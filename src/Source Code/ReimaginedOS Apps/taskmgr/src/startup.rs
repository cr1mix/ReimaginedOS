// ReimaginedOS Task Manager - startup apps. Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
// Same sources and on/off switch as Windows: Run keys + Startup folders, state in Explorer\StartupApproved (so
// Windows Settings > Apps > Startup shows the same thing).
use std::path::PathBuf;

use winreg::enums::{HKEY_CURRENT_USER, HKEY_LOCAL_MACHINE, KEY_READ, KEY_SET_VALUE, KEY_WOW64_64KEY};
use winreg::{RegKey, RegValue};

const RUN: &str = r"Software\Microsoft\Windows\CurrentVersion\Run";
const RUN32: &str = r"Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run";
const APPROVED: &str = r"Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved";

#[derive(Clone)]
pub struct Entry {
    pub name: String,
    pub command: String,
    pub source: String, // shown to the user
    pub enabled: bool,
    hive_lm: bool,
    approved_key: &'static str, // Run / Run32 / StartupFolder
    pub exe: Option<String>,
}

fn approved(hive_lm: bool, key: &str, name: &str) -> bool {
    let root = RegKey::predef(if hive_lm { HKEY_LOCAL_MACHINE } else { HKEY_CURRENT_USER });
    match root.open_subkey_with_flags(format!(r"{APPROVED}\{key}"), KEY_READ | KEY_WOW64_64KEY) {
        Ok(k) => match k.get_raw_value(name) {
            Ok(v) => v.bytes.first().map(|b| b & 1 == 0).unwrap_or(true),
            Err(_) => true,
        },
        Err(_) => true,
    }
}

/// The executable inside a command line ("C:\x\a.exe" --flag  ->  C:\x\a.exe).
pub fn exe_of(cmd: &str) -> Option<String> {
    let c = cmd.trim();
    let exe = if let Some(rest) = c.strip_prefix('"') {
        rest.split('"').next().unwrap_or("").to_string()
    } else {
        let low = c.to_ascii_lowercase();
        match low.find(".exe") {
            Some(i) => c[..i + 4].to_string(),
            None => c.split(' ').next().unwrap_or("").to_string(),
        }
    };
    let exe = expand_env(&exe);
    if exe.is_empty() { None } else { Some(exe) }
}

fn expand_env(s: &str) -> String {
    let mut out = String::new();
    let mut rest = s;
    while let Some(a) = rest.find('%') {
        out.push_str(&rest[..a]);
        let after = &rest[a + 1..];
        match after.find('%') {
            Some(b) => {
                let var = &after[..b];
                out.push_str(&std::env::var(var).unwrap_or_else(|_| format!("%{var}%")));
                rest = &after[b + 1..];
            }
            None => {
                out.push_str(&rest[a..]);
                rest = "";
            }
        }
    }
    out.push_str(rest);
    out
}

fn startup_folder(common: bool) -> Option<PathBuf> {
    let base = if common { std::env::var_os("ProgramData") } else { std::env::var_os("APPDATA") }?;
    Some(PathBuf::from(base).join(r"Microsoft\Windows\Start Menu\Programs\Startup"))
}

pub fn list() -> Vec<Entry> {
    let mut v = Vec::new();
    for (lm, path, key, label) in [
        (false, RUN, "Run", "Registry (current user)"),
        (true, RUN, "Run", "Registry (all users)"),
        (true, RUN32, "Run32", "Registry (all users, 32-bit)"),
    ] {
        let root = RegKey::predef(if lm { HKEY_LOCAL_MACHINE } else { HKEY_CURRENT_USER });
        if let Ok(k) = root.open_subkey_with_flags(path, KEY_READ | KEY_WOW64_64KEY) {
            for (name, val) in k.enum_values().flatten() {
                let cmd = val.to_string().trim_matches('"').to_string();
                let cmd = if val.to_string().starts_with('"') { val.to_string() } else { cmd };
                v.push(Entry {
                    enabled: approved(lm, key, &name),
                    exe: exe_of(&cmd),
                    name,
                    command: cmd,
                    source: label.into(),
                    hive_lm: lm,
                    approved_key: key,
                });
            }
        }
    }
    for common in [false, true] {
        if let Some(dir) = startup_folder(common) {
            for f in std::fs::read_dir(&dir).into_iter().flatten().flatten() {
                let n = f.file_name().to_string_lossy().into_owned();
                if n.eq_ignore_ascii_case("desktop.ini") {
                    continue;
                }
                let p = f.path().to_string_lossy().into_owned();
                v.push(Entry {
                    enabled: approved(common, "StartupFolder", &n),
                    name: n.trim_end_matches(".lnk").to_string(),
                    exe: Some(p.clone()),
                    command: p,
                    source: if common { "Startup folder (all users)".into() } else { "Startup folder".into() },
                    hive_lm: common,
                    approved_key: "StartupFolder",
                });
            }
        }
    }
    v
}

/// Turns an entry on/off the way Windows does (12-byte StartupApproved value: 02 = on, 03 = off + time stamp).
pub fn set_enabled(e: &Entry, on: bool) -> bool {
    let root = RegKey::predef(if e.hive_lm { HKEY_LOCAL_MACHINE } else { HKEY_CURRENT_USER });
    let Ok((k, _)) = root.create_subkey_with_flags(format!(r"{APPROVED}\{}", e.approved_key), KEY_SET_VALUE | KEY_WOW64_64KEY) else {
        return false;
    };
    let mut bytes = vec![if on { 2u8 } else { 3u8 }, 0, 0, 0];
    let ft = if on {
        0u64
    } else {
        // FILETIME now (100 ns since 1601)
        let unix = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map(|d| d.as_nanos() / 100).unwrap_or(0) as u64;
        unix + 116_444_736_000_000_000
    };
    bytes.extend_from_slice(&ft.to_le_bytes());
    // the value name in StartupApproved is the file name for Startup-folder entries
    let name = if e.approved_key == "StartupFolder" {
        std::path::Path::new(&e.command).file_name().map(|n| n.to_string_lossy().into_owned()).unwrap_or_else(|| e.name.clone())
    } else {
        e.name.clone()
    };
    k.set_raw_value(&name, &RegValue { bytes: bytes.into(), vtype: winreg::enums::RegType::REG_BINARY }).is_ok()
}
