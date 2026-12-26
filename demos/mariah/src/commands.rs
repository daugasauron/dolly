//! Every command once: its name, its letter after Control+K, its keys and its icon. The bar, the hints, the list of
//! commands and the key bindings are all made of this table.

use gpui::{Action, App, KeyBinding};
use gpui_component::IconName;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Command {
    New, Open, FindFile, Save, SaveAs, Rename, Delete, Close, Next, Previous, Undo, Redo, Cut, Copy, Paste, SelectAll, Find, Replace,
    Search, GoTo, Comment, Duplicate, LineUp, LineDown, Files, Wrap, Larger, Smaller, Language, Commands, Leader, Quit,
}

#[derive(Clone, PartialEq, Action)]
#[action(namespace = mariah, no_json)]
pub struct Do(pub Command);

pub struct Entry {
    pub command: Command,
    pub title: &'static str,
    /// After Control+K, or nothing.
    pub letter: &'static str,
    /// The first is the one shown.
    pub keys: &'static [&'static str],
    pub icon: Option<IconName>,
}

const fn entry(command: Command, title: &'static str, letter: &'static str, keys: &'static [&'static str], icon: Option<IconName>) -> Entry {
    Entry { command, title, letter, keys, icon }
}

pub const TABLE: &[Entry] = &[
    entry(Command::New, "New", "n", &["ctrl-n"], Some(IconName::Plus)),
    entry(Command::Open, "Open", "o", &["ctrl-o"], Some(IconName::FolderOpen)),
    entry(Command::FindFile, "Go to file", "p", &["ctrl-p"], Some(IconName::File)),
    entry(Command::Save, "Save", "s", &["ctrl-s"], Some(IconName::Check)),
    entry(Command::SaveAs, "Save as", "a", &["ctrl-shift-s"], None),
    entry(Command::Rename, "Rename the file", "m", &["f2"], None),
    entry(Command::Delete, "Delete the file", "", &[], None),
    entry(Command::Close, "Close tab", "w", &["ctrl-w"], Some(IconName::Close)),
    entry(Command::Next, "Next tab", "]", &["ctrl-tab", "ctrl-pagedown"], None),
    entry(Command::Previous, "Previous tab", "[", &["ctrl-shift-tab", "ctrl-pageup"], None),
    entry(Command::Undo, "Undo", "u", &["ctrl-z"], Some(IconName::Undo2)),
    entry(Command::Redo, "Redo", "y", &["ctrl-y", "ctrl-shift-z"], Some(IconName::Redo2)),
    entry(Command::Cut, "Cut", "x", &["ctrl-x"], None),
    entry(Command::Copy, "Copy", "c", &["ctrl-c"], Some(IconName::Copy)),
    entry(Command::Paste, "Paste", "v", &["ctrl-v"], None),
    entry(Command::SelectAll, "Select all", "e", &["ctrl-a"], None),
    entry(Command::Find, "Find", "f", &["ctrl-f"], Some(IconName::Search)),
    entry(Command::Replace, "Replace", "r", &["ctrl-h"], Some(IconName::Replace)),
    entry(Command::Search, "Search in files", "g", &["ctrl-shift-f"], None),
    entry(Command::GoTo, "Go to line", "l", &["ctrl-g"], None),
    entry(Command::Comment, "Comment lines", "/", &["ctrl-/"], None),
    entry(Command::Duplicate, "Duplicate lines", "d", &["ctrl-shift-d"], None),
    entry(Command::LineUp, "Move lines up", "k", &["alt-up"], None),
    entry(Command::LineDown, "Move lines down", "j", &["alt-down"], None),
    entry(Command::Files, "Files", "b", &["ctrl-b"], Some(IconName::PanelLeft)),
    entry(Command::Wrap, "Wrap long lines", "z", &["alt-z"], None),
    entry(Command::Larger, "Larger text", "=", &["ctrl-=", "ctrl-+"], None),
    entry(Command::Smaller, "Smaller text", "-", &["ctrl--"], None),
    entry(Command::Language, "Language", "t", &[], None),
    entry(Command::Commands, "All commands", "space", &["ctrl-shift-p", "f1"], Some(IconName::Ellipsis)),
    entry(Command::Leader, "Keys", "", &["ctrl-k"], None),
    entry(Command::Quit, "Quit", "q", &["ctrl-q"], None),
];

pub fn of(command: Command) -> &'static Entry {
    TABLE.iter().find(|entry| entry.command == command).expect("every command is in the table")
}

/// "ctrl-shift-s" as people read it: "Ctrl+Shift+S".
pub fn shown(keys: &str) -> String {
    let (keys, last) = if let Some(keys) = keys.strip_suffix("--") { (keys, "-") } else { keys.rsplit_once('-').unwrap_or(("", keys)) };
    let word = |word: &str| {
        let mut letters = word.chars();
        letters.next().map(|first| first.to_uppercase().chain(letters).collect::<String>()).unwrap_or_default()
    };
    keys.split('-').filter(|part| !part.is_empty()).chain([last]).map(word).collect::<Vec<_>>().join("+")
}

pub fn bind(cx: &mut App) {
    for entry in TABLE {
        // The text field's own keys do these, in whatever field has the keyboard.
        if matches!(entry.command, Command::Undo | Command::Redo | Command::Cut | Command::Copy | Command::Paste | Command::SelectAll) {
            continue;
        }
        cx.bind_keys(entry.keys.iter().map(|keys| KeyBinding::new(keys, Do(entry.command), Some("Mariah"))));
        // The field knows some of these keys itself; ours is asked first.
        cx.bind_keys(entry.keys.iter().map(|keys| KeyBinding::new(keys, Do(entry.command), Some("Mariah > Input"))));
    }
    cx.bind_keys([KeyBinding::new("ctrl-shift-z", gpui_component::input::Redo, Some("Input"))]);
}
