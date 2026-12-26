// ReimaginedOS Task Manager - system data. Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
// One NtQuerySystemInformation(SystemProcessInformation) call per refresh gives every process with CPU times, memory,
// threads, handles and I/O counters (what Windows' Task Manager uses too); no WMI, no per-process polling.
use std::collections::HashMap;
use std::ffi::c_void;

use windows::Wdk::System::SystemInformation::{NtQuerySystemInformation, SYSTEM_INFORMATION_CLASS};
use windows::Win32::Foundation::{CloseHandle, FILETIME, HWND, LPARAM};
use windows::Win32::NetworkManagement::IpHelper::{FreeMibTable, GetIfTable2, MIB_IF_TABLE2};
use windows::Win32::System::SystemInformation::{GetSystemInfo, GlobalMemoryStatusEx, MEMORYSTATUSEX, SYSTEM_INFO};
use windows::Win32::System::Threading::{
    GetSystemTimes, OpenProcess, QueryFullProcessImageNameW, TerminateProcess, PROCESS_NAME_WIN32, PROCESS_QUERY_LIMITED_INFORMATION,
    PROCESS_TERMINATE,
};
use windows::Win32::UI::WindowsAndMessaging::{EnumWindows, GetWindow, GetWindowTextLengthW, GetWindowThreadProcessId, IsWindowVisible, GW_OWNER};
use windows::core::{BOOL, PWSTR};

#[repr(C)]
struct UnicodeString {
    len: u16,
    max: u16,
    buf: *const u16,
}

/// SYSTEM_PROCESS_INFORMATION (x64 layout, documented fields + the ones behind winternl's Reserved arrays).
#[repr(C)]
struct Spi {
    next: u32,
    threads: u32,
    ws_private: i64,
    hard_faults: u32,
    threads_hwm: u32,
    cycle_time: u64,
    create_time: i64,
    user_time: i64,
    kernel_time: i64,
    image: UnicodeString,
    base_priority: i32,
    pid: usize,
    ppid: usize,
    handles: u32,
    session: u32,
    unique_key: usize,
    peak_virtual: usize,
    virtual_size: usize,
    page_faults: u32,
    peak_ws: usize,
    ws: usize,
    quota_peak_paged: usize,
    quota_paged: usize,
    quota_peak_nonpaged: usize,
    quota_nonpaged: usize,
    pagefile: usize,
    peak_pagefile: usize,
    private_pages: usize,
    read_ops: i64,
    write_ops: i64,
    other_ops: i64,
    read_bytes: i64,
    write_bytes: i64,
    other_bytes: i64,
}

#[derive(Clone)]
#[allow(dead_code)] // ppid / session: for the process tree and per-user grouping
pub struct Proc {
    pub pid: u32,
    pub ppid: u32,
    pub name: String,
    pub session: u32,
    pub threads: u32,
    pub handles: u32,
    pub mem: u64,       // private working set (what Windows' Task Manager shows as "Memory")
    pub cpu_time: i64,  // 100 ns
    pub io_bytes: i64,  // read + write
    pub create_time: i64,
    // filled from deltas
    pub cpu: f32,       // percent of the whole machine
    pub disk: f64,      // bytes/s
}

pub fn processes() -> Vec<Proc> {
    let mut buf: Vec<u8> = vec![0; 512 * 1024];
    loop {
        let mut need = 0u32;
        let st = unsafe {
            NtQuerySystemInformation(SYSTEM_INFORMATION_CLASS(5), buf.as_mut_ptr() as *mut c_void, buf.len() as u32, &mut need)
        };
        if st.0 == 0xC0000004u32 as i32 {
            buf.resize((need as usize).max(buf.len() * 2) + 64 * 1024, 0);
            continue;
        }
        if st.0 < 0 {
            return vec![];
        }
        break;
    }
    let mut out = Vec::with_capacity(256);
    let mut off = 0usize;
    loop {
        let p = unsafe { &*(buf.as_ptr().add(off) as *const Spi) };
        let name = if p.image.buf.is_null() {
            if p.pid == 0 { "System Idle Process".to_string() } else { "System".to_string() }
        } else {
            let s = unsafe { std::slice::from_raw_parts(p.image.buf, (p.image.len / 2) as usize) };
            String::from_utf16_lossy(s)
        };
        out.push(Proc {
            pid: p.pid as u32,
            ppid: p.ppid as u32,
            name,
            session: p.session,
            threads: p.threads,
            handles: p.handles,
            mem: p.ws_private.max(0) as u64,
            cpu_time: p.user_time + p.kernel_time,
            io_bytes: p.read_bytes + p.write_bytes,
            create_time: p.create_time,
            cpu: 0.0,
            disk: 0.0,
        });
        if p.next == 0 {
            break;
        }
        off += p.next as usize;
    }
    out
}

pub fn cpu_count() -> u32 {
    let mut si = SYSTEM_INFO::default();
    unsafe { GetSystemInfo(&mut si) };
    si.dwNumberOfProcessors.max(1)
}

fn ft(f: FILETIME) -> u64 {
    (f.dwHighDateTime as u64) << 32 | f.dwLowDateTime as u64
}

/// (idle, kernel+user) system times, 100 ns.
pub fn system_times() -> (u64, u64) {
    let (mut i, mut k, mut u) = (FILETIME::default(), FILETIME::default(), FILETIME::default());
    unsafe {
        let _ = GetSystemTimes(Some(&mut i), Some(&mut k), Some(&mut u));
    }
    (ft(i), ft(k) + ft(u))
}

pub struct MemInfo {
    pub total: u64,
    pub avail: u64,
    pub commit_total: u64,
    pub commit_limit: u64,
}

pub fn memory() -> MemInfo {
    let mut m = MEMORYSTATUSEX { dwLength: std::mem::size_of::<MEMORYSTATUSEX>() as u32, ..Default::default() };
    unsafe {
        let _ = GlobalMemoryStatusEx(&mut m);
    }
    MemInfo { total: m.ullTotalPhys, avail: m.ullAvailPhys, commit_total: m.ullTotalPageFile - m.ullAvailPageFile, commit_limit: m.ullTotalPageFile }
}

/// Bytes received / sent on all physical network adapters since boot.
pub fn network_bytes() -> (u64, u64) {
    let mut t: *mut MIB_IF_TABLE2 = std::ptr::null_mut();
    if unsafe { GetIfTable2(&mut t) }.is_err() || t.is_null() {
        return (0, 0);
    }
    let (mut rx, mut tx) = (0u64, 0u64);
    unsafe {
        let n = (*t).NumEntries as usize;
        let rows = std::slice::from_raw_parts((*t).Table.as_ptr(), n);
        for r in rows {
            // hardware interfaces only (skips loopback, filters, virtual miniport duplicates)
            if r.InterfaceAndOperStatusFlags._bitfield & 1 != 0 {
                rx += r.InOctets;
                tx += r.OutOctets;
            }
        }
        FreeMibTable(t as *const c_void);
    }
    (rx, tx)
}

pub fn image_path(pid: u32) -> Option<String> {
    unsafe {
        let h = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, false, pid).ok()?;
        let mut buf = [0u16; 1024];
        let mut n = buf.len() as u32;
        let r = QueryFullProcessImageNameW(h, PROCESS_NAME_WIN32, PWSTR(buf.as_mut_ptr()), &mut n);
        let _ = CloseHandle(h);
        r.ok()?;
        Some(String::from_utf16_lossy(&buf[..n as usize]))
    }
}

pub fn kill(pid: u32) -> bool {
    unsafe {
        match OpenProcess(PROCESS_TERMINATE, false, pid) {
            Ok(h) => {
                let ok = TerminateProcess(h, 1).is_ok();
                let _ = CloseHandle(h);
                ok
            }
            Err(_) => false,
        }
    }
}

/// PIDs that own a visible, unowned, titled top-level window ("Apps" in Task Manager).
pub fn window_pids() -> HashMap<u32, ()> {
    unsafe extern "system" fn cb(h: HWND, l: LPARAM) -> BOOL {
        let map = &mut *(l.0 as *mut HashMap<u32, ()>);
        if IsWindowVisible(h).as_bool() && GetWindow(h, GW_OWNER).map(|o| o.0.is_null()).unwrap_or(true) && GetWindowTextLengthW(h) > 0 {
            let mut pid = 0u32;
            GetWindowThreadProcessId(h, Some(&mut pid));
            map.insert(pid, ());
        }
        BOOL(1)
    }
    let mut map: HashMap<u32, ()> = HashMap::new();
    unsafe {
        let _ = EnumWindows(Some(cb), LPARAM(&mut map as *mut _ as isize));
    }
    map
}
