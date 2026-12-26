// ReimaginedOS Image Viewer - decoding (runs on a worker thread). Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
use std::fs::File;
use std::io::BufReader;
use std::path::Path;

use image::{AnimationDecoder, DynamicImage, ImageDecoder, ImageFormat, ImageReader, RgbaImage};
use slint::{Rgba8Pixel, SharedPixelBuffer};

pub type Buf = SharedPixelBuffer<Rgba8Pixel>;

/// Pictures larger than this on their long side also get a downscaled copy for zoomed-out viewing: the software
/// renderer then scales ~4 MP instead of 24+ MP on every frame, and small zooms look smoother.
const SMALL_MAX: u32 = 2048;
/// Animated GIFs: keep every frame only while they fit in this much memory, else show the first frame.
const ANIM_BUDGET: u64 = 384 * 1024 * 1024;

pub struct Decoded {
    pub frames: Vec<(Buf, u32)>, // pixels, delay in ms (one entry for still pictures)
    pub small: Option<Buf>,
    pub w: u32,
    pub h: u32,
    pub kind: String,
}

pub const EXTENSIONS: &[&str] = &["jpg", "jpeg", "jpe", "jfif", "png", "gif", "bmp", "dib", "webp", "ico", "tif", "tiff"];

pub fn supported(p: &Path) -> bool {
    p.extension().and_then(|e| e.to_str()).map(|e| EXTENSIONS.contains(&e.to_ascii_lowercase().as_str())).unwrap_or(false)
}

fn kind_name(f: Option<ImageFormat>) -> String {
    match f {
        Some(ImageFormat::Jpeg) => "JPEG image",
        Some(ImageFormat::Png) => "PNG image",
        Some(ImageFormat::Gif) => "GIF image",
        Some(ImageFormat::Bmp) => "Bitmap image",
        Some(ImageFormat::WebP) => "WebP image",
        Some(ImageFormat::Ico) => "Icon",
        Some(ImageFormat::Tiff) => "TIFF image",
        _ => "Image",
    }
    .to_string()
}

fn to_buf(img: &RgbaImage) -> Buf {
    Buf::clone_from_slice(img.as_raw(), img.width(), img.height())
}

fn small_of(img: &RgbaImage) -> Option<Buf> {
    let (w, h) = img.dimensions();
    let m = w.max(h);
    if m <= SMALL_MAX * 5 / 4 {
        return None;
    }
    let s = SMALL_MAX as f64 / m as f64;
    let t = image::imageops::thumbnail(img, ((w as f64 * s).round() as u32).max(1), ((h as f64 * s).round() as u32).max(1));
    Some(to_buf(&t))
}

pub fn load(path: &Path) -> Result<Decoded, String> {
    let reader = ImageReader::open(path).map_err(|e| e.to_string())?.with_guessed_format().map_err(|e| e.to_string())?;
    let format = reader.format();
    let kind = kind_name(format);

    if format == Some(ImageFormat::Gif) {
        let file = File::open(path).map_err(|e| e.to_string())?;
        let dec = image::codecs::gif::GifDecoder::new(BufReader::new(file)).map_err(|e| e.to_string())?;
        let (w, h) = dec.dimensions();
        let per = w as u64 * h as u64 * 4;
        let max_frames = (ANIM_BUDGET / per.max(1)).max(1) as usize;
        let mut frames = Vec::new();
        for f in dec.into_frames().take(max_frames) {
            let f = f.map_err(|e| e.to_string())?;
            let (n, d) = f.delay().numer_denom_ms();
            let ms = if d == 0 { 100 } else { n / d };
            // browsers treat 0-10 ms as 100 ms; so do we
            let ms = if ms <= 10 { 100 } else { ms };
            frames.push((to_buf(f.buffer()), ms));
        }
        if frames.is_empty() {
            return Err("The file has no frames".into());
        }
        return Ok(Decoded { frames, small: None, w, h, kind });
    }

    let mut dec = reader.into_decoder().map_err(|e| e.to_string())?;
    let orientation = dec.orientation().unwrap_or(image::metadata::Orientation::NoTransforms);
    let mut img = DynamicImage::from_decoder(dec).map_err(|e| e.to_string())?;
    img.apply_orientation(orientation); // camera photos taken upright
    let rgba = img.into_rgba8();
    let (w, h) = rgba.dimensions();
    let small = small_of(&rgba);
    Ok(Decoded { frames: vec![(to_buf(&rgba), 0)], small, w, h, kind })
}

/// 90° steps clockwise (1, 2 or 3).
pub fn rotate(b: &Buf, steps: u8) -> Buf {
    let (w, h) = (b.width() as usize, b.height() as usize);
    let src = b.as_slice();
    let (nw, nh) = if steps % 2 == 1 { (h, w) } else { (w, h) };
    let mut out = Buf::new(nw as u32, nh as u32);
    let dst = out.make_mut_slice();
    for y in 0..h {
        for x in 0..w {
            let (nx, ny) = match steps % 4 {
                1 => (h - 1 - y, x),
                2 => (w - 1 - x, h - 1 - y),
                3 => (y, w - 1 - x),
                _ => (x, y),
            };
            dst[ny * nw + nx] = src[y * w + x];
        }
    }
    out
}

/// "IMG 2" < "IMG 10": digit runs compare as numbers, the rest without case.
pub fn natural_cmp(a: &str, b: &str) -> std::cmp::Ordering {
    let (mut x, mut y) = (a.chars().peekable(), b.chars().peekable());
    loop {
        match (x.peek().copied(), y.peek().copied()) {
            (None, None) => return std::cmp::Ordering::Equal,
            (None, _) => return std::cmp::Ordering::Less,
            (_, None) => return std::cmp::Ordering::Greater,
            (Some(c), Some(d)) if c.is_ascii_digit() && d.is_ascii_digit() => {
                let mut n1 = String::new();
                while let Some(c) = x.peek().copied().filter(|c| c.is_ascii_digit()) {
                    n1.push(c);
                    x.next();
                }
                let mut n2 = String::new();
                while let Some(c) = y.peek().copied().filter(|c| c.is_ascii_digit()) {
                    n2.push(c);
                    y.next();
                }
                let (t1, t2) = (n1.trim_start_matches('0'), n2.trim_start_matches('0'));
                let o = t1.len().cmp(&t2.len()).then_with(|| t1.cmp(t2));
                if o != std::cmp::Ordering::Equal {
                    return o;
                }
            }
            (Some(c), Some(d)) => {
                let o = c.to_lowercase().cmp(d.to_lowercase());
                if o != std::cmp::Ordering::Equal {
                    return o;
                }
                x.next();
                y.next();
            }
        }
    }
}
