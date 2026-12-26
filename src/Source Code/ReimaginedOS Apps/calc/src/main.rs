// ReimaginedOS Calculator. Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
// Expression entry with a live result, standard and scientific keypads,
// history, keyboard input and clipboard.
#![windows_subsystem = "windows"]

mod engine;

use std::cell::RefCell;
use std::rc::Rc;
use std::time::Duration;

use engine::{group, Calc, Outcome};
use ros_common::Settings;
use slint::{ComponentHandle, Model, ModelRc, SharedString, VecModel};

slint::include_modules!();

const APP: &str = "Calculator";
const MAX_HISTORY: usize = 100;

struct App {
    calc: Calc,
    /// raw (expression, result), newest first; the model shows them with digit grouping
    raw: Vec<(String, String)>,
    history: Rc<VecModel<HistItem>>,
    settings: Settings,
    snack_gen: u32,
}
type Shared = Rc<RefCell<App>>;

fn main() {
    let ui = CalcWindow::new().expect("window");
    ros_common::fit_to_screen(ui.window(), 380.0, 640.0); // default window size

    let settings = Settings::load(APP);
    let mut calc = Calc::new();
    calc.deg = settings.get_or("degrees", true);
    ui.set_scientific(settings.get_or("scientific", false));
    ui.set_history_open(settings.get_or("history", false));
    ui.set_version(env!("CARGO_PKG_VERSION").into());

    let raw = load_history();
    let history = Rc::new(VecModel::from(raw.iter().map(shown).collect::<Vec<_>>()));
    ui.set_history(ModelRc::from(history.clone()));
    let app: Shared = Rc::new(RefCell::new(App { calc, raw, history, settings, snack_gen: 0 }));
    refresh(&ui, &app);

    {
        let (w, app) = (ui.as_weak(), app.clone());
        ui.on_key(move |k| {
            let Some(ui) = w.upgrade() else { return };
            press(&ui, &app, k.as_str());
        });
    }
    {
        let (w, app) = (ui.as_weak(), app.clone());
        ui.on_typed(move |t| {
            let Some(ui) = w.upgrade() else { return false };
            let Some(k) = key_for_char(t.as_str()) else { return false };
            press(&ui, &app, k);
            true
        });
    }
    {
        let (w, app) = (ui.as_weak(), app.clone());
        ui.on_copy(move || {
            let Some(ui) = w.upgrade() else { return };
            let text = app.borrow().calc.copy_text();
            if text.is_empty() {
                return;
            }
            let ok = clipboard::set_text(ros_common::hwnd_of(ui.window()), &text);
            snack(&ui, &app, if ok { "Copied" } else { "Couldn't copy" });
        });
    }
    {
        let (w, app) = (ui.as_weak(), app.clone());
        ui.on_paste(move || {
            let Some(ui) = w.upgrade() else { return };
            match clipboard::get_text(ros_common::hwnd_of(ui.window())) {
                Some(t) if !t.trim().is_empty() => {
                    app.borrow_mut().calc.paste(&t);
                    refresh(&ui, &app);
                }
                _ => snack(&ui, &app, "Nothing to paste"),
            }
        });
    }
    {
        let (w, app) = (ui.as_weak(), app.clone());
        ui.on_pick_history(move |i| {
            let Some(ui) = w.upgrade() else { return };
            {
                let mut a = app.borrow_mut();
                let Some(expr) = a.raw.get(i as usize).map(|h| h.0.clone()) else { return };
                // back to that calculation: its expression, editable, with its result as the live preview
                a.calc.input("AC");
                a.calc.expr = expr;
            }
            refresh(&ui, &app);
        });
    }
    {
        let (w, app) = (ui.as_weak(), app.clone());
        ui.on_clear_history(move || {
            let Some(ui) = w.upgrade() else { return };
            let mut a = app.borrow_mut();
            a.raw.clear();
            a.history.set_vec(Vec::new());
            save_history(&a.raw);
            drop(a);
            snack(&ui, &app, "History cleared");
        });
    }
    {
        let (w, app) = (ui.as_weak(), app.clone());
        ui.on_settings_changed(move || {
            let Some(ui) = w.upgrade() else { return };
            save_settings(&ui, &app);
        });
    }

    ui.show().expect("show");
    ros_common::style_window(ui.window());
    slint::run_event_loop().expect("event loop");
    save_settings(&ui, &app);
}

fn press(ui: &CalcWindow, app: &Shared, key: &str) {
    let out = app.borrow_mut().calc.input(key);
    if let Outcome::Result(expr, result) = out {
        let mut a = app.borrow_mut();
        let h = (expr, result);
        a.history.insert(0, shown(&h));
        a.raw.insert(0, h);
        a.raw.truncate(MAX_HISTORY);
        while a.history.row_count() > MAX_HISTORY {
            a.history.remove(a.history.row_count() - 1);
        }
        save_history(&a.raw);
    }
    if key == "deg" {
        save_settings(ui, app);
    }
    refresh(ui, app);
}

fn refresh(ui: &CalcWindow, app: &Shared) {
    let a = app.borrow();
    let c = &a.calc;
    let shown = group(&c.expr);
    ui.set_expr_len(shown.chars().count() as i32);
    ui.set_expr_text(shown.into());
    ui.set_preview(group(&c.preview()).into());
    ui.set_prev_text(if c.done && !c.prev.is_empty() { format!("{} =", group(&c.prev)).into() } else { SharedString::new() });
    ui.set_error_text(c.error.map(|e| e.message()).unwrap_or("").into());
    ui.set_deg(c.deg);
    ui.set_inv(c.inv);
}

/// Keyboard characters -> keypad keys (Windows Calculator letters for the scientific functions).
fn key_for_char(t: &str) -> Option<&'static str> {
    let mut cs = t.chars();
    let c = cs.next()?;
    if cs.next().is_some() {
        return None;
    }
    Some(match c {
        '0' => "0",
        '1' => "1",
        '2' => "2",
        '3' => "3",
        '4' => "4",
        '5' => "5",
        '6' => "6",
        '7' => "7",
        '8' => "8",
        '9' => "9",
        '.' | ',' => ".",
        '+' => "+",
        '-' | '−' => "−",
        '*' | 'x' | 'X' | '×' => "×",
        '/' | '÷' => "÷",
        '^' => "^",
        '%' => "%",
        '!' => "!",
        '(' => "(",
        ')' => ")",
        'p' | 'P' | 'π' => "π",
        'e' | 'E' => "e",
        's' | 'S' => "sin",
        'o' | 'O' => "cos",
        't' | 'T' => "tan",
        'n' | 'N' => "ln",
        'l' | 'L' => "log",
        'r' | 'R' | '@' | '√' => "√",
        'q' | 'Q' | '²' => "²",
        'i' | 'I' => "inv",
        'd' | 'D' => "deg",
        _ => return None,
    })
}

fn snack(ui: &CalcWindow, app: &Shared, msg: &str) {
    let gen = {
        let mut a = app.borrow_mut();
        a.snack_gen += 1;
        a.snack_gen
    };
    ui.set_snackbar(msg.into());
    let (w, app) = (ui.as_weak(), app.clone());
    slint::Timer::single_shot(Duration::from_secs(2), move || {
        if app.borrow().snack_gen == gen {
            if let Some(ui) = w.upgrade() {
                ui.set_snackbar(SharedString::new());
            }
        }
    });
}

fn save_settings(ui: &CalcWindow, app: &Shared) {
    let mut a = app.borrow_mut();
    let deg = a.calc.deg;
    a.settings.set("degrees", deg);
    a.settings.set("scientific", ui.get_scientific());
    a.settings.set("history", ui.get_history_open());
    a.settings.save();
}

fn shown(h: &(String, String)) -> HistItem {
    HistItem { expr: group(&h.0).into(), result: group(&h.1).into() }
}

// history.txt: one "expression<TAB>result" per line, newest first
fn load_history() -> Vec<(String, String)> {
    let p = ros_common::data_dir(APP).join("history.txt");
    std::fs::read_to_string(p)
        .unwrap_or_default()
        .lines()
        .filter_map(|l| l.split_once('\t'))
        .take(MAX_HISTORY)
        .map(|(e, r)| (e.to_string(), r.to_string()))
        .collect()
}
fn save_history(h: &[(String, String)]) {
    let s: String = h.iter().map(|(e, r)| format!("{e}\t{r}\r\n")).collect();
    let _ = std::fs::write(ros_common::data_dir(APP).join("history.txt"), s);
}
mod clipboard {
    use windows::Win32::Foundation::{HANDLE, HGLOBAL, HWND};
    use windows::Win32::System::DataExchange::{CloseClipboard, EmptyClipboard, GetClipboardData, OpenClipboard, SetClipboardData};
    use windows::Win32::System::Memory::{GlobalAlloc, GlobalLock, GlobalUnlock, GMEM_MOVEABLE};
    use windows::Win32::System::Ole::CF_UNICODETEXT;

    pub fn set_text(owner: Option<HWND>, text: &str) -> bool {
        let w: Vec<u16> = text.encode_utf16().chain(Some(0)).collect();
        unsafe {
            let Ok(mem) = GlobalAlloc(GMEM_MOVEABLE, w.len() * 2) else { return false };
            let p = GlobalLock(mem) as *mut u16;
            if p.is_null() {
                return false;
            }
            std::ptr::copy_nonoverlapping(w.as_ptr(), p, w.len());
            let _ = GlobalUnlock(mem);
            if OpenClipboard(owner).is_err() {
                return false;
            }
            let _ = EmptyClipboard();
            let ok = SetClipboardData(CF_UNICODETEXT.0 as u32, Some(HANDLE(mem.0))).is_ok();
            let _ = CloseClipboard();
            ok
        }
    }

    pub fn get_text(owner: Option<HWND>) -> Option<String> {
        unsafe {
            OpenClipboard(owner).ok()?;
            let mut out = None;
            if let Ok(h) = GetClipboardData(CF_UNICODETEXT.0 as u32) {
                let g = HGLOBAL(h.0);
                let p = GlobalLock(g) as *const u16;
                if !p.is_null() {
                    let mut n = 0;
                    while *p.add(n) != 0 && n < 4096 {
                        n += 1;
                    }
                    out = Some(String::from_utf16_lossy(std::slice::from_raw_parts(p, n)));
                    let _ = GlobalUnlock(g);
                }
            }
            let _ = CloseClipboard();
            out
        }
    }
}
