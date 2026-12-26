//! The icons this program shows: Lucide's, by the names gpui-component asks for.

use gpui::{AssetSource, Result, SharedString};
use std::borrow::Cow;

pub struct Icons;

const FILES: &[(&str, &[u8])] = &[
    ("icons/plus.svg", include_bytes!("icons/plus.svg")),
    ("icons/folder-open.svg", include_bytes!("icons/folder-open.svg")),
    ("icons/file.svg", include_bytes!("icons/file.svg")),
    ("icons/check.svg", include_bytes!("icons/check.svg")),
    ("icons/close.svg", include_bytes!("icons/close.svg")),
    ("icons/undo-2.svg", include_bytes!("icons/undo-2.svg")),
    ("icons/redo-2.svg", include_bytes!("icons/redo-2.svg")),
    ("icons/copy.svg", include_bytes!("icons/copy.svg")),
    ("icons/search.svg", include_bytes!("icons/search.svg")),
    ("icons/replace.svg", include_bytes!("icons/replace.svg")),
    ("icons/panel-left.svg", include_bytes!("icons/panel-left.svg")),
    ("icons/ellipsis.svg", include_bytes!("icons/ellipsis.svg")),
    ("icons/chevron-down.svg", include_bytes!("icons/chevron-down.svg")),
    ("icons/chevron-right.svg", include_bytes!("icons/chevron-right.svg")),
    ("icons/chevron-left.svg", include_bytes!("icons/chevron-left.svg")),
    ("icons/case-sensitive.svg", include_bytes!("icons/case-sensitive.svg")),
];

impl AssetSource for Icons {
    fn load(&self, path: &str) -> Result<Option<Cow<'static, [u8]>>> {
        Ok(FILES.iter().find(|(name, _)| *name == path).map(|(_, bytes)| Cow::Borrowed(*bytes)))
    }

    fn list(&self, path: &str) -> Result<Vec<SharedString>> {
        Ok(FILES.iter().filter(|(name, _)| name.starts_with(path)).map(|(name, _)| (*name).into()).collect())
    }
}
