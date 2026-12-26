// ReimaginedOS Calculator - expression engine. Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
//! The expression is kept as the text the user sees (− × ÷ π √ and function names, no digit grouping) and parsed
//! again on every change, so the live result, editing and history all work on one string.

use std::f64::consts::{E, PI};

pub const MINUS: char = '−';
const MAX_LEN: usize = 240;

#[derive(Debug, Clone, Copy, PartialEq)]
pub enum CalcError {
    Syntax,
    DivZero,
    Domain,
    Overflow,
}

impl CalcError {
    pub fn message(self) -> &'static str {
        match self {
            CalcError::Syntax => "Incomplete expression",
            CalcError::DivZero => "Can't divide by zero",
            CalcError::Domain => "Invalid input",
            CalcError::Overflow => "Result is too large",
        }
    }
}

type R<T> = Result<T, CalcError>;

/// Multi-character tokens: backspace removes them whole, the parser reads them as functions.
const FUNCS: &[&str] = &["sin⁻¹(", "cos⁻¹(", "tan⁻¹(", "sin(", "cos(", "tan(", "ln(", "log(", "√("];
const NAMES: &[&str] = &["sin⁻¹", "cos⁻¹", "tan⁻¹", "sin", "cos", "tan", "ln", "log"];

// ---------------------------------------------------------------------------------------------------------------
// parser: expr = term (± term)* ; term = unary ((×|÷|implicit) unary)* ; unary = ± unary | power ;
// power = postfix (^ unary)? (right-assoc) ; postfix = primary (! | % | ²)* ; primary = number | π | e | (expr) | f(expr)
// A missing ")" at the end is closed automatically. "a ± b%" means a ± a·b/100 (as on a desk calculator).

struct Parser {
    s: Vec<char>,
    i: usize,
    deg: bool,
}

impl Parser {
    fn peek(&self) -> Option<char> {
        self.s.get(self.i).copied()
    }
    fn starts(&self, w: &str) -> bool {
        let mut j = self.i;
        for c in w.chars() {
            if self.s.get(j) != Some(&c) {
                return false;
            }
            j += 1;
        }
        true
    }
    fn starts_operand(c: char) -> bool {
        c.is_ascii_digit() || matches!(c, '.' | '(' | 'π' | 'e' | '√' | 's' | 'c' | 't' | 'l')
    }

    fn expr(&mut self) -> R<f64> {
        let (mut v, _) = self.term()?;
        while let Some(c) = self.peek() {
            let plus = match c {
                '+' => true,
                MINUS | '-' => false,
                _ => break,
            };
            self.i += 1;
            let (r, pct) = self.term()?;
            let r = if pct { v * r } else { r };
            v = if plus { v + r } else { v - r };
        }
        Ok(v)
    }

    /// (value, the term is a bare percentage)
    fn term(&mut self) -> R<(f64, bool)> {
        let (mut v, mut pct) = self.unary()?;
        while let Some(c) = self.peek() {
            match c {
                '×' | '*' => {
                    self.i += 1;
                    v *= self.unary()?.0;
                }
                '÷' | '/' => {
                    self.i += 1;
                    let r = self.unary()?.0;
                    if r == 0.0 {
                        return Err(CalcError::DivZero);
                    }
                    v /= r;
                }
                c if Self::starts_operand(c) => v *= self.unary()?.0, // 2π, 3(4+1), (1)(2)
                _ => break,
            }
            pct = false;
        }
        Ok((v, pct))
    }

    fn unary(&mut self) -> R<(f64, bool)> {
        match self.peek() {
            Some(MINUS) | Some('-') => {
                self.i += 1;
                let (v, p) = self.unary()?;
                Ok((-v, p))
            }
            Some('+') => {
                self.i += 1;
                self.unary()
            }
            _ => self.power(),
        }
    }

    fn power(&mut self) -> R<(f64, bool)> {
        let (b, p) = self.postfix()?;
        if self.peek() == Some('^') {
            self.i += 1;
            let (e, _) = self.unary()?;
            if b == 0.0 && e < 0.0 {
                return Err(CalcError::DivZero);
            }
            let r = b.powf(e);
            if r.is_nan() {
                return Err(CalcError::Domain);
            }
            return Ok((r, false));
        }
        Ok((b, p))
    }

    fn postfix(&mut self) -> R<(f64, bool)> {
        let mut v = self.primary()?;
        let mut pct = false;
        loop {
            match self.peek() {
                Some('!') => {
                    v = factorial(v)?;
                    pct = false;
                }
                Some('%') => {
                    v /= 100.0;
                    pct = true;
                }
                Some('²') => {
                    v *= v;
                    pct = false;
                }
                _ => break,
            }
            self.i += 1;
        }
        Ok((v, pct))
    }

    /// "(expr)" with the closing parenthesis optional at the very end
    fn group(&mut self) -> R<f64> {
        self.i += 1; // (
        let v = self.expr()?;
        match self.peek() {
            Some(')') => {
                self.i += 1;
                Ok(v)
            }
            None => Ok(v),
            _ => Err(CalcError::Syntax),
        }
    }

    fn argument(&mut self) -> R<f64> {
        if self.peek() == Some('(') { self.group() } else { Ok(self.unary()?.0) }
    }

    fn primary(&mut self) -> R<f64> {
        let Some(c) = self.peek() else { return Err(CalcError::Syntax) };
        match c {
            '0'..='9' | '.' => self.number(),
            'π' => {
                self.i += 1;
                Ok(PI)
            }
            'e' => {
                self.i += 1;
                Ok(E)
            }
            '(' => self.group(),
            '√' => {
                self.i += 1;
                let x = self.argument()?;
                if x < 0.0 { Err(CalcError::Domain) } else { Ok(x.sqrt()) }
            }
            _ => {
                for name in NAMES {
                    if self.starts(name) {
                        self.i += name.chars().count();
                        let x = self.argument()?;
                        return self.apply(name, x);
                    }
                }
                Err(CalcError::Syntax)
            }
        }
    }

    fn number(&mut self) -> R<f64> {
        let mut t = String::new();
        let mut dot = false;
        while let Some(c) = self.peek() {
            if c.is_ascii_digit() {
                t.push(c);
            } else if c == '.' && !dot {
                dot = true;
                t.push(c);
            } else {
                break;
            }
            self.i += 1;
        }
        // exponent written by results: 1.5E20, 2E−7
        if self.peek() == Some('E') {
            let save = self.i;
            self.i += 1;
            let mut e = String::from("e");
            if let Some(s @ (MINUS | '-' | '+')) = self.peek() {
                e.push(if s == '+' { '+' } else { '-' });
                self.i += 1;
            }
            let digits = self.i;
            while matches!(self.peek(), Some('0'..='9')) {
                e.push(self.s[self.i]);
                self.i += 1;
            }
            if self.i == digits {
                self.i = save; // "E" without digits: not part of the number
                return Err(CalcError::Syntax);
            }
            t.push_str(&e);
        }
        if t == "." {
            return Err(CalcError::Syntax);
        }
        t.parse::<f64>().map_err(|_| CalcError::Syntax)
    }

    fn apply(&self, name: &str, x: f64) -> R<f64> {
        let to_rad = |x: f64| if self.deg { x.to_radians() } else { x };
        let from_rad = |x: f64| if self.deg { x.to_degrees() } else { x };
        let r = match name {
            "sin" | "cos" | "tan" => {
                // degrees: exact values at multiples of 90 (sin 180 = 0, not 1.2e-16; tan 90 is undefined)
                if self.deg && (x % 90.0) == 0.0 {
                    let q = ((x / 90.0).rem_euclid(4.0)) as i32;
                    let (s, c) = [(0.0, 1.0), (1.0, 0.0), (0.0, -1.0), (-1.0, 0.0)][q as usize];
                    match name {
                        "sin" => s,
                        "cos" => c,
                        _ => {
                            if c == 0.0 {
                                return Err(CalcError::Domain);
                            }
                            s / c
                        }
                    }
                } else {
                    let a = to_rad(x);
                    let r = match name {
                        "sin" => a.sin(),
                        "cos" => a.cos(),
                        _ => a.tan(),
                    };
                    if r.abs() < 1e-15 { 0.0 } else { r }
                }
            }
            "sin⁻¹" | "cos⁻¹" => {
                if !(-1.0..=1.0).contains(&x) {
                    return Err(CalcError::Domain);
                }
                from_rad(if name == "sin⁻¹" { x.asin() } else { x.acos() })
            }
            "tan⁻¹" => from_rad(x.atan()),
            "ln" | "log" => {
                if x <= 0.0 {
                    return Err(CalcError::Domain);
                }
                if name == "ln" { x.ln() } else { x.log10() }
            }
            _ => return Err(CalcError::Syntax),
        };
        Ok(r)
    }
}

fn factorial(v: f64) -> R<f64> {
    if v < 0.0 || v.fract() != 0.0 {
        return Err(CalcError::Domain);
    }
    if v > 170.0 {
        return Err(CalcError::Overflow);
    }
    Ok((1..=v as u64).fold(1.0, |a, k| a * k as f64))
}

pub fn evaluate(expr: &str, deg: bool) -> R<f64> {
    let mut p = Parser { s: expr.chars().collect(), i: 0, deg };
    let v = p.expr()?;
    if p.i != p.s.len() {
        return Err(CalcError::Syntax);
    }
    if v.is_nan() {
        return Err(CalcError::Domain);
    }
    if !v.is_finite() {
        return Err(CalcError::Overflow);
    }
    Ok(v)
}

// ---------------------------------------------------------------------------------------------------------------
// formatting

/// 15 significant digits (hides binary noise: 0.1 + 0.2 = 0.3), scientific notation outside 1e-10 .. 1e16.
pub fn format_num(v: f64) -> String {
    if v == 0.0 {
        return "0".into();
    }
    let a = v.abs();
    let s = if !(1e-10..1e16).contains(&a) {
        let s = format!("{:.12e}", a);
        let (m, e) = s.split_once('e').unwrap_or((&s, "0"));
        let m = if m.contains('.') { m.trim_end_matches('0').trim_end_matches('.') } else { m };
        format!("{m}E{}", e.replace('-', "−"))
    } else {
        let mag = a.log10().floor() as i32;
        let dec = (14 - mag).clamp(0, 16) as usize;
        let s = format!("{:.*}", dec, a);
        if s.contains('.') { s.trim_end_matches('0').trim_end_matches('.').to_string() } else { s }
    };
    if v < 0.0 { format!("{MINUS}{s}") } else { s }
}

/// Digit grouping for display only (1234567.891 -> 1,234,567.891); fractions and exponents stay as they are.
pub fn group(expr: &str) -> String {
    let c: Vec<char> = expr.chars().collect();
    let mut out = String::with_capacity(expr.len() + 8);
    let mut i = 0;
    let mut frac = false;
    let mut exp = false;
    while i < c.len() {
        if c[i].is_ascii_digit() {
            let start = i;
            while i < c.len() && c[i].is_ascii_digit() {
                i += 1;
            }
            let run = &c[start..i];
            if frac || exp {
                out.extend(run);
            } else {
                for (k, d) in run.iter().enumerate() {
                    if k > 0 && (run.len() - k) % 3 == 0 {
                        out.push(',');
                    }
                    out.push(*d);
                }
            }
            continue;
        }
        match c[i] {
            '.' => frac = true,
            'E' => exp = true,
            MINUS if i > 0 && c[i - 1] == 'E' => {}
            _ => {
                frac = false;
                exp = false;
            }
        }
        out.push(c[i]);
        i += 1;
    }
    out
}

// ---------------------------------------------------------------------------------------------------------------
// editing

pub struct Calc {
    pub expr: String,
    /// the expression that produced the result now shown ("12×3"), after "="
    pub prev: String,
    pub done: bool,
    pub error: Option<CalcError>,
    pub deg: bool,
    pub inv: bool,
}

pub enum Outcome {
    None,
    /// "=" produced a result: (expression, result) for the history
    Result(String, String),
}

fn is_operand_end(c: char) -> bool {
    c.is_ascii_digit() || matches!(c, '.' | ')' | 'π' | 'e' | '%' | '!' | '²')
}
fn is_binary(c: char) -> bool {
    matches!(c, '+' | MINUS | '×' | '÷' | '^')
}

impl Calc {
    pub fn new() -> Self {
        Calc { expr: String::new(), prev: String::new(), done: false, error: None, deg: true, inv: false }
    }

    fn last(&self) -> Option<char> {
        self.expr.chars().last()
    }
    fn open_parens(&self) -> i32 {
        self.expr.chars().fold(0, |n, c| match c {
            '(' => n + 1,
            ')' => n - 1,
            _ => n,
        })
    }
    /// characters of the number being typed (after the last non-number character)
    fn current_number(&self) -> &str {
        let cut = self.expr.char_indices().rev().find(|(_, c)| !(c.is_ascii_digit() || *c == '.')).map(|(i, c)| i + c.len_utf8()).unwrap_or(0);
        &self.expr[cut..]
    }

    /// Live result while typing: only when the expression has an operation in it and is complete.
    pub fn preview(&self) -> String {
        if self.done || self.expr.is_empty() || self.error.is_some() {
            return String::new();
        }
        // a plain number ("42", "−7", "1.5E−7") has nothing to show
        let body = self.expr.trim_start_matches(MINUS);
        let mut p = Parser { s: body.chars().collect(), i: 0, deg: self.deg };
        if p.number().is_ok() && p.i == p.s.len() {
            return String::new();
        }
        match evaluate(&self.expr, self.deg) {
            Ok(v) => format_num(v),
            Err(_) => String::new(),
        }
    }

    fn start_fresh_if_done(&mut self, continues: bool) {
        if self.done {
            if !continues {
                self.expr.clear();
            }
            self.prev.clear();
            self.done = false;
        }
        self.error = None;
    }

    pub fn input(&mut self, key: &str) -> Outcome {
        match key {
            "AC" => {
                self.expr.clear();
                self.prev.clear();
                self.done = false;
                self.error = None;
            }
            "back" => {
                self.error = None;
                if self.done {
                    self.done = false;
                    self.prev.clear();
                }
                if let Some(f) = FUNCS.iter().find(|f| self.expr.ends_with(*f)) {
                    let n = self.expr.len() - f.len();
                    self.expr.truncate(n);
                } else {
                    self.expr.pop();
                }
            }
            "inv" => self.inv = !self.inv,
            "deg" => self.deg = !self.deg,
            "=" => return self.equals(),
            _ if self.expr.chars().count() >= MAX_LEN => {}
            "." => {
                self.start_fresh_if_done(false);
                if !self.current_number().contains('.') {
                    if self.current_number().is_empty() {
                        self.expr.push('0');
                    }
                    self.expr.push('.');
                }
            }
            d if d.len() == 1 && d.as_bytes()[0].is_ascii_digit() => {
                self.start_fresh_if_done(false);
                if self.current_number() == "0" {
                    self.expr.pop(); // no leading zeros: "07" -> "7"
                }
                self.expr.push_str(d);
            }
            "+" | "−" | "×" | "÷" | "^" => {
                let op = key.chars().next().unwrap();
                self.start_fresh_if_done(true);
                match self.last() {
                    None => {
                        if op == MINUS {
                            self.expr.push(op);
                        }
                    }
                    Some('(') => {
                        if op == MINUS {
                            self.expr.push(op);
                        }
                    }
                    Some(l) if is_binary(l) => {
                        if op == MINUS && matches!(l, '×' | '÷' | '^') {
                            self.expr.push(op); // 3 × −2
                        } else {
                            // replace the operator (and a unary minus after it)
                            self.expr.pop();
                            if self.last().is_some_and(is_binary) {
                                self.expr.pop();
                            }
                            if self.expr.is_empty() || self.last() == Some('(') {
                                if op == MINUS {
                                    self.expr.push(op);
                                }
                            } else {
                                self.expr.push(op);
                            }
                        }
                    }
                    Some(_) => self.expr.push(op),
                }
            }
            "%" | "!" | "²" => {
                self.start_fresh_if_done(true);
                if self.last().is_some_and(is_operand_end) && self.last() != Some('.') {
                    self.expr.push_str(key);
                }
            }
            "(" => {
                self.start_fresh_if_done(false);
                self.expr.push('(');
            }
            ")" => {
                self.start_fresh_if_done(true);
                if self.open_parens() > 0 && self.last().is_some_and(is_operand_end) {
                    self.expr.push(')');
                }
            }
            "()" => {
                let close = !self.done && self.open_parens() > 0 && self.last().is_some_and(is_operand_end);
                self.input(if close { ")" } else { "(" });
            }
            "π" | "e" => {
                self.start_fresh_if_done(false);
                self.expr.push_str(key);
            }
            "√" => {
                self.start_fresh_if_done(false);
                self.expr.push_str("√(");
            }
            "sin" | "cos" | "tan" | "ln" | "log" => {
                self.start_fresh_if_done(false);
                let f = match (key, self.inv) {
                    ("sin", true) => "sin⁻¹(",
                    ("cos", true) => "cos⁻¹(",
                    ("tan", true) => "tan⁻¹(",
                    ("ln", true) => "e^(",
                    ("log", true) => "10^(",
                    ("sin", _) => "sin(",
                    ("cos", _) => "cos(",
                    ("tan", _) => "tan(",
                    ("ln", _) => "ln(",
                    _ => "log(",
                };
                self.expr.push_str(f);
            }
            _ => {}
        }
        Outcome::None
    }

    fn equals(&mut self) -> Outcome {
        if self.expr.is_empty() || self.done {
            return Outcome::None;
        }
        // close what is open, so "(2+3" is stored as "(2+3)"
        let mut e = self.expr.clone();
        while e.ends_with('(') {
            e.pop();
        }
        for _ in 0..self.open_parens().max(0) {
            e.push(')');
        }
        match evaluate(&e, self.deg) {
            Ok(v) => {
                let r = format_num(v);
                self.prev = e.clone();
                self.expr = r.clone();
                self.done = true;
                self.error = None;
                Outcome::Result(e, r)
            }
            Err(err) => {
                self.error = Some(err);
                Outcome::None
            }
        }
    }

    /// Text from the clipboard: typed in as if keyed (ASCII operators and words mapped to the display symbols).
    pub fn paste(&mut self, text: &str) {
        let mut t = text.trim().to_lowercase().replace([' ', '\t', '\r', '\n', ','], "");
        for (a, b) in [("asin", "sin⁻¹"), ("acos", "cos⁻¹"), ("atan", "tan⁻¹"), ("sqrt", "√"), ("pi", "π")] {
            t = t.replace(a, b);
        }
        let mut out = String::new();
        let cs: Vec<char> = t.chars().collect();
        let mut i = 0;
        while i < cs.len() {
            let c = cs[i];
            let m = match c {
                '-' | '–' => Some(MINUS),
                '*' | 'x' | '·' => Some('×'),
                '/' | ':' => Some('÷'),
                '0'..='9' | '.' | '+' | '^' | '(' | ')' | '%' | '!' | '²' | 'π' | '√' | MINUS | '×' | '÷' | '⁻' | '¹' => Some(c),
                'e' => {
                    // 1.5e20 (exponent) vs e (constant)
                    let prev_digit = i > 0 && (cs[i - 1].is_ascii_digit() || cs[i - 1] == '.');
                    let next_num = cs.get(i + 1).is_some_and(|n| n.is_ascii_digit() || ((*n == '-' || *n == '+') && cs.get(i + 2).is_some_and(|d| d.is_ascii_digit())));
                    Some(if prev_digit && next_num { 'E' } else { 'e' })
                }
                's' | 'i' | 'n' | 'c' | 'o' | 't' | 'a' | 'l' | 'g' => Some(c),
                _ => None,
            };
            if let Some(m) = m {
                out.push(m);
            }
            i += 1;
        }
        if out.is_empty() {
            return;
        }
        if self.done || self.error.is_some() {
            self.expr.clear();
            self.prev.clear();
            self.done = false;
            self.error = None;
        }
        self.expr.push_str(&out);
        let n: String = self.expr.chars().take(MAX_LEN).collect();
        self.expr = n;
    }

    /// What Ctrl+C copies: the result (or the live result), with an ASCII minus for other apps.
    pub fn copy_text(&self) -> String {
        let p = self.preview();
        let s = if !p.is_empty() { p } else { self.expr.clone() };
        s.replace(MINUS, "-")
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn ev(s: &str) -> String {
        match evaluate(s, true) {
            Ok(v) => format_num(v),
            Err(e) => format!("{e:?}"),
        }
    }
    fn keys(c: &mut Calc, ks: &[&str]) {
        for k in ks {
            c.input(k);
        }
    }

    #[test]
    fn arithmetic() {
        assert_eq!(ev("0.1+0.2"), "0.3");
        assert_eq!(ev("2+3×4"), "14");
        assert_eq!(ev("(2+3)×4"), "20");
        assert_eq!(ev("2^3^2"), "512");
        assert_eq!(ev("−2^2"), "−4");
        assert_eq!(ev("2^−1"), "0.5");
        assert_eq!(ev("1÷3"), "0.333333333333333");
        assert_eq!(ev("1÷0"), "DivZero");
        assert_eq!(ev("2π"), ev("π×2"));
        assert_eq!(ev("3(4+1)"), "15");
        assert_eq!(ev("(2+3"), "5");
        assert_eq!(ev("5+"), "Syntax");
        assert_eq!(ev("5!"), "120");
        assert_eq!(ev("3²"), "9");
        assert_eq!(ev("1.5E3+1"), "1501");
        assert_eq!(ev("2E−3"), "0.002");
    }

    #[test]
    fn percent() {
        assert_eq!(ev("50+10%"), "55");
        assert_eq!(ev("50−10%"), "45");
        assert_eq!(ev("50×10%"), "5");
        assert_eq!(ev("10%"), "0.1");
    }

    #[test]
    fn functions() {
        assert_eq!(ev("sin(30)"), "0.5");
        assert_eq!(ev("sin(180)"), "0");
        assert_eq!(ev("cos(90)"), "0");
        assert_eq!(ev("tan(90)"), "Domain");
        assert_eq!(ev("tan(45)"), "1");
        assert_eq!(ev("sin⁻¹(1)"), "90");
        assert_eq!(ev("√(16)"), "4");
        assert_eq!(ev("√16+9"), "13");
        assert_eq!(ev("√(−1)"), "Domain");
        assert_eq!(ev("log(1000)"), "3");
        assert_eq!(ev("ln(e)"), "1");
        assert_eq!(ev("10^(2)"), "100");
        assert_eq!(ev("e^(0)"), "1");
        assert_eq!(format_num(evaluate("sin(π)", false).unwrap()), "0");
    }

    #[test]
    fn formatting() {
        assert_eq!(format_num(1e20), "1E20");
        assert_eq!(format_num(-2.5e-12), "−2.5E−12");
        assert_eq!(format_num(1234567.0), "1234567");
        assert_eq!(group("1234567.891234+1000×2E1234"), "1,234,567.891234+1,000×2E1234");
        assert_eq!(group("−1234"), "−1,234");
    }

    #[test]
    fn editing() {
        let mut c = Calc::new();
        keys(&mut c, &["0", "7", "+", "×", "2"]);
        assert_eq!(c.expr, "7×2");
        assert_eq!(c.preview(), "14");
        keys(&mut c, &["×", "−", "3"]);
        assert_eq!(c.expr, "7×2×−3");
        keys(&mut c, &["="]);
        assert_eq!(c.expr, "−42");
        assert!(c.done);
        keys(&mut c, &["+", "2"]); // continues from the result
        assert_eq!(c.expr, "−42+2");
        keys(&mut c, &["="]);
        keys(&mut c, &["5"]); // a digit after "=" starts over
        assert_eq!(c.expr, "5");
        keys(&mut c, &[".", ".", "5", "AC", "sin", "3", "0", "back", "back", "back"]);
        assert_eq!(c.expr, "");
        keys(&mut c, &["()", "2", "+", "3", "()", "()", "4"]);
        assert_eq!(c.expr, "(2+3)(4");
        keys(&mut c, &["="]);
        assert_eq!(c.expr, "20");
        assert_eq!(c.prev, "(2+3)(4)");
        c.input("AC");
        keys(&mut c, &["1", "÷", "0", "="]);
        assert_eq!(c.error, Some(CalcError::DivZero));
        assert_eq!(c.expr, "1÷0");
    }

    #[test]
    fn paste() {
        let mut c = Calc::new();
        c.paste("2 * (3 - 1) / 4");
        assert_eq!(c.expr, "2×(3−1)÷4");
        assert_eq!(c.preview(), "1");
        c.input("AC");
        c.paste("1.5e3 + sqrt(16) + pi");
        assert_eq!(c.expr, "1.5E3+√(16)+π");
        c.input("AC");
        c.paste("1,234,567");
        assert_eq!(c.expr, "1234567");
    }
}
