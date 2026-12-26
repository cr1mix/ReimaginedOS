// ReimaginedOS Notepad. Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
// Tabs, find/replace, encodings (UTF-8/BOM, UTF-16, ANSI), line endings kept.
#![windows_subsystem = "windows"]

mod doc;

use std::cell::RefCell;
use std::path::PathBuf;
use std::rc::Rc;
use std::time::Duration;

use doc::Doc;
use ros_common::Settings;
use slint::{ComponentHandle, Model, ModelRc, SharedString, VecModel};

slint::include_modules!();

const FILTERS: &[(&str, &str)] = &[("Text documents (*.txt)", "*.txt"), ("All files (*.*)", "*.*")];

enum Pending {
    Tab(usize),
    Window,
}

struct App {
    docs: Vec<Doc>,
    cur: usize,
    next_untitled: usize,
    pending: Option<Pending>,
    snack_gen: u32,
}

type Shared = Rc<RefCell<App>>;

fn main() {
    let ui = NotepadWindow::new().expect("window");
    let settings = Settings::load("Notepad");
    ui.set_wrap(settings.get_or("wrap", false));
    ui.set_font_size(settings.get_or("font_size", 15.0));
    ui.set_zoom(settings.get_or("zoom", 100));

    let app: Shared = Rc::new(RefCell::new(App { docs: vec![], cur: 0, next_untitled: 1, pending: None, snack_gen: 0 }));

    // files from the command line (Explorer "Open with", file associations); else one empty tab
    // It may be called with Windows Notepad's command lines: switches such
    // as /p (print verb) or /A are skipped, and an unquoted path with spaces counts as one file name, like there.
    let words: Vec<String> = std::env::args_os()
        .skip(1)
        .map(|a| a.to_string_lossy().into_owned())
        .filter(|a| !a.is_empty() && !(a.starts_with('/') && a.len() <= 3))
        .collect();
    let joined = words.join(" ");
    let args: Vec<PathBuf> = if words.len() > 1 && std::path::Path::new(&joined).is_file() {
        vec![PathBuf::from(joined)]
    } else {
        words.into_iter().map(PathBuf::from).collect()
    };
    for p in &args {
        open_path(&ui, &app, p.clone());
    }
    if app.borrow().docs.is_empty() {
        add_untitled(&ui, &app);
    }

    wire(&ui, &app);
    ros_common::fit_to_screen(ui.window(), 960.0, 660.0); // default window size
    ui.show().expect("show");
    ros_common::style_window(ui.window());
    ui.invoke_focus_editor();
    slint::run_event_loop().expect("event loop");

    let mut s = Settings::load("Notepad");
    s.set("wrap", ui.get_wrap());
    s.set("zoom", ui.get_zoom());
    s.set("font_size", ui.get_font_size());
    s.save();
}

// ---- tabs ----------------------------------------------------------------------------------------------------------

fn refresh_tabs(ui: &NotepadWindow, app: &Shared) {
    let a = app.borrow();
    let items: Vec<TabData> = a.docs.iter().map(|d| TabData { title: d.title().into(), modified: d.modified }).collect();
    ui.set_tabs(ModelRc::new(VecModel::from(items)));
    ui.set_current(a.cur as i32);
    if let Some(d) = a.docs.get(a.cur) {
        ui.set_status_enc(d.enc.label().into());
        ui.set_status_eol(d.eol.label().into());
    }
}

/// Copies the editor text back into the current document (the editor holds the live text).
fn stash(ui: &NotepadWindow, app: &Shared) {
    let mut a = app.borrow_mut();
    let cur = a.cur;
    if let Some(d) = a.docs.get_mut(cur) {
        d.text = ui.get_doc_text().to_string();
        d.cursor = ui.get_cursor();
    }
}

fn show_doc(ui: &NotepadWindow, app: &Shared, i: usize) {
    {
        let mut a = app.borrow_mut();
        a.cur = i.min(a.docs.len().saturating_sub(1));
    }
    let (text, cursor) = {
        let a = app.borrow();
        let d = &a.docs[a.cur];
        (d.text.clone(), d.cursor)
    };
    ui.set_doc_text(text.into());
    refresh_tabs(ui, app);
    ui.invoke_select_range(cursor, cursor);
    update_status(ui);
}

fn select_tab(ui: &NotepadWindow, app: &Shared, i: usize) {
    if i == app.borrow().cur || i >= app.borrow().docs.len() {
        return;
    }
    stash(ui, app);
    show_doc(ui, app, i);
}

fn add_untitled(ui: &NotepadWindow, app: &Shared) {
    if !app.borrow().docs.is_empty() {
        stash(ui, app);
    }
    {
        let mut a = app.borrow_mut();
        let no = a.next_untitled;
        a.next_untitled += 1;
        a.docs.push(Doc::new_untitled(no));
    }
    let n = app.borrow().docs.len() - 1;
    show_doc(ui, app, n);
}

fn open_path(ui: &NotepadWindow, app: &Shared, p: PathBuf) {
    // already open: just switch to it
    let existing = app.borrow().docs.iter().position(|d| d.path.as_ref().map(|x| x.eq(&p)).unwrap_or(false));
    if let Some(i) = existing {
        select_tab(ui, app, i);
        return;
    }
    match Doc::load(p.clone()) {
        Ok(d) => {
            if !app.borrow().docs.is_empty() {
                stash(ui, app);
            }
            let replace_blank = {
                let a = app.borrow();
                a.docs.get(a.cur).map(|c| c.is_blank()).unwrap_or(false)
            };
            {
                let mut a = app.borrow_mut();
                if replace_blank {
                    let c = a.cur;
                    a.docs[c] = d;
                } else {
                    a.docs.push(d);
                    a.cur = a.docs.len() - 1;
                }
            }
            let c = app.borrow().cur;
            show_doc(ui, app, c);
        }
        Err(e) => snack(ui, app, format!("Couldn't open {}: {}", p.display(), e)),
    }
}

// ---- save / close --------------------------------------------------------------------------------------------------

/// Saves document i (asks for a name when it has none). Returns false if the user cancelled or it failed.
fn save_doc(ui: &NotepadWindow, app: &Shared, i: usize, save_as: bool) -> bool {
    if i == app.borrow().cur {
        stash(ui, app);
    }
    let (path, title) = {
        let a = app.borrow();
        (a.docs[i].path.clone(), a.docs[i].title())
    };
    let target = match (&path, save_as) {
        (Some(p), false) => Some(p.clone()),
        _ => ros_common::dialogs::save_file(ros_common::hwnd_of(ui.window()), FILTERS, path.as_deref(), &format!("{title}.txt")),
    };
    let Some(target) = target else { return false };
    let r = app.borrow().docs[i].save_to(&target);
    match r {
        Ok(()) => {
            {
                let mut a = app.borrow_mut();
                a.docs[i].path = Some(target);
                a.docs[i].modified = false;
            }
            refresh_tabs(ui, app);
            true
        }
        Err(e) => {
            snack(ui, app, format!("Couldn't save: {e}"));
            false
        }
    }
}

fn close_tab_now(ui: &NotepadWindow, app: &Shared, i: usize) {
    let left = {
        let mut a = app.borrow_mut();
        if i >= a.docs.len() {
            return;
        }
        a.docs.remove(i);
        if a.cur > i || a.cur >= a.docs.len() {
            a.cur = a.cur.saturating_sub(1);
        }
        a.docs.len()
    };
    if left == 0 {
        // like Windows Notepad: closing the last tab closes the window
        let _ = ui.hide();
        let _ = slint::quit_event_loop();
        return;
    }
    let c = app.borrow().cur;
    show_doc(ui, app, c);
}

fn request_close_tab(ui: &NotepadWindow, app: &Shared, i: usize) {
    if i == app.borrow().cur {
        stash(ui, app);
    }
    let modified = app.borrow().docs.get(i).map(|d| d.modified).unwrap_or(false);
    if modified {
        select_tab(ui, app, i);
        app.borrow_mut().pending = Some(Pending::Tab(i));
        ui.set_dialog_file(app.borrow().docs[i].title().into());
        ui.set_dialog("unsaved".into());
    } else {
        close_tab_now(ui, app, i);
    }
}

/// Window close: walks the unsaved documents one by one (save / don't save / cancel), then quits.
fn continue_window_close(ui: &NotepadWindow, app: &Shared) {
    stash(ui, app);
    let next = app.borrow().docs.iter().position(|d| d.modified);
    match next {
        Some(i) => {
            select_tab(ui, app, i);
            app.borrow_mut().pending = Some(Pending::Window);
            ui.set_dialog_file(app.borrow().docs[i].title().into());
            ui.set_dialog("unsaved".into());
        }
        None => {
            let _ = ui.hide();
            let _ = slint::quit_event_loop();
        }
    }
}

fn dialog_result(ui: &NotepadWindow, app: &Shared, r: &str) {
    ui.set_dialog("".into());
    let pending = app.borrow_mut().pending.take();
    let Some(p) = pending else {
        ui.invoke_focus_editor();
        return;
    };
    let i = match p {
        Pending::Tab(i) => i,
        Pending::Window => app.borrow().cur,
    };
    match r {
        "save" => {
            if !save_doc(ui, app, i, false) {
                ui.invoke_focus_editor();
                return;
            }
        }
        "discard" => app.borrow_mut().docs[i].modified = false,
        _ => {
            ui.invoke_focus_editor();
            return;
        }
    }
    match p {
        Pending::Tab(i) => close_tab_now(ui, app, i),
        Pending::Window => continue_window_close(ui, app),
    }
}

// ---- status / find -------------------------------------------------------------------------------------------------

fn update_status(ui: &NotepadWindow) {
    let t = ui.get_doc_text();
    let (c, a) = (ui.get_cursor().max(0) as usize, ui.get_anchor().max(0) as usize);
    let (line, col) = doc::line_col(&t, c);
    ui.set_status_pos(format!("Ln {line}, Col {col}").into());
    let chars = t.chars().count();
    let sel = if a != c {
        let (lo, hi) = (a.min(c).min(t.len()), a.max(c).min(t.len()));
        let s = t.get(lo..hi).map(|s| s.chars().count()).unwrap_or(0);
        format!("{s} of {chars} characters")
    } else {
        format!("{chars} characters")
    };
    ui.set_status_count(sel.into());
}

fn snack(ui: &NotepadWindow, app: &Shared, msg: String) {
    let gen = {
        let mut a = app.borrow_mut();
        a.snack_gen += 1;
        a.snack_gen
    };
    ui.set_snackbar(msg.into());
    let w = ui.as_weak();
    let app = app.clone();
    slint::Timer::single_shot(Duration::from_secs(4), move || {
        if app.borrow().snack_gen == gen {
            if let Some(ui) = w.upgrade() {
                ui.set_snackbar(SharedString::new());
            }
        }
    });
}

fn find(ui: &NotepadWindow, app: &Shared, backwards: bool) -> bool {
    let needle = ui.get_find_text().to_string();
    if needle.is_empty() {
        ui.set_find_visible(true);
        ui.invoke_focus_find();
        return false;
    }
    let t = ui.get_doc_text();
    let (c, a) = (ui.get_cursor().max(0) as usize, ui.get_anchor().max(0) as usize);
    let from = if backwards { c.min(a) } else { c.max(a) };
    match doc::find(&t, &needle, from, backwards, ui.get_match_case()) {
        Some(i) => {
            ui.invoke_select_range(i as i32, (i + needle.len()) as i32);
            true
        }
        None => {
            snack(ui, app, format!("Can't find \"{needle}\""));
            false
        }
    }
}

fn mark_modified(ui: &NotepadWindow, app: &Shared) {
    let changed = {
        let mut a = app.borrow_mut();
        let c = a.cur;
        match a.docs.get_mut(c) {
            Some(d) if !d.modified => {
                d.modified = true;
                true
            }
            _ => false,
        }
    };
    if changed {
        refresh_tabs(ui, app);
    }
}

// ---- wiring --------------------------------------------------------------------------------------------------------

fn wire(ui: &NotepadWindow, app: &Shared) {
    macro_rules! on {
        ($setter:ident, |$ui:ident, $app:ident $(, $arg:ident : $t:ty)*| $body:block) => {{
            let w = ui.as_weak();
            let a = app.clone();
            ui.$setter(move |$($arg: $t),*| {
                let Some($ui) = w.upgrade() else { return Default::default() };
                let $app = &a;
                $body
            });
        }};
    }

    on!(on_new_tab, |ui, app| { add_untitled(&ui, app); ui.invoke_focus_editor(); });
    on!(on_new_window, |_ui, _app| {
        if let Ok(exe) = std::env::current_exe() {
            let _ = std::process::Command::new(exe).spawn();
        }
    });
    on!(on_open, |ui, app| {
        for p in ros_common::dialogs::open_files(ros_common::hwnd_of(ui.window()), FILTERS) {
            open_path(&ui, app, p);
        }
        ui.invoke_focus_editor();
    });
    on!(on_save, |ui, app| {
        let c = app.borrow().cur;
        if save_doc(&ui, app, c, false) {
            snack(&ui, app, "Saved".into());
        }
        ui.invoke_focus_editor();
    });
    on!(on_save_as, |ui, app| {
        let c = app.borrow().cur;
        if save_doc(&ui, app, c, true) {
            snack(&ui, app, "Saved".into());
        }
        ui.invoke_focus_editor();
    });
    on!(on_select_tab, |ui, app, i: i32| { select_tab(&ui, app, i.max(0) as usize); ui.invoke_focus_editor(); });
    on!(on_close_tab, |ui, app, i: i32| { request_close_tab(&ui, app, i.max(0) as usize); });
    on!(on_edited, |ui, app| { mark_modified(&ui, app); update_status(&ui); });
    on!(on_cursor_moved, |ui, _app, _c: i32| { update_status(&ui); });
    on!(on_find, |ui, app, back: bool| { find(&ui, app, back); });
    on!(on_replace_one, |ui, app| {
        let needle = ui.get_find_text().to_string();
        if needle.is_empty() {
            return;
        }
        let t = ui.get_doc_text().to_string();
        let (c, a) = (ui.get_cursor().max(0) as usize, ui.get_anchor().max(0) as usize);
        let (lo, hi) = (c.min(a), c.max(a));
        let sel = t.get(lo..hi).unwrap_or("");
        let hit = if ui.get_match_case() { sel == needle } else { sel.eq_ignore_ascii_case(&needle) };
        if hit {
            let with = ui.get_replace_text().to_string();
            let nt = format!("{}{}{}", &t[..lo], with, &t[hi..]);
            ui.set_doc_text(nt.into());
            let end = (lo + with.len()) as i32;
            ui.invoke_select_range(end, end);
            mark_modified(&ui, app);
        }
        find(&ui, app, false);
    });
    on!(on_replace_all, |ui, app| {
        let needle = ui.get_find_text().to_string();
        let t = ui.get_doc_text().to_string();
        let n = doc::count(&t, &needle, ui.get_match_case());
        if n == 0 {
            snack(&ui, app, format!("Can't find \"{needle}\""));
            return;
        }
        let nt = doc::replace_all(&t, &needle, &ui.get_replace_text(), ui.get_match_case());
        ui.set_doc_text(nt.into());
        mark_modified(&ui, app);
        update_status(&ui);
        snack(&ui, app, format!("Replaced {n} occurrence{}", if n == 1 { "" } else { "s" }));
    });
    on!(on_goto_line, |ui, app, s: SharedString| {
        match s.trim().parse::<usize>() {
            Ok(n) if n >= 1 => {
                ui.set_dialog("".into());
                let off = doc::line_start(&ui.get_doc_text(), n) as i32;
                ui.invoke_select_range(off, off);
            }
            _ => snack(&ui, app, "Type a line number".into()),
        }
    });
    on!(on_dialog_result, |ui, app, r: SharedString| { dialog_result(&ui, app, r.as_str()); });
    on!(on_zoom_by, |ui, _app, d: i32| {
        let z = if d == 0 { 100 } else { (ui.get_zoom() + d * 10).clamp(30, 500) };
        ui.set_zoom(z);
    });
    on!(on_wrap_changed, |_ui, _app, _w: bool| {});

    // window close button / Alt+F4
    let w = ui.as_weak();
    let a = app.clone();
    ui.window().on_close_requested(move || {
        if let Some(ui) = w.upgrade() {
            continue_window_close(&ui, &a);
        }
        slint::CloseRequestResponse::KeepWindowShown
    });

    let _ = ui.get_tabs().row_count();
}
