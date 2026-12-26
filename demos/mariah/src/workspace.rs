//! The window: a bar of buttons, the folder's files, a tab for each open file, the text, and a line of facts.

use crate::commands::{self, Command, Do};
use crate::document::{self, Document};
use crate::files::{self, Files};
use crate::languages;
use crate::look;
use crate::picker::{self, Act, Kind, Picker};
use gpui::prelude::*;
use gpui::*;
use gpui_component::input::{Copy, Cut, Enter, Escape, Input, InputEvent, InputState, MoveDown, MoveUp, Paste, Redo, SelectAll, Undo};
use gpui_component::tooltip::Tooltip;
use gpui_component::{Icon, IconName, RopeExt as _, Sizable as _};
use std::path::PathBuf;
use std::time::Duration;

/// A window narrower than this is a phone's: larger targets, small words under the icons, the files over the text.
const NARROW: Pixels = px(680.0);

#[derive(Clone, PartialEq)]
enum Question {
    /// Close this tab and lose its changes?
    Close(EntityId),
    /// Leave with these changes?
    Quit,
    /// The file was written by another program since it was read here.
    Overwrite,
    /// Write over a file that is not this tab's?
    Replace(PathBuf),
    Delete(PathBuf),
}

pub struct Workspace {
    root: PathBuf,
    documents: Vec<Document>,
    at: usize,
    files: Files,
    files_shown: bool,
    files_at: Option<usize>,
    files_focus: FocusHandle,
    files_scroll: UniformListScrollHandle,
    files_width: Pixels,
    tabs_scroll: ScrollHandle,
    picker: Option<Picker>,
    question: Option<Question>,
    leader: bool,
    keys_focus: FocusHandle,
    said: Option<(String, bool)>,
    said_until: Option<Task<()>>,
    size: f32,
    wrap: bool,
    narrow: bool,
    _fit: Subscription,
    watch: Vec<(EntityId, Subscription)>,
    search: Option<Task<()>>,
    _poll: Task<()>,
}

impl Workspace {
    pub fn new(root: PathBuf, window: &mut Window, cx: &mut Context<Self>) -> Self {
        let poll = cx.spawn_in(window, async move |this, cx| {
            loop {
                cx.background_executor().timer(Duration::from_millis(1500)).await;
                if this.update_in(cx, |this, window, cx| this.look_at_disk(window, cx)).is_err() {
                    return;
                }
            }
        });
        let narrow = window.viewport_size().width < NARROW;
        let mut files = Files::new(root.clone());
        files.read();
        Self {
            root,
            documents: Vec::new(),
            at: 0,
            files,
            files_shown: !narrow,
            files_at: None,
            files_focus: cx.focus_handle(),
            files_scroll: UniformListScrollHandle::new(),
            files_width: px(230.0),
            tabs_scroll: ScrollHandle::new(),
            picker: None,
            question: None,
            leader: false,
            keys_focus: cx.focus_handle(),
            said: None,
            said_until: None,
            size: if narrow { 14.0 } else { 15.0 },
            wrap: narrow,
            narrow,
            _fit: cx.observe_window_bounds(window, |this, window, cx| this.fit(window, cx)),
            watch: Vec::new(),
            search: None,
            _poll: poll,
        }
    }

    /// A window that became a phone's, or is one no longer: its manager says the size after it opened.
    fn fit(&mut self, window: &mut Window, cx: &mut Context<Self>) {
        let narrow = window.viewport_size().width < NARROW;
        if self.narrow == narrow {
            return;
        }
        self.narrow = narrow;
        self.files_shown = !narrow;
        self.size = if narrow { 14.0 } else { 15.0 };
        self.set_wrap(narrow, window, cx);
        cx.notify();
    }

    fn set_wrap(&mut self, wrap: bool, window: &mut Window, cx: &mut Context<Self>) {
        self.wrap = wrap;
        for document in &self.documents {
            document.input.update(cx, |input, cx| input.set_soft_wrap(wrap, window, cx));
        }
    }

    /// What other programs did to the files meanwhile.
    fn look_at_disk(&mut self, window: &mut Window, cx: &mut Context<Self>) {
        if self.files_shown && self.files.read() {
            cx.notify();
        }
        for document in &mut self.documents {
            if !document.outside && document.written_outside() {
                if document.changed {
                    document.keep();
                } else {
                    document.reload(window, cx);
                }
                cx.notify();
            }
        }
    }

    fn say(&mut self, text: impl Into<String>, wrong: bool, cx: &mut Context<Self>) {
        self.say_for(if wrong { 8 } else { 3 }, text, wrong, cx);
    }

    /// The first line below the text: what to try.
    pub fn greet(&mut self, cx: &mut Context<Self>) {
        if self.said.is_some() {
            return;
        }
        let text = if self.narrow { "Tap the text and type" } else { "Click into the text and type; Ctrl+K shows every key, Ctrl+P finds a file" };
        self.say_for(30, text, false, cx);
    }

    fn say_for(&mut self, seconds: u64, text: impl Into<String>, wrong: bool, cx: &mut Context<Self>) {
        self.said = Some((text.into(), wrong));
        self.said_until = Some(cx.spawn(async move |this, cx| {
            cx.background_executor().timer(Duration::from_secs(seconds)).await;
            let _ = this.update(cx, |this, cx| {
                this.said = None;
                cx.notify();
            });
        }));
        cx.notify();
    }

    fn document(&self) -> Option<&Document> {
        self.documents.get(self.at)
    }

    fn write(&mut self, window: &mut Window, cx: &mut Context<Self>) {
        match self.document() {
            Some(document) => {
                let input = document.input.clone();
                input.update(cx, |input, cx| input.focus(window, cx));
            }
            None => self.keys_focus.focus(window),
        }
        cx.notify();
    }

    fn add(&mut self, document: Document, window: &mut Window, cx: &mut Context<Self>) {
        let id = document.input.entity_id();
        let watch = cx.subscribe_in(&document.input, window, move |this, input, event: &InputEvent, _, cx| {
            if matches!(event, InputEvent::Change) {
                if let Some(document) = this.documents.iter_mut().find(|document| document.input == *input) {
                    document.compare(cx);
                    // What was said is of the text before.
                    if document.changed {
                        this.said = None;
                    }
                }
                cx.notify();
            }
        });
        // The line of facts names the cursor's place.
        let place = cx.observe(&document.input, |_, _, cx| cx.notify());
        self.watch.push((id, watch));
        self.watch.push((id, place));
        // An untouched empty tab gives its place.
        let empty = self.document().is_some_and(|open| open.path.is_none() && !open.changed && open.input.read(cx).text().len() == 0);
        if empty && document.path.is_some() {
            self.watch.retain(|(id, _)| *id != self.documents[self.at].input.entity_id());
            self.documents[self.at] = document;
        } else {
            let place = (self.at + 1).min(self.documents.len());
            self.documents.insert(place, document);
            self.at = place;
        }
        self.show(self.at, window, cx);
    }

    fn show(&mut self, at: usize, window: &mut Window, cx: &mut Context<Self>) {
        self.at = at;
        self.tabs_scroll.scroll_to_item(at);
        let title = self.document().map_or("mariah".into(), |document| format!("mariah - {}", document.name));
        window.set_window_title(&title);
        if let Some(path) = self.document().and_then(|document| document.path.clone()) {
            self.files_at = self.files.reveal(&path);
            if let Some(row) = self.files_at {
                self.files_scroll.scroll_to_item(row, ScrollStrategy::Center);
            }
        }
        self.write(window, cx);
    }

    pub fn open(&mut self, path: PathBuf, line: usize, window: &mut Window, cx: &mut Context<Self>) {
        let path = std::path::absolute(&path).unwrap_or(path);
        if let Some(at) = self.documents.iter().position(|document| document.path.as_ref() == Some(&path)) {
            self.show(at, window, cx);
        } else {
            let text = if path.exists() { document::read(&path) } else { Ok(String::new()) };
            match text {
                Ok(text) => {
                    let document = Document::new(Some(path), text, self.wrap, window, cx);
                    self.add(document, window, cx);
                }
                Err(error) => return self.say(format!("{}: {error}", picker::short(&path, &self.root)), true, cx),
            }
        }
        if line > 0 {
            self.go_to(line, window, cx);
        }
    }

    pub fn new_document(&mut self, window: &mut Window, cx: &mut Context<Self>) {
        let document = Document::new(None, String::new(), self.wrap, window, cx);
        self.add(document, window, cx);
    }

    fn go_to(&mut self, line: usize, window: &mut Window, cx: &mut Context<Self>) {
        let Some(document) = self.document() else { return };
        // A text just opened has no layout to scroll in before its first picture.
        let input = document.input.clone();
        cx.on_next_frame(window, move |_, _, cx| {
            input.update(cx, |input, cx| {
                let line = (line - 1).min(input.text().lines_len().saturating_sub(1));
                let at = input.text().line_start_offset(line);
                input.select(at..at, cx);
                input.center(cx);
            });
        });
        cx.notify();
    }

    /// Whether the text is on the disk now.
    fn save(&mut self, anyway: bool, window: &mut Window, cx: &mut Context<Self>) -> bool {
        let Some(document) = self.documents.get_mut(self.at) else { return false };
        let Some(path) = document.path.clone() else {
            self.pick(Kind::SaveAs, window, cx);
            return false;
        };
        if !anyway && (document.outside || document.written_outside()) {
            self.ask(Question::Overwrite, window, cx);
            return false;
        }
        self.save_to(path, cx)
    }

    fn save_to(&mut self, path: PathBuf, cx: &mut Context<Self>) -> bool {
        let shown = picker::short(&path, &self.root);
        let Some(document) = self.documents.get_mut(self.at) else { return false };
        match document.save(path, cx) {
            Ok(()) => {
                self.files.read();
                self.say(format!("Saved {shown}"), false, cx);
                true
            }
            Err(error) => {
                self.say(format!("Not saved: {shown}: {error}"), true, cx);
                false
            }
        }
    }

    /// The tab's file at another place; what is not saved stays so.
    fn rename(&mut self, path: PathBuf, window: &mut Window, cx: &mut Context<Self>) {
        let Some(document) = self.documents.get_mut(self.at) else { return };
        match document.rename(path, cx) {
            Ok(()) => {
                self.files.read();
                self.show(self.at, window, cx);
            }
            Err(error) => self.say(format!("Not renamed: {error}"), true, cx),
        }
    }

    fn close(&mut self, at: usize, anyway: bool, window: &mut Window, cx: &mut Context<Self>) {
        let Some(document) = self.documents.get(at) else { return };
        if document.changed && !anyway {
            self.show(at, window, cx);
            let id = self.documents[at].input.entity_id();
            return self.ask(Question::Close(id), window, cx);
        }
        let id = document.input.entity_id();
        self.watch.retain(|(of, _)| *of != id);
        self.documents.remove(at);
        if self.at > at || self.at >= self.documents.len() {
            self.at = self.at.saturating_sub(1);
        }
        self.show(self.at, window, cx);
    }

    fn ask(&mut self, question: Question, window: &mut Window, cx: &mut Context<Self>) {
        self.question = Some(question);
        self.keys_focus.focus(window);
        cx.notify();
    }

    /// Whether the window may close: nothing would be lost.
    pub fn may_quit(&mut self, window: &mut Window, cx: &mut Context<Self>) -> bool {
        let Some(at) = self.documents.iter().position(|document| document.changed) else { return true };
        self.show(at, window, cx);
        self.ask(Question::Quit, window, cx);
        false
    }

    fn answer(&mut self, save: bool, window: &mut Window, cx: &mut Context<Self>) {
        let Some(question) = self.question.take() else { return };
        self.write(window, cx);
        match question {
            Question::Replace(path) if save => {
                self.save_to(path, cx);
                self.show(self.at, window, cx);
            }
            Question::Replace(_) => self.pick(Kind::SaveAs, window, cx),
            Question::Delete(path) if save => match std::fs::remove_file(&path) {
                Ok(()) => {
                    self.close(self.at, true, window, cx);
                    self.files.read();
                    self.say(format!("Deleted {}", picker::short(&path, &self.root)), false, cx);
                }
                Err(error) => self.say(format!("Not deleted: {error}"), true, cx),
            },
            Question::Delete(_) => {}
            Question::Overwrite if save => {
                self.save(true, window, cx);
            }
            Question::Overwrite => {
                if let Some(document) = self.documents.get_mut(self.at) {
                    document.reload(window, cx);
                }
            }
            Question::Close(id) => {
                if save && !self.save(false, window, cx) {
                    return;
                }
                if let Some(at) = self.documents.iter().position(|document| document.input.entity_id() == id) {
                    self.close(at, true, window, cx);
                }
            }
            Question::Quit => {
                if save && !self.save(false, window, cx) {
                    return;
                }
                if !save {
                    self.documents[self.at].changed = false;
                }
                if self.may_quit(window, cx) {
                    cx.quit();
                }
            }
        }
    }

    fn pick(&mut self, kind: Kind, window: &mut Window, cx: &mut Context<Self>) {
        let input = cx.new(|cx| InputState::new(window, cx).placeholder(kind.placeholder()));
        let typed = cx.subscribe_in(&input, window, |this, input, event: &InputEvent, window, cx| {
            if matches!(event, InputEvent::Change) {
                let typed = input.read(cx).value();
                this.choose(&typed, window, cx);
            }
        });
        let folder = match kind {
            Kind::Open | Kind::SaveAs | Kind::Rename => {
                let path = self.document().and_then(|document| document.path.clone());
                let folder = path.as_deref().and_then(|path| path.parent()).unwrap_or(&self.root).to_path_buf();
                let mut line = folder.to_string_lossy().into_owned();
                if !line.ends_with('/') {
                    line.push('/');
                }
                if let (Kind::SaveAs | Kind::Rename, Some(name)) = (kind, path.as_deref().and_then(|path| path.file_name())) {
                    line.push_str(&name.to_string_lossy());
                }
                line
            }
            // What is selected is what one looks for.
            Kind::Text => self
                .document()
                .map(|document| {
                    let input = document.input.read(cx);
                    input.text().slice(input.selection()).to_string()
                })
                .filter(|text| !text.contains('\n'))
                .unwrap_or_default(),
            _ => String::new(),
        };
        let all = if matches!(kind, Kind::File | Kind::Text) { files::below(&self.root, 20_000) } else { Vec::new() };
        self.picker = Some(Picker {
            kind,
            input: input.clone(),
            choices: Vec::new(),
            at: 0,
            scroll: UniformListScrollHandle::new(),
            root: self.root.clone(),
            all,
            busy: false,
            _typed: typed,
        });
        self.leader = false;
        input.update(cx, |input, cx| {
            let end = folder.len();
            input.set_value(folder.clone(), window, cx);
            input.select(end..end, cx);
            input.focus(window, cx);
        });
        self.choose(&folder, window, cx);
    }

    fn choose(&mut self, typed: &str, window: &mut Window, cx: &mut Context<Self>) {
        let Some(picker) = &mut self.picker else { return };
        picker.choose(typed);
        picker.scroll.scroll_to_item(0, ScrollStrategy::Top);
        if picker.kind == Kind::Text {
            let wanted = typed.to_string();
            let (all, root) = (picker.all.clone(), picker.root.clone());
            picker.busy = wanted.len() > 1;
            if !picker.busy {
                picker.choices.clear();
                self.search = None;
            } else {
                // The one before is dropped: only the last letters' search ends.
                self.search = Some(cx.spawn_in(window, async move |this, cx| {
                    cx.background_executor().timer(Duration::from_millis(120)).await;
                    let found = cx.background_executor().spawn(async move { picker::search(&all, &root, &wanted) }).await;
                    let _ = this.update(cx, |this, cx| {
                        if let Some(picker) = &mut this.picker {
                            (picker.choices, picker.at, picker.busy) = (found, 0, false);
                        }
                        cx.notify();
                    });
                }));
            }
        }
        cx.notify();
    }

    fn step_choice(&mut self, by: isize, cx: &mut Context<Self>) {
        let Some(picker) = &mut self.picker else { return };
        let count = picker.choices.len() as isize;
        if count > 0 {
            picker.at = (picker.at as isize + by).rem_euclid(count) as usize;
            picker.scroll.scroll_to_item(picker.at, ScrollStrategy::Center);
            cx.notify();
        }
    }

    fn leave_picker(&mut self, window: &mut Window, cx: &mut Context<Self>) {
        self.picker = None;
        self.search = None;
        self.write(window, cx);
    }

    fn take(&mut self, at: usize, window: &mut Window, cx: &mut Context<Self>) {
        let Some(picker) = &self.picker else { return };
        let Some(choice) = picker.choices.get(at) else { return };
        let act = choice.act.clone();
        if let Act::Enter(folder) = act {
            let input = picker.input.clone();
            let mut line = folder.to_string_lossy().into_owned();
            if !line.ends_with('/') {
                line.push('/');
            }
            input.update(cx, |input, cx| {
                let end = line.len();
                input.set_value(line.clone(), window, cx);
                input.select(end..end, cx);
                input.focus(window, cx);
            });
            return self.choose(&line, window, cx);
        }
        self.leave_picker(window, cx);
        match act {
            Act::Enter(_) => {}
            Act::Open(path, line) => self.open(path, line, window, cx),
            Act::Rename(path) => self.rename(path, window, cx),
            Act::Save(path) if path.exists() && self.document().and_then(|document| document.path.as_ref()) != Some(&path) => {
                self.ask(Question::Replace(path), window, cx);
            }
            Act::Save(path) => {
                self.save_to(path, cx);
                self.show(self.at, window, cx);
            }
            Act::Line(line) => self.go_to(line, window, cx),
            Act::Speak(name) => {
                if let Some(document) = self.documents.get_mut(self.at) {
                    document.speak(languages::named(name), cx);
                }
            }
            Act::Do(command) => self.run(command, window, cx),
        }
    }

    fn change(&mut self, window: &mut Window, cx: &mut Context<Self>, how: impl FnOnce(&mut InputState, &'static str, &mut Window, &mut Context<InputState>)) {
        if let Some(document) = self.document() {
            let mark = document.language.comment;
            document.input.clone().update(cx, |input, cx| how(input, mark, window, cx));
        }
    }

    pub fn run(&mut self, command: Command, window: &mut Window, cx: &mut Context<Self>) {
        if self.question.is_some() {
            return;
        }
        self.leader = false;
        // The keys of the text field go to the text, wherever the keyboard was.
        let field: Option<Box<dyn Action>> = match command {
            Command::Undo => Some(Box::new(Undo)),
            Command::Redo => Some(Box::new(Redo)),
            Command::Cut => Some(Box::new(Cut)),
            Command::Copy => Some(Box::new(Copy)),
            Command::Paste => Some(Box::new(Paste)),
            Command::SelectAll => Some(Box::new(SelectAll)),
            _ => None,
        };
        if let Some(action) = field {
            self.write(window, cx);
            return window.dispatch_action(action, cx);
        }
        let count = self.documents.len();
        match command {
            Command::New => self.new_document(window, cx),
            Command::Open => self.pick(Kind::Open, window, cx),
            Command::FindFile => self.pick(Kind::File, window, cx),
            Command::Save => {
                self.save(false, window, cx);
            }
            Command::SaveAs => self.pick(Kind::SaveAs, window, cx),
            Command::Rename | Command::Delete => match self.document().and_then(|document| document.path.clone()) {
                Some(path) if command == Command::Delete => self.ask(Question::Delete(path), window, cx),
                Some(_) => self.pick(Kind::Rename, window, cx),
                None => self.say("This text is no file yet", true, cx),
            },
            Command::Close => self.close(self.at, false, window, cx),
            Command::Next if count > 0 => self.show((self.at + 1) % count, window, cx),
            Command::Previous if count > 0 => self.show((self.at + count - 1) % count, window, cx),
            Command::Find | Command::Replace => {
                if let Some(document) = self.document() {
                    document.input.clone().update(cx, |input, cx| input.open_search(command == Command::Replace, window, cx));
                }
            }
            Command::Search => self.pick(Kind::Text, window, cx),
            Command::GoTo => self.pick(Kind::Line, window, cx),
            Command::Language => self.pick(Kind::Language, window, cx),
            Command::Commands => self.pick(Kind::Commands, window, cx),
            Command::Comment => {
                if self.document().is_some_and(|document| document.language.comment.is_empty()) {
                    return self.say("This language has no comment for a line", true, cx);
                }
                self.change(window, cx, document::comment);
            }
            Command::Duplicate => self.change(window, cx, |input, _, window, cx| document::duplicate(input, window, cx)),
            Command::LineUp => self.change(window, cx, |input, _, window, cx| document::carry(input, true, window, cx)),
            Command::LineDown => self.change(window, cx, |input, _, window, cx| document::carry(input, false, window, cx)),
            Command::Files => {
                self.files_shown = !self.files_shown;
                if self.files_shown {
                    self.files.read();
                    self.files_focus.focus(window);
                } else {
                    self.write(window, cx);
                }
            }
            Command::Wrap => {
                self.set_wrap(!self.wrap, window, cx);
                self.say(if self.wrap { "Long lines are wrapped" } else { "Long lines go on to the right" }, false, cx);
            }
            Command::Larger => self.size = (self.size + 1.0).min(40.0),
            Command::Smaller => self.size = (self.size - 1.0).max(8.0),
            Command::Leader => {
                self.leader = true;
                self.keys_focus.focus(window);
            }
            Command::Quit => {
                if self.may_quit(window, cx) {
                    cx.quit();
                }
            }
            _ => {}
        }
        cx.notify();
    }

    /// The keyboard while a question stands or Control+K was pressed.
    fn key(&mut self, event: &KeyDownEvent, window: &mut Window, cx: &mut Context<Self>) {
        let key = event.keystroke.key.as_str();
        if self.question.is_some() {
            match key {
                "enter" | "s" => self.answer(true, window, cx),
                "n" | "d" | "r" => self.answer(false, window, cx),
                "escape" | "c" => {
                    self.question = None;
                    self.write(window, cx);
                }
                _ => {}
            }
            cx.stop_propagation();
        } else if self.leader {
            let found = commands::TABLE.iter().find(|entry| !entry.letter.is_empty() && entry.letter == key);
            self.leader = false;
            match found {
                Some(entry) => {
                    self.write(window, cx);
                    self.run(entry.command, window, cx);
                }
                None => self.write(window, cx),
            }
            cx.stop_propagation();
        }
    }

    fn files_key(&mut self, event: &KeyDownEvent, window: &mut Window, cx: &mut Context<Self>) {
        let count = self.files.rows.len();
        let at = self.files_at.unwrap_or(0).min(count.saturating_sub(1));
        let Some(row) = self.files.rows.get(at).cloned() else { return };
        let to = match event.keystroke.key.as_str() {
            "down" | "j" => (at + 1).min(count - 1),
            "up" | "k" => at.saturating_sub(1),
            "home" => 0,
            "end" => count - 1,
            "pagedown" => (at + 20).min(count - 1),
            "pageup" => at.saturating_sub(20),
            "right" | "l" if row.folder && !self.files.open.contains(&row.path) => {
                self.files.toggle(&row.path);
                at
            }
            "left" | "h" if row.folder && self.files.open.contains(&row.path) => {
                self.files.toggle(&row.path);
                at
            }
            "left" | "h" => self.files.rows[..at].iter().rposition(|above| above.depth < row.depth).unwrap_or(at),
            "enter" | "space" => return self.press_row(at, window, cx),
            "escape" => return self.write(window, cx),
            _ => return,
        };
        self.files_at = Some(to);
        self.files_scroll.scroll_to_item(to, ScrollStrategy::Center);
        cx.stop_propagation();
        cx.notify();
    }

    fn press_row(&mut self, at: usize, window: &mut Window, cx: &mut Context<Self>) {
        let Some(row) = self.files.rows.get(at).cloned() else { return };
        self.files_at = Some(at);
        if row.folder {
            self.files.toggle(&row.path);
            self.files_focus.focus(window);
        } else {
            if window.viewport_size().width < NARROW {
                self.files_shown = false;
            }
            self.open(row.path, 0, window, cx);
        }
        cx.notify();
    }

    fn button(&self, command: Command, words: bool, narrow: bool, cx: &mut Context<Self>) -> impl IntoElement + use<> {
        let entry = commands::of(command);
        let hint = match entry.keys.first() {
            Some(keys) => format!("{} ({})", entry.title, commands::shown(keys)),
            None => entry.title.into(),
        };
        let lit = match command {
            Command::Save => self.document().is_some_and(|document| document.changed || document.path.is_none()),
            Command::Files => self.files_shown,
            _ => false,
        };
        div()
            .id(entry.title)
            .flex()
            .items_center()
            .justify_center()
            .map(|this| {
                if narrow {
                    this.flex_col().flex_1().min_w_0().h(px(44.0)).gap(px(2.0)).text_size(px(10.5)).line_height(px(12.0))
                } else {
                    this.flex_none().gap_1p5().h(px(28.0)).min_w(px(28.0)).when(words, |this| this.px_2p5())
                }
            })
            .bg(look::raised())
            .border_1()
            .border_color(look::line())
            .text_color(if lit { look::yellow() } else { look::text() })
            .hover(|this| this.border_color(look::yellow()).text_color(look::yellow()))
            .active(|this| this.bg(look::yellow()).text_color(look::bar()))
            .cursor_pointer()
            .children(entry.icon.clone().map(|icon| Icon::new(icon).with_size(if narrow { px(18.0) } else { px(15.0) })))
            .when(words, |this| this.child(entry.title))
            .when(narrow, |this| this.child(if command == Command::Commands { "More" } else { entry.title }))
            .when(!narrow && self.picker.is_none(), |this| this.tooltip(move |window, cx| Tooltip::new(hint.clone()).build(window, cx)))
            .on_mouse_down(MouseButton::Left, |_, window, _| window.prevent_default())
            .on_click(cx.listener(move |this, _, window, cx| this.run(command, window, cx)))
    }

    fn bar(&self, width: Pixels, cx: &mut Context<Self>) -> impl IntoElement + use<> {
        let narrow = width < NARROW;
        let words = width > px(1000.0);
        let shown: &[Command] = if narrow {
            &[Command::Files, Command::Open, Command::Save, Command::Undo, Command::Redo, Command::Find, Command::New, Command::Commands]
        } else {
            &[
                Command::Files, Command::New, Command::Open, Command::Save, Command::Undo, Command::Redo, Command::Find, Command::Replace,
                Command::FindFile, Command::Commands,
            ]
        };
        let shown: Vec<_> = shown.iter().map(|command| self.button(*command, words, narrow, cx).into_any_element()).collect();
        div().flex().flex_none().items_center().gap_1().p_1().bg(look::bar()).border_b_1().border_color(look::line()).children(shown)
    }

    fn tabs(&self, narrow: bool, cx: &mut Context<Self>) -> impl IntoElement + use<> {
        let height = if narrow { px(40.0) } else { px(30.0) };
        let tabs: Vec<_> = self
            .documents
            .iter()
            .enumerate()
            .map(|(at, document)| {
                let here = at == self.at;
                let changed = document.changed;
                div()
                    .id(("tab", document.input.entity_id()))
                    .relative()
                    .flex()
                    .flex_none()
                    .items_center()
                    .gap_2()
                    .h(height)
                    .pl_3()
                    .pr_1()
                    .border_r_1()
                    .border_color(look::line())
                    .bg(if here { look::ground() } else { look::bar() })
                    .text_color(if here { look::text() } else { look::quiet() })
                    .when(!here, |this| this.hover(|this| this.text_color(look::text())))
                    .cursor_pointer()
                    .child(
                        div().absolute().top_0().left_0().right_0().h(px(2.0)).bg(if here { look::yellow() } else { look::bar() }),
                    )
                    .child(document.name.clone())
                    .child(
                        div()
                            .id("close")
                            .flex()
                            .items_center()
                            .justify_center()
                            .size(if narrow { px(32.0) } else { px(20.0) })
                            .hover(|this| this.bg(look::line()).text_color(look::yellow()))
                            .when(changed, |this| this.child(div().size(px(8.0)).bg(look::yellow())))
                            .when(!changed, |this| this.child(Icon::new(IconName::Close).with_size(px(13.0))))
                            .on_click(cx.listener(move |this, _, window, cx| {
                                cx.stop_propagation();
                                this.close(at, false, window, cx)
                            })),
                    )
                    .on_mouse_down(MouseButton::Middle, cx.listener(move |this, _, window, cx| this.close(at, false, window, cx)))
                    .on_click(cx.listener(move |this, _, window, cx| this.show(at, window, cx)))
            })
            .collect();
        div()
            .id("tabs")
            .flex()
            .flex_none()
            .h(height)
            .w_full()
            .bg(look::bar())
            .overflow_x_scroll()
            .track_scroll(&self.tabs_scroll)
            .children(tabs)
    }

    fn tree(&self, narrow: bool, window: &Window, cx: &mut Context<Self>) -> impl IntoElement + use<> {
        let height = if narrow { px(38.0) } else { px(23.0) };
        let focused = self.files_focus.is_focused(window);
        let rows = uniform_list(
            "files",
            self.files.rows.len(),
            cx.processor(move |this, range: std::ops::Range<usize>, _, cx| {
                range
                    .filter_map(|at| this.files.rows.get(at).map(|row| (at, row.clone())))
                    .map(|(at, row)| {
                        let open = this.files.open.contains(&row.path);
                        let here = this.files_at == Some(at);
                        let shown = this.document().is_some_and(|document| document.path.as_ref() == Some(&row.path));
                        div()
                            .id(at)
                            .flex()
                            .items_center()
                            .gap_1()
                            .h(height)
                            .w_full()
                            .pl(px(8.0 + 14.0 * row.depth as f32))
                            .text_color(if shown { look::yellow() } else if row.folder { look::text() } else { look::quiet() })
                            .when(here, |this| this.bg(if focused { look::line() } else { look::raised() }))
                            .hover(|this| this.bg(look::raised()).text_color(look::text()))
                            .cursor_pointer()
                            .child(match (row.folder, open) {
                                (true, true) => Icon::new(IconName::ChevronDown).with_size(px(13.0)).into_any_element(),
                                (true, false) => Icon::new(IconName::ChevronRight).with_size(px(13.0)).into_any_element(),
                                _ => div().w(px(13.0)).into_any_element(),
                            })
                            .child(div().whitespace_nowrap().child(row.name.clone()))
                            .on_click(cx.listener(move |this, _, window, cx| this.press_row(at, window, cx)))
                    })
                    .collect::<Vec<_>>()
            }),
        )
        .track_scroll(self.files_scroll.clone())
        .flex_1()
        .mb(px(8.0));
        let name = self.root.file_name().map_or("/".into(), |name| name.to_string_lossy().into_owned());
        div()
            .flex()
            .flex_col()
            .flex_none()
            .h_full()
            .w(if narrow { px(300.0) } else { self.files_width })
            .bg(look::bar())
            .border_r_1()
            .border_color(look::line())
            .track_focus(&self.files_focus)
            .key_context("Files")
            .on_key_down(cx.listener(Self::files_key))
            .child(
                div()
                    .id("root")
                    .flex()
                    .flex_none()
                    .items_center()
                    .h(if narrow { px(40.0) } else { px(30.0) })
                    .px_3()
                    .text_color(look::yellow())
                    .tooltip({
                        let root = self.root.to_string_lossy().into_owned();
                        move |window, cx| Tooltip::new(root.clone()).build(window, cx)
                    })
                    .child(name),
            )
            .child(rows)
    }

    fn facts(&self, narrow: bool, cx: &mut Context<Self>) -> impl IntoElement + use<> {
        let mut right: Vec<(Command, String)> = Vec::new();
        let mut left = (String::new(), look::quiet());
        if let Some(document) = self.document() {
            let input = document.input.read(cx);
            let place = input.cursor_position();
            let selected = input.selection().len();
            if !narrow && selected > 0 {
                right.push((Command::GoTo, format!("{} selected", input.text().slice(input.selection()).chars().count())));
            }
            right.push((Command::GoTo, format!("{}:{}", place.line + 1, place.character + 1)));
            right.push((Command::Language, document.language.title.into()));
            left.0 = document.path.as_ref().map_or("not saved yet".into(), |path| picker::short(path, &self.root));
            if document.outside {
                left = (format!("{} was written by another program", document.name), look::red());
            }
        }
        if let Some((said, wrong)) = &self.said {
            left = (said.clone(), if *wrong { look::red() } else { look::yellow() });
        }
        if !narrow {
            right.push((Command::Leader, "Ctrl+K keys".into()));
        }
        let right: Vec<_> = right
            .into_iter()
            .enumerate()
            .map(|(at, (command, text))| {
                div()
                    .id(("fact", at))
                    .flex()
                    .flex_none()
                    .items_center()
                    .h_full()
                    .px_2()
                    .cursor_pointer()
                    .hover(|this| this.bg(look::raised()).text_color(look::yellow()))
                    .child(text)
                    .on_click(cx.listener(move |this, _, window, cx| this.run(command, window, cx)))
            })
            .collect();
        div()
            .flex()
            .flex_none()
            .items_center()
            .h(if narrow { px(32.0) } else { px(24.0) })
            .pl_3()
            .text_size(px(13.0))
            .bg(look::bar())
            .border_t_1()
            .border_color(look::line())
            .text_color(look::quiet())
            .child(div().flex_1().overflow_hidden().whitespace_nowrap().text_color(left.1).child(left.0))
            .children(right)
    }

    fn picker_shown(&self, narrow: bool, cx: &mut Context<Self>) -> Option<impl IntoElement + use<>> {
        let picker = self.picker.as_ref()?;
        let height = if narrow { px(42.0) } else { px(26.0) };
        let count = picker.choices.len();
        let nothing = match (picker.busy, count) {
            (true, _) => Some("searching"),
            (_, 0) if picker.input.read(cx).text().len() > 0 => Some("nothing"),
            _ => None,
        };
        let rows = uniform_list(
            "choices",
            count,
            cx.processor(move |this, range: std::ops::Range<usize>, _, cx| {
                let Some(picker) = &this.picker else { return Vec::new() };
                range
                    .filter_map(|at| picker.choices.get(at).map(|choice| (at, choice.clone(), picker.at == at)))
                    .map(|(at, choice, here)| {
                        div()
                            .id(at)
                            .flex()
                            .items_center()
                            .gap_3()
                            .h(height)
                            .w_full()
                            .px_3()
                            .when(here, |this| this.bg(look::yellow()).text_color(look::bar()))
                            .when(!here, |this| this.hover(|this| this.bg(look::line())))
                            .cursor_pointer()
                            .child(div().flex_1().overflow_hidden().whitespace_nowrap().child(choice.label))
                            .child(div().flex_none().text_color(if here { look::bar() } else { look::quiet() }).child(choice.detail))
                            .on_click(cx.listener(move |this, _, window, cx| this.take(at, window, cx)))
                    })
                    .collect::<Vec<_>>()
            }),
        )
        .track_scroll(picker.scroll.clone())
        .h(height * (count.min(14) as f32));
        Some(
            div()
                .absolute()
                .inset_0()
                .flex()
                .justify_center()
                .items_start()
                .bg(look::bar().opacity(0.5))
                .occlude()
                .on_mouse_down(MouseButton::Left, cx.listener(|this, _, window, cx| this.leave_picker(window, cx)))
                .child(
                    div()
                        .key_context("Picker")
                        .flex()
                        .flex_col()
                        .w(px(680.0))
                        .max_w_full()
                        .when(!narrow, |this| this.mt(px(50.0)))
                        .bg(look::raised())
                        .border_1()
                        .border_color(look::yellow())
                        .occlude()
                        .on_mouse_down(MouseButton::Left, |_, _, cx| cx.stop_propagation())
                        .on_action(cx.listener(|this, _: &MoveUp, _, cx| this.step_choice(-1, cx)))
                        .on_action(cx.listener(|this, _: &MoveDown, _, cx| this.step_choice(1, cx)))
                        .on_action(cx.listener(|this, _: &Escape, window, cx| this.leave_picker(window, cx)))
                        .on_action(cx.listener(|this, _: &Enter, window, cx| {
                            if let Some(at) = this.picker.as_ref().map(|picker| picker.at) {
                                this.take(at, window, cx);
                            }
                        }))
                        .child(
                            div()
                                .flex()
                                .items_center()
                                .pl_3()
                                .border_b_1()
                                .border_color(look::line())
                                .child(div().flex_none().text_color(look::yellow()).child(picker.kind.title()))
                                .child(Input::new(&picker.input).appearance(false).h(if narrow { px(46.0) } else { px(36.0) }))
                                .child(
                                    div()
                                        .id("leave")
                                        .flex()
                                        .flex_none()
                                        .items_center()
                                        .justify_center()
                                        .size(if narrow { px(46.0) } else { px(36.0) })
                                        .cursor_pointer()
                                        .hover(|this| this.text_color(look::yellow()))
                                        .child(Icon::new(IconName::Close).with_size(px(15.0)))
                                        .on_click(cx.listener(|this, _, window, cx| this.leave_picker(window, cx))),
                                ),
                        )
                        .child(rows)
                        .children(nothing.map(|text| div().px_3().py_2().text_color(look::quiet()).child(text))),
                ),
        )
    }

    fn question_shown(&self, narrow: bool, cx: &mut Context<Self>) -> Option<impl IntoElement + use<>> {
        let name = self.document().map(|document| document.name.clone()).unwrap_or_default();
        let (text, yes, no) = match self.question.as_ref()? {
            Question::Overwrite => (format!("Another program wrote {name} since it was read here."), "Save mine", "Read theirs"),
            Question::Replace(path) => (format!("{} is there already.", picker::short(path, &self.root)), "Write over it", "Another name"),
            Question::Delete(path) => (format!("Delete {} for good?", picker::short(path, &self.root)), "Delete", ""),
            _ => (format!("{name} has changes that are not saved."), "Save", "Don't save"),
        };
        let height = if narrow { px(44.0) } else { px(32.0) };
        let answer = |id: &'static str, first: bool| {
            div()
                .id(id)
                .flex()
                .items_center()
                .h(height)
                .px_4()
                .border_1()
                .border_color(if first { look::yellow() } else { look::line() })
                .when(first, |this| this.bg(look::yellow()).text_color(look::bar()))
                .hover(|this| this.border_color(look::text()))
                .cursor_pointer()
                .child(id)
        };
        Some(
            div().absolute().inset_0().flex().justify_center().items_start().bg(look::bar().opacity(0.5)).occlude().child(
                div()
                    .flex()
                    .flex_col()
                    .gap_4()
                    .p_4()
                    .mx_2()
                    .mt(px(90.0))
                    .bg(look::raised())
                    .border_1()
                    .border_color(look::yellow())
                    .child(text)
                    .child(
                        div()
                            .flex()
                            .flex_wrap()
                            .gap_2()
                            .child(answer(yes, true).on_click(cx.listener(|this, _, window, cx| this.answer(true, window, cx))))
                            .when(!no.is_empty(), |this| {
                                this.child(answer(no, false).on_click(cx.listener(|this, _, window, cx| this.answer(false, window, cx))))
                            })
                            .child(answer("Cancel", false).on_click(cx.listener(|this, _, window, cx| {
                                this.question = None;
                                this.write(window, cx);
                            }))),
                    ),
            ),
        )
    }

    fn hints(&self, cx: &mut Context<Self>) -> Option<impl IntoElement + use<>> {
        self.leader.then(|| {
            let rows: Vec<_> = commands::TABLE
                .iter()
                .filter(|entry| !entry.letter.is_empty())
                .map(|entry| {
                    let command = entry.command;
                    div()
                        .id(entry.title)
                        .flex()
                        .w(px(196.0))
                        .px_2()
                        .py_0p5()
                        .gap_2()
                        .cursor_pointer()
                        .hover(|this| this.bg(look::line()))
                        .child(div().w(px(42.0)).flex_none().text_color(look::yellow()).child(entry.letter))
                        .child(entry.title)
                        .on_click(cx.listener(move |this, _, window, cx| {
                            this.write(window, cx);
                            this.run(command, window, cx)
                        }))
                })
                .collect();
            div()
                .absolute()
                .bottom_0()
                .left_0()
                .right_0()
                .flex()
                .flex_wrap()
                .p_2()
                .bg(look::raised())
                .border_t_1()
                .border_color(look::yellow())
                .occlude()
                .children(rows)
        })
    }

    fn empty(&self, cx: &mut Context<Self>) -> impl IntoElement + use<> {
        let lines: Vec<_> = [Command::Open, Command::FindFile, Command::New, Command::Search]
            .into_iter()
            .map(|command| {
                let entry = commands::of(command);
                div()
                    .id(entry.title)
                    .flex()
                    .justify_between()
                    .w(px(280.0))
                    .px_3()
                    .py_2()
                    .cursor_pointer()
                    .hover(|this| this.bg(look::raised()).text_color(look::yellow()))
                    .child(entry.title)
                    .child(div().text_color(look::quiet()).child(entry.keys.first().map(|keys| commands::shown(keys)).unwrap_or_default()))
                    .on_click(cx.listener(move |this, _, window, cx| this.run(command, window, cx)))
            })
            .collect();
        div().size_full().flex().flex_col().items_center().justify_center().children(lines)
    }
}

impl Render for Workspace {
    fn render(&mut self, window: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let width = window.viewport_size().width;
        let narrow = width < NARROW;
        let text = self.document().map(|document| {
            Input::new(&document.input)
                .appearance(false)
                .h_full()
                .p_0()
                .pl_1()
                .bg(look::ground())
                .text_size(px(self.size))
                .line_height(relative(1.4))
        });
        div()
            .id("mariah")
            .key_context("Mariah")
            .size_full()
            .relative()
            .flex()
            .flex_col()
            .bg(look::ground())
            .text_color(look::text())
            .text_size(px(14.0))
            .font_family(look::FONT)
            .on_action(cx.listener(|this, action: &Do, window, cx| this.run(action.0, window, cx)))
            .child(div().absolute().size_0().track_focus(&self.keys_focus).on_key_down(cx.listener(Self::key)))
            .child(self.bar(width, cx))
            .child(
                div()
                    .relative()
                    .flex()
                    .flex_1()
                    .min_h_0()
                    .when(self.files_shown && !narrow, |this| {
                        this.child(self.tree(false, window, cx)).child(
                            div()
                                .id("edge")
                                .absolute()
                                .left(self.files_width - px(3.0))
                                .w(px(6.0))
                                .h_full()
                                .cursor_col_resize()
                                .hover(|this| this.bg(look::yellow()))
                                .on_drag(Edge, |_, _, _, cx| cx.new(|_| Edge)),
                        )
                    })
                    .on_drag_move(cx.listener(|this, event: &DragMoveEvent<Edge>, _, cx| {
                        this.files_width = (event.event.position.x - event.bounds.left()).clamp(px(120.0), px(700.0));
                        cx.notify();
                    }))
                    .child(
                        div()
                            .flex()
                            .flex_col()
                            .flex_1()
                            .min_w_0()
                            .h_full()
                            .child(self.tabs(narrow, cx))
                            .child(div().flex_1().min_h_0().w_full().children(text).when(self.documents.is_empty(), |this| this.child(self.empty(cx)))),
                    )
                    .when(self.files_shown && narrow, |this| {
                        this.child(
                            div()
                                .absolute()
                                .inset_0()
                                .bg(look::bar().opacity(0.5))
                                .occlude()
                                .on_mouse_down(
                                    MouseButton::Left,
                                    cx.listener(|this, _, window, cx| {
                                        this.files_shown = false;
                                        this.write(window, cx)
                                    }),
                                )
                                .child(div().h_full().w(px(300.0)).occlude().on_mouse_down(MouseButton::Left, |_, _, cx| cx.stop_propagation()).child(self.tree(true, window, cx))),
                        )
                    })
                    .children(self.hints(cx)),
            )
            .child(self.facts(narrow, cx))
            .children(self.picker_shown(narrow, cx))
            .children(self.question_shown(narrow, cx))
    }
}

/// The files' right edge, held to make them wider; nothing is drawn at the pointer.
struct Edge;

impl Render for Edge {
    fn render(&mut self, _: &mut Window, _: &mut Context<Self>) -> impl IntoElement {
        Empty
    }
}
