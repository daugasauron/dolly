/*
 * SPDX-License-Identifier: BSD-2-Clause
 */

#include <AK/Format.h>
#include <LibCore/EventLoop.h>
#include <UI/Dolly/Application.h>
#include <UI/Dolly/BrowserWindow.h>

#include <whitney.h>

namespace Ladybird {

Application::Application() = default;
Application::~Application() = default;

ErrorOr<void> Application::new_window(Vector<URL::URL> const& urls)
{
    auto window = TRY(BrowserWindow::create(urls));
    window->on_close = [this, closing = window.ptr()] {
        // Not under its own callback: once the event loop comes back to it.
        Core::deferred_invoke([this, closing] { close_window(*closing); });
    };
    m_active = window.ptr();
    m_windows.append(move(window));
    return {};
}

void Application::close_window(BrowserWindow& window)
{
    m_windows.remove_first_matching([&](auto& each) { return each.ptr() == &window; });
    if (m_active == &window)
        m_active = m_windows.is_empty() ? nullptr : m_windows.last().ptr();
    if (m_windows.is_empty())
        Core::EventLoop::current().quit(0);
}

Optional<WebView::ViewImplementation&> Application::active_web_view() const
{
    if (!m_active)
        return {};
    return m_active->view();
}

Optional<WebView::ViewImplementation&> Application::open_blank_new_tab(Web::HTML::ActivateTab activate_tab) const
{
    if (!m_active)
        return {};
    return m_active->new_tab(activate_tab);
}

void Application::open_url_in_new_window(URL::URL const& url)
{
    if (auto result = new_window({ url }); result.is_error())
        warnln("ladybird: no new window: {}", result.error());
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
