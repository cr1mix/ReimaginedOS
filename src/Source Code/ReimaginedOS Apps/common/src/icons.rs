// ReimaginedOS apps - icons and thumbnails as pixel buffers. Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
// Buffers (not slint::Image) so worker threads can load them: turn them into images on the UI thread with
// slint::Image::from_rgba8.
use std::ffi::c_void;

use slint::{Rgba8Pixel, SharedPixelBuffer};
use windows::core::HSTRING;
use windows::Win32::Foundation::SIZE;
use windows::Win32::Graphics::Gdi::{
    CreateCompatibleDC, DeleteDC, DeleteObject, GetDIBits, GetObjectW, BITMAP, BITMAPINFO, BITMAPINFOHEADER, BI_RGB, DIB_RGB_COLORS, HBITMAP,
};
use windows::Win32::Storage::FileSystem::FILE_FLAGS_AND_ATTRIBUTES;
use windows::Win32::UI::Shell::{
    IShellItemImageFactory, SHCreateItemFromParsingName, SHGetFileInfoW, SHFILEINFOW, SHGFI_ICON, SHGFI_LARGEICON, SHGFI_SMALLICON,
    SHGFI_USEFILEATTRIBUTES, SIIGBF, SIIGBF_BIGGERSIZEOK, SIIGBF_ICONONLY,
};
use windows::Win32::UI::WindowsAndMessaging::{DestroyIcon, GetIconInfo, HICON, ICONINFO};

pub type Buffer = SharedPixelBuffer<Rgba8Pixel>;

/// 32-bit BGRA pixels of a bitmap, top-down.
unsafe fn bitmap_pixels(bmp: HBITMAP) -> Option<(u32, u32, Vec<u8>)> {
    let mut bm = BITMAP::default();
    if GetObjectW(bmp.into(), std::mem::size_of::<BITMAP>() as i32, Some(&mut bm as *mut _ as *mut c_void)) == 0 || bm.bmWidth <= 0 || bm.bmHeight == 0 {
        return None;
    }
    let (w, h) = (bm.bmWidth as u32, bm.bmHeight.unsigned_abs());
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
    let n = GetDIBits(dc, bmp, 0, h, Some(px.as_mut_ptr() as *mut c_void), &mut bi, DIB_RGB_COLORS);
    let _ = DeleteDC(dc);
    if n == 0 {
        return None;
    }
    Some((w, h, px))
}

/// Icon handle -> RGBA (the handle is not destroyed).
pub fn hicon_to_buffer(icon: HICON) -> Option<Buffer> {
    unsafe {
        let mut ii = ICONINFO::default();
        GetIconInfo(icon, &mut ii).ok()?;
        let out = if ii.hbmColor.is_invalid() {
            None // monochrome icon: not worth supporting
        } else {
            bitmap_pixels(ii.hbmColor).map(|(w, h, px)| {
                // icons without an alpha channel (old 24-bit ones) read as fully transparent: make them opaque
                let has_alpha = px.chunks_exact(4).any(|c| c[3] != 0);
                let mut buf = Buffer::new(w, h);
                for (d, s) in buf.make_mut_slice().iter_mut().zip(px.chunks_exact(4)) {
                    *d = Rgba8Pixel { r: s[2], g: s[1], b: s[0], a: if has_alpha { s[3] } else { 255 } };
                }
                buf
            })
        };
        if !ii.hbmColor.is_invalid() {
            let _ = DeleteObject(ii.hbmColor.into());
        }
        if !ii.hbmMask.is_invalid() {
            let _ = DeleteObject(ii.hbmMask.into());
        }
        out
    }
}

/// Premultiplied 32-bit bitmap (IShellItemImageFactory) -> straight RGBA. The bitmap is deleted.
pub fn hbitmap_to_buffer(bmp: HBITMAP) -> Option<Buffer> {
    unsafe {
        let r = bitmap_pixels(bmp);
        let _ = DeleteObject(bmp.into());
        let (w, h, px) = r?;
        let has_alpha = px.chunks_exact(4).any(|c| c[3] != 0);
        let mut buf = Buffer::new(w, h);
        for (d, s) in buf.make_mut_slice().iter_mut().zip(px.chunks_exact(4)) {
            let a = if has_alpha { s[3] } else { 255 };
            let un = |c: u8| if a == 0 || a == 255 { c } else { ((c as u32 * 255 + a as u32 / 2) / a as u32).min(255) as u8 };
            *d = Rgba8Pixel { r: un(s[2]), g: un(s[1]), b: un(s[0]), a };
        }
        Some(buf)
    }
}

/// The icon Explorer shows for a path (SHGetFileInfo). `by_type`: only the extension counts (no file access).
pub fn file_icon(path: &str, large: bool, by_type: bool) -> Option<Buffer> {
    unsafe {
        let mut fi = SHFILEINFOW::default();
        let mut flags = SHGFI_ICON | if large { SHGFI_LARGEICON } else { SHGFI_SMALLICON };
        if by_type {
            flags |= SHGFI_USEFILEATTRIBUTES;
        }
        let attr = FILE_FLAGS_AND_ATTRIBUTES(if by_type { 0x80 } else { 0 }); // FILE_ATTRIBUTE_NORMAL
        let r = SHGetFileInfoW(&HSTRING::from(path), attr, Some(&mut fi), std::mem::size_of::<SHFILEINFOW>() as u32, flags);
        if r == 0 || fi.hIcon.is_invalid() {
            return None;
        }
        let b = hicon_to_buffer(fi.hIcon);
        let _ = DestroyIcon(fi.hIcon);
        b
    }
}

/// Icon (or thumbnail when `thumbnail`) of any shell item: a path, "shell:AppsFolder\<id>", "::{CLSID}"...
/// COM must be initialized on the calling thread.
pub fn shell_item_image(parsing_name: &str, size: i32, thumbnail: bool) -> Option<Buffer> {
    unsafe {
        let f: IShellItemImageFactory = SHCreateItemFromParsingName(&HSTRING::from(parsing_name), None).ok()?;
        let flags = if thumbnail { SIIGBF_BIGGERSIZEOK } else { SIIGBF(SIIGBF_ICONONLY.0 | SIIGBF_BIGGERSIZEOK.0) };
        let bmp = f.GetImage(SIZE { cx: size, cy: size }, flags).ok()?;
        hbitmap_to_buffer(bmp)
    }
}

/// Downscale (box filter) a buffer to at most `max` px on its longer side.
pub fn fit(buf: Buffer, max: u32) -> Buffer {
    let (w, h) = (buf.width(), buf.height());
    if w <= max && h <= max {
        return buf;
    }
    let s = max as f32 / w.max(h) as f32;
    let (nw, nh) = (((w as f32 * s).round() as u32).max(1), ((h as f32 * s).round() as u32).max(1));
    let src = buf.as_slice();
    let mut out = Buffer::new(nw, nh);
    let dst = out.make_mut_slice();
    for y in 0..nh {
        let (y0, y1) = ((y * h / nh) as usize, (((y + 1) * h / nh).max(y * h / nh + 1)) as usize);
        for x in 0..nw {
            let (x0, x1) = ((x * w / nw) as usize, (((x + 1) * w / nw).max(x * w / nw + 1)) as usize);
            let (mut r, mut g, mut b, mut a, mut n) = (0u32, 0u32, 0u32, 0u32, 0u32);
            for yy in y0..y1.min(h as usize) {
                for xx in x0..x1.min(w as usize) {
                    let p = src[yy * w as usize + xx];
                    // weight by alpha so transparent pixels don't darken the edges
                    r += p.r as u32 * p.a as u32;
                    g += p.g as u32 * p.a as u32;
                    b += p.b as u32 * p.a as u32;
                    a += p.a as u32;
                    n += 1;
                }
            }
            dst[(y * nw + x) as usize] = if a == 0 {
                Rgba8Pixel { r: 0, g: 0, b: 0, a: 0 }
            } else {
                Rgba8Pixel { r: (r / a) as u8, g: (g / a) as u8, b: (b / a) as u8, a: (a / n.max(1)) as u8 }
            };
        }
    }
    out
}
