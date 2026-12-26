// ReimaginedOS shared helpers for the Rust apps. Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
use std::path::PathBuf;

pub mod dialogs;
pub mod icons;

use raw_window_handle::{HasWindowHandle, RawWindowHandle};
use windows::Win32::Foundation::HWND;
use windows::Win32::Graphics::Dwm::{DwmSetWindowAttribute, DWMWINDOWATTRIBUTE};

/// Material 3 dark "surface" of the ReimaginedOS scheme (keep in sync with ui-kit/m3.slint).
pub const SURFACE_RGB: (u8, u8, u8) = (0x1A, 0x11, 0x10);
pub const ON_SURFACE_RGB: (u8, u8, u8) = (0xF1, 0xDF, 0xDC);

pub fn hwnd_of(w: &slint::Window) -> Option<HWND> {
    let h = w.window_handle();
    let wh = h.window_handle().ok()?;
    match wh.as_raw() {
        RawWindowHandle::Win32(r) => Some(HWND(r.hwnd.get() as *mut _)),
        _ => None,
    }
}

fn colorref((r, g, b): (u8, u8, u8)) -> u32 {
    r as u32 | (g as u32) << 8 | (b as u32) << 16
}

/// Dark native title bar painted in the app's surface color, so the frame and the content read as one surface.
/// The native frame stays (snap layouts, resize borders, accessibility all keep working).
pub fn style_window(w: &slint::Window) {
    let Some(hwnd) = hwnd_of(w) else { return };
    unsafe {
        let dark: i32 = 1;
        let _ = DwmSetWindowAttribute(hwnd, DWMWINDOWATTRIBUTE(20), &dark as *const _ as _, 4); // DWMWA_USE_IMMERSIVE_DARK_MODE
        let cap = colorref(SURFACE_RGB);
        let _ = DwmSetWindowAttribute(hwnd, DWMWINDOWATTRIBUTE(35), &cap as *const _ as _, 4); // DWMWA_CAPTION_COLOR
        let txt = colorref(ON_SURFACE_RGB);
        let _ = DwmSetWindowAttribute(hwnd, DWMWINDOWATTRIBUTE(36), &txt as *const _ as _, 4); // DWMWA_TEXT_COLOR
        let round: i32 = 2;
        let _ = DwmSetWindowAttribute(hwnd, DWMWINDOWATTRIBUTE(33), &round as *const _ as _, 4); // DWMWA_WINDOW_CORNER_PREFERENCE = round
    }
    check_after_show(hwnd);
}

/// Safety net after show(): if the live window still exceeds the work area (Slint resized it after creation),
/// maximize it. Checked twice, as the first layout's timing varies.
fn check_after_show(hwnd: HWND) {
    use windows::Win32::Foundation::RECT;
    use windows::Win32::Graphics::Gdi::{GetMonitorInfoW, MonitorFromWindow, MONITORINFO, MONITOR_DEFAULTTONEAREST};
    use windows::Win32::UI::WindowsAndMessaging::{GetWindowRect, IsWindow, IsZoomed, ShowWindow, SW_MAXIMIZE};
    let h = hwnd.0 as isize;
    for ms in [200u64, 900] {
        slint::Timer::single_shot(std::time::Duration::from_millis(ms), move || unsafe {
            let hwnd = HWND(h as *mut _);
            if !IsWindow(Some(hwnd)).as_bool() || IsZoomed(hwnd).as_bool() {
                return;
            }
            let mut mi = MONITORINFO { cbSize: std::mem::size_of::<MONITORINFO>() as u32, ..Default::default() };
            let mut r = RECT::default();
            if !GetMonitorInfoW(MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST), &mut mi).as_bool() || GetWindowRect(hwnd, &mut r).is_err() {
                return;
            }
            let a = mi.rcWork;
            // the invisible resize borders (~8 px each side) may hang outside
            if r.right - r.left > a.right - a.left + 16 || r.bottom - r.top > a.bottom - a.top + 8 || r.right > a.right + 8 || r.bottom > a.bottom + 8 {
                let _ = ShowWindow(hwnd, SW_MAXIMIZE);
            }
        });
    }
}
/// Call before show() with the app's default size (logical px; the .slint windows set no preferred size). Slint only lays out after show(), and
/// set_maximized() before show() is ignored, but an explicit size and position are used when the window is created:
/// a default size that does not fit this screen's work area (small laptops, VMs at 1024x768) fills it, otherwise
/// the window opens centred instead of cascaded off the bottom-right.
pub fn fit_to_screen(w: &slint::Window, pref_w: f32, pref_h: f32) {
    use windows::Win32::Foundation::RECT;
    use windows::Win32::UI::HiDpi::GetDpiForSystem;
    use windows::Win32::UI::WindowsAndMessaging::{SystemParametersInfoW, SPI_GETWORKAREA, SYSTEM_PARAMETERS_INFO_UPDATE_FLAGS};
    unsafe {
        let mut r = RECT::default();
        if SystemParametersInfoW(SPI_GETWORKAREA, 0, Some(&mut r as *mut _ as *mut _), SYSTEM_PARAMETERS_INFO_UPDATE_FLAGS(0)).is_err() {
            return;
        }
        let scale = GetDpiForSystem().max(96) as f32 / 96.0;
        // work area in logical px, less the native frame (borders, title bar)
        let (aw, ah) = ((r.right - r.left) as f32 / scale, (r.bottom - r.top) as f32 / scale);
        let (fw, fh) = (16.0, 40.0);
        let (cw, ch) = (pref_w.min(aw - fw), pref_h.min(ah - fh));
        w.set_size(slint::LogicalSize::new(cw, ch));
        let x = r.left as f32 / scale + (aw - cw - fw) / 2.0;
        let y = r.top as f32 / scale + (ah - ch - fh) / 2.0;
        w.set_position(slint::LogicalPosition::new(x.max(r.left as f32 / scale), y.max(r.top as f32 / scale)));
    }
}
/// Per-user settings folder: %LOCALAPPDATA%\ReimaginedOS\<app>
pub fn data_dir(app: &str) -> PathBuf {
    let base = std::env::var_os("LOCALAPPDATA").map(PathBuf::from).unwrap_or_else(std::env::temp_dir);
    let d = base.join("ReimaginedOS").join(app);
    let _ = std::fs::create_dir_all(&d);
    d
}

/// Tiny key=value settings file (no serde: keeps the binaries small).
pub struct Settings {
    path: PathBuf,
    items: Vec<(String, String)>,
}

impl Settings {
    pub fn load(app: &str) -> Self {
        let path = data_dir(app).join("settings.ini");
        let items = std::fs::read_to_string(&path)
            .unwrap_or_default()
            .lines()
            .filter_map(|l| l.split_once('=').map(|(k, v)| (k.trim().to_string(), v.trim().to_string())))
            .collect();
        Settings { path, items }
    }
    pub fn get(&self, k: &str) -> Option<&str> {
        self.items.iter().find(|(a, _)| a == k).map(|(_, v)| v.as_str())
    }
    pub fn get_or<T: std::str::FromStr>(&self, k: &str, d: T) -> T {
        self.get(k).and_then(|v| v.parse().ok()).unwrap_or(d)
    }
    pub fn set(&mut self, k: &str, v: impl ToString) {
        let v = v.to_string();
        match self.items.iter_mut().find(|(a, _)| a == k) {
            Some(e) => e.1 = v,
            None => self.items.push((k.to_string(), v)),
        }
    }
    pub fn save(&self) {
        let s: String = self.items.iter().map(|(k, v)| format!("{k}={v}\r\n")).collect();
        let _ = std::fs::write(&self.path, s);
    }
}
