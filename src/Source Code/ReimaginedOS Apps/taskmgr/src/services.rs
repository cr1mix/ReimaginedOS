// ReimaginedOS Task Manager - services. Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
use windows::core::{HSTRING, PCWSTR, PWSTR};
use windows::Win32::System::Services::{
    CloseServiceHandle, ControlService, EnumServicesStatusExW, OpenSCManagerW, OpenServiceW, QueryServiceConfigW, StartServiceW,
    ENUM_SERVICE_STATUS_PROCESSW, QUERY_SERVICE_CONFIGW, SC_ENUM_PROCESS_INFO, SC_MANAGER_CONNECT, SC_MANAGER_ENUMERATE_SERVICE,
    SERVICE_CONTROL_STOP, SERVICE_QUERY_CONFIG, SERVICE_START, SERVICE_STATE_ALL, SERVICE_STATUS, SERVICE_STOP, SERVICE_WIN32,
};

#[derive(Clone)]
pub struct Service {
    pub name: String,
    pub display: String,
    pub state: u32, // 1 stopped, 2 start pending, 3 stop pending, 4 running, ...
    pub pid: u32,
    pub start_type: u32, // 0 boot, 1 system, 2 automatic, 3 manual, 4 disabled
}

pub fn state_label(s: u32) -> &'static str {
    match s {
        1 => "Stopped",
        2 => "Starting",
        3 => "Stopping",
        4 => "Running",
        5 => "Continuing",
        6 => "Pausing",
        7 => "Paused",
        _ => "",
    }
}

pub fn start_label(t: u32) -> &'static str {
    match t {
        0 => "Boot",
        1 => "System",
        2 => "Automatic",
        3 => "Manual",
        4 => "Disabled",
        _ => "",
    }
}

unsafe fn pwstr(p: PWSTR) -> String {
    if p.is_null() { String::new() } else { p.to_string().unwrap_or_default() }
}

pub fn list() -> Vec<Service> {
    let mut out = Vec::new();
    unsafe {
        let Ok(scm) = OpenSCManagerW(PCWSTR::null(), PCWSTR::null(), SC_MANAGER_CONNECT | SC_MANAGER_ENUMERATE_SERVICE) else { return out };
        let mut need = 0u32;
        let mut count = 0u32;
        let mut resume = 0u32;
        let _ = EnumServicesStatusExW(scm, SC_ENUM_PROCESS_INFO, SERVICE_WIN32, SERVICE_STATE_ALL, None, &mut need, &mut count, Some(&mut resume), PCWSTR::null());
        let mut buf = vec![0u8; need as usize + 4096];
        resume = 0;
        if EnumServicesStatusExW(scm, SC_ENUM_PROCESS_INFO, SERVICE_WIN32, SERVICE_STATE_ALL, Some(&mut buf), &mut need, &mut count, Some(&mut resume), PCWSTR::null()).is_ok() {
            let items = std::slice::from_raw_parts(buf.as_ptr() as *const ENUM_SERVICE_STATUS_PROCESSW, count as usize);
            for s in items {
                let name = pwstr(s.lpServiceName);
                out.push(Service {
                    start_type: start_type(scm, &name),
                    display: pwstr(s.lpDisplayName),
                    state: s.ServiceStatusProcess.dwCurrentState.0,
                    pid: s.ServiceStatusProcess.dwProcessId,
                    name,
                });
            }
        }
        let _ = CloseServiceHandle(scm);
    }
    out.sort_by(|a, b| a.display.to_lowercase().cmp(&b.display.to_lowercase()));
    out
}

unsafe fn start_type(scm: windows::Win32::System::Services::SC_HANDLE, name: &str) -> u32 {
    let Ok(h) = OpenServiceW(scm, &HSTRING::from(name), SERVICE_QUERY_CONFIG) else { return 99 };
    let mut need = 0u32;
    let _ = QueryServiceConfigW(h, None, 0, &mut need);
    let mut buf = vec![0u8; need.max(64) as usize];
    let t = if QueryServiceConfigW(h, Some(buf.as_mut_ptr() as *mut QUERY_SERVICE_CONFIGW), buf.len() as u32, &mut need).is_ok() {
        (*(buf.as_ptr() as *const QUERY_SERVICE_CONFIGW)).dwStartType.0
    } else {
        99
    };
    let _ = CloseServiceHandle(h);
    t
}

/// Start or stop a service. Needs an elevated Task Manager for most services.
pub fn control(name: &str, start: bool) -> Result<(), String> {
    unsafe {
        let scm = OpenSCManagerW(PCWSTR::null(), PCWSTR::null(), SC_MANAGER_CONNECT).map_err(|e| e.message())?;
        let r = (|| {
            let h = OpenServiceW(scm, &HSTRING::from(name), if start { SERVICE_START } else { SERVICE_STOP }).map_err(|e| e.message())?;
            let r = if start {
                StartServiceW(h, None).map_err(|e| e.message())
            } else {
                let mut st = SERVICE_STATUS::default();
                ControlService(h, SERVICE_CONTROL_STOP, &mut st).map_err(|e| e.message())
            };
            let _ = CloseServiceHandle(h);
            r
        })();
        let _ = CloseServiceHandle(scm);
        r
    }
}
