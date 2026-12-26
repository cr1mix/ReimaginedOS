// ReimaginedOS Task Manager. Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
// Processes (grouped like Windows: Apps / Background / Windows processes), Performance (CPU, memory, disk, network),
// Startup apps and Services. One process snapshot per second; only the visible page is turned into UI rows.
#![windows_subsystem = "windows"]

mod icons;
mod services;
mod startup;
mod sys;

use std::cell::RefCell;
use std::collections::{HashMap, HashSet, VecDeque};
use std::rc::Rc;
use std::time::{Duration, Instant};

use slint::{Color, ComponentHandle, Model, ModelRc, SharedString, VecModel};
use windows::core::{HSTRING, PCWSTR};
use windows::Win32::UI::Shell::{IsUserAnAdmin, ShellExecuteW};
use windows::Win32::UI::WindowsAndMessaging::SW_SHOWNORMAL;

slint::include_modules!();

const HIST: usize = 60;
const WINDOWS_NAMES: &[&str] = &[
    "system", "registry", "smss.exe", "csrss.exe", "wininit.exe", "winlogon.exe", "services.exe", "lsass.exe", "svchost.exe",
    "fontdrvhost.exe", "dwm.exe", "memory compression", "lsaiso.exe", "spoolsv.exe", "sihost.exe", "ctfmon.exe",
];

struct Hist {
    cpu: VecDeque<f32>,
    mem: VecDeque<f32>,
    disk: VecDeque<f64>,
    net: VecDeque<f64>,
}

struct State {
    ncpu: u32,
    prev: HashMap<u32, (i64, i64, i64)>, // pid -> (cpu time, io bytes, create time)
    prev_at: Instant,
    prev_sys: (u64, u64),
    prev_net: (u64, u64),
    procs: Vec<sys::Proc>,
    total_cpu: f32,
    disk_rate: f64,
    net_rate: (f64, f64),
    paths: HashMap<(u32, i64), Option<String>>,
    cache: icons::Cache,
    expanded: HashSet<String>,
    hist: Hist,
    startup: Vec<startup::Entry>,
    services: Vec<services::Service>,
    sysroot: String,
    cpu_name: String,
    snack_gen: u32,
    rows: Rc<VecModel<ProcRow>>,
    groups: HashMap<String, Vec<u32>>, // selection key -> pids (for End task)
    group_path: HashMap<String, String>,
}

type Shared = Rc<RefCell<State>>;

fn main() {
    let ui = TaskManagerWindow::new().expect("window");
    ros_common::fit_to_screen(ui.window(), 1040.0, 700.0); // default window size, before anything touches the window
    let elevated = unsafe { IsUserAnAdmin().as_bool() };
    ui.set_elevated(elevated);
    let rows = Rc::new(VecModel::<ProcRow>::default());
    ui.set_procs(ModelRc::from(rows.clone()));

    let sysroot = std::env::var("SystemRoot").unwrap_or_else(|_| r"C:\Windows".into()).to_lowercase();
    let st: Shared = Rc::new(RefCell::new(State {
        ncpu: sys::cpu_count(),
        prev: HashMap::new(),
        prev_at: Instant::now(),
        prev_sys: sys::system_times(),
        prev_net: sys::network_bytes(),
        procs: vec![],
        total_cpu: 0.0,
        disk_rate: 0.0,
        net_rate: (0.0, 0.0),
        paths: HashMap::new(),
        cache: icons::Cache::default(),
        expanded: HashSet::new(),
        hist: Hist { cpu: VecDeque::new(), mem: VecDeque::new(), disk: VecDeque::new(), net: VecDeque::new() },
        startup: vec![],
        services: vec![],
        sysroot,
        cpu_name: cpu_name(),
        snack_gen: 0,
        rows,
        groups: HashMap::new(),
        group_path: HashMap::new(),
    }));

    sample(&st);
    wire(&ui, &st);
    refresh_page(&ui, &st);

    let timer = slint::Timer::default();
    {
        let w = ui.as_weak();
        let st = st.clone();
        timer.start(slint::TimerMode::Repeated, Duration::from_secs(1), move || {
            sample(&st);
            if let Some(ui) = w.upgrade() {
                match ui.get_page() {
                    0 => build_procs(&ui, &st),
                    1 => build_perf(&ui, &st),
                    _ => {}
                }
            }
        });
    }

    ui.show().expect("show");
    ros_common::style_window(ui.window());
    slint::run_event_loop().expect("event loop");
}

fn cpu_name() -> String {
    use winreg::enums::HKEY_LOCAL_MACHINE;
    winreg::RegKey::predef(HKEY_LOCAL_MACHINE)
        .open_subkey(r"HARDWARE\DESCRIPTION\System\CentralProcessor\0")
        .and_then(|k| k.get_value::<String, _>("ProcessorNameString"))
        .map(|s| s.trim().to_string())
        .unwrap_or_default()
}

// ---- sampling ------------------------------------------------------------------------------------------------------

fn push<T>(q: &mut VecDeque<T>, v: T) {
    q.push_back(v);
    while q.len() > HIST {
        q.pop_front();
    }
}

fn sample(st: &Shared) {
    let mut s = st.borrow_mut();
    let now = Instant::now();
    let dt = now.duration_since(s.prev_at).as_secs_f64().max(0.05);
    let mut procs = sys::processes();
    let ncpu = s.ncpu as f64;
    let mut next = HashMap::with_capacity(procs.len());
    let mut disk_total = 0.0;
    for p in procs.iter_mut() {
        if let Some(&(cpu0, io0, ct)) = s.prev.get(&p.pid) {
            if ct == p.create_time {
                p.cpu = (((p.cpu_time - cpu0).max(0) as f64 / 1e7) / dt / ncpu * 100.0) as f32;
                p.disk = (p.io_bytes - io0).max(0) as f64 / dt;
                disk_total += p.disk;
            }
        }
        next.insert(p.pid, (p.cpu_time, p.io_bytes, p.create_time));
    }
    s.prev = next;
    s.prev_at = now;

    let (idle, busy) = sys::system_times();
    let (i0, b0) = s.prev_sys;
    let (di, db) = (idle.saturating_sub(i0) as f64, busy.saturating_sub(b0) as f64);
    s.total_cpu = if db > 0.0 { ((1.0 - di / db) * 100.0).clamp(0.0, 100.0) as f32 } else { 0.0 };
    s.prev_sys = (idle, busy);

    let net = sys::network_bytes();
    let (r0, t0) = s.prev_net;
    s.net_rate = (net.0.saturating_sub(r0) as f64 / dt, net.1.saturating_sub(t0) as f64 / dt);
    s.prev_net = net;
    s.disk_rate = disk_total;

    let m = sys::memory();
    let used = 100.0 * (m.total - m.avail) as f32 / m.total.max(1) as f32;
    let cpu = s.total_cpu;
    let nr = s.net_rate.0 + s.net_rate.1;
    push(&mut s.hist.cpu, cpu);
    push(&mut s.hist.mem, used);
    push(&mut s.hist.disk, disk_total);
    push(&mut s.hist.net, nr);
    // forget paths of processes that are gone
    let alive: HashSet<(u32, i64)> = procs.iter().map(|p| (p.pid, p.create_time)).collect();
    s.paths.retain(|k, _| alive.contains(k));
    s.procs = procs;
}

// ---- processes page ------------------------------------------------------------------------------------------------

fn fmt_mem(b: f64) -> String {
    if b >= 1024.0 * 1024.0 * 1024.0 {
        format!("{:.1} GB", b / 1024.0 / 1024.0 / 1024.0)
    } else {
        format!("{:.1} MB", b / 1024.0 / 1024.0)
    }
}

fn fmt_rate(b: f64) -> String {
    if b < 0.05 * 1024.0 * 1024.0 { "0 MB/s".into() } else { format!("{:.1} MB/s", b / 1024.0 / 1024.0) }
}

fn fmt_cpu(c: f32) -> String {
    if c < 0.05 { "0%".into() } else { format!("{c:.1}%") }
}

struct Group {
    key: String,
    path: Option<String>,
    name: String,
    pids: Vec<usize>, // indices into procs
    cpu: f32,
    mem: u64,
    disk: f64,
    section: u8, // 0 apps, 1 background, 2 windows
}

fn build_procs(ui: &TaskManagerWindow, st: &Shared) {
    let mut guard = st.borrow_mut();
    let s = &mut *guard;
    let windows = sys::window_pids();
    let total_mem = sys::memory().total.max(1) as f64;
    let search = ui.get_search().to_lowercase();

    // resolve image paths (cached per pid + start time)
    let mut groups: Vec<Group> = Vec::new();
    let mut index: HashMap<String, usize> = HashMap::new();
    for (i, p) in s.procs.iter().enumerate() {
        if p.pid == 0 {
            continue;
        }
        let key = (p.pid, p.create_time);
        let path = s.paths.entry(key).or_insert_with(|| sys::image_path(p.pid)).clone();
        let gkey = format!("g:{}", path.as_deref().map(|x| x.to_lowercase()).unwrap_or_else(|| p.name.to_lowercase()));
        let gi = *index.entry(gkey.clone()).or_insert_with(|| {
            groups.push(Group { key: gkey.clone(), path: path.clone(), name: String::new(), pids: vec![], cpu: 0.0, mem: 0, disk: 0.0, section: 1 });
            groups.len() - 1
        });
        let g = &mut groups[gi];
        g.pids.push(i);
        g.cpu += p.cpu;
        g.mem += p.mem;
        g.disk += p.disk;
    }
    for g in groups.iter_mut() {
        let first = &s.procs[g.pids[0]];
        g.name = match &g.path {
            Some(path) => s.cache.name(path, &first.name),
            None => first.name.clone(),
        };
        let lname = first.name.to_lowercase();
        let in_windir = g.path.as_deref().map(|p| p.to_lowercase().starts_with(&s.sysroot)).unwrap_or(false);
        // system processes are never "Apps", even when they own a window (csrss owns the hard-error dialogs)
        let system = WINDOWS_NAMES.contains(&lname.as_str()) || g.path.is_none();
        g.section = if system {
            2
        } else if g.pids.iter().any(|&i| windows.contains_key(&s.procs[i].pid)) {
            0
        } else if in_windir {
            2
        } else {
            1
        };
    }
    if !search.is_empty() {
        groups.retain(|g| {
            g.name.to_lowercase().contains(&search) || g.pids.iter().any(|&i| s.procs[i].name.to_lowercase().contains(&search) || s.procs[i].pid.to_string() == search)
        });
    }

    let (col, desc) = (ui.get_sort_col(), ui.get_sort_desc());
    let cmp = |a: &Group, b: &Group| {
        let o = match col {
            0 => a.name.to_lowercase().cmp(&b.name.to_lowercase()),
            1 => a.cpu.partial_cmp(&b.cpu).unwrap_or(std::cmp::Ordering::Equal),
            2 => a.mem.cmp(&b.mem),
            3 => a.disk.partial_cmp(&b.disk).unwrap_or(std::cmp::Ordering::Equal),
            _ => s.procs[a.pids[0]].pid.cmp(&s.procs[b.pids[0]].pid),
        };
        let o = if desc { o.reverse() } else { o };
        o.then_with(|| b.mem.cmp(&a.mem))
    };

    let mut rows: Vec<ProcRow> = Vec::with_capacity(s.procs.len() + 3);
    s.groups.clear();
    s.group_path.clear();
    let blank = slint::Image::default();
    for (sec, title) in [(0u8, "Apps"), (1, "Background processes"), (2, "Windows processes")] {
        let mut gs: Vec<&Group> = groups.iter().filter(|g| g.section == sec).collect();
        if gs.is_empty() {
            continue;
        }
        gs.sort_by(|a, b| cmp(a, b));
        rows.push(ProcRow { kind: 0, key: format!("s:{sec}").into(), name: format!("{title} ({})", gs.len()).into(), icon: blank.clone(), ..Default::default() });
        for g in gs {
            let icon = g.path.as_deref().and_then(|p| s.cache.icon(p));
            let single = g.pids.len() == 1;
            let key = if single { format!("p:{}", s.procs[g.pids[0]].pid) } else { g.key.clone() };
            let expanded = !single && s.expanded.contains(&g.key);
            s.groups.insert(key.clone(), g.pids.iter().map(|&i| s.procs[i].pid).collect());
            if let Some(p) = &g.path {
                s.group_path.insert(key.clone(), p.clone());
            }
            rows.push(ProcRow {
                kind: 1,
                key: key.into(),
                name: g.name.clone().into(),
                has_icon: icon.is_some(),
                icon: icon.clone().unwrap_or_default(),
                count: g.pids.len() as i32,
                expanded,
                cpu: fmt_cpu(g.cpu).into(),
                cpu_load: (g.cpu / 50.0).min(1.0),
                mem: fmt_mem(g.mem as f64).into(),
                mem_load: (g.mem as f64 / (total_mem * 0.2)).min(1.0) as f32,
                disk: fmt_rate(g.disk).into(),
                disk_load: (g.disk / (40.0 * 1024.0 * 1024.0)).min(1.0) as f32,
                pid: if single { s.procs[g.pids[0]].pid.to_string().into() } else { SharedString::new() },
            });
            if expanded {
                let mut kids: Vec<usize> = g.pids.clone();
                kids.sort_by(|a, b| s.procs[*b].mem.cmp(&s.procs[*a].mem));
                for i in kids {
                    let p = &s.procs[i];
                    let key = format!("p:{}", p.pid);
                    s.groups.insert(key.clone(), vec![p.pid]);
                    if let Some(path) = &g.path {
                        s.group_path.insert(key.clone(), path.clone());
                    }
                    rows.push(ProcRow {
                        kind: 2,
                        key: key.into(),
                        name: p.name.clone().into(),
                        has_icon: icon.is_some(),
                        icon: icon.clone().unwrap_or_default(),
                        count: 1,
                        expanded: false,
                        cpu: fmt_cpu(p.cpu).into(),
                        cpu_load: (p.cpu / 50.0).min(1.0),
                        mem: fmt_mem(p.mem as f64).into(),
                        mem_load: (p.mem as f64 / (total_mem * 0.2)).min(1.0) as f32,
                        disk: fmt_rate(p.disk).into(),
                        disk_load: (p.disk / (40.0 * 1024.0 * 1024.0)).min(1.0) as f32,
                        pid: p.pid.to_string().into(),
                    });
                }
            }
        }
    }

    // update the model in place when the row layout is unchanged (no re-creation, no flicker)
    let model = s.rows.clone();
    let same = model.row_count() == rows.len() && rows.iter().enumerate().all(|(i, r)| model.row_data(i).map(|o| o.key == r.key && o.kind == r.kind).unwrap_or(false));
    if same {
        for (i, r) in rows.into_iter().enumerate() {
            if model.row_data(i).as_ref() != Some(&r) {
                model.set_row_data(i, r);
            }
        }
    } else {
        model.set_vec(rows);
    }

    let m = sys::memory();
    ui.set_total_cpu(format!("{:.0}%", s.total_cpu).into());
    ui.set_total_mem(format!("{:.0}%", 100.0 * (m.total - m.avail) as f64 / m.total.max(1) as f64).into());
    ui.set_total_disk(fmt_rate(s.disk_rate).into());
    ui.set_proc_count(s.procs.len().saturating_sub(1) as i32);
}

// ---- performance page ----------------------------------------------------------------------------------------------

/// History scaled to 0..1 for the column graphs.
fn values_of(vals: impl Iterator<Item = f64>, max: f64) -> ModelRc<f32> {
    let v: Vec<f32> = vals.map(|x| (x / max.max(1e-9)).clamp(0.0, 1.0) as f32).collect();
    ModelRc::new(VecModel::from(v))
}

fn build_perf(ui: &TaskManagerWindow, st: &Shared) {
    let s = st.borrow();
    let m = sys::memory();
    let gb = |b: u64| format!("{:.1} GB", b as f64 / 1024.0 / 1024.0 / 1024.0);
    let disk_max = s.hist.disk.iter().cloned().fold(1024.0 * 1024.0, f64::max);
    let net_max = s.hist.net.iter().cloned().fold(125_000.0, f64::max);
    let red = Color::from_rgb_u8(0xFF, 0xB4, 0xAB);
    let cards = vec![
        PerfCard { title: "CPU".into(), value: format!("{:.0}%", s.total_cpu).into(), sub: format!("{} logical processors", s.ncpu).into(), values: values_of(s.hist.cpu.iter().map(|&x| x as f64), 100.0), color: red },
        PerfCard { title: "Memory".into(), value: format!("{} / {}", gb(m.total - m.avail), gb(m.total)).into(), sub: format!("{:.0}% in use", 100.0 * (m.total - m.avail) as f64 / m.total.max(1) as f64).into(), values: values_of(s.hist.mem.iter().map(|&x| x as f64), 100.0), color: Color::from_rgb_u8(0xE7, 0xBD, 0xB8) },
        PerfCard { title: "Disk".into(), value: fmt_rate(s.disk_rate).into(), sub: "All processes".into(), values: values_of(s.hist.disk.iter().cloned(), disk_max), color: Color::from_rgb_u8(0xE0, 0xC3, 0x8C) },
        PerfCard {
            title: "Network".into(),
            value: format!("R {}  S {}", net(s.net_rate.0), net(s.net_rate.1)).into(),
            sub: "All adapters".into(),
            values: values_of(s.hist.net.iter().cloned(), net_max),
            color: Color::from_rgb_u8(0xB7, 0xC8, 0xE8),
        },
    ];
    let sel = ui.get_perf_sel();
    let uptime = Duration::from_millis(unsafe { windows::Win32::System::SystemInformation::GetTickCount64() });
    let up = format!("{}:{:02}:{:02}:{:02}", uptime.as_secs() / 86400, uptime.as_secs() / 3600 % 24, uptime.as_secs() / 60 % 60, uptime.as_secs() % 60);
    let threads: u32 = s.procs.iter().map(|p| p.threads).sum();
    let handles: u32 = s.procs.iter().map(|p| p.handles).sum();
    let stat = |l: &str, v: String| Stat { label: l.into(), value: v.into() };
    let (title, model, stats) = match sel {
        0 => ("CPU", s.cpu_name.clone(), vec![
            stat("Utilization", format!("{:.0}%", s.total_cpu)),
            stat("Processes", s.procs.len().saturating_sub(1).to_string()),
            stat("Threads", threads.to_string()),
            stat("Handles", handles.to_string()),
            stat("Logical processors", s.ncpu.to_string()),
            stat("Up time", up),
        ]),
        1 => ("Memory", gb(m.total), vec![
            stat("In use", gb(m.total - m.avail)),
            stat("Available", gb(m.avail)),
            stat("Committed", format!("{} / {}", gb(m.commit_total), gb(m.commit_limit))),
        ]),
        2 => ("Disk", String::new(), vec![stat("Read + write", fmt_rate(s.disk_rate)), stat("Peak (60 s)", fmt_rate(disk_max))]),
        _ => ("Network", String::new(), vec![stat("Receive", net(s.net_rate.0)), stat("Send", net(s.net_rate.1)), stat("Peak (60 s)", net(net_max))]),
    };
    ui.set_cards(ModelRc::new(VecModel::from(cards)));
    ui.set_perf_title(title.into());
    ui.set_perf_model(model.into());
    ui.set_perf_stats(ModelRc::new(VecModel::from(stats)));
}

fn net(bytes_per_s: f64) -> String {
    let bits = bytes_per_s * 8.0;
    if bits >= 1e9 { format!("{:.1} Gbps", bits / 1e9) } else if bits >= 1e6 { format!("{:.1} Mbps", bits / 1e6) } else { format!("{:.0} Kbps", bits / 1e3) }
}

// ---- startup / services pages --------------------------------------------------------------------------------------

fn build_startup(ui: &TaskManagerWindow, st: &Shared) {
    let mut s = st.borrow_mut();
    s.startup = startup::list();
    let entries = s.startup.clone();
    let rows: Vec<StartupRow> = entries
        .iter()
        .map(|e| {
            let icon = e.exe.as_deref().and_then(|p| s.cache.icon(p));
            StartupRow {
                name: e.name.clone().into(),
                command: e.command.clone().into(),
                source: e.source.clone().into(),
                enabled: e.enabled,
                has_icon: icon.is_some(),
                icon: icon.unwrap_or_default(),
            }
        })
        .collect();
    ui.set_startup(ModelRc::new(VecModel::from(rows)));
}

fn build_services(ui: &TaskManagerWindow, st: &Shared) {
    let mut s = st.borrow_mut();
    let q = ui.get_search().to_lowercase();
    s.services = services::list().into_iter().filter(|x| q.is_empty() || x.name.to_lowercase().contains(&q) || x.display.to_lowercase().contains(&q)).collect();
    let rows: Vec<ServiceRow> = s
        .services
        .iter()
        .map(|x| ServiceRow {
            name: x.name.clone().into(),
            display: x.display.clone().into(),
            state: services::state_label(x.state).into(),
            running: x.state == 4,
            pid: if x.pid > 0 { x.pid.to_string().into() } else { SharedString::new() },
            start: services::start_label(x.start_type).into(),
        })
        .collect();
    ui.set_services(ModelRc::new(VecModel::from(rows)));
}

fn refresh_page(ui: &TaskManagerWindow, st: &Shared) {
    match ui.get_page() {
        0 => build_procs(ui, st),
        1 => build_perf(ui, st),
        2 => build_startup(ui, st),
        _ => build_services(ui, st),
    }
}

fn snack(ui: &TaskManagerWindow, st: &Shared, msg: String) {
    let gen = {
        let mut s = st.borrow_mut();
        s.snack_gen += 1;
        s.snack_gen
    };
    ui.set_snackbar(msg.into());
    let w = ui.as_weak();
    let st = st.clone();
    slint::Timer::single_shot(Duration::from_secs(4), move || {
        if st.borrow().snack_gen == gen {
            if let Some(ui) = w.upgrade() {
                ui.set_snackbar(SharedString::new());
            }
        }
    });
}

fn shell_exec(file: &str, params: &str, admin: bool) -> bool {
    unsafe {
        let r = ShellExecuteW(
            None,
            &HSTRING::from(if admin { "runas" } else { "open" }),
            &HSTRING::from(file),
            &HSTRING::from(params),
            PCWSTR::null(),
            SW_SHOWNORMAL,
        );
        r.0 as isize > 32
    }
}

fn split_command(s: &str) -> (String, String) {
    let s = s.trim();
    if let Some(rest) = s.strip_prefix('"') {
        let end = rest.find('"').unwrap_or(rest.len());
        (rest[..end].to_string(), rest.get(end + 1..).unwrap_or("").trim().to_string())
    } else {
        match s.split_once(' ') {
            // keep paths with spaces working when the whole thing exists ("C:\Program Files\x\y.exe")
            Some((a, b)) if !std::path::Path::new(s).exists() => (a.to_string(), b.to_string()),
            _ => (s.to_string(), String::new()),
        }
    }
}

// ---- wiring --------------------------------------------------------------------------------------------------------

fn wire(ui: &TaskManagerWindow, st: &Shared) {
    macro_rules! on {
        ($setter:ident, |$ui:ident, $st:ident $(, $arg:ident : $t:ty)*| $body:block) => {{
            let w = ui.as_weak();
            let s = st.clone();
            ui.$setter(move |$($arg: $t),*| {
                let Some($ui) = w.upgrade() else { return Default::default() };
                let $st = &s;
                $body
            });
        }};
    }

    on!(on_page_changed, |ui, st, _p: i32| { refresh_page(&ui, st); });
    on!(on_search_changed, |ui, st, _t: SharedString| { refresh_page(&ui, st); });
    on!(on_sort_by, |ui, st, c: i32| {
        if ui.get_sort_col() == c {
            ui.set_sort_desc(!ui.get_sort_desc());
        } else {
            ui.set_sort_col(c);
            ui.set_sort_desc(c != 0 && c != 4);
        }
        build_procs(&ui, st);
    });
    on!(on_toggle_group, |ui, st, key: SharedString| {
        {
            let mut s = st.borrow_mut();
            let k = key.to_string();
            if !s.expanded.remove(&k) {
                s.expanded.insert(k);
            }
        }
        build_procs(&ui, st);
    });
    on!(on_end_task, |ui, st| {
        let key = ui.get_selected().to_string();
        let pids = st.borrow().groups.get(&key).cloned().unwrap_or_default();
        if pids.is_empty() {
            return;
        }
        let failed = pids.iter().filter(|&&p| !sys::kill(p)).count();
        if failed > 0 {
            let hint = if ui.get_elevated() { "" } else { " Restart Task Manager as administrator to end it." };
            snack(&ui, st, format!("Couldn't end {failed} process{}.{hint}", if failed == 1 { "" } else { "es" }));
        }
        ui.set_selected(SharedString::new());
        sample(st);
        build_procs(&ui, st);
    });
    on!(on_open_location, |ui, st| {
        let key = ui.get_selected().to_string();
        if let Some(p) = st.borrow().group_path.get(&key) {
            let _ = std::process::Command::new("explorer.exe").arg(format!("/select,{p}")).spawn();
        }
    });
    on!(on_run_task, |ui, st, cmd: SharedString, admin: bool| {
        let (f, a) = split_command(&cmd);
        if f.is_empty() {
            return;
        }
        if shell_exec(&f, &a, admin) {
            ui.set_run_dialog(false);
        } else {
            snack(&ui, st, format!("Windows can't find \"{f}\""));
        }
    });
    on!(on_restart_elevated, |_ui, _st| {
        if let Ok(exe) = std::env::current_exe() {
            if shell_exec(&exe.to_string_lossy(), "", true) {
                let _ = slint::quit_event_loop();
            }
        }
    });
    on!(on_startup_toggled, |ui, st, i: i32, on: bool| {
        let e = st.borrow().startup.get(i as usize).cloned();
        if let Some(e) = e {
            if !startup::set_enabled(&e, on) {
                snack(&ui, st, "Couldn't change it. Startup apps for all users need administrator rights.".into());
            }
        }
        build_startup(&ui, st);
    });
    on!(on_service_action, |ui, st, i: i32, what: SharedString| {
        let name = st.borrow().services.get(i as usize).map(|x| x.name.clone());
        let Some(name) = name else { return };
        let r = match what.as_str() {
            "start" => services::control(&name, true),
            "stop" => services::control(&name, false),
            _ => services::control(&name, false).and_then(|_| {
                std::thread::sleep(Duration::from_millis(1500));
                services::control(&name, true)
            }),
        };
        if let Err(e) = r {
            snack(&ui, st, format!("{name}: {}", e.trim()));
        }
        let w = ui.as_weak();
        let s2 = st.clone();
        slint::Timer::single_shot(Duration::from_millis(800), move || {
            if let Some(ui) = w.upgrade() {
                build_services(&ui, &s2);
            }
        });
    });
}
