// Native Windows file dialogs (IFileOpenDialog / IFileSaveDialog). Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
use std::path::{Path, PathBuf};

use windows::core::{HSTRING, PCWSTR};
use windows::Win32::Foundation::HWND;
use windows::Win32::System::Com::{CoCreateInstance, CoInitializeEx, CoTaskMemFree, CLSCTX_INPROC_SERVER, COINIT_APARTMENTTHREADED};
use windows::Win32::UI::Shell::Common::COMDLG_FILTERSPEC;
use windows::Win32::UI::Shell::{
    FileOpenDialog, FileSaveDialog, IFileOpenDialog, IFileSaveDialog, IShellItem, SHCreateItemFromParsingName, SIGDN_FILESYSPATH,
};

fn wide(s: &str) -> Vec<u16> {
    s.encode_utf16().chain(std::iter::once(0)).collect()
}

struct Filters {
    _names: Vec<Vec<u16>>,
    _specs: Vec<Vec<u16>>,
    list: Vec<COMDLG_FILTERSPEC>,
}

fn filters(f: &[(&str, &str)]) -> Filters {
    let names: Vec<Vec<u16>> = f.iter().map(|(n, _)| wide(n)).collect();
    let specs: Vec<Vec<u16>> = f.iter().map(|(_, s)| wide(s)).collect();
    let list = names
        .iter()
        .zip(specs.iter())
        .map(|(n, s)| COMDLG_FILTERSPEC { pszName: PCWSTR(n.as_ptr()), pszSpec: PCWSTR(s.as_ptr()) })
        .collect();
    Filters { _names: names, _specs: specs, list }
}

unsafe fn item_path(item: &IShellItem) -> Option<PathBuf> {
    let p = item.GetDisplayName(SIGDN_FILESYSPATH).ok()?;
    let s = p.to_string().ok();
    CoTaskMemFree(Some(p.0 as _));
    s.map(PathBuf::from)
}

pub fn open_files(owner: Option<HWND>, f: &[(&str, &str)]) -> Vec<PathBuf> {
    unsafe {
        let _ = CoInitializeEx(None, COINIT_APARTMENTTHREADED);
        let Ok(dlg) = CoCreateInstance::<_, IFileOpenDialog>(&FileOpenDialog, None, CLSCTX_INPROC_SERVER) else { return vec![] };
        let fl = filters(f);
        let _ = dlg.SetFileTypes(&fl.list);
        if let Ok(o) = dlg.GetOptions() {
            let _ = dlg.SetOptions(o | windows::Win32::UI::Shell::FOS_ALLOWMULTISELECT);
        }
        if dlg.Show(owner).is_err() {
            return vec![];
        }
        let Ok(items) = dlg.GetResults() else { return vec![] };
        let n = items.GetCount().unwrap_or(0);
        (0..n).filter_map(|i| items.GetItemAt(i).ok().and_then(|it| item_path(&it))).collect()
    }
}

pub fn save_file(owner: Option<HWND>, f: &[(&str, &str)], current: Option<&Path>, default_name: &str) -> Option<PathBuf> {
    unsafe {
        let _ = CoInitializeEx(None, COINIT_APARTMENTTHREADED);
        let dlg: IFileSaveDialog = CoCreateInstance(&FileSaveDialog, None, CLSCTX_INPROC_SERVER).ok()?;
        let fl = filters(f);
        let _ = dlg.SetFileTypes(&fl.list);
        let _ = dlg.SetDefaultExtension(&HSTRING::from("txt"));
        match current {
            Some(p) => {
                if let Some(dir) = p.parent() {
                    if let Ok(folder) = SHCreateItemFromParsingName::<_, _, IShellItem>(&HSTRING::from(dir.as_os_str()), None) {
                        let _ = dlg.SetFolder(&folder);
                    }
                }
                if let Some(n) = p.file_name() {
                    let _ = dlg.SetFileName(&HSTRING::from(n));
                }
            }
            None => {
                let _ = dlg.SetFileName(&HSTRING::from(default_name));
            }
        }
        dlg.Show(owner).ok()?;
        let item = dlg.GetResult().ok()?;
        item_path(&item)
    }
}
