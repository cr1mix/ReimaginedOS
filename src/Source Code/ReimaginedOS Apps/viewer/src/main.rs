// ReimaginedOS Image Viewer. Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
// Opens a picture, browses the other pictures of its folder (arrows / wheel-free: the wheel zooms), zoom and pan,
// rotate (view only), file info, delete to the Recycle Bin, copy, set as desktop background. Decoding runs on a
// worker thread; big photos also get a downscaled copy that is shown while zoomed out.
#![windows_subsystem = "windows"]

mod decode;
mod winops;

use std::cell::RefCell;
use std::path::{Path, PathBuf};
use std::rc::Rc;
use std::time::Duration;

use decode::Buf;
use slint::{ComponentHandle, Image, ModelRc, SharedString, VecModel};

slint::include_modules!();

struct Pic {
    path: PathBuf,
    frames: Vec<(Buf, u32)>, // rotated as shown
    small: Option<Buf>,
    w: u32,
    h: u32,
    kind: String,
    rotation: u8,
    using_small: bool,
    frame: usize,
}

struct App {
    files: Vec<PathBuf>,
    idx: usize,
    pic: Option<Pic>,
    gen: u64,
    anim: slint::Timer,
    snack_gen: u32,
}

type Shared = Rc<RefCell<App>>;

fn main() {
    let ui = ViewerWindow::new().expect("window");
    let app: Shared = Rc::new(RefCell::new(App { files: vec![], idx: 0, pic: None, gen: 0, anim: slint::Timer::default(), snack_gen: 0 }));
    wire(&ui, &app);

    // the picture from the command line; an unquoted path with spaces counts as one name
    let words: Vec<String> = std::env::args_os().skip(1).map(|a| a.to_string_lossy().into_owned()).filter(|a| !a.is_empty() && !a.starts_with('/')).collect();
    let joined = words.join(" ");
    let first = if words.len() > 1 && Path::new(&joined).is_file() { Some(PathBuf::from(joined)) } else { words.into_iter().next().map(PathBuf::from) };
    if let Some(p) = first {
        open_path(&ui, &app, p);
    }

    ros_common::fit_to_screen(ui.window(), 1100.0, 740.0); // default window size
    ui.show().expect("show");
    ros_common::style_window(ui.window());
    ui.invoke_focus_canvas();
    slint::run_event_loop().expect("event loop");
}

// ---- folder ----------------------------------------------------------------------------------------------------------

fn folder_files(p: &Path) -> Vec<PathBuf> {
    let Some(dir) = p.parent() else { return vec![p.to_path_buf()] };
    let mut v: Vec<PathBuf> = std::fs::read_dir(dir)
        .into_iter()
        .flatten()
        .flatten()
        .filter(|e| e.file_type().map(|t| t.is_file()).unwrap_or(false))
        .map(|e| e.path())
        .filter(|f| decode::supported(f))
        .collect();
    v.sort_by(|a, b| decode::natural_cmp(&a.file_name().unwrap_or_default().to_string_lossy(), &b.file_name().unwrap_or_default().to_string_lossy()));
    if !v.iter().any(|f| f == p) {
        v.push(p.to_path_buf());
    }
    v
}

fn open_path(ui: &ViewerWindow, app: &Shared, p: PathBuf) {
    let p = std::fs::canonicalize(&p).map(|c| PathBuf::from(c.to_string_lossy().trim_start_matches(r"\\?\"))).unwrap_or(p);
    let files = folder_files(&p);
    let idx = files.iter().position(|f| f == &p).unwrap_or(0);
    {
        let mut a = app.borrow_mut();
        a.files = files;
        a.idx = idx;
    }
    load_current(ui, app);
}

fn go(ui: &ViewerWindow, app: &Shared, to: isize) {
    {
        let mut a = app.borrow_mut();
        if a.files.is_empty() {
            return;
        }
        let n = a.files.len() as isize;
        let i = to.clamp(0, n - 1) as usize;
        if i == a.idx && a.pic.is_some() {
            return;
        }
        a.idx = i;
    }
    load_current(ui, app);
}

// ---- loading -------------------------------------------------------------------------------------------------------

fn load_current(ui: &ViewerWindow, app: &Shared) {
    let (path, gen, pos, n) = {
        let mut a = app.borrow_mut();
        a.gen += 1;
        a.anim.stop();
        let Some(p) = a.files.get(a.idx).cloned() else { return };
        (p, a.gen, a.idx, a.files.len())
    };
    let name = path.file_name().map(|n| n.to_string_lossy().into_owned()).unwrap_or_default();
    ui.set_file_name(name.into());
    ui.set_position(if n > 1 { format!("{} / {}", pos + 1, n).into() } else { SharedString::new() });
    ui.set_can_prev(pos > 0);
    ui.set_can_next(pos + 1 < n);
    ui.set_loading(true);
    ui.set_error(SharedString::new());

    // the result comes back through the event loop; the UI thread finds the App again in APP (Rc is not Send)
    let w = ui.as_weak();
    std::thread::spawn(move || {
        let r = decode::load(&path);
        let _ = slint::invoke_from_event_loop(move || {
            let Some(ui) = w.upgrade() else { return };
            APP.with(|cell| {
                if let Some(app) = cell.borrow().as_ref() {
                    finish_load(&ui, app, gen, path, r);
                }
            });
        });
    });
}

thread_local! {
    static APP: RefCell<Option<Shared>> = const { RefCell::new(None) };
}

fn finish_load(ui: &ViewerWindow, app: &Shared, gen: u64, path: PathBuf, r: Result<decode::Decoded, String>) {
    if app.borrow().gen != gen {
        return; // the user moved on meanwhile
    }
    ui.set_loading(false);
    match r {
        Ok(d) => {
            app.borrow_mut().pic = Some(Pic { path, frames: d.frames, small: d.small, w: d.w, h: d.h, kind: d.kind, rotation: 0, using_small: false, frame: 0 });
            ui.set_fit(true);
            show_pic(ui, app);
            start_animation(ui, app);
        }
        Err(e) => {
            app.borrow_mut().pic = None;
            ui.set_has_image(false);
            ui.set_picture(Image::default());
            ui.set_error(format!("Can't show this picture.\n{e}").into());
            ui.set_info(ModelRc::default());
        }
    }
}

/// Pushes the current picture (full or downscaled copy) and its info to the window.
fn show_pic(ui: &ViewerWindow, app: &Shared) {
    let mut a = app.borrow_mut();
    let Some(p) = a.pic.as_mut() else { return };
    let (ow, oh) = if p.rotation % 2 == 1 { (p.h, p.w) } else { (p.w, p.h) };
    ui.set_orig_w(ow as f32);
    ui.set_orig_h(oh as f32);
    let zoom = ui.get_eff_zoom();
    p.using_small = wants_small(p, zoom);
    let buf = if p.using_small { p.small.clone().unwrap() } else { p.frames[p.frame.min(p.frames.len() - 1)].0.clone() };
    ui.set_picture(Image::from_rgba8(buf));
    ui.set_has_image(true);

    let size = std::fs::metadata(&p.path).ok();
    let bytes = size.as_ref().map(|m| m.len()).unwrap_or(0);
    let mp = (p.w as f64 * p.h as f64) / 1e6;
    let mut rows = vec![
        InfoRow { label: "Name".into(), value: p.path.file_name().unwrap_or_default().to_string_lossy().into_owned().into() },
        InfoRow { label: "Dimensions".into(), value: format!("{} x {} pixels ({mp:.1} MP)", ow, oh).into() },
        InfoRow { label: "Type".into(), value: if p.frames.len() > 1 { format!("{} ({} frames)", p.kind, p.frames.len()) } else { p.kind.clone() }.into() },
        InfoRow { label: "File size".into(), value: human_size(bytes).into() },
    ];
    if let Some(t) = size.and_then(|m| m.modified().ok()) {
        rows.push(InfoRow { label: "Modified".into(), value: winops::local_time(t).into() });
    }
    if let Some(dir) = p.path.parent() {
        rows.push(InfoRow { label: "Folder".into(), value: dir.display().to_string().into() });
    }
    ui.set_info(ModelRc::new(VecModel::from(rows)));
}

fn wants_small(p: &Pic, zoom: f32) -> bool {
    match &p.small {
        Some(s) => {
            let shown = zoom as f64 * p.w.max(p.h) as f64;
            shown <= s.width().max(s.height()) as f64 * 1.05
        }
        None => false,
    }
}

fn human_size(b: u64) -> String {
    let f = b as f64;
    if f >= 1024.0 * 1024.0 { format!("{:.1} MB", f / 1024.0 / 1024.0) } else if f >= 1024.0 { format!("{:.0} KB", f / 1024.0) } else { format!("{b} bytes") }
}

fn start_animation(ui: &ViewerWindow, app: &Shared) {
    let (gen, delay) = {
        let a = app.borrow();
        match &a.pic {
            Some(p) if p.frames.len() > 1 => (a.gen, p.frames[p.frame].1),
            _ => return,
        }
    };
    let w = ui.as_weak();
    let app2 = app.clone();
    app.borrow().anim.start(slint::TimerMode::SingleShot, Duration::from_millis(delay as u64), move || {
        let Some(ui) = w.upgrade() else { return };
        {
            let mut a = app2.borrow_mut();
            if a.gen != gen {
                return;
            }
            let Some(p) = a.pic.as_mut() else { return };
            p.frame = (p.frame + 1) % p.frames.len();
            ui.set_picture(Image::from_rgba8(p.frames[p.frame].0.clone()));
        }
        start_animation(&ui, &app2);
    });
}

fn snack(ui: &ViewerWindow, app: &Shared, msg: &str) {
    let gen = {
        let mut a = app.borrow_mut();
        a.snack_gen += 1;
        a.snack_gen
    };
    ui.set_snackbar(msg.into());
    let w = ui.as_weak();
    let app = app.clone();
    slint::Timer::single_shot(Duration::from_secs(3), move || {
        if app.borrow().snack_gen == gen {
            if let Some(ui) = w.upgrade() {
                ui.set_snackbar(SharedString::new());
            }
        }
    });
}

fn current_path(app: &Shared) -> Option<PathBuf> {
    app.borrow().pic.as_ref().map(|p| p.path.clone())
}

// ---- wiring --------------------------------------------------------------------------------------------------------

fn wire(ui: &ViewerWindow, app: &Shared) {
    APP.with(|c| *c.borrow_mut() = Some(app.clone()));
    macro_rules! on {
        ($setter:ident, |$ui:ident, $app:ident $(, $arg:ident : $t:ty)*| $body:block) => {{
            let w = ui.as_weak();
            let s = app.clone();
            ui.$setter(move |$($arg: $t),*| {
                let Some($ui) = w.upgrade() else { return Default::default() };
                let $app = &s;
                $body
            });
        }};
    }

    on!(on_open, |ui, app| {
        let owner = ros_common::hwnd_of(ui.window());
        let filters = [("Pictures", "*.jpg;*.jpeg;*.jpe;*.jfif;*.png;*.gif;*.bmp;*.dib;*.webp;*.ico;*.tif;*.tiff"), ("All files", "*.*")];
        if let Some(p) = ros_common::dialogs::open_files(owner, &filters).into_iter().next() {
            open_path(&ui, app, p);
        }
    });
    on!(on_prev, |ui, app| {
        let i = app.borrow().idx as isize;
        go(&ui, app, i - 1);
    });
    on!(on_next, |ui, app| {
        let i = app.borrow().idx as isize;
        go(&ui, app, i + 1);
    });
    on!(on_first, |ui, app| { go(&ui, app, 0); });
    on!(on_last, |ui, app| {
        let n = app.borrow().files.len() as isize;
        go(&ui, app, n - 1);
    });
    on!(on_rotate, |ui, app, dir: i32| {
        {
            let mut a = app.borrow_mut();
            let Some(p) = a.pic.as_mut() else { return };
            let steps = if dir > 0 { 1 } else { 3 };
            for f in p.frames.iter_mut() {
                f.0 = decode::rotate(&f.0, steps);
            }
            if let Some(s) = &p.small {
                p.small = Some(decode::rotate(s, steps));
            }
            p.rotation = (p.rotation + steps) % 4;
        }
        ui.set_fit(true);
        show_pic(&ui, app);
    });
    on!(on_zoom_changed, |ui, app, z: f32| {
        let change = app.borrow().pic.as_ref().map(|p| wants_small(p, z) != p.using_small).unwrap_or(false);
        if change {
            show_pic(&ui, app);
        }
    });
    on!(on_delete_file, |ui, app| {
        let Some(path) = current_path(app) else { return };
        if !winops::recycle(ros_common::hwnd_of(ui.window()), &path) {
            snack(&ui, app, "Couldn't delete the picture");
            return;
        }
        let empty = {
            let mut a = app.borrow_mut();
            let i = a.idx;
            a.files.retain(|f| f != &path);
            a.pic = None;
            if a.idx >= a.files.len() && !a.files.is_empty() {
                a.idx = a.files.len() - 1;
            }
            let _ = i;
            a.files.is_empty()
        };
        if empty {
            app.borrow_mut().gen += 1;
            ui.set_has_image(false);
            ui.set_picture(Image::default());
            ui.set_file_name(SharedString::new());
            ui.set_position(SharedString::new());
            ui.set_can_prev(false);
            ui.set_can_next(false);
        } else {
            load_current(&ui, app);
        }
        snack(&ui, app, "Moved to the Recycle Bin");
    });
    on!(on_copy_image, |ui, app| {
        let buf = app.borrow().pic.as_ref().map(|p| p.frames[p.frame.min(p.frames.len() - 1)].0.clone());
        let Some(buf) = buf else { return };
        let ok = winops::copy_image(ros_common::hwnd_of(ui.window()), &buf);
        snack(&ui, app, if ok { "Picture copied" } else { "Couldn't copy the picture" });
    });
    on!(on_set_wallpaper, |ui, app| {
        let Some(path) = current_path(app) else { return };
        let ok = winops::set_wallpaper(&path);
        snack(&ui, app, if ok { "Set as desktop background" } else { "Couldn't set the desktop background" });
    });
    on!(on_show_in_folder, |_ui, app| {
        if let Some(p) = current_path(app) {
            winops::show_in_folder(&p);
        }
    });
}
