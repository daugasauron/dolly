/*
 * Ladybird's frontend on Dolly's whitney: the browser's application, its windows (each a window of
 * /dev/win), its clipboard whitney's (/dev/clip).
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#pragma once

#include <AK/NonnullOwnPtr.h>
#include <AK/Vector.h>
#include <LibURL/URL.h>
#include <LibWebView/Application.h>

namespace Ladybird {

class BrowserWindow;

class Application : public WebView::Application {
    WEB_VIEW_APPLICATION(Application)

public:
    virtual ~Application() override;

    // A window of its own, its tabs the URLs' (the new tab page's where there are none); the
    // application ends with its last window.
    ErrorOr<void> new_window(Vector<URL::URL> const& urls);
    // The window a key or a pointer was last given to.
    void set_active_window(BrowserWindow& window) { m_active = &window; }

private:
    explicit Application();

    virtual Optional<WebView::ViewImplementation&> active_web_view() const override;
    virtual Optional<WebView::ViewImplementation&> open_blank_new_tab(Web::HTML::ActivateTab) const override;
    virtual void open_url_in_new_window(URL::URL const&) override;
    virtual void display_error_dialog(StringView error_message) const override;
    virtual Utf16String clipboard_text(ClipboardType) const override;
    virtual Vector<Web::Clipboard::SystemClipboardRepresentation> clipboard_entries() const override;
    virtual void insert_clipboard_entry(Web::Clipboard::SystemClipboardRepresentation) override;

    void close_window(BrowserWindow&);

    Vector<NonnullOwnPtr<BrowserWindow>> m_windows;
    BrowserWindow* m_active { nullptr };
};

}
