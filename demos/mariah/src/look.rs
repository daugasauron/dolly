//! The site's look: its yellow on dark, Iosevka, flat and square.

use gpui::{App, Hsla, SharedString, px, rgb};
use gpui_component::highlighter::HighlightTheme;
use gpui_component::scroll::ScrollbarShow;
use gpui_component::{Theme, ThemeMode};
use std::sync::Arc;

pub const FONT: &str = "IosevkaTerm Nerd Font Mono";

pub fn ground() -> Hsla { rgb(0x262626).into() }
pub fn bar() -> Hsla { rgb(0x1f1f1f).into() }
pub fn raised() -> Hsla { rgb(0x30302e).into() }
pub fn line() -> Hsla { rgb(0x3a3835).into() }
pub fn text() -> Hsla { rgb(0xe8e3d7).into() }
pub fn quiet() -> Hsla { rgb(0xa39e93).into() }
pub fn yellow() -> Hsla { rgb(0xf2d45c).into() }
pub fn red() -> Hsla { rgb(0xe0785a).into() }

const SYNTAX: &str = r##"{
  "name": "Dolly", "appearance": "dark",
  "style": {
    "editor.background": "#262626", "editor.foreground": "#e8e3d7",
    "editor.active_line.background": "#2e2d2b", "editor.line_number": "#77736c", "editor.active_line_number": "#f2d45c",
    "syntax": {
      "attribute": {"color": "#c98f6b"}, "boolean": {"color": "#e0a05a"},
      "comment": {"color": "#8a857b", "font_style": "italic"}, "comment_doc": {"color": "#9c9788", "font_style": "italic"},
      "constant": {"color": "#e0a05a"}, "constructor": {"color": "#d8b84a"}, "embedded": {"color": "#e8e3d7"},
      "emphasis": {"color": "#e8e3d7", "font_style": "italic"}, "emphasis.strong": {"color": "#e8e3d7", "font_weight": 700},
      "enum": {"color": "#8fb8a8"}, "function": {"color": "#8fb3c9"}, "hint": {"color": "#a39e93"},
      "keyword": {"color": "#f2d45c"}, "label": {"color": "#e0a05a"}, "link_text": {"color": "#8fb3c9"},
      "link_uri": {"color": "#8fb8a8"}, "number": {"color": "#e0a05a"}, "operator": {"color": "#c9bfa4"},
      "preproc": {"color": "#c98f6b"}, "primary": {"color": "#e8e3d7"}, "property": {"color": "#d3c6aa"},
      "punctuation": {"color": "#a39e93"}, "punctuation.bracket": {"color": "#b5af9f"},
      "punctuation.delimiter": {"color": "#a39e93"}, "punctuation.list_marker": {"color": "#f2d45c"},
      "punctuation.special": {"color": "#c98f6b"}, "string": {"color": "#a9b665"}, "string.escape": {"color": "#c98f6b"},
      "string.regex": {"color": "#8fb8a8"}, "string.special": {"color": "#8fb8a8"}, "tag": {"color": "#f2d45c"},
      "text.literal": {"color": "#a9b665"}, "title": {"color": "#f2d45c", "font_weight": 700},
      "type": {"color": "#8fb8a8"}, "variable": {"color": "#e8e3d7"}, "variable.special": {"color": "#c98f6b"},
      "variant": {"color": "#8fb8a8"}
    }
  }
}"##;

pub fn apply(cx: &mut App) {
    Theme::change(ThemeMode::Dark, None, cx);
    let theme = Theme::global_mut(cx);
    theme.highlight_theme = Arc::new(serde_json::from_str::<HighlightTheme>(SYNTAX).expect("the syntax colours"));
    theme.font_family = SharedString::from(FONT);
    theme.mono_font_family = SharedString::from(FONT);
    theme.font_size = px(15.0);
    theme.mono_font_size = px(15.0);
    theme.radius = px(0.0);
    theme.radius_lg = px(0.0);
    theme.shadow = false;
    theme.scrollbar_show = ScrollbarShow::Always;
    for (colour, value) in [
        (&mut theme.colors.background, ground()), (&mut theme.colors.foreground, text()), (&mut theme.colors.border, line()),
        (&mut theme.colors.input, line()), (&mut theme.colors.caret, yellow()), (&mut theme.colors.ring, yellow()),
        (&mut theme.colors.selection, yellow().opacity(0.28)), (&mut theme.colors.popover, raised()),
        (&mut theme.colors.popover_foreground, text()), (&mut theme.colors.muted, raised()),
        (&mut theme.colors.muted_foreground, quiet()), (&mut theme.colors.primary, yellow()),
        (&mut theme.colors.primary_foreground, bar()), (&mut theme.colors.primary_hover, yellow()),
        (&mut theme.colors.secondary, raised()), (&mut theme.colors.secondary_foreground, text()),
        (&mut theme.colors.secondary_hover, line()), (&mut theme.colors.secondary_active, line()),
        (&mut theme.colors.accent, line()), (&mut theme.colors.accent_foreground, text()),
        (&mut theme.colors.scrollbar, bar().opacity(0.0)), (&mut theme.colors.scrollbar_thumb, quiet().opacity(0.35)),
        (&mut theme.colors.scrollbar_thumb_hover, quiet().opacity(0.6)),
    ] {
        *colour = value;
    }
}
