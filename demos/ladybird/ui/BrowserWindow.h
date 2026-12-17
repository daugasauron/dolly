/*
 * Ladybird's frontend on Dolly's whitney: the browser's window of /dev/win, a line of chrome (the
 * address, being loaded or edited) above the page's view, drawn a frame at a time as the manager
 * shows them.
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#pragma once

#include <AK/ByteString.h>
#include <AK/NonnullOwnPtr.h>
#include <AK/Vector.h>
#include <LibCore/Notifier.h>
#include <LibURL/URL.h>
#include <UI/Dolly/Line.h>
#include <UI/Dolly/WebContentView.h>

#include <whitney.h>

namespace Ladybird {

class BrowserWindow {
public:
    static ErrorOr<NonnullOwnPtr<BrowserWindow>> create(Vector<URL::URL> const& urls);
    ~BrowserWindow();

    WebContentView& view() { return *m_view; }

private:
    BrowserWindow(whitney_window*, Vector<URL::URL> const& urls);

    void read_records();
    void resize(int width, int height, u32 scale);
    // A frame to draw: now, or when the manager has shown the one before (FRAME).
    void changed();
    void draw_frame();
    // A key the chrome takes (the address line, the browser's own keys): true where it did.
    bool chrome_key(whitney_record const&);
    void edit(whitney_record const&, StringView key);
    void set_title(StringView);
    void set_cursor(Gfx::Cursor const&);

    whitney_window* m_window { nullptr };
    OwnPtr<WebContentView> m_view;
    RefPtr<Core::Notifier> m_notifier;
    int m_width { 0 };
    int m_height { 0 };
    double m_scale { 1.0 };
    int m_chrome { 0 };  // The chrome's height in the window's pixels.
    bool m_waiting { false };  // A frame presented, not yet shown (no FRAME since).
    bool m_dirty { true };
    bool m_loading { false };
    bool m_editing { false };
    Line m_line;
    ByteString m_address;
    ByteString m_cursor { "default" };
};

}
