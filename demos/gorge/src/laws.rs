//! The numbers a world is made of. Every number in the functions its field is worked out with is taken out of the shader and told to the card beside it,
//! so that it can be another one in the next frame with nothing compiled; and each knows its place in the source, where the new one is written.
use std::collections::{BTreeMap, BTreeSet};
use std::ops::Range;

/// The most numbers a world tells the card, in vec4f.
pub const ROWS: usize = 1024;
/// Where they lie in the two buffers that carry them: behind the job of making a part of the world, and behind the frame.
pub const IN_JOB: u64 = 112;
pub const IN_FRAME: u64 = 544;

#[derive(Clone, Debug)]
pub struct Law { pub now: f32, pub first: f32, pub before: f32, /** It stands within a wave or a noise: how often, not how far. */ pub wave: bool, /** Where it stands in the source. */ pub at: Range<usize>, /** The function it is in, or the constant it is. */ pub of: String, /** The world calls it by a name. */ pub named: bool }
#[derive(Clone, Default)]
pub struct Laws { pub all: Vec<Law>, /** The world's source with a mark for each; and without them. */ marked: String, rest: String }
/// Who asks for a number, and so where it lies.
#[derive(Clone, Copy, PartialEq)]
pub enum Reader { Job, Frame, Feeler, Nobody }

#[derive(Clone, Copy, PartialEq, Debug)]
enum Kind { Name, Number, Sign }
fn tokens(text: &str) -> Vec<(Kind, Range<usize>)> {
    let (b, mut i, mut all) = (text.as_bytes(), 0, vec![]);
    let named = |c: u8| c.is_ascii_alphanumeric() || c == b'_';
    while i < b.len() {
        let from = i;
        if b[i..].starts_with(b"//") { while i < b.len() && b[i] != b'\n' { i += 1; } continue; }
        if b[i..].starts_with(b"/*") { while i < b.len() && !b[i..].starts_with(b"*/") { i += 1; } i += 2; continue; }
        if b[i].is_ascii_digit() || b[i] == b'.' && b.get(i + 1).is_some_and(u8::is_ascii_digit) {
            while i < b.len() && (named(b[i]) || b[i] == b'.' || (b[i] == b'-' || b[i] == b'+') && b[i - 1] == b'e' && !text[from..i].starts_with("0x")) { i += 1; }
            all.push((Kind::Number, from..i)); continue;
        }
        if named(b[i]) { while i < b.len() && named(b[i]) { i += 1; } all.push((Kind::Name, from..i)); continue; }
        i += 1;
        if !b[from].is_ascii_whitespace() { while !text.is_char_boundary(i) { i += 1; } all.push((Kind::Sign, from..i)); }
    }
    all
}
/// Numbers that are taken for no more than arithmetic, written so; 1.00 is one that can be pulled.
const PLAIN: [&str; 4] = ["0.0", "0.5", "1.0", "2.0"];
/// A number as one writes it: no more digits than one can tell apart.
pub fn written(v: f32) -> String {
    let digits = if v.abs() >= 100.0 { 1 } else if v.abs() >= 1.0 { 2 } else { (2.0 - v.abs().max(1e-5).log10().ceil()) as usize + 1 };
    let mut s = format!("{v:.digits$}"); while s.ends_with('0') && !s.ends_with(".0") { s.pop(); }
    if PLAIN.contains(&s.as_str()) { s.push('0'); } s
}

impl Laws {
    pub fn of(text: &str) -> Laws {
        let all = tokens(text); let word = |n: usize| all.get(n).map_or("", |t: &(Kind, Range<usize>)| &text[t.1.clone()]);
        // The functions, each with its body's tokens; and the constants that are one number.
        let (mut functions, mut constants, mut depth, mut n) = (BTreeMap::<&str, Range<usize>>::new(), BTreeMap::<&str, usize>::new(), 0i32, 0);
        while n < all.len() {
            match word(n) { "{" => depth += 1, "}" => depth -= 1, _ => () }
            if depth == 0 && word(n) == "fn" {
                let name = word(n + 1); let mut k = n; while k < all.len() && word(k) != "{" { k += 1; }
                let (from, mut deep) = (k, 0); while k < all.len() { match word(k) { "{" => deep += 1, "}" => deep -= 1, _ => () } k += 1; if deep == 0 { break; } }
                functions.insert(name, from..k); n = k; continue;
            }
            if depth == 0 && word(n) == "const" && word(n + 2) == "=" && word(n + 4) == ";" && all[n + 3].0 == Kind::Number && word(n + 3).contains('.') && word(n + 1) != "STEEP" { constants.insert(word(n + 1), n + 3); }
            n += 1;
        }
        // Those the field is worked out with.
        let inside = |mut k: usize| { let mut deep = 0; while k > 0 { k -= 1; match word(k) { ")" => deep += 1, "(" if deep > 0 => deep -= 1, "(" if ["sin", "cos", "noise", "noises", "fract", "floor", "round", "hash3"].contains(&word(k.max(1) - 1)) => return true, ";" | "{" if deep == 0 => return false, _ => () } } false };
        let (mut reached, mut open) = (BTreeSet::from(["field"]), vec!["field"]);
        while let Some(name) = open.pop() { for k in functions.get(name).cloned().unwrap_or(0..0) { let called = word(k); if functions.contains_key(called) && word(k + 1) == "(" && reached.insert(called) { open.push(called); } } }
        let mut laws = Laws::default(); let mut marks = BTreeMap::<usize, (usize, usize)>::new(); let mut whole = BTreeMap::<&str, usize>::new(); // by place: which token becomes which number; the constants among them
        let mut law = |token: usize, of: &str, named: bool| -> Option<usize> {
            let s = word(token); let now: f32 = s.trim_end_matches('f').parse().ok()?;
            if !s.contains('.') || s.contains('e') || PLAIN.contains(&s) || laws.all.len() >= ROWS * 4 { return None; }
            laws.all.push(Law { now, first: now, before: now, wave: inside(token), at: all[token].1.clone(), of: of.to_string(), named }); Some(laws.all.len() - 1)
        };
        // pow() of something below nothing is a number only while its exponent stands in the source.
        let exponent = |k: usize| word(k + 1) == ")" && word(k - 1) == "," && { let (mut k, mut deep) = (k, 1); while k > 0 && deep > 0 { k -= 1; match word(k) { ")" => deep += 1, "(" => deep -= 1, _ => () } } k > 0 && word(k - 1) == "pow" };
        for (name, body) in functions.iter().filter(|f| reached.contains(f.0)) { for k in body.clone() {
            if all[k].0 == Kind::Number && exponent(k) { continue; }
            if all[k].0 == Kind::Number { if let Some(l) = law(k, name, false) { marks.insert(all[k].1.start, (k, l)); } }
            else if let Some(c) = constants.get(word(k)).filter(|_| word(k - 1) != "." && word(k - 1) != "let") { if !whole.contains_key(word(k)) { if let Some(l) = law(*c, word(k), true) { whole.insert(word(k), l); } } }
        } }
        for body in functions.values() { for k in body.clone() { if let Some(l) = whole.get(word(k)) { if word(k - 1) != "." { marks.insert(all[k].1.start, (k, *l)); } } } }
        // A constant within a function that is worked out from one of them is no constant any more.
        let mut freed = BTreeSet::<usize>::new();
        for body in functions.values() {
            let mut names = BTreeSet::<&str>::new();
            for k in body.clone().filter(|k| word(*k) == "const") {
                let mut e = k + 3; let mut moves = false; while word(e) != ";" { moves |= marks.contains_key(&all[e].1.start) || names.contains(word(e)); e += 1; }
                if moves { freed.insert(all[k].1.start); names.insert(word(k + 1)); }
            }
        }
        let mut last = 0;
        for (kind, r) in &all {
            if let Some((_, l)) = marks.get(&r.start) { laws.marked += &text[last..r.start]; laws.marked += &format!("@{l}@"); last = r.end; }
            else if *kind == Kind::Name && freed.contains(&r.start) { laws.marked += &text[last..r.start]; laws.marked += "let"; last = r.end; }
        }
        laws.marked += &text[last..];
        let mut places: Vec<Range<usize>> = laws.all.iter().map(|l| l.at.clone()).collect(); places.sort_by_key(|r| r.start);
        let mut last = 0; for r in places { laws.rest += &text[last..r.start]; laws.rest += "@"; last = r.end; } laws.rest += &text[last..]; laws
    }
    /// The world's source for one who reads the numbers there.
    pub fn text(&self, reader: Reader) -> String {
        let (mut out, mut rest) = (String::with_capacity(self.marked.len() * 5 / 4), &self.marked[..]);
        while let Some(a) = rest.find('@') {
            let after = &rest[a + 1..]; let end = after.find('@'); let n = end.and_then(|e| after[..e].parse::<usize>().ok());
            let Some(n) = n else { out += &rest[..a + 1]; rest = after; continue; };
            out += &rest[..a]; out += &if reader == Reader::Nobody { format!("{:?}", self.all[n].now) } else { format!("held({n}u)") };
            rest = &after[end.unwrap() + 1..];
        }
        out += rest;
        // By a function's name, which no variable of a world hides. The feeler has one of its own.
        out + match reader { Reader::Job => "\nfn held(n: u32) -> f32 { return job.k[n >> 2u][n & 3u]; }\n", Reader::Frame => "\nfn held(n: u32) -> f32 { return frame.k[n >> 2u][n & 3u]; }\n", _ => "" }
    }
    /// What number N was before it was last changed for good: told by who holds it.
    pub fn was(&self, n: usize) -> f32 { self.all[n].before }
    /// Takes the numbers of another text of the same laws; false where more than numbers is different.
    pub fn take(&mut self, other: &Laws) -> bool {
        if self.rest != other.rest { return false; }
        for (l, o) in self.all.iter_mut().zip(&other.all) { l.now = o.now; } true
    }
    pub fn numbers(&self) -> Vec<f32> { let mut n: Vec<f32> = self.all.iter().map(|l| l.now).collect(); n.resize(ROWS * 4, 0.0); n }
    /// Number N's line as it is now between the two about it, no more than MOST letters of each round that number; where in its line the number is; and which line of the file it is.
    pub fn line(&self, text: &str, n: usize, most: usize) -> ([String; 3], [usize; 2], usize) {
        let row = text[..self.all[n].at.start].matches('\n').count(); let of = |row: usize| -> (String, [usize; 2]) {
            let Some(line) = text.split('\n').nth(row) else { return (String::new(), [0; 2]) }; let from = line.as_ptr() as usize - text.as_ptr() as usize;
            let mut in_it: Vec<(usize, &Law)> = self.all.iter().enumerate().filter(|(_, l)| l.at.start >= from && l.at.end <= from + line.len()).collect(); in_it.sort_by_key(|l| l.1.at.start);
            let plain = |s: &str| s.chars().map(|c| if c.is_ascii() { c } else { '?' }).collect::<String>(); // so that a letter is a byte
            let (mut out, mut last, mut at) = (String::new(), from, [0; 2]);
            for (i, l) in in_it { out += &plain(&text[last..l.at.start]); let a = out.len(); out += &if l.now == l.first && i != n { text[l.at.clone()].to_string() } else { written(l.now) }; if i == n { at = [a, out.len()]; } last = l.at.end; }
            (out + &plain(&text[last..from + line.len()]), at)
        };
        let (line, at) = of(row); let trimmed = line.len() - line.trim_start().len();
        let low = if line.len() <= most { 0 } else if line.len() - trimmed <= most { trimmed } else { at[0].saturating_sub((most - (at[1] - at[0]).min(most)) * 3 / 5).clamp(trimmed, (line.len() - most).max(trimmed)) };
        let part = |s: String| s[low.min(s.len())..(low + most).min(s.len())].to_string();
        ([part(if row > 0 { of(row - 1).0 } else { String::new() }), part(line), part(of(row + 1).0)], [at[0] - low, (at[1] - low).min(most)], row + 1)
    }
    /// What the source says about number N behind its line.
    pub fn says(&self, text: &str, n: usize) -> Option<String> { let l = &self.all[n]; let (_, words) = text[l.at.end..].lines().next()?.split_once("// ")?; l.named.then(|| words.trim().to_string()) }
    /// The source with the numbers as they are now.
    pub fn source(&self, text: &str) -> String {
        let mut order: Vec<&Law> = self.all.iter().filter(|l| l.now != l.first).collect(); order.sort_by_key(|l| l.at.start);
        let (mut out, mut last) = (String::new(), 0);
        for l in order { out += &text[last..l.at.start]; out += &written(l.now); last = l.at.end; }
        out + &text[last..]
    }
}

#[cfg(test)]
mod test {
    use super::*;
    #[test]
    fn numbers_come_out_and_go_back() {
        let text = "const WALL = 134.0; // 3.5 in words\n//@ sun 2.6\nfn a(p: vec3f) -> f32 { const SIDE = 2.4; return p.x * 0.3 - SIDE - WALL + 1e-5; }\nfn field(p: vec3f) -> f32 { return a(p) + pow(sin(p.x * (1.0 + p.y)), 3.0) + max(p.y, 1.0); }\nfn other() -> f32 { return 7.7 + WALL; }";
        let mut l = Laws::of(text);
        assert_eq!(l.all.iter().map(|l| l.now).collect::<Vec<_>>(), [2.4, 0.3, 134.0]);
        assert!(l.text(Reader::Job).contains("let SIDE = held(0u); return p.x * held(1u) - SIDE - held(2u) + 1e-5"));
        assert!(l.text(Reader::Frame).contains("7.7 + held(2u)") && l.text(Reader::Nobody).contains("//@ sun 2.6"));
        let (lines, at, row) = l.line(text, 1, 200); assert_eq!((lines[0].as_str(), lines[1].as_str(), at, row), ("//@ sun 2.6", "fn a(p: vec3f) -> f32 { const SIDE = 2.4; return p.x * 0.3 - SIDE - WALL + 1e-5; }", [55, 58], 3)); assert_eq!(l.line(text, 1, 20).0[1].len(), 20);
        assert_eq!((l.says(text, 2).as_deref(), l.says(text, 1)), (Some("3.5 in words"), None));
        assert_eq!([0.0, 0.5, 2.0, 134.04, 0.0123].map(written), ["0.00", "0.50", "2.00", "134.0", "0.0123"]);
        assert!(l.take(&Laws::of(&text.replace("0.3 -", "0.9 -"))) && l.all[1].now == 0.9 && !l.take(&Laws::of(&text.replace("7.7", "7.8"))));
        assert!(Laws::of("fn field(p: vec3f) -> f32 { return 1.75 + 0.55 * sin(p.z * 0.19) + 0.085; }").all.iter().map(|l| l.wave).eq([false, false, true, false]));
        l.all[1].now = 0.4567; assert_eq!(l.source(text), text.replace("0.3 -", "0.457 -"));
    }
    /// Every number of every world changed, written into its file and read again: the same laws, and the numbers as they were written.
    #[test]
    fn worlds_keep_what_is_written() {
        for (name, text) in crate::render::WORLDS {
            let mut l = Laws::of(text); assert!(l.all.len() > 50, "{name}: {}", l.all.len()); assert_eq!(l.source(text), text);
            for (n, law) in l.all.iter_mut().enumerate() { law.now = law.first * (1.1 + 0.37 * (n % 7) as f32); }
            let again = Laws::of(&l.source(text)); let mut other = Laws::of(text);
assert!(other.take(&again), "{name}: other laws once written");
            for (a, b) in l.all.iter().zip(&other.all) { assert!((a.now - b.now).abs() <= a.now.abs() * 0.05 + 1e-9, "{name}: {} in {} came back as {}", a.now, a.of, b.now); }
        }
    }
}
