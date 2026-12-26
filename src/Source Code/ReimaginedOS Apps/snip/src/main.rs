// ReimaginedOS Snip - the screenshot tool (Win+Shift+S, Print Screen, ms-screenclip:). Copyright (C) ReimaginedOS and
// cr1mix | GPLv3 or later
//
// Freezes the screen (every monitor), dims it, and the user drags a box: that part is copied to the clipboard and
// saved as a PNG in Pictures\Screenshots, and a small card in the corner says so (click it to open the picture).
// Enter takes the whole screen, Esc or a right click cancels. Pure Win32 + GDI: it starts in a few milliseconds and
// needs no GPU. Arguments (the ms-screenclip: URI and its options) are ignored.
#![windows_subsystem = "windows"]

use std::cell::RefCell;
use std::ffi::c_void;
use std::path::PathBuf;

use windows::core::{w, PCWSTR};
use windows::Win32::Foundation::{COLORREF, HANDLE, HWND, LPARAM, LRESULT, POINT, RECT, WPARAM};
use windows::Win32::Graphics::Gdi::*;
use windows::Win32::System::Com::CoTaskMemFree;
use windows::Win32::System::DataExchange::{CloseClipboard, EmptyClipboard, OpenClipboard, SetClipboardData};
use windows::Win32::System::LibraryLoader::GetModuleHandleW;
use windows::Win32::System::Memory::{GlobalAlloc, GlobalLock, GlobalUnlock, GMEM_MOVEABLE};
use windows::Win32::System::SystemInformation::GetLocalTime;
use windows::Win32::UI::HiDpi::{SetProcessDpiAwarenessContext, DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2};
use windows::Win32::UI::Input::KeyboardAndMouse::{ReleaseCapture, SetCapture, SetFocus, VK_ESCAPE, VK_RETURN};
use windows::Win32::UI::Shell::{FOLDERID_Pictures, SHGetKnownFolderPath, ShellExecuteW, KF_FLAG_DEFAULT};
use windows::Win32::UI::WindowsAndMessaging::*;

const OVERLAY_CLASS: PCWSTR = w!("ReimaginedOS.Snip");
const TOAST_CLASS: PCWSTR = w!("ReimaginedOS.Snip.Card");
const ACCENT: COLORREF = rgb(0xE5, 0x48, 0x4D);
const CF_DIB: u32 = 8;

const fn rgb(r: u8, g: u8, b: u8) -> COLORREF {
    COLORREF(r as u32 | (g as u32) << 8 | (b as u32) << 16)
}

/// A 32-bit top-down DIB selected into its own memory DC.
struct Canvas {
    dc: HDC,
    bmp: HBITMAP,
    bits: *mut u8,
    w: i32,
    h: i32,
}

impl Canvas {
    unsafe fn new(w: i32, h: i32) -> Option<Canvas> {
        let bmi = BITMAPINFO {
            bmiHeader: BITMAPINFOHEADER {
                biSize: std::mem::size_of::<BITMAPINFOHEADER>() as u32,
                biWidth: w,
                biHeight: -h,
                biPlanes: 1,
                biBitCount: 32,
                biCompression: BI_RGB.0,
                ..Default::default()
            },
            ..Default::default()
        };
        let mut bits: *mut c_void = std::ptr::null_mut();
        let bmp = CreateDIBSection(None, &bmi, DIB_RGB_COLORS, &mut bits, None, 0).ok()?;
        let dc = CreateCompatibleDC(None);
        SelectObject(dc, bmp.into());
        Some(Canvas { dc, bmp, bits: bits as *mut u8, w, h })
    }
    fn pixels(&self) -> &[u8] {
        unsafe { std::slice::from_raw_parts(self.bits, (self.w * self.h * 4) as usize) }
    }
    fn pixels_mut(&mut self) -> &mut [u8] {
        unsafe { std::slice::from_raw_parts_mut(self.bits, (self.w * self.h * 4) as usize) }
    }
}

impl Drop for Canvas {
    fn drop(&mut self) {
        unsafe {
            let _ = DeleteDC(self.dc);
            let _ = DeleteObject(self.bmp.into());
        }
    }
}

struct Overlay {
    x: i32,
    y: i32,
    shot: Canvas,
    dim: Canvas,
    back: Canvas,
    start: Option<POINT>,
    cur: POINT,
    hint: RECT, // the monitor the hint is centred on (client coordinates)
    scale: f32,
    font: HFONT,
}

struct Card {
    thumb: Canvas,
    path: PathBuf,
    scale: f32,
    title: HFONT,
    body: HFONT,
}

thread_local! {
    static OVERLAY: RefCell<Option<Overlay>> = const { RefCell::new(None) };
    static CARD: RefCell<Option<Card>> = const { RefCell::new(None) };
}

fn with_overlay<R>(f: impl FnOnce(&mut Overlay) -> R) -> Option<R> {
    OVERLAY.with(|o| o.try_borrow_mut().ok().and_then(|mut g| g.as_mut().map(f)))
}

fn wide(s: &str) -> Vec<u16> {
    s.encode_utf16().chain(std::iter::once(0)).collect()
}

unsafe fn font(px: f32, weight: i32) -> HFONT {
    CreateFontW(-(px.round() as i32), 0, 0, 0, weight, 0, 0, 0, DEFAULT_CHARSET, OUT_TT_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY, 0, w!("Segoe UI"))
}

unsafe fn fill(dc: HDC, r: RECT, c: COLORREF) {
    let b = CreateSolidBrush(c);
    FillRect(dc, &r, b);
    let _ = DeleteObject(b.into());
}

unsafe fn round_fill(dc: HDC, r: RECT, radius: i32, c: COLORREF) {
    let b = CreateSolidBrush(c);
    let ob = SelectObject(dc, b.into());
    let op = SelectObject(dc, GetStockObject(NULL_PEN));
    let _ = RoundRect(dc, r.left, r.top, r.right + 1, r.bottom + 1, radius, radius);
    SelectObject(dc, op);
    SelectObject(dc, ob);
    let _ = DeleteObject(b.into());
}

unsafe fn text_size(dc: HDC, f: HFONT, s: &str) -> (i32, i32) {
    let mut buf: Vec<u16> = s.encode_utf16().collect();
    let mut r = RECT::default();
    let old = SelectObject(dc, f.into());
    DrawTextW(dc, &mut buf, &mut r, DT_SINGLELINE | DT_NOPREFIX | DT_CALCRECT);
    SelectObject(dc, old);
    (r.right - r.left, r.bottom - r.top)
}

unsafe fn text(dc: HDC, f: HFONT, s: &str, mut r: RECT, c: COLORREF, fmt: DRAW_TEXT_FORMAT) {
    let mut buf: Vec<u16> = s.encode_utf16().collect();
    let old = SelectObject(dc, f.into());
    SetBkMode(dc, TRANSPARENT);
    SetTextColor(dc, c);
    DrawTextW(dc, &mut buf, &mut r, fmt | DT_SINGLELINE | DT_NOPREFIX);
    SelectObject(dc, old);
}

fn norm(a: POINT, b: POINT) -> RECT {
    RECT { left: a.x.min(b.x), top: a.y.min(b.y), right: a.x.max(b.x) + 1, bottom: a.y.max(b.y) + 1 }
}

fn lp_point(lp: LPARAM) -> POINT {
    POINT { x: (lp.0 & 0xFFFF) as i16 as i32, y: ((lp.0 >> 16) & 0xFFFF) as i16 as i32 }
}

// ---- the overlay --------------------------------------------------------------------------------------------------

unsafe fn paint_overlay(o: &mut Overlay, hwnd: HWND) {
    let mut ps = PAINTSTRUCT::default();
    let dc = BeginPaint(hwnd, &mut ps);
    let b = o.back.dc;
    let _ = BitBlt(b, 0, 0, o.back.w, o.back.h, Some(o.dim.dc), 0, 0, SRCCOPY);
    let s = o.scale;
    if let Some(st) = o.start {
        let r = norm(st, o.cur);
        let (w, h) = (r.right - r.left, r.bottom - r.top);
        let _ = BitBlt(b, r.left, r.top, w, h, Some(o.shot.dc), r.left, r.top, SRCCOPY);
        // a 2 px accent frame just outside the box (the box itself shows exactly what is taken)
        let t = (2.0 * s).round().max(1.0) as i32;
        fill(b, RECT { left: r.left - t, top: r.top - t, right: r.right + t, bottom: r.top }, ACCENT);
        fill(b, RECT { left: r.left - t, top: r.bottom, right: r.right + t, bottom: r.bottom + t }, ACCENT);
        fill(b, RECT { left: r.left - t, top: r.top, right: r.left, bottom: r.bottom }, ACCENT);
        fill(b, RECT { left: r.right, top: r.top, right: r.right + t, bottom: r.bottom }, ACCENT);
        // size chip above the box (inside it when there is no room above)
        let label = format!("{w} \u{00D7} {h}");
        let (tw, th) = text_size(b, o.font, &label);
        let (px, py) = ((10.0 * s) as i32, (5.0 * s) as i32);
        let cw = tw + 2 * px;
        let ch = th + 2 * py;
        let gap = (8.0 * s) as i32;
        let mut cy = r.top - t - gap - ch;
        if cy < 0 {
            cy = r.top + gap;
        }
        let cx = r.left.clamp(0, (o.back.w - cw).max(0));
        let chip = RECT { left: cx, top: cy, right: cx + cw, bottom: cy + ch };
        round_fill(b, chip, (12.0 * s) as i32, rgb(0x1F, 0x1F, 0x23));
        text(b, o.font, &label, chip, rgb(0xF2, 0xF2, 0xF4), DT_CENTER | DT_VCENTER);
    } else {
        let hint = "Drag to snip an area   \u{00B7}   Enter: whole screen   \u{00B7}   Esc: cancel";
        let (tw, th) = text_size(b, o.font, hint);
        let (px, py) = ((18.0 * s) as i32, (10.0 * s) as i32);
        let cw = tw + 2 * px;
        let ch = th + 2 * py;
        let cx = o.hint.left + (o.hint.right - o.hint.left - cw) / 2;
        let cy = o.hint.top + (28.0 * s) as i32;
        let chip = RECT { left: cx, top: cy, right: cx + cw, bottom: cy + ch };
        round_fill(b, chip, (ch as f32 * 0.9) as i32, rgb(0x1F, 0x1F, 0x23));
        text(b, o.font, hint, chip, rgb(0xF2, 0xF2, 0xF4), DT_CENTER | DT_VCENTER);
    }
    let _ = BitBlt(dc, 0, 0, o.back.w, o.back.h, Some(b), 0, 0, SRCCOPY);
    let _ = EndPaint(hwnd, &ps);
}

/// The chosen part of the frozen screen: (width, height, BGRA top-down).
fn take(o: &Overlay, r: RECT) -> (i32, i32, Vec<u8>) {
    let r = RECT { left: r.left.max(0), top: r.top.max(0), right: r.right.min(o.shot.w), bottom: r.bottom.min(o.shot.h) };
    let (w, h) = (r.right - r.left, r.bottom - r.top);
    let src = o.shot.pixels();
    let mut out = Vec::with_capacity((w * h * 4) as usize);
    for y in r.top..r.bottom {
        let a = ((y * o.shot.w + r.left) * 4) as usize;
        out.extend_from_slice(&src[a..a + (w * 4) as usize]);
    }
    for p in out.chunks_exact_mut(4) {
        p[3] = 255;
    }
    (w, h, out)
}

unsafe extern "system" fn overlay_proc(hwnd: HWND, msg: u32, wp: WPARAM, lp: LPARAM) -> LRESULT {
    match msg {
        WM_PAINT => {
            if with_overlay(|o| paint_overlay(o, hwnd)).is_none() {
                return DefWindowProcW(hwnd, msg, wp, lp);
            }
            LRESULT(0)
        }
        WM_ERASEBKGND => LRESULT(1),
        WM_SETCURSOR => {
            if let Ok(c) = LoadCursorW(None, IDC_CROSS) {
                SetCursor(Some(c));
            }
            LRESULT(1)
        }
        WM_LBUTTONDOWN => {
            let p = lp_point(lp);
            with_overlay(|o| {
                o.start = Some(p);
                o.cur = p;
            });
            SetCapture(hwnd);
            let _ = InvalidateRect(Some(hwnd), None, false);
            LRESULT(0)
        }
        WM_MOUSEMOVE => {
            let p = lp_point(lp);
            if with_overlay(|o| {
                let moved = o.start.is_some() && (o.cur.x != p.x || o.cur.y != p.y);
                o.cur = p;
                moved
            }) == Some(true)
            {
                let _ = InvalidateRect(Some(hwnd), None, false);
            }
            LRESULT(0)
        }
        WM_LBUTTONUP => {
            let p = lp_point(lp);
            let shot = with_overlay(|o| {
                let st = o.start.take()?;
                let r = norm(st, p);
                // a click without a drag is no snip
                if r.right - r.left < 4 || r.bottom - r.top < 4 {
                    return None;
                }
                Some(take(o, r))
            })
            .flatten();
            let _ = ReleaseCapture();
            match shot {
                Some(s) => done(hwnd, s),
                None => {
                    let _ = InvalidateRect(Some(hwnd), None, false);
                }
            }
            LRESULT(0)
        }
        WM_RBUTTONUP => {
            let _ = DestroyWindow(hwnd);
            LRESULT(0)
        }
        WM_KEYDOWN => {
            if wp.0 == VK_ESCAPE.0 as usize {
                let _ = DestroyWindow(hwnd);
            } else if wp.0 == VK_RETURN.0 as usize {
                if let Some(s) = with_overlay(|o| take(o, RECT { left: 0, top: 0, right: o.shot.w, bottom: o.shot.h })) {
                    done(hwnd, s);
                }
            }
            LRESULT(0)
        }
        WM_DESTROY => {
            // the card (if any) keeps the process alive; otherwise this was the end
            let card = CARD.with(|c| c.borrow().is_some());
            if !card {
                PostQuitMessage(0);
            }
            LRESULT(0)
        }
        _ => DefWindowProcW(hwnd, msg, wp, lp),
    }
}

/// Clipboard + PNG, then the overlay goes away and the card comes up.
unsafe fn done(overlay: HWND, (w, h, px): (i32, i32, Vec<u8>)) {
    let _ = ShowWindow(overlay, SW_HIDE);
    copy_to_clipboard(overlay, w, h, &px);
    let path = save_png(w, h, &px);
    let scale = with_overlay(|o| o.scale).unwrap_or(1.0);
    if let Some(p) = path {
        show_card(w, h, &px, p, scale);
    }
    let _ = DestroyWindow(overlay);
}

unsafe fn copy_to_clipboard(owner: HWND, w: i32, h: i32, px: &[u8]) {
    // CF_DIB: BITMAPINFOHEADER + bottom-up 32-bit rows (every app that pastes images reads it)
    let hdr = BITMAPINFOHEADER {
        biSize: std::mem::size_of::<BITMAPINFOHEADER>() as u32,
        biWidth: w,
        biHeight: h,
        biPlanes: 1,
        biBitCount: 32,
        biCompression: BI_RGB.0,
        biSizeImage: (w * h * 4) as u32,
        ..Default::default()
    };
    let hs = std::mem::size_of::<BITMAPINFOHEADER>();
    let total = hs + px.len();
    let Ok(mem) = GlobalAlloc(GMEM_MOVEABLE, total) else { return };
    let dst = GlobalLock(mem) as *mut u8;
    if dst.is_null() {
        return;
    }
    std::ptr::copy_nonoverlapping(&hdr as *const _ as *const u8, dst, hs);
    let row = (w * 4) as usize;
    for y in 0..h as usize {
        let src = &px[(h as usize - 1 - y) * row..][..row];
        std::ptr::copy_nonoverlapping(src.as_ptr(), dst.add(hs + y * row), row);
    }
    let _ = GlobalUnlock(mem);
    for _ in 0..10 {
        if OpenClipboard(Some(owner)).is_ok() {
            let _ = EmptyClipboard();
            let _ = SetClipboardData(CF_DIB, Some(HANDLE(mem.0)));
            let _ = CloseClipboard();
            return;
        }
        std::thread::sleep(std::time::Duration::from_millis(30));
    }
}

fn pictures() -> PathBuf {
    unsafe {
        if let Ok(p) = SHGetKnownFolderPath(&FOLDERID_Pictures, KF_FLAG_DEFAULT, None) {
            let s = p.to_string().unwrap_or_default();
            CoTaskMemFree(Some(p.0 as *const c_void));
            if !s.is_empty() {
                return PathBuf::from(s);
            }
        }
    }
    PathBuf::from(std::env::var("USERPROFILE").unwrap_or_else(|_| "C:\\".into())).join("Pictures")
}

fn save_png(w: i32, h: i32, px: &[u8]) -> Option<PathBuf> {
    let dir = pictures().join("Screenshots");
    std::fs::create_dir_all(&dir).ok()?;
    let t = unsafe { GetLocalTime() };
    let stem = format!("Screenshot {:04}-{:02}-{:02} {:02}{:02}{:02}", t.wYear, t.wMonth, t.wDay, t.wHour, t.wMinute, t.wSecond);
    let mut path = dir.join(format!("{stem}.png"));
    let mut n = 2;
    while path.exists() {
        path = dir.join(format!("{stem} ({n}).png"));
        n += 1;
    }
    let mut rgb = Vec::with_capacity((w * h * 3) as usize);
    for p in px.chunks_exact(4) {
        rgb.extend_from_slice(&[p[2], p[1], p[0]]);
    }
    let file = std::fs::File::create(&path).ok()?;
    let mut enc = png::Encoder::new(std::io::BufWriter::new(file), w as u32, h as u32);
    enc.set_color(png::ColorType::Rgb);
    enc.set_depth(png::BitDepth::Eight);
    enc.set_compression(png::Compression::Fast);
    let mut wr = enc.write_header().ok()?;
    wr.write_image_data(&rgb).ok()?;
    wr.finish().ok()?;
    Some(path)
}

// ---- the card ("Snip copied") -------------------------------------------------------------------------------------

const CARD_W: f32 = 420.0;
const CARD_H: f32 = 92.0;
const THUMB_W: f32 = 96.0;
const THUMB_H: f32 = 60.0;

unsafe fn show_card(w: i32, h: i32, px: &[u8], path: PathBuf, scale: f32) {
    // thumbnail: the snip fitted into THUMB_W x THUMB_H
    let (tw, th) = ((THUMB_W * scale) as i32, (THUMB_H * scale) as i32);
    let Some(mut src) = Canvas::new(w, h) else { return };
    src.pixels_mut().copy_from_slice(px);
    let Some(thumb) = Canvas::new(tw, th) else { return };
    fill(thumb.dc, RECT { left: 0, top: 0, right: tw, bottom: th }, rgb(0x2A, 0x2A, 0x30));
    let k = (tw as f32 / w as f32).min(th as f32 / h as f32);
    let (dw, dh) = (((w as f32 * k) as i32).max(1), ((h as f32 * k) as i32).max(1));
    SetStretchBltMode(thumb.dc, HALFTONE);
    let _ = StretchBlt(thumb.dc, (tw - dw) / 2, (th - dh) / 2, dw, dh, Some(src.dc), 0, 0, w, h, SRCCOPY);
    drop(src);

    let (cw, ch) = ((CARD_W * scale) as i32, (CARD_H * scale) as i32);
    let mut pt = POINT::default();
    let _ = GetCursorPos(&mut pt);
    let mut mi = MONITORINFO { cbSize: std::mem::size_of::<MONITORINFO>() as u32, ..Default::default() };
    let _ = GetMonitorInfoW(MonitorFromPoint(pt, MONITOR_DEFAULTTOPRIMARY), &mut mi);
    let wa = mi.rcWork;
    let m = (16.0 * scale) as i32;
    CARD.with(|c| {
        *c.borrow_mut() = Some(Card { thumb, path, scale, title: font(15.0 * scale, 600), body: font(13.0 * scale, 400) });
    });
    let inst = GetModuleHandleW(None).unwrap_or_default();
    let Ok(hwnd) = CreateWindowExW(
        WS_EX_TOPMOST | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE,
        TOAST_CLASS,
        w!("Snip copied"),
        WS_POPUP,
        wa.right - cw - m,
        wa.bottom - ch - m,
        cw,
        ch,
        None,
        None,
        Some(inst.into()),
        None,
    ) else {
        PostQuitMessage(0);
        return;
    };
    let rgn = CreateRoundRectRgn(0, 0, cw + 1, ch + 1, (16.0 * scale) as i32, (16.0 * scale) as i32);
    SetWindowRgn(hwnd, Some(rgn), false);
    let _ = ShowWindow(hwnd, SW_SHOWNOACTIVATE);
    SetTimer(Some(hwnd), 1, 5000, None);
}

unsafe fn paint_card(hwnd: HWND) {
    let mut ps = PAINTSTRUCT::default();
    let dc = BeginPaint(hwnd, &mut ps);
    CARD.with(|c| {
        if let Some(c) = c.borrow().as_ref() {
            let s = c.scale;
            let mut rc = RECT::default();
            let _ = GetClientRect(hwnd, &mut rc);
            let Some(back) = Canvas::new(rc.right, rc.bottom) else { return };
            let b = back.dc;
            fill(b, rc, rgb(0x1C, 0x1C, 0x21));
            // a hairline edge (the region clips the corners)
            let pen = CreatePen(PS_SOLID, 1, rgb(0x3A, 0x3A, 0x42));
            let op = SelectObject(b, pen.into());
            let ob = SelectObject(b, GetStockObject(NULL_BRUSH));
            let _ = RoundRect(b, 0, 0, rc.right, rc.bottom, (16.0 * s) as i32, (16.0 * s) as i32);
            SelectObject(b, ob);
            SelectObject(b, op);
            let _ = DeleteObject(pen.into());
            let pad = (14.0 * s) as i32;
            let ty = (rc.bottom - c.thumb.h) / 2;
            let _ = BitBlt(b, pad, ty, c.thumb.w, c.thumb.h, Some(c.thumb.dc), 0, 0, SRCCOPY);
            let x = pad + c.thumb.w + (14.0 * s) as i32;
            let mid = rc.bottom / 2;
            text(b, c.title, "Snip copied to the clipboard", RECT { left: x, top: mid - (24.0 * s) as i32, right: rc.right - pad, bottom: mid }, rgb(0xF2, 0xF2, 0xF4), DT_LEFT | DT_BOTTOM | DT_END_ELLIPSIS);
            text(b, c.body, "Saved in Pictures\\Screenshots  \u{00B7}  click to open", RECT { left: x, top: mid + (2.0 * s) as i32, right: rc.right - pad, bottom: mid + (24.0 * s) as i32 }, rgb(0xB4, 0xB4, 0xBC), DT_LEFT | DT_TOP | DT_END_ELLIPSIS);
            let _ = BitBlt(dc, 0, 0, rc.right, rc.bottom, Some(b), 0, 0, SRCCOPY);
        }
    });
    let _ = EndPaint(hwnd, &ps);
}

unsafe extern "system" fn card_proc(hwnd: HWND, msg: u32, wp: WPARAM, lp: LPARAM) -> LRESULT {
    match msg {
        WM_PAINT => {
            paint_card(hwnd);
            LRESULT(0)
        }
        WM_ERASEBKGND => LRESULT(1),
        WM_MOUSEACTIVATE => LRESULT(MA_NOACTIVATE as isize),
        WM_SETCURSOR => {
            if let Ok(c) = LoadCursorW(None, IDC_HAND) {
                SetCursor(Some(c));
            }
            LRESULT(1)
        }
        WM_LBUTTONUP => {
            let path = CARD.with(|c| c.borrow().as_ref().map(|c| c.path.clone()));
            if let Some(p) = path {
                let wp = wide(&p.to_string_lossy());
                ShellExecuteW(None, w!("open"), PCWSTR(wp.as_ptr()), None, None, SW_SHOWNORMAL);
            }
            let _ = DestroyWindow(hwnd);
            LRESULT(0)
        }
        WM_RBUTTONUP | WM_TIMER => {
            let _ = DestroyWindow(hwnd);
            LRESULT(0)
        }
        WM_DESTROY => {
            PostQuitMessage(0);
            LRESULT(0)
        }
        _ => DefWindowProcW(hwnd, msg, wp, lp),
    }
}

// ---- start ------------------------------------------------------------------------------------------------------

fn main() {
    unsafe {
        let _ = SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
        // one snip at a time (Win+Shift+S pressed twice)
        if FindWindowW(OVERLAY_CLASS, None).is_ok_and(|h| !h.is_invalid()) {
            return;
        }
        let (x, y) = (GetSystemMetrics(SM_XVIRTUALSCREEN), GetSystemMetrics(SM_YVIRTUALSCREEN));
        let (w, h) = (GetSystemMetrics(SM_CXVIRTUALSCREEN), GetSystemMetrics(SM_CYVIRTUALSCREEN));
        if w <= 0 || h <= 0 {
            return;
        }
        // freeze the screen first, before any window of ours exists
        let Some(shot) = Canvas::new(w, h) else { return };
        let screen = GetDC(None);
        let _ = BitBlt(shot.dc, 0, 0, w, h, Some(screen), x, y, ROP_CODE(SRCCOPY.0 | CAPTUREBLT.0));
        let dpi = GetDeviceCaps(Some(screen), LOGPIXELSY);
        ReleaseDC(None, screen);
        let Some(mut dim) = Canvas::new(w, h) else { return };
        for (d, s) in dim.pixels_mut().chunks_exact_mut(4).zip(shot.pixels().chunks_exact(4)) {
            d[0] = (s[0] as u16 * 115 / 255) as u8;
            d[1] = (s[1] as u16 * 115 / 255) as u8;
            d[2] = (s[2] as u16 * 115 / 255) as u8;
            d[3] = 255;
        }
        let Some(back) = Canvas::new(w, h) else { return };

        let mut pt = POINT::default();
        let _ = GetCursorPos(&mut pt);
        let mut mi = MONITORINFO { cbSize: std::mem::size_of::<MONITORINFO>() as u32, ..Default::default() };
        let _ = GetMonitorInfoW(MonitorFromPoint(pt, MONITOR_DEFAULTTOPRIMARY), &mut mi);
        let m = mi.rcMonitor;
        let hint = RECT { left: m.left - x, top: m.top - y, right: m.right - x, bottom: m.bottom - y };
        let scale = (dpi.max(96) as f32) / 96.0;
        let f = font(14.0 * scale, 600);
        OVERLAY.with(|o| {
            *o.borrow_mut() = Some(Overlay { x, y, shot, dim, back, start: None, cur: POINT::default(), hint, scale, font: f });
        });

        let inst = GetModuleHandleW(None).unwrap_or_default();
        for (class, proc) in [(OVERLAY_CLASS, overlay_proc as unsafe extern "system" fn(HWND, u32, WPARAM, LPARAM) -> LRESULT), (TOAST_CLASS, card_proc)] {
            let wc = WNDCLASSW { lpfnWndProc: Some(proc), hInstance: inst.into(), lpszClassName: class, ..Default::default() };
            RegisterClassW(&wc);
        }
        let (ox, oy) = with_overlay(|o| (o.x, o.y)).unwrap_or((x, y));
        let Ok(hwnd) = CreateWindowExW(WS_EX_TOPMOST | WS_EX_TOOLWINDOW, OVERLAY_CLASS, w!("ReimaginedOS Snip"), WS_POPUP, ox, oy, w, h, None, None, Some(inst.into()), None) else {
            return;
        };
        let _ = ShowWindow(hwnd, SW_SHOW);
        let _ = SetForegroundWindow(hwnd);
        let _ = SetFocus(Some(hwnd));

        let mut msg = MSG::default();
        while GetMessageW(&mut msg, None, 0, 0).as_bool() {
            let _ = TranslateMessage(&msg);
            DispatchMessageW(&msg);
        }
    }
}
