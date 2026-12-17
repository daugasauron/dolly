/*
 * SPDX-License-Identifier: BSD-2-Clause
 */

#include <AK/Format.h>
#include <UI/Dolly/Application.h>
#include <UI/Dolly/BrowserWindow.h>

#include <whitney.h>

namespace Ladybird {

Application::Application() = default;

Application::~Application() = default;

Optional<WebView::ViewImplementation&> Application::active_web_view() const
{
    if (!m_window)
        return {};
    return m_window->view();
}

void Application::display_error_dialog(StringView error_message) const
{
    warnln("ladybird: {}", error_message);
}

static ByteString read_clip()
{
    // At most the clipboard's size (262,144 bytes).
    auto buffer = MUST(ByteBuffer::create_uninitialized(262144));
    auto length = whitney_clip_read(reinterpret_cast<char*>(buffer.data()), buffer.size());
    if (length <= 0)
        return {};
    return ByteString { StringView { buffer.data(), static_cast<size_t>(length) } };
}

Utf16String Application::clipboard_text(ClipboardType) const
{
    return Utf16String::from_utf8(read_clip());
}

Vector<Web::Clipboard::SystemClipboardRepresentation> Application::clipboard_entries() const
{
    auto text = read_clip();
    if (text.is_empty())
        return {};
    return { Web::Clipboard::SystemClipboardRepresentation { .data = move(text), .mime_type = "text/plain"_string } };
}

void Application::insert_clipboard_entry(Web::Clipboard::SystemClipboardRepresentation entry)
{
    if (entry.mime_type == "text/plain"sv)
        (void)whitney_clip_write(entry.data.characters(), entry.data.length());
    WebView::Application::insert_clipboard_entry(move(entry));
}

}
