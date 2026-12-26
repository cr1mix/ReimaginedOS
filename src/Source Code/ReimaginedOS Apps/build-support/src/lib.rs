// ReimaginedOS apps - build.rs helper. Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
// Turns an app's app.svg into a multi-size .ico and embeds it with a VERSIONINFO block (FileDescription is the name
// Explorer, the taskbar and our Task Manager show) through rc.exe from the Windows SDK.
use std::path::{Path, PathBuf};

const SIZES: [u32; 9] = [16, 20, 24, 32, 40, 48, 64, 96, 256];

fn render_png(tree: &resvg::usvg::Tree, size: u32) -> Vec<u8> {
    let mut pix = resvg::tiny_skia::Pixmap::new(size, size).expect("pixmap");
    let s = tree.size();
    let t = resvg::tiny_skia::Transform::from_scale(size as f32 / s.width(), size as f32 / s.height());
    resvg::render(tree, t, &mut pix.as_mut());
    // tiny-skia pixels are premultiplied; PNG wants straight alpha
    let mut rgba = Vec::with_capacity((size * size * 4) as usize);
    for p in pix.pixels() {
        let c = p.demultiply();
        rgba.extend_from_slice(&[c.red(), c.green(), c.blue(), c.alpha()]);
    }
    let mut out = Vec::new();
    {
        let mut enc = png::Encoder::new(&mut out, size, size);
        enc.set_color(png::ColorType::Rgba);
        enc.set_depth(png::BitDepth::Eight);
        let mut w = enc.write_header().expect("png header");
        w.write_image_data(&rgba).expect("png data");
        w.finish().expect("png finish");
    }
    out
}

/// ICO with one PNG entry per size (Windows reads PNG entries at every size since Vista).
fn write_ico(svg: &Path, ico: &Path) {
    let data = std::fs::read(svg).unwrap_or_else(|e| panic!("{}: {e}", svg.display()));
    let tree = resvg::usvg::Tree::from_data(&data, &resvg::usvg::Options::default()).expect("svg");
    let images: Vec<(u32, Vec<u8>)> = SIZES.iter().map(|&s| (s, render_png(&tree, s))).collect();
    let mut f = Vec::new();
    f.extend_from_slice(&[0, 0, 1, 0]);
    f.extend_from_slice(&(images.len() as u16).to_le_bytes());
    let mut offset = 6 + 16 * images.len() as u32;
    for (s, png) in &images {
        let b = if *s >= 256 { 0u8 } else { *s as u8 };
        f.extend_from_slice(&[b, b, 0, 0]);
        f.extend_from_slice(&1u16.to_le_bytes()); // planes
        f.extend_from_slice(&32u16.to_le_bytes()); // bit count
        f.extend_from_slice(&(png.len() as u32).to_le_bytes());
        f.extend_from_slice(&offset.to_le_bytes());
        offset += png.len() as u32;
    }
    for (_, png) in &images {
        f.extend_from_slice(png);
    }
    std::fs::write(ico, f).expect("write ico");
}

fn rc_str(s: &str) -> String {
    s.replace('\\', "\\\\").replace('"', "\"\"")
}

/// Call from build.rs: `ros_build::app_resources("app.svg", "Notepad", "reimaginedos_notepad.exe")` (or an .ico).
pub fn app_resources(svg: &str, description: &str, original_name: &str) {
    let manifest = PathBuf::from(std::env::var("CARGO_MANIFEST_DIR").unwrap());
    let out = PathBuf::from(std::env::var("OUT_DIR").unwrap());
    let svg = manifest.join(svg);
    println!("cargo:rerun-if-changed={}", svg.display());
    let ico = out.join("app.ico");
    // a ready .ico (the shell's brand icon) is used as it is
    if svg.extension().is_some_and(|e| e.eq_ignore_ascii_case("ico")) {
        std::fs::copy(&svg, &ico).expect("copy ico");
    } else {
        write_ico(&svg, &ico);
    }

    let ver = std::env::var("CARGO_PKG_VERSION").unwrap_or_else(|_| "0.3.0".into());
    let mut parts: Vec<u16> = ver.split(['.', '-']).filter_map(|p| p.parse().ok()).collect();
    parts.resize(4, 0);
    let vc = format!("{},{},{},{}", parts[0], parts[1], parts[2], parts[3]);
    let rc = format!(
        r#"#pragma code_page(65001)
1 ICON "{ico}"
1 VERSIONINFO
FILEVERSION {vc}
PRODUCTVERSION {vc}
FILEOS 0x40004
FILETYPE 0x1
BEGIN
  BLOCK "StringFileInfo"
  BEGIN
    BLOCK "040904B0"
    BEGIN
      VALUE "CompanyName", "ReimaginedOS"
      VALUE "FileDescription", "{desc}"
      VALUE "FileVersion", "{ver}"
      VALUE "InternalName", "{orig}"
      VALUE "LegalCopyright", "ReimaginedOS and cr1mix, GPLv3 or later"
      VALUE "OriginalFilename", "{orig}"
      VALUE "ProductName", "ReimaginedOS"
      VALUE "ProductVersion", "{ver}"
    END
  END
  BLOCK "VarFileInfo"
  BEGIN
    VALUE "Translation", 0x409, 1200
  END
END
"#,
        ico = rc_str(&ico.to_string_lossy()),
        desc = rc_str(description),
        orig = rc_str(original_name),
    );
    let rc_path = out.join("app.rc");
    std::fs::write(&rc_path, rc).expect("write rc");
    embed_resource::compile(&rc_path, embed_resource::NONE).manifest_optional().expect("rc.exe (Windows SDK) failed");
}
