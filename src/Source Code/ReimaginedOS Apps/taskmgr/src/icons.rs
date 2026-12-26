// ReimaginedOS Task Manager - exe icons and friendly names (cached per path). Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
use std::collections::HashMap;
use std::ffi::c_void;

use slint::{Image, Rgba8Pixel, SharedPixelBuffer};
use windows::core::{HSTRING, PCWSTR};
use windows::Win32::Graphics::Gdi::{
    CreateCompatibleDC, DeleteDC, DeleteObject, GetDIBits, GetObjectW, BITMAP, BITMAPINFO, BITMAPINFOHEADER, BI_RGB, DIB_RGB_COLORS,
};
use windows::Win32::Storage::FileSystem::{GetFileVersionInfoSizeW, GetFileVersionInfoW, VerQueryValueW};
use windows::Win32::Storage::FileSystem::FILE_FLAGS_AND_ATTRIBUTES;
use windows::Win32::UI::Shell::{SHGetFileInfoW, SHFILEINFOW, SHGFI_ICON, SHGFI_SMALLICON, SHGFI_LARGEICON};
use windows::Win32::UI::WindowsAndMessaging::{DestroyIcon, GetIconInfo, HICON, ICONINFO};

#[derive(Default)]
pub struct Cache {
    icons: HashMap<String, Option<Image>>,
    names: HashMap<String, String>,
}

impl Cache {
    pub fn icon(&mut self, path: &str) -> Option<Image> {
        if let Some(i) = self.icons.get(path) {
            return i.clone();
        }
        let i = load_icon(path, false);
        self.icons.insert(path.to_string(), i.clone());
        i
    }

    /// FileDescription from the version resource ("Brave Browser"), else the file name without .exe.
    pub fn name(&mut self, path: &str, fallback: &str) -> String {
        if let Some(n) = self.names.get(path) {
            return n.clone();
        }
        let n = file_description(path).filter(|s| !s.trim().is_empty()).unwrap_or_else(|| fallback.trim_end_matches(".exe").to_string());
        self.names.insert(path.to_string(), n.clone());
        n
    }
}

pub fn load_icon(path: &str, large: bool) -> Option<Image> {
    unsafe {
        let mut fi = SHFILEINFOW::default();
        let flags = SHGFI_ICON | if large { SHGFI_LARGEICON } else { SHGFI_SMALLICON };
        let r = SHGetFileInfoW(&HSTRING::from(path), FILE_FLAGS_AND_ATTRIBUTES(0), Some(&mut fi), std::mem::size_of::<SHFILEINFOW>() as u32, flags);
        if r == 0 || fi.hIcon.is_invalid() {
            return None;
        }
        let img = hicon_to_image(fi.hIcon);
        let _ = DestroyIcon(fi.hIcon);
        img
    }
}

pub unsafe fn hicon_to_image(icon: HICON) -> Option<Image> {
    let mut ii = ICONINFO::default();
    GetIconInfo(icon, &mut ii).ok()?;
    let mut bm = BITMAP::default();
    let got = GetObjectW(ii.hbmColor.into(), std::mem::size_of::<BITMAP>() as i32, Some(&mut bm as *mut _ as *mut c_void));
    let result = if got == 0 || bm.bmWidth <= 0 {
        None
    } else {
        let (w, h) = (bm.bmWidth as u32, bm.bmHeight as u32);
        let mut bi = BITMAPINFO::default();
        bi.bmiHeader = BITMAPINFOHEADER {
            biSize: std::mem::size_of::<BITMAPINFOHEADER>() as u32,
            biWidth: w as i32,
            biHeight: -(h as i32),
            biPlanes: 1,
            biBitCount: 32,
            biCompression: BI_RGB.0,
            ..Default::default()
        };
        let mut px = vec![0u8; (w * h * 4) as usize];
        let dc = CreateCompatibleDC(None);
        let n = GetDIBits(dc, ii.hbmColor, 0, h, Some(px.as_mut_ptr() as *mut c_void), &mut bi, DIB_RGB_COLORS);
        let _ = DeleteDC(dc);
        if n == 0 {
            None
        } else {
            // BGRA -> RGBA; icons without an alpha channel (old 24-bit ones) are fully transparent: make them opaque
            let has_alpha = px.chunks_exact(4).any(|c| c[3] != 0);
            let mut buf = SharedPixelBuffer::<Rgba8Pixel>::new(w, h);
            for (d, s) in buf.make_mut_slice().iter_mut().zip(px.chunks_exact(4)) {
                *d = Rgba8Pixel { r: s[2], g: s[1], b: s[0], a: if has_alpha { s[3] } else { 255 } };
            }
            Some(Image::from_rgba8(buf))
        }
    };
    if !ii.hbmColor.is_invalid() {
        let _ = DeleteObject(ii.hbmColor.into());
    }
    if !ii.hbmMask.is_invalid() {
        let _ = DeleteObject(ii.hbmMask.into());
    }
    result
}

fn file_description(path: &str) -> Option<String> {
    unsafe {
        let p = HSTRING::from(path);
        let size = GetFileVersionInfoSizeW(&p, None);
        if size == 0 {
            return None;
        }
        let mut data = vec![0u8; size as usize];
        GetFileVersionInfoW(&p, None, size, data.as_mut_ptr() as *mut c_void).ok()?;
        // first translation (language, code page)
        let mut ptr: *mut c_void = std::ptr::null_mut();
        let mut len = 0u32;
        let tr = HSTRING::from("\\VarFileInfo\\Translation");
        if !VerQueryValueW(data.as_ptr() as *const c_void, PCWSTR(tr.as_ptr()), &mut ptr, &mut len).as_bool() || len < 4 {
            return None;
        }
        let lang = *(ptr as *const u16);
        let cp = *(ptr as *const u16).add(1);
        let key = HSTRING::from(format!("\\StringFileInfo\\{lang:04x}{cp:04x}\\FileDescription"));
        if !VerQueryValueW(data.as_ptr() as *const c_void, PCWSTR(key.as_ptr()), &mut ptr, &mut len).as_bool() || len == 0 {
            return None;
        }
        let s = std::slice::from_raw_parts(ptr as *const u16, len as usize);
        let s = String::from_utf16_lossy(s);
        Some(s.trim_end_matches('\0').trim().to_string())
    }
}
