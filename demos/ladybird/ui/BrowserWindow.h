/*
 * Ladybird's frontend on Dolly's whitney: a browser window of /dev/win, its tabs' views under the
 * chrome Qt's frontend has (Chrome.h): a tab bar, a toolbar (back, forward, reload, the address, the
 * bookmark star, the menu), the bookmarks bar, a find bar, the page's dialogs and menus. A frame is
 * drawn at a time, as the manager shows them.
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#pragma once

#include <AK/ByteString.h>
#include <AK/Function.h>
#include <AK/NonnullOwnPtr.h>
#include <AK/Optional.h>
#include <AK/StringBuilder.h>
#include <AK/Vector.h>
#include <AK/Weakable.h>
#include <LibCore/Notifier.h>
#include <LibCore/Timer.h>
#include <LibGfx/Point.h>
#include <LibURL/URL.h>
#include <LibWeb/HTML/ActivateTab.h>
#include <LibWeb/HTML/SelectItem.h>
#include <LibWebView/Menu.h>
#include <UI/Dolly/WebContentView.h>

#include <stdio.h>
#include <whitney.h>

struct ImGuiContext;

namespace Ladybird {

class BrowserWindow : public Weakable<BrowserWindow> {
public:
    static ErrorOr<NonnullOwnPtr<BrowserWindow>> create(Vector<URL::URL> const& urls);
    ~BrowserWindow();

    WebContentView& view() { return *m_tabs[m_current].view; }
    // A tab after the current one, showing the URL (where there is one), made current where asked; a
    // page's own (`window.open`) in its opener's WebContent.
    WebContentView& new_tab(Web::HTML::ActivateTab, Optional<URL::URL> const& = {}, RefPtr<WebView::WebContentClient> opener = nullptr, u64 page_index = 0);

    // It closed (CLOSE, or its last tab did): the application lets it go.
    Function<void()> on_close;

private:
    struct Tab {
        NonnullOwnPtr<WebContentView> view;
        u64 id { 0 };
        ByteString title;
        ByteString url;
        bool loading { false };
    };
    enum class Dialog {
        Alert,
        Confirm,
        Prompt,
    };
    struct Question {
        WebContentView* view;
        Dialog kind;
        ByteString text;
        char prompt[1024] {};
    };

    explicit BrowserWindow(whitney_window*);

    void read_records();
    void key(whitney_record const&);
    void pointer(whitney_record const&);
    // A key the browser takes before the page and the chrome (Qt's shortcuts): true where it did.
    bool shortcut(whitney_record const&);
    // A key or text while the address, find or prompt field is being focused, held until it is (ImGui
    // activates it a frame or two later): true where it was.
    bool hold(whitney_record const&);
    // The field focused (or a few frames gone without it): what was held, to ImGui.
    void release_held();
    void resize(int width, int height, u32 scale);
    void set_fullscreen(WebContentView&, bool);
    // The views below the chrome and above the find bar, as tall as they are now.
    void place_views();
    void hook(WebContentView&);
    // A frame to draw: now, or when the manager has shown the one before (FRAME).
    void changed();
    void draw_frame();
    void draw_tabs();
    void draw_toolbar();
    void draw_bookmarks();
    void draw_find();
    void draw_menu();
    void draw_page_popups();
    void draw_hover();

    // The tab current; `from_bar` where the tab bar selected it already.
    void activate(size_t, bool from_bar = false);
    // The tab closed once the event loop comes back (not under its view's or ImGui's frame).
    void request_close(WebContentView&);
    void close_tab(size_t);
    void reopen_closed_tab();
    // Files for the page's <input type=file>, from adele (`adele pick`); none where cancelled.
    void pick_files(WebContentView&, bool multiple);
    void open_find();
    void close_find();
    Optional<size_t> index_of(WebContentView const&) const;
    bool is_current(WebContentView const& view) const { return &view == m_tabs[m_current].view.ptr(); }
    // A popup, dialog or field of the chrome takes the keys and the pointer.
    bool chrome_has_input() const;
    void set_title(StringView);
    void set_cursor(Gfx::Cursor const&);

    whitney_window* m_window { nullptr };
    ImGuiContext* m_imgui { nullptr };
    RefPtr<Core::Notifier> m_notifier;
    // A frame after input has settled: ImGui's tooltips show after a pause.
    RefPtr<Core::Timer> m_settle;
    // Hidden, the page too, HIDE_AFTER_MS after its load.
    RefPtr<Core::Timer> m_hide;
    Vector<Tab> m_tabs;
    size_t m_current { 0 };
    Optional<size_t> m_selecting;  // A tab the tab bar is to select (it does so a frame later).
    u64 m_next_id { 1 };
    int m_width { 0 };
    int m_height { 0 };
    float m_scale { 1 };
    int m_top { 0 };     // The chrome's height above the page.
    int m_bottom { 0 };  // The find bar's below it.
    bool m_waiting { false };  // A frame presented, not yet shown (no FRAME since).
    bool m_dirty { true };
    bool m_drawing { false };  // In a frame: a change under it (a tab the menu opened) waits for the next.
    bool m_shown { true };
    bool m_page_pressed { false };  // A press on the page: its release is the page's too.
    int m_pointer_y { 0 };
    bool m_pointer_on_chrome { false };
    ByteString m_cursor { "default" };

    char m_address[4096] {};
    bool m_editing_address { false };
    bool m_focus_address { false };
    int m_focus_frames { 0 };
    Vector<whitney_record> m_held;
    ByteString m_hover;  // A link's address under the pointer.

    bool m_finding { false };
    bool m_fullscreen { false };  // A page's fullscreen: no chrome, the page the whole window.
    bool m_focus_find { false };
    bool m_editing_find { false };
    char m_find[256] {};
    size_t m_find_index { 0 };
    Optional<size_t> m_find_total;

    bool m_open_menu { false };
    WebContentView* m_context_view { nullptr };
    WebView::Menu* m_context_menu { nullptr };
    Gfx::IntPoint m_context_at;
    bool m_open_context { false };

    Vector<Question> m_questions;  // Unanswered, the first of them shown; each page waits for its own answer.
    WebContentView* m_asked { nullptr };  // Whose the dialog shows, null where none is open.
    bool m_focus_prompt { false };

    FILE* m_picker { nullptr };  // adele running, its output being read.
    RefPtr<Core::Notifier> m_picker_notifier;
    WebContentView* m_picker_view { nullptr };
    StringBuilder m_picked;
    WebContentView* m_select_view { nullptr };
    Vector<Web::HTML::SelectItem> m_select_items;
    Gfx::IntPoint m_select_at;
    bool m_open_select { false };
};

}
