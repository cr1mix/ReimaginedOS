// ReimaginedOS Image Viewer - Windows operations. Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
use std::ffi::c_void;
use std::os::windows::ffi::OsStrExt;
use std::path::Path;

use windows::core::PCWSTR;
use windows::Win32::Foundation::{HANDLE, HWND, SYSTEMTIME, FILETIME};
use windows::Win32::Globalization::{GetDateFormatEx, GetTimeFormatEx, DATE_LONGDATE, TIME_FORMAT_FLAGS};
use windows::Win32::Graphics::Gdi::{BITMAPINFOHEADER, BI_RGB};
use windows::Win32::System::DataExchange::{CloseClipboard, EmptyClipboard, OpenClipboard, SetClipboardData};
use windows::Win32::System::Memory::{GlobalAlloc, GlobalLock, GlobalUnlock, GMEM_MOVEABLE};
use windows::Win32::System::Ole::CF_DIB;
use windows::Win32::System::Time::{FileTimeToSystemTime, SystemTimeToTzSpecificLocalTime};
use windows::Win32::UI::Shell::{SHFileOperationW, FOF_ALLOWUNDO, FOF_NOCONFIRMATION, FOF_NOERRORUI, FOF_SILENT, FO_DELETE, SHFILEOPSTRUCTW};
use windows::Win32::UI::WindowsAndMessaging::{SystemParametersInfoW, SPIF_SENDCHANGE, SPIF_UPDATEINIFILE, SPI_SETDESKWALLPAPER};

use crate::decode::Buf;

/// Moves the file to the Recycle Bin.
pub fn recycle(owner: Option<HWND>, p: &Path) -> bool {
    let mut from: Vec<u16> = p.as_os_str().encode_wide().collect();
    from.extend_from_slice(&[0, 0]);
    let mut op = SHFILEOPSTRUCTW {
        hwnd: owner.unwrap_or_default(),
        wFunc: FO_DELETE,
        pFrom: PCWSTR(from.as_ptr()),
        fFlags: (FOF_ALLOWUNDO | FOF_NOCONFIRMATION | FOF_SILENT | FOF_NOERRORUI).0 as u16,
        ..Default::default()
    };
    unsafe { SHFileOperationW(&mut op) == 0 && !op.fAnyOperationsAborted.as_bool() }
}

pub fn set_wallpaper(p: &Path) -> bool {
    let w: Vec<u16> = p.as_os_str().encode_wide().chain(Some(0)).collect();
    unsafe { SystemParametersInfoW(SPI_SETDESKWALLPAPER, 0, Some(w.as_ptr() as *mut c_void), SPIF_UPDATEINIFILE | SPIF_SENDCHANGE).is_ok() }
}

/// Puts the picture on the clipboard as a 32-bit DIB (what Paint, Office and browsers paste).
pub fn copy_image(owner: Option<HWND>, b: &Buf) -> bool {
    let (w, h) = (b.width() as usize, b.height() as usize);
    let hdr = std::mem::size_of::<BITMAPINFOHEADER>();
    let size = hdr + w * h * 4;
    unsafe {
        let Ok(mem) = GlobalAlloc(GMEM_MOVEABLE, size) else { return false };
        let ptr = GlobalLock(mem) as *mut u8;
        if ptr.is_null() {
            return false;
        }
        let bi = BITMAPINFOHEADER {
            biSize: hdr as u32,
            biWidth: w as i32,
            biHeight: h as i32, // bottom-up
            biPlanes: 1,
            biBitCount: 32,
            biCompression: BI_RGB.0,
            biSizeImage: (w * h * 4) as u32,
            ..Default::default()
        };
        std::ptr::copy_nonoverlapping(&bi as *const _ as *const u8, ptr, hdr);
        let px = std::slice::from_raw_parts_mut(ptr.add(hdr), w * h * 4);
        let src = b.as_slice();
        for y in 0..h {
            let row = &src[(h - 1 - y) * w..(h - y) * w];
            for (x, p) in row.iter().enumerate() {
                let o = (y * w + x) * 4;
                px[o] = p.b;
                px[o + 1] = p.g;
                px[o + 2] = p.r;
                px[o + 3] = p.a;
            }
        }
        let _ = GlobalUnlock(mem);
        if OpenClipboard(owner).is_err() {
            return false;
        }
        let _ = EmptyClipboard();
        let ok = SetClipboardData(CF_DIB.0 as u32, Some(HANDLE(mem.0))).is_ok();
        let _ = CloseClipboard();
        ok
    }
}

pub fn show_in_folder(p: &Path) {
    let _ = std::process::Command::new("explorer.exe").arg(format!("/select,{}", p.display())).spawn();
}

/// "Wednesday, 17 December 2026, 13:40" in the user's own format.
pub fn local_time(t: std::time::SystemTime) -> String {
    let Ok(d) = t.duration_since(std::time::UNIX_EPOCH) else { return String::new() };
    let ft100 = d.as_nanos() as u64 / 100 + 116_444_736_000_000_000;
    let ft = FILETIME { dwLowDateTime: ft100 as u32, dwHighDateTime: (ft100 >> 32) as u32 };
    unsafe {
        let mut utc = SYSTEMTIME::default();
        let mut local = SYSTEMTIME::default();
        if FileTimeToSystemTime(&ft, &mut utc).is_err() || SystemTimeToTzSpecificLocalTime(None, &utc, &mut local).is_err() {
            return String::new();
        }
        let mut date = [0u16; 128];
        let mut time = [0u16; 64];
        let n = GetDateFormatEx(PCWSTR::null(), DATE_LONGDATE, Some(&local), PCWSTR::null(), Some(&mut date), PCWSTR::null());
        let m = GetTimeFormatEx(PCWSTR::null(), TIME_FORMAT_FLAGS(2) /* no seconds */, Some(&local), PCWSTR::null(), Some(&mut time));
        let d = String::from_utf16_lossy(&date[..(n.max(1) - 1) as usize]);
        let t = String::from_utf16_lossy(&time[..(m.max(1) - 1) as usize]);
        format!("{d}, {t}")
    }
}
