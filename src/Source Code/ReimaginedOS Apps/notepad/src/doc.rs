// ReimaginedOS Notepad - documents: encodings and line endings. Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
use std::path::PathBuf;

use windows::Win32::Globalization::{MultiByteToWideChar, WideCharToMultiByte, CP_ACP, MULTI_BYTE_TO_WIDE_CHAR_FLAGS};

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Enc {
    Utf8,
    Utf8Bom,
    Utf16Le,
    Utf16Be,
    Ansi,
}

impl Enc {
    pub fn label(self) -> &'static str {
        match self {
            Enc::Utf8 => "UTF-8",
            Enc::Utf8Bom => "UTF-8 with BOM",
            Enc::Utf16Le => "UTF-16 LE",
            Enc::Utf16Be => "UTF-16 BE",
            Enc::Ansi => "ANSI",
        }
    }
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Eol {
    Crlf,
    Lf,
    Cr,
}

impl Eol {
    pub fn label(self) -> &'static str {
        match self {
            Eol::Crlf => "Windows (CRLF)",
            Eol::Lf => "Unix (LF)",
            Eol::Cr => "Macintosh (CR)",
        }
    }
}

pub struct Doc {
    pub path: Option<PathBuf>,
    pub untitled_no: usize,
    /// Text as the editor holds it: line endings normalized to \n.
    pub text: String,
    pub enc: Enc,
    pub eol: Eol,
    pub modified: bool,
    pub cursor: i32,
}

impl Doc {
    pub fn new_untitled(no: usize) -> Self {
        Doc { path: None, untitled_no: no, text: String::new(), enc: Enc::Utf8, eol: Eol::Crlf, modified: false, cursor: 0 }
    }

    pub fn title(&self) -> String {
        match &self.path {
            Some(p) => p.file_name().map(|n| n.to_string_lossy().into_owned()).unwrap_or_default(),
            None if self.untitled_no <= 1 => "Untitled".into(),
            None => format!("Untitled {}", self.untitled_no),
        }
    }

    pub fn is_blank(&self) -> bool {
        self.path.is_none() && !self.modified && self.text.is_empty()
    }

    pub fn load(path: PathBuf) -> std::io::Result<Doc> {
        let bytes = std::fs::read(&path)?;
        let (raw, enc) = decode(&bytes);
        let eol = detect_eol(&raw);
        let text = if raw.contains('\r') { raw.replace("\r\n", "\n").replace('\r', "\n") } else { raw };
        Ok(Doc { path: Some(path), untitled_no: 0, text, enc, eol, modified: false, cursor: 0 })
    }

    pub fn save_to(&self, path: &PathBuf) -> std::io::Result<()> {
        let t = match self.eol {
            Eol::Lf => self.text.clone(),
            Eol::Crlf => self.text.replace('\n', "\r\n"),
            Eol::Cr => self.text.replace('\n', "\r"),
        };
        let tmp = path.with_extension("ros-save.tmp");
        std::fs::write(&tmp, encode(&t, self.enc))?;
        // replace in one step so a crash mid-write never leaves a half file
        std::fs::rename(&tmp, path).or_else(|_| {
            let r = std::fs::copy(&tmp, path).map(|_| ());
            let _ = std::fs::remove_file(&tmp);
            r
        })
    }
}

fn detect_eol(s: &str) -> Eol {
    let crlf = s.matches("\r\n").count();
    let lf = s.matches('\n').count() - crlf;
    let cr = s.matches('\r').count() - crlf;
    if crlf == 0 && lf == 0 && cr == 0 {
        Eol::Crlf
    } else if crlf >= lf && crlf >= cr {
        Eol::Crlf
    } else if lf >= cr {
        Eol::Lf
    } else {
        Eol::Cr
    }
}

fn decode(b: &[u8]) -> (String, Enc) {
    if b.starts_with(&[0xEF, 0xBB, 0xBF]) {
        return (String::from_utf8_lossy(&b[3..]).into_owned(), Enc::Utf8Bom);
    }
    if b.starts_with(&[0xFF, 0xFE]) {
        let u: Vec<u16> = b[2..].chunks_exact(2).map(|c| u16::from_le_bytes([c[0], c[1]])).collect();
        return (String::from_utf16_lossy(&u), Enc::Utf16Le);
    }
    if b.starts_with(&[0xFE, 0xFF]) {
        let u: Vec<u16> = b[2..].chunks_exact(2).map(|c| u16::from_be_bytes([c[0], c[1]])).collect();
        return (String::from_utf16_lossy(&u), Enc::Utf16Be);
    }
    match std::str::from_utf8(b) {
        Ok(s) => (s.to_string(), Enc::Utf8),
        Err(_) => (ansi_to_string(b), Enc::Ansi),
    }
}

fn encode(s: &str, enc: Enc) -> Vec<u8> {
    match enc {
        Enc::Utf8 => s.as_bytes().to_vec(),
        Enc::Utf8Bom => [&[0xEF, 0xBB, 0xBF][..], s.as_bytes()].concat(),
        Enc::Utf16Le => [0xFF, 0xFE].into_iter().chain(s.encode_utf16().flat_map(|c| c.to_le_bytes())).collect(),
        Enc::Utf16Be => [0xFE, 0xFF].into_iter().chain(s.encode_utf16().flat_map(|c| c.to_be_bytes())).collect(),
        Enc::Ansi => string_to_ansi(s),
    }
}

fn ansi_to_string(b: &[u8]) -> String {
    unsafe {
        let n = MultiByteToWideChar(CP_ACP, MULTI_BYTE_TO_WIDE_CHAR_FLAGS(0), b, None);
        if n <= 0 {
            return String::from_utf8_lossy(b).into_owned();
        }
        let mut w = vec![0u16; n as usize];
        MultiByteToWideChar(CP_ACP, MULTI_BYTE_TO_WIDE_CHAR_FLAGS(0), b, Some(&mut w));
        String::from_utf16_lossy(&w)
    }
}

fn string_to_ansi(s: &str) -> Vec<u8> {
    let w: Vec<u16> = s.encode_utf16().collect();
    unsafe {
        let n = WideCharToMultiByte(CP_ACP, 0, &w, None, windows::core::PCSTR::null(), None);
        if n <= 0 {
            return s.as_bytes().to_vec();
        }
        let mut out = vec![0u8; n as usize];
        WideCharToMultiByte(CP_ACP, 0, &w, Some(&mut out), windows::core::PCSTR::null(), None);
        out
    }
}

/// 1-based line and column (in characters) of a byte offset in s.
pub fn line_col(s: &str, off: usize) -> (usize, usize) {
    let mut off = off.min(s.len());
    while !s.is_char_boundary(off) {
        off -= 1;
    }
    let pre = &s[..off];
    let line = pre.bytes().filter(|&b| b == b'\n').count() + 1;
    let col = pre.rsplit('\n').next().map(|l| l.chars().count()).unwrap_or(0) + 1;
    (line, col)
}

/// Byte offset where 1-based line n starts (end of text if past the last line).
pub fn line_start(s: &str, n: usize) -> usize {
    if n <= 1 {
        return 0;
    }
    s.match_indices('\n').nth(n - 2).map(|(i, _)| i + 1).unwrap_or(s.len())
}

/// Finds needle from byte offset `from` (wraps around). Case-insensitive matching folds ASCII only, which keeps byte
/// offsets identical between the folded and the real text.
pub fn find(hay: &str, needle: &str, from: usize, backwards: bool, match_case: bool) -> Option<usize> {
    if needle.is_empty() {
        return None;
    }
    let (h, n) = if match_case { (hay.to_string(), needle.to_string()) } else { (hay.to_ascii_lowercase(), needle.to_ascii_lowercase()) };
    let from = from.min(h.len());
    let ok = |i: &usize| hay.is_char_boundary(*i);
    if backwards {
        let before = h[..from].rmatch_indices(&n).map(|(i, _)| i).find(ok);
        before.or_else(|| h.rmatch_indices(&n).map(|(i, _)| i).find(ok))
    } else {
        let after = h[from..].match_indices(&n).map(|(i, _)| i + from).find(ok);
        after.or_else(|| h.match_indices(&n).map(|(i, _)| i).find(ok))
    }
}

pub fn count(hay: &str, needle: &str, match_case: bool) -> usize {
    if needle.is_empty() {
        return 0;
    }
    if match_case {
        hay.matches(needle).count()
    } else {
        hay.to_ascii_lowercase().matches(&needle.to_ascii_lowercase()).count()
    }
}

pub fn replace_all(hay: &str, needle: &str, with: &str, match_case: bool) -> String {
    if match_case {
        return hay.replace(needle, with);
    }
    let low = hay.to_ascii_lowercase();
    let n = needle.to_ascii_lowercase();
    let mut out = String::with_capacity(hay.len());
    let mut last = 0;
    for (i, _) in low.match_indices(&n) {
        out.push_str(&hay[last..i]);
        out.push_str(with);
        last = i + needle.len();
    }
    out.push_str(&hay[last..]);
    out
}
