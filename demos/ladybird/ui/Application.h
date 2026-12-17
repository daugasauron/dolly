/*
 * Ladybird's frontend on Dolly's whitney: the browser's application, one window, its clipboard
 * whitney's (/dev/clip).
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#pragma once

#include <LibWebView/Application.h>

namespace Ladybird {

class BrowserWindow;

class Application : public WebView::Application {
    WEB_VIEW_APPLICATION(Application)

public:
    virtual ~Application() override;

    void set_window(BrowserWindow* window) { m_window = window; }

private:
    explicit Application();

    virtual Optional<WebView::ViewImplementation&> active_web_view() const override;
    virtual void display_error_dialog(StringView error_message) const override;

    virtual Utf16String clipboard_text(ClipboardType) const override;
    virtual Vector<Web::Clipboard::SystemClipboardRepresentation> clipboard_entries() const override;
    virtual void insert_clipboard_entry(Web::Clipboard::SystemClipboardRepresentation) override;

    BrowserWindow* m_window { nullptr };
};

}
