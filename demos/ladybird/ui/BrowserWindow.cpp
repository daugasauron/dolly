/*
 * SPDX-License-Identifier: BSD-2-Clause
 */

#include <AK/LexicalPath.h>
#include <AK/StringBuilder.h>
#include <AK/Utf8View.h>
#include <AK/WeakPtr.h>
#include <LibCore/EventLoop.h>
#include <LibCore/File.h>
#include <LibGfx/Cursor.h>
#include <LibWeb/HTML/SelectedFile.h>
#include <LibWeb/HTML/VisibilityState.h>
#include <LibWebView/Application.h>
#include <LibWebView/HistoryStore.h>
#include <LibWebView/URL.h>
#include <LibWebView/WebContentClient.h>
#include <UI/Dolly/Application.h>
#include <UI/Dolly/BrowserWindow.h>
#include <UI/Dolly/Chrome.h>
#include <UI/Dolly/imgui_impl_whitney.h>
#include <imgui_internal.h>
#include <math.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

namespace Ladybird {

// whitney's records (whitney.h).
static constexpr u32 KEY = 1, TEXT = 2, FOCUS = 4, POINTER = 6, SCROLL = 7, RESIZE = 12, CLOSE = 64, FRAME = 65, SHOWN = 67;
static constexpr u32 KEY_RELEASE = 0, POINTER_RELEASE = 0, POINTER_PRESS = 1;
static constexpr u32 SHIFT = 1, CONTROL = 2, ALT = 4, META = 8;
// How long a hidden window's page goes on painting after its load before it is hidden too.
static constexpr int HIDE_AFTER_MS = 2000;
// Frames a field asked for is given to be activated before the keys held for it go on regardless.
static constexpr int FOCUS_FRAMES = 10;
// A tab's title in the tab bar, in characters.
static constexpr size_t TAB_TITLE = 28;
// ImGui's flags of a window that is a piece of the chrome.
static constexpr ImGuiWindowFlags PIECE = ImGuiWindowFlags_NoDecoration | ImGuiWindowFlags_NoMove | ImGuiWindowFlags_NoSavedSettings
    | ImGuiWindowFlags_NoBringToFrontOnFocus | ImGuiWindowFlags_NoScrollWithMouse | ImGuiWindowFlags_NoNav;

// ImGui's current context the window's for a while, the one before after it: a window opened under
// another's frame (the menu's New Window) must not leave that frame in its context.
class CurrentContext {
public:
    explicit CurrentContext(ImGuiContext* context)
        : m_previous(ImGui::GetCurrentContext())
    {
        ImGui::SetCurrentContext(context);
    }
    ~CurrentContext()
    {
        if (m_previous)
            ImGui::SetCurrentContext(m_previous);
    }

private:
    ImGuiContext* m_previous { nullptr };
};

static char const* read_clip(ImGuiContext*)
{
    // At most the clipboard's size (262,144 bytes).
    static char buffer[262144 + 1];
    auto length = whitney_clip_read(buffer, sizeof buffer - 1);
    buffer[length > 0 ? length : 0] = 0;
    return buffer;
}

static void write_clip(ImGuiContext*, char const* text)
{
    (void)whitney_clip_write(text, strlen(text));
}

static String string_of(char const* text)
{
    // A page's own words, cut to a field's length, may end inside a character.
    return String::from_utf8_with_replacement_character({ text, strlen(text) }, String::WithBOMHandling::No);
}

ErrorOr<NonnullOwnPtr<BrowserWindow>> BrowserWindow::create(Vector<URL::URL> const& urls)
{
    auto* window = whitney_open("Ladybird", 1280, 800);
    if (!window)
        return Error::from_string_literal("whitney: no window");
    auto browser = adopt_own(*new BrowserWindow(window));
    if (urls.is_empty())
        browser->new_tab(Web::HTML::ActivateTab::Yes, WebView::Application::settings().new_tab_page_url());
    // Each after the one before; the first current.
    for (auto const& url : urls)
        browser->new_tab(Web::HTML::ActivateTab::Yes, url);
    browser->activate(0);
    browser->changed();
    return browser;
}

BrowserWindow::BrowserWindow(whitney_window* window)
    : m_window(window)
{
    // It fills the screen below the manager's bar: the manager says the size (RESIZE).
    whitney_command(m_window, "fill 1");

    m_imgui = ImGui::CreateContext();
    CurrentContext context { m_imgui };
    auto& io = ImGui::GetIO();
    io.IniFilename = nullptr;
    io.ConfigInputTextCursorBlink = false;
    // The keys ImGui takes (a field, a menu open): Escape closes a menu, the arrows move in it.
    io.ConfigFlags |= ImGuiConfigFlags_NavEnableKeyboard;
    // Ctrl+Tab is the browser's (the next tab), not ImGui's window switcher.
    m_imgui->ConfigNavWindowingKeyNext = 0;
    m_imgui->ConfigNavWindowingKeyPrev = 0;
    auto& platform = ImGui::GetPlatformIO();
    platform.Platform_GetClipboardTextFn = read_clip;
    platform.Platform_SetClipboardTextFn = write_clip;
    ImGui_ImplWhitney_Init(m_window);
    Chrome::set_style(m_scale);

    m_width = whitney_width(m_window);
    m_height = whitney_height(m_window);
    place_views();

    m_notifier = Core::Notifier::construct(whitney_fd(m_window), Core::Notifier::Type::Read);
    m_notifier->on_activation = [this] { read_records(); };
    m_settle = Core::Timer::create_single_shot(600, [this] { changed(); });
    m_hide = Core::Timer::create_single_shot(HIDE_AFTER_MS, [this] {
        if (m_shown || m_tabs.is_empty())
            return;
        if (m_tabs[m_current].loading)
            m_hide->restart();
        else
            view().set_system_visibility_state(Web::HTML::VisibilityState::Hidden);
    });
}

BrowserWindow::~BrowserWindow()
{
    m_notifier->set_enabled(false);
    m_settle->stop();
    m_hide->stop();
    m_tabs.clear();
    auto* previous = ImGui::GetCurrentContext();
    ImGui::SetCurrentContext(m_imgui);
    ImGui_ImplWhitney_Shutdown();
    ImGui::DestroyContext(m_imgui);
    ImGui::SetCurrentContext(previous == m_imgui ? nullptr : previous);
    whitney_close(m_window);
}

WebContentView& BrowserWindow::new_tab(Web::HTML::ActivateTab activate_tab, Optional<URL::URL> const& url, RefPtr<WebView::WebContentClient> opener, u64 page_index)
{
    auto view = make<WebContentView>(m_window, move(opener), page_index);
    auto& page = *view;
    page.set_geometry(m_top, m_width, max(m_height - m_top - m_bottom, 1), m_scale);
    page.set_system_visibility_state(Web::HTML::VisibilityState::Hidden);
    hook(page);
    auto index = m_tabs.is_empty() ? 0 : m_current + 1;
    m_tabs.insert(index, Tab { move(view), m_next_id++, {}, {}, false });
    if (activate_tab == Web::HTML::ActivateTab::Yes)
        activate(index);
    if (url.has_value())
        page.load(*url);
    changed();
    return page;
}

void BrowserWindow::hook(WebContentView& page)
{
    auto* view = &page;
    page.on_paint = [this, view] {
        if (is_current(*view))
            changed();
    };
    page.on_title_change = [this, view](Utf16String const& title) {
        auto index = index_of(*view);
        if (!index.has_value())
            return;
        auto utf8 = title.to_utf8();
        m_tabs[*index].title = ByteString { utf8.bytes_as_string_view() };
        if (is_current(*view))
            set_title(m_tabs[*index].title);
        changed();
    };
    auto set_url = [this, view](URL::URL const& url) {
        if (auto index = index_of(*view); index.has_value())
            m_tabs[*index].url = url.serialize().to_byte_string();
        changed();
    };
    page.on_url_change = [set_url](URL::URL const& url) { set_url(url); };
    page.on_load_start = [this, view, set_url](URL::URL const& url, bool) {
        set_url(url);
        if (auto index = index_of(*view); index.has_value())
            m_tabs[*index].loading = true;
    };
    page.on_load_finish = [this, view](URL::URL const&) {
        if (auto index = index_of(*view); index.has_value())
            m_tabs[*index].loading = false;
        changed();
    };
    page.on_cursor_change = [this, view](Gfx::Cursor const& cursor) {
        if (is_current(*view))
            set_cursor(cursor);
    };
    page.on_link_hover = [this, view](URL::URL const& url) {
        if (!is_current(*view))
            return;
        m_hover = url.serialize().to_byte_string();
        changed();
    };
    page.on_link_unhover = [this, view] {
        if (!is_current(*view))
            return;
        m_hover = {};
        changed();
    };
    page.on_new_web_view = [this, view](Web::HTML::ActivateTab activate_tab, Web::HTML::WebViewHints, Optional<u64> page_index) -> String {
        if (page_index.has_value())
            return new_tab(activate_tab, {}, view->client(), *page_index).handle();
        return new_tab(activate_tab).handle();
    };
    page.on_activate_tab = [this, view] {
        if (auto index = index_of(*view); index.has_value())
            activate(*index);
    };
    page.on_close = [this, view] { request_close(*view); };
    page.on_find_in_page = [this, view](size_t index, Optional<size_t> const& total) {
        if (!is_current(*view))
            return;
        m_find_index = index;
        m_find_total = total;
        changed();
    };
    auto ask = [this, view](Dialog kind, String const& text, StringView default_ = {}) {
        m_questions.append({ view, kind, text.to_byte_string() });
        auto& prompt = m_questions.last().prompt;
        memcpy(prompt, default_.characters_without_null_termination(), min(default_.length(), sizeof prompt - 1));
        changed();
    };
    page.on_request_alert = [ask](String const& message) { ask(Dialog::Alert, message); };
    page.on_request_confirm = [ask](String const& message) { ask(Dialog::Confirm, message); };
    page.on_request_prompt = [ask](String const& message, String const& default_) { ask(Dialog::Prompt, message, default_); };
    page.on_request_select_dropdown = [this, view](Gfx::IntPoint position, i32, Vector<Web::HTML::SelectItem> items) {
        m_select_view = view;
        m_select_items = move(items);
        m_select_at = { position.x(), position.y() + m_top };
        m_open_select = true;
        changed();
    };
    page.on_request_file_picker = [this, view](Web::HTML::FileFilter const&, Web::HTML::AllowMultipleFiles multiple) {
        pick_files(*view, multiple == Web::HTML::AllowMultipleFiles::Yes);
    };
    // No colour dialog here: the page hears that none was chosen.
    page.on_request_color_picker = [view](Color) { view->color_picker_update({}, Web::HTML::ColorPickerUpdateState::Closed); };
    // A page's fullscreen (a video's): the page takes the whole window, the chrome gone until it ends.
    page.on_fullscreen_window = [this, view] { set_fullscreen(*view, true); };
    page.on_exit_fullscreen_window = [this, view] { set_fullscreen(*view, false); };
    for (auto* menu : { &page.page_context_menu(), &page.link_context_menu(), &page.image_context_menu(), &page.media_context_menu() }) {
        menu->on_activation = [this, view, menu](Gfx::IntPoint position) {
            m_context_view = view;
            m_context_menu = menu;
            m_context_at = { position.x(), position.y() + m_top };
            m_open_context = true;
            changed();
        };
    }
}

Optional<size_t> BrowserWindow::index_of(WebContentView const& view) const
{
    for (size_t i = 0; i < m_tabs.size(); ++i) {
        if (m_tabs[i].view.ptr() == &view)
            return i;
    }
    return {};
}

void BrowserWindow::activate(size_t index, bool from_bar)
{
    if (index >= m_tabs.size())
        return;
    if (index != m_current && m_current < m_tabs.size()) {
        m_tabs[m_current].view->set_system_visibility_state(Web::HTML::VisibilityState::Hidden);
        m_tabs[m_current].view->set_has_focus(false);
    }
    m_current = index;
    if (!from_bar)
        m_selecting = index;
    auto& tab = m_tabs[index];
    tab.view->set_system_visibility_state(m_shown ? Web::HTML::VisibilityState::Visible : Web::HTML::VisibilityState::Hidden);
    tab.view->set_has_focus(true);
    // A tab without a title yet leaves the window's own name, which a manager places it by (cher's
    // `place Ladybird 2`): a window's first title is the one it goes by.
    set_title(tab.title.is_empty() ? "Ladybird"sv : tab.title.view());
    m_hover = {};
    m_find_total = {};
    if (m_finding && m_find[0])
        tab.view->find_in_page(string_of(m_find));
    changed();
}

void BrowserWindow::pick_files(WebContentView& view, bool multiple)
{
    // adele, cher's file picker, chooses: `adele pick` prints the paths picked, one a line, nothing
    // where cancelled. Its output is read as it comes, so this window goes on drawing meanwhile.
    if (m_picker) {
        view.file_picker_closed({});
        return;
    }
    m_picker = popen(multiple ? "adele pick --multiple" : "adele pick", "r");
    if (!m_picker) {
        view.file_picker_closed({});
        return;
    }
    m_picker_view = &view;
    m_picked.clear();
    m_picker_notifier = Core::Notifier::construct(fileno(m_picker), Core::Notifier::Type::Read);
    m_picker_notifier->on_activation = [this] {
        char bytes[4096];
        auto count = read(fileno(m_picker), bytes, sizeof bytes);
        if (count > 0) {
            m_picked.append(StringView { bytes, static_cast<size_t>(count) });
            return;
        }
        m_picker_notifier->set_enabled(false);
        pclose(m_picker);
        m_picker = nullptr;
        Vector<Web::HTML::SelectedFile> files;
        for (auto path : m_picked.string_view().split_view('\n')) {
            auto file = Core::File::open(path, Core::File::OpenMode::Read);
            if (file.is_error())
                continue;
            auto contents = file.value()->read_until_eof();
            if (!contents.is_error())
                files.empend(ByteString { LexicalPath::basename(path) }, contents.release_value());
        }
        if (m_picker_view && index_of(*m_picker_view).has_value())
            m_picker_view->file_picker_closed(move(files));
        m_picker_view = nullptr;
    };
}

void BrowserWindow::request_close(WebContentView& view)
{
    Core::deferred_invoke([weak = make_weak_ptr(), view = &view] {
        if (!weak)
            return;
        if (auto index = weak->index_of(*view); index.has_value())
            weak->close_tab(*index);
    });
}

void BrowserWindow::close_tab(size_t index)
{
    auto* view = m_tabs[index].view.ptr();
    WebView::Application::history_store().record_closed_tab(view->url());
    if (m_context_view == view)
        m_context_view = nullptr, m_context_menu = nullptr;
    if (m_select_view == view)
        m_select_view = nullptr;
    m_questions.remove_all_matching([&](auto const& question) { return question.view == view; });
    m_tabs.remove(index);
    if (m_tabs.is_empty()) {
        m_notifier->set_enabled(false);
        if (on_close)
            on_close();
        return;
    }
    if (index < m_current || m_current >= m_tabs.size())
        --m_current;
    // The one current is gone: its neighbour shows (activate's hiding the current skipped).
    auto current = m_current;
    m_current = m_tabs.size();
    activate(current);
}

void BrowserWindow::reopen_closed_tab()
{
    auto entry = WebView::Application::history_store().pop_most_recently_closed_entry();
    if (!entry.has_value() || entry->urls.is_empty())
        return;
    if (entry->was_window) {
        if (auto result = Application::the().new_window(entry->urls); result.is_error())
            warnln("ladybird: no new window: {}", result.error());
        return;
    }
    new_tab(Web::HTML::ActivateTab::Yes, entry->urls.first());
}

void BrowserWindow::open_find()
{
    m_finding = true;
    m_focus_find = true;
    changed();
}

void BrowserWindow::close_find()
{
    m_finding = false;
    m_editing_find = false;
    m_find_total = {};
    view().find_in_page({});
    changed();
}

void BrowserWindow::set_fullscreen(WebContentView& view, bool fullscreen)
{
    m_fullscreen = fullscreen;
    view.set_is_fullscreen(fullscreen ? Web::ViewportIsFullscreen::Yes : Web::ViewportIsFullscreen::No);
    m_top = -1;  // The views placed again: the whole window, or below the chrome.
    place_views();
    changed();
}

void BrowserWindow::resize(int width, int height, u32 scale)
{
    m_width = width;
    m_height = height;
    if (scale != 0 && scale / 1000.0f != m_scale) {
        m_scale = scale / 1000.0f;
        Chrome::set_style(m_scale);
    }
    m_top = 0;
    place_views();
}

void BrowserWindow::place_views()
{
    auto const& style = ImGui::GetStyle();
    auto row = style.FontSizeBase * style.FontScaleMain * style.FontScaleDpi + style.FramePadding.y * 2;
    int rows = WebView::Application::settings().show_bookmarks_bar() ? 3 : 2;
    auto top = m_fullscreen ? 0 : static_cast<int>(ceilf(style.WindowPadding.y * 2 + row * rows + style.ItemSpacing.y * (rows - 1)));
    auto bottom = m_finding && !m_fullscreen ? static_cast<int>(ceilf(style.WindowPadding.y * 2 + row)) : 0;
    if (top == m_top && bottom == m_bottom)
        return;
    m_top = top;
    m_bottom = bottom;
    for (auto& tab : m_tabs)
        tab.view->set_geometry(m_top, m_width, max(m_height - m_top - m_bottom, 1), m_scale);
    m_dirty = true;
}

bool BrowserWindow::chrome_has_input() const
{
    // The fields' own state as the last frame left it, not ImGui's WantTextInput, which follows a
    // frame later: keys typed in between belong to the field just focused, or to the page just left.
    return m_editing_address || m_editing_find || m_focus_address || m_focus_find
        || m_open_menu || m_open_context || m_open_select
        || !m_questions.is_empty() || ImGui::IsPopupOpen("", ImGuiPopupFlags_AnyPopupId | ImGuiPopupFlags_AnyPopupLevel);
}

void BrowserWindow::read_records()
{
    CurrentContext context { m_imgui };
    whitney_record records[32];
    int count;
    while ((count = whitney_read(m_window, records, 32)) > 0) {
        for (int i = 0; i < count; ++i) {
            auto const& record = records[i];
            switch (record.type) {
            case KEY:
                key(record);
                break;
            case TEXT:
                if (hold(record))
                    break;
                if (chrome_has_input())
                    ImGui_ImplWhitney_ProcessRecord(&record);
                else
                    view().text(record);
                changed();
                break;
            case FOCUS:
                ImGui_ImplWhitney_ProcessRecord(&record);
                view().set_has_focus(record.action != 0);
                if (record.action != 0)
                    Application::the().set_active_window(*this);
                changed();
                break;
            case SHOWN:
                // A page hidden (its window on another workspace) is not painted, as a browser's
                // background tab; but only HIDE_AFTER_MS after its load, so that its last paints (a
                // web font's text) are in the window when its workspace is shown again.
                m_shown = record.action != 0;
                if (m_shown) {
                    m_hide->stop();
                    view().set_system_visibility_state(Web::HTML::VisibilityState::Visible);
                } else {
                    m_hide->restart();
                }
                // A frame waiting for FRAME, which a hidden window is not told: drawn now.
                if (!m_shown && m_dirty)
                    changed();
                break;
            case POINTER:
                pointer(record);
                break;
            case SCROLL:
                if (m_pointer_on_chrome || chrome_has_input()) {
                    ImGui_ImplWhitney_ProcessRecord(&record);
                    changed();
                } else {
                    view().scroll(record);
                }
                break;
            case RESIZE:
                if (record.x > 0 && record.y > 0 && whitney_resize(m_window, record.x, record.y) == 0)
                    resize(record.x, record.y, record.a);
                changed();
                break;
            case CLOSE:
                m_notifier->set_enabled(false);
                if (on_close)
                    on_close();
                return;
            case FRAME:
                m_waiting = false;
                if (m_dirty)
                    draw_frame();
                break;
            default:
                break;
            }
        }
    }
}

void BrowserWindow::key(whitney_record const& record)
{
    bool press = record.action != KEY_RELEASE;
    if (press)
        Application::the().set_active_window(*this);
    // Escape ends a page's fullscreen, as in any browser.
    if (press && m_fullscreen && StringView { reinterpret_cast<char const*>(record.data), record.key_length } == "Escape"sv) {
        view().exit_fullscreen();
        set_fullscreen(view(), false);
        return;
    }
    if (press && shortcut(record)) {
        changed();
        return;
    }
    if (hold(record))
        return;
    // ImGui hears every release (a key it saw pressed must not stay down in it) and the presses
    // while it takes the keys; the page the rest.
    bool chrome = chrome_has_input();
    if (!press || chrome)
        ImGui_ImplWhitney_ProcessRecord(&record);
    if (!chrome)
        view().key(record);
    if (chrome)
        changed();
}

void BrowserWindow::pointer(whitney_record const& record)
{
    bool press = record.action == POINTER_PRESS, release = record.action == POINTER_RELEASE;
    if (press)
        Application::the().set_active_window(*this);
    m_pointer_y = record.y;
    bool was_on_chrome = m_pointer_on_chrome;
    m_pointer_on_chrome = record.y < m_top || record.y >= m_height - m_bottom;
    bool popup = ImGui::IsPopupOpen("", ImGuiPopupFlags_AnyPopupId | ImGuiPopupFlags_AnyPopupLevel) || !m_questions.is_empty();
    ImGui_ImplWhitney_ProcessRecord(&record);
    bool page = !popup && (m_page_pressed || (!m_pointer_on_chrome && !(press && ImGui::GetIO().WantCaptureMouse)));
    if (page)
        view().pointer(record);
    if (press && page)
        m_page_pressed = true;
    if (release)
        m_page_pressed = false;
    if (popup || m_pointer_on_chrome || was_on_chrome || press || release) {
        changed();
        m_settle->restart();
    }
}

bool BrowserWindow::shortcut(whitney_record const& record)
{
    StringView key { reinterpret_cast<char const*>(record.data), record.key_length };
    StringView code { reinterpret_cast<char const*>(record.data) + record.key_length, record.code_length };
    auto modifiers = record.modifiers & (SHIFT | CONTROL | ALT | META);
    bool none = modifiers == 0, control = modifiers == CONTROL, control_shift = modifiers == (CONTROL | SHIFT), alt = modifiers == ALT;
    auto letter = [&](char c) { return code.length() == 4 && code.starts_with("Key"sv) && code[3] == c; };
    auto& app = WebView::Application::the();
    auto& current = view();

    if ((control && letter('L')) || (alt && letter('D')) || (none && key == "F6"sv)) {
        m_focus_address = true;
    } else if (control && letter('T')) {
        new_tab(Web::HTML::ActivateTab::Yes, WebView::Application::settings().new_tab_page_url());
        m_focus_address = true;
    } else if (control_shift && letter('T')) {
        reopen_closed_tab();
    } else if (control && letter('W')) {
        request_close(current);
    } else if (control && letter('N')) {
        if (auto result = Application::the().new_window({}); result.is_error())
            warnln("ladybird: no new window: {}", result.error());
    } else if ((control && (key == "Tab"sv || key == "PageDown"sv))) {
        activate((m_current + 1) % m_tabs.size());
    } else if ((control_shift && key == "Tab"sv) || (control && key == "PageUp"sv)) {
        activate((m_current + m_tabs.size() - 1) % m_tabs.size());
    } else if (control && code.length() == 6 && code.starts_with("Digit"sv) && code[5] >= '1' && code[5] <= '9') {
        activate(code[5] == '9' ? m_tabs.size() - 1 : min<size_t>(code[5] - '1', m_tabs.size() - 1));
    } else if ((control && letter('R')) || (none && key == "F5"sv)) {
        app.reload_action().activate();
    } else if (alt && key == "ArrowLeft"sv) {
        current.navigate_back_action().activate();
    } else if (alt && key == "ArrowRight"sv) {
        current.navigate_forward_action().activate();
    } else if (control && letter('F')) {
        open_find();
    } else if (m_finding && ((none && key == "F3"sv) || (control && letter('G')))) {
        current.find_in_page_next_match();
    } else if (m_finding && ((modifiers == SHIFT && key == "F3"sv) || (control_shift && letter('G')))) {
        current.find_in_page_previous_match();
    } else if ((control || control_shift) && (code == "Equal"sv || code == "NumpadAdd"sv)) {
        current.zoom_in();
    } else if (control && (code == "Minus"sv || code == "NumpadSubtract"sv)) {
        current.zoom_out();
    } else if (control && (code == "Digit0"sv || code == "Numpad0"sv)) {
        current.reset_zoom();
    } else if (control && letter('D')) {
        current.toggle_bookmark_action().activate();
    } else {
        return false;
    }
    return true;
}

bool BrowserWindow::hold(whitney_record const& record)
{
    if (!m_focus_address && !m_focus_find && !m_focus_prompt)
        return false;
    m_held.append(record);
    changed();
    return true;
}

void BrowserWindow::release_held()
{
    for (auto const& record : m_held)
        ImGui_ImplWhitney_ProcessRecord(&record);
    m_held.clear();
    m_focus_frames = 0;
    m_dirty = true;
}

void BrowserWindow::changed()
{
    // Hidden (its workspace not shown), the manager shows none of its frames and tells it no FRAME:
    // it draws as things change (rarely: a hidden page does not paint), so that the window holds
    // its page when its workspace is shown.
    m_dirty = true;
    if ((!m_waiting || !m_shown) && !m_drawing)
        draw_frame();
}

void BrowserWindow::draw_frame()
{
    // Its last tab closed: the window goes once the event loop comes back to the application.
    if (m_tabs.is_empty())
        return;
    m_dirty = false;
    m_drawing = true;
    CurrentContext context { m_imgui };
    place_views();
    ImGui_ImplWhitney_NewFrame();
    ImGui::NewFrame();

    if (!m_fullscreen) {
        ImGui::SetNextWindowPos({ 0, 0 });
        ImGui::SetNextWindowSize({ static_cast<float>(m_width), static_cast<float>(m_top) });
        ImGui::Begin("chrome", nullptr, PIECE);
        draw_tabs();
        draw_toolbar();
        if (WebView::Application::settings().show_bookmarks_bar())
            draw_bookmarks();
        ImGui::End();
    }
    if (m_finding && !m_fullscreen)
        draw_find();
    draw_menu();
    draw_page_popups();
    draw_hover();
    ImGui::Render();
    m_drawing = false;
    // ImGui spreads a key's press and release over frames: more frames until it has taken them all.
    // The shade under a question comes over frames as well.
    if (m_imgui->InputEventsQueue.Size > 0 || m_focus_address || m_focus_find || m_focus_prompt || (m_asked && m_imgui->DimBgRatio < 1))
        m_dirty = true;
    view().draw();
    ImGui_ImplWhitney_DrawData(ImGui::GetDrawData());
    whitney_present(m_window, 0, 0, m_width, m_height);
    m_waiting = true;
}

static ByteString tab_label(ByteString const& title)
{
    if (title.is_empty())
        return "New Tab";
    // At most TAB_TITLE characters; "##" would end ImGui's label.
    StringBuilder label;
    size_t count = 0;
    for (auto code_point : Utf8View { title.view() }) {
        if (count++ == TAB_TITLE) {
            label.append("…"sv);
            break;
        }
        label.append_code_point(code_point == '#' ? 0xFF03 : code_point);
    }
    return label.to_byte_string();
}

void BrowserWindow::draw_tabs()
{
    auto const& style = ImGui::GetStyle();
    // The tab bar's ground, darker than the toolbar that the current tab opens onto.
    ImGui::GetWindowDrawList()->AddRectFilled({ 0, 0 }, { static_cast<float>(m_width), style.WindowPadding.y + ImGui::GetFrameHeight() }, ImGui::GetColorU32(ImGuiCol_Tab));
    if (m_selecting.has_value() && *m_selecting >= m_tabs.size())
        m_selecting.clear();
    if (!ImGui::BeginTabBar("tabs", ImGuiTabBarFlags_FittingPolicyShrink | ImGuiTabBarFlags_NoTooltip))
        return;
    Optional<size_t> chosen;
    WebContentView* closing = nullptr;
    for (size_t i = 0; i < m_tabs.size(); ++i) {
        auto& tab = m_tabs[i];
        auto label = ByteString::formatted("{}###{}", tab_label(tab.title), tab.id);
        bool open = true;
        if (tab.loading)
            ImGui::PushStyleColor(ImGuiCol_Text, ImGui::GetStyleColorVec4(ImGuiCol_TextDisabled));
        bool selecting = m_selecting.has_value() && *m_selecting == i;
        bool selected = ImGui::BeginTabItem(label.characters(), &open, selecting ? ImGuiTabItemFlags_SetSelected : 0);
        if (tab.loading)
            ImGui::PopStyleColor();
        if (ImGui::IsItemHovered() && ImGui::IsMouseReleased(ImGuiMouseButton_Middle))
            open = false;
        ImGui::SetItemTooltip("%s", tab.title.characters());
        if (selected) {
            ImGui::EndTabItem();
            if (selecting)
                m_selecting.clear();
            else if (!m_selecting.has_value() && i != m_current)
                chosen = i;
        }
        if (!open)
            closing = tab.view.ptr();
    }
    if (ImGui::TabItemButton("+", ImGuiTabItemFlags_Trailing | ImGuiTabItemFlags_NoTooltip)) {
        new_tab(Web::HTML::ActivateTab::Yes, WebView::Application::settings().new_tab_page_url());
        m_focus_address = true;
    }
    ImGui::EndTabBar();
    if (m_selecting.has_value())
        m_dirty = true;  // The tab bar selects it in the next frame.
    if (chosen.has_value())
        activate(*chosen, true);
    if (closing)
        request_close(*closing);
}

void BrowserWindow::draw_toolbar()
{
    auto& app = WebView::Application::the();
    auto& current = view();
    auto const& style = ImGui::GetStyle();

    Chrome::button(Chrome::BACK, current.navigate_back_action());
    ImGui::SameLine();
    Chrome::button(Chrome::FORWARD, current.navigate_forward_action());
    ImGui::SameLine();
    Chrome::button(Chrome::RELOAD, app.reload_action());
    ImGui::SameLine();

    auto icon = ImGui::GetFrameHeight();
    ImGui::SetNextItemWidth(max(ImGui::GetContentRegionAvail().x - (icon + style.ItemSpacing.x) * 2, 64.0f));
    if (!m_editing_address) {
        auto const& url = m_tabs[m_current].url;
        auto length = min(url.length(), sizeof m_address - 1);
        memcpy(m_address, url.characters(), length);
        m_address[length] = 0;
    }
    // Asked once: ImGui takes a frame or two to activate it, and asking again starts over.
    if (m_focus_address && m_focus_frames == 0)
        ImGui::SetKeyboardFocusHere();
    if (ImGui::InputTextWithHint("##address", "Search or enter address", m_address, sizeof m_address, ImGuiInputTextFlags_EnterReturnsTrue | ImGuiInputTextFlags_AutoSelectAll)) {
        if (auto url = WebView::sanitize_url(StringView { m_address, strlen(m_address) }, WebView::Application::settings().search_engine()); url.has_value())
            current.load(url.release_value());
    }
    m_editing_address = ImGui::IsItemActive();
    if (m_focus_address && (m_editing_address || ++m_focus_frames > FOCUS_FRAMES)) {
        m_focus_address = false;
        release_held();
    }
    ImGui::SameLine();

    auto& star = current.toggle_bookmark_action();
    Chrome::button(star.engaged() ? Chrome::STAR : Chrome::STAR_EMPTY, star);
    ImGui::SameLine();
    if (Chrome::icon_button(Chrome::MENU))
        m_open_menu = true;
    ImGui::SetItemTooltip("Menu");
}

void BrowserWindow::draw_bookmarks()
{
    // The bookmarks menu's bookmarks and folders, its own actions (manage, toggle) left out.
    for (auto& entry : WebView::Application::the().bookmarks_menu().items()) {
        entry.visit(
            [](NonnullRefPtr<WebView::Action>& action) {
                if (action->id() != WebView::ActionID::BookmarkItem)
                    return;
                ImGui::PushID(action.ptr());
                if (ImGui::Button(ByteString { action->text() }.characters()))
                    action->activate();
                ImGui::PopID();
                ImGui::SameLine();
            },
            [](NonnullRefPtr<WebView::Menu>& folder) {
                ImGui::PushID(folder.ptr());
                auto label = ByteString::formatted("{} {}", Chrome::glyph(Chrome::FOLDER), folder->title());
                if (ImGui::Button(label.characters()))
                    ImGui::OpenPopup("folder");
                if (ImGui::BeginPopup("folder")) {
                    Chrome::items(*folder);
                    ImGui::EndPopup();
                }
                ImGui::PopID();
                ImGui::SameLine();
            },
            [](WebView::Separator) {});
    }
    ImGui::NewLine();
}

void BrowserWindow::draw_find()
{
    auto& current = view();
    ImGui::SetNextWindowPos({ 0, static_cast<float>(m_height - m_bottom) });
    ImGui::SetNextWindowSize({ static_cast<float>(m_width), static_cast<float>(m_bottom) });
    ImGui::Begin("find", nullptr, PIECE);
    if (m_focus_find && m_focus_frames == 0)
        ImGui::SetKeyboardFocusHere();
    ImGui::SetNextItemWidth(320 * m_scale);
    bool entered = ImGui::InputTextWithHint("##find", "Find in page", m_find, sizeof m_find, ImGuiInputTextFlags_EnterReturnsTrue);
    m_editing_find = ImGui::IsItemActive();
    if (m_focus_find && (m_editing_find || ++m_focus_frames > FOCUS_FRAMES)) {
        m_focus_find = false;
        release_held();
    }
    if (ImGui::IsItemEdited())
        current.find_in_page(string_of(m_find));
    if (entered) {
        if (ImGui::GetIO().KeyShift)
            current.find_in_page_previous_match();
        else
            current.find_in_page_next_match();
        m_focus_find = true;
    }
    if (ImGui::IsItemDeactivated() && ImGui::IsKeyPressed(ImGuiKey_Escape))
        close_find();
    ImGui::SameLine();
    if (Chrome::icon_button(Chrome::UP))
        current.find_in_page_previous_match();
    ImGui::SetItemTooltip("Previous match");
    ImGui::SameLine();
    if (Chrome::icon_button(Chrome::DOWN))
        current.find_in_page_next_match();
    ImGui::SetItemTooltip("Next match");
    ImGui::SameLine();
    if (m_find_total.has_value()) {
        if (*m_find_total == 0)
            ImGui::TextDisabled("No matches");
        else
            ImGui::TextUnformatted(ByteString::formatted("{} of {}", m_find_index + 1, *m_find_total).characters());
        ImGui::SameLine();
    }
    if (Chrome::icon_button(Chrome::CLOSE))
        close_find();
    ImGui::SetItemTooltip("Close");
    ImGui::End();
}

void BrowserWindow::draw_menu()
{
    auto& app = WebView::Application::the();
    if (m_open_menu) {
        ImGui::OpenPopup("menu");
        m_open_menu = false;
    }
    // Below the menu button, at the window's right edge.
    ImGui::SetNextWindowPos({ static_cast<float>(m_width), static_cast<float>(m_top) }, ImGuiCond_Appearing, { 1, 0 });
    if (!ImGui::BeginPopup("menu"))
        return;
    if (ImGui::MenuItem("New Tab", "Ctrl+T")) {
        new_tab(Web::HTML::ActivateTab::Yes, WebView::Application::settings().new_tab_page_url());
        m_focus_address = true;
    }
    if (ImGui::MenuItem("New Window", "Ctrl+N")) {
        if (auto result = Application::the().new_window({}); result.is_error())
            warnln("ladybird: no new window: {}", result.error());
    }
    if (ImGui::MenuItem("Reopen Closed Tab", "Ctrl+Shift+T", false, WebView::Application::history_store().has_recently_closed_entries()))
        reopen_closed_tab();
    if (ImGui::MenuItem("Close Tab", "Ctrl+W"))
        request_close(view());
    ImGui::Separator();
    if (ImGui::BeginMenu("Edit")) {
        Chrome::item(app.cut_selection_action(), "Ctrl+X");
        Chrome::item(app.copy_selection_action(), "Ctrl+C");
        Chrome::item(app.paste_action(), "Ctrl+V");
        Chrome::item(app.select_all_action(), "Ctrl+A");
        ImGui::Separator();
        if (ImGui::MenuItem("Find in Page", "Ctrl+F"))
            open_find();
        ImGui::Separator();
        Chrome::item(app.open_settings_page_action());
        ImGui::EndMenu();
    }
    if (ImGui::BeginMenu("View")) {
        if (ImGui::MenuItem("Next Tab", "Ctrl+Tab"))
            activate((m_current + 1) % m_tabs.size());
        if (ImGui::MenuItem("Previous Tab", "Ctrl+Shift+Tab"))
            activate((m_current + m_tabs.size() - 1) % m_tabs.size());
        ImGui::Separator();
        Chrome::submenu(app.zoom_menu());
        ImGui::Separator();
        Chrome::submenu(app.color_scheme_menu());
        Chrome::submenu(app.contrast_menu());
        Chrome::submenu(app.motion_menu());
        ImGui::EndMenu();
    }
    Chrome::submenu(app.bookmarks_menu());
    Chrome::submenu(app.history_menu());
    Chrome::submenu(app.inspect_menu());
    Chrome::submenu(app.debug_menu());
    if (ImGui::BeginMenu("Help")) {
        Chrome::item(app.open_about_page_action());
        ImGui::EndMenu();
    }
    ImGui::EndPopup();
}

void BrowserWindow::draw_page_popups()
{
    auto alive = [this](WebContentView* view) { return view && index_of(*view).has_value(); };

    // The page's context menus (page, link, image, media), Ladybird's own.
    if (m_open_context) {
        ImGui::OpenPopup("context");
        m_open_context = false;
    }
    ImGui::SetNextWindowPos({ static_cast<float>(m_context_at.x()), static_cast<float>(m_context_at.y()) }, ImGuiCond_Appearing);
    if (alive(m_context_view) && m_context_menu && ImGui::BeginPopup("context")) {
        Chrome::items(*m_context_menu);
        ImGui::EndPopup();
    }

    // A <select>'s options.
    if (m_open_select) {
        ImGui::OpenPopup("select");
        m_open_select = false;
    }
    ImGui::SetNextWindowPos({ static_cast<float>(m_select_at.x()), static_cast<float>(m_select_at.y()) }, ImGuiCond_Appearing);
    if (ImGui::BeginPopup("select")) {
        Optional<u32> chosen;
        auto option = [&](Web::HTML::SelectItemOption const& item) {
            ImGui::PushID(static_cast<int>(item.id));
            if (ImGui::Selectable(item.label.to_byte_string().characters(), item.selected, item.disabled ? ImGuiSelectableFlags_Disabled : 0))
                chosen = item.id;
            ImGui::PopID();
        };
        for (auto const& item : m_select_items) {
            item.visit(
                [&](Web::HTML::SelectItemOption const& each) { option(each); },
                [&](Web::HTML::SelectItemOptionGroup const& group) {
                    ImGui::TextDisabled("%s", group.label.to_byte_string().characters());
                    ImGui::Indent();
                    for (auto const& each : group.items)
                        option(each);
                    ImGui::Unindent();
                },
                [](Web::HTML::SelectItemSeparator const&) { ImGui::Separator(); });
        }
        if (chosen.has_value()) {
            if (alive(m_select_view))
                m_select_view->select_dropdown_closed(chosen);
            m_select_view = nullptr;
            ImGui::CloseCurrentPopup();
        }
        ImGui::EndPopup();
    } else if (m_select_view) {
        // Closed with no choice (Escape, a click elsewhere).
        if (alive(m_select_view))
            m_select_view->select_dropdown_closed({});
        m_select_view = nullptr;
    }

    // The pages' alerts, confirms and prompts, one at a time as they came, each over its own tab.
    if (!m_questions.is_empty() && m_asked != m_questions.first().view) {
        ImGui::OpenPopup("dialog");
        m_asked = m_questions.first().view;
        activate(*index_of(*m_asked));
        // What was typed for a field below is not the page's answer; ImGui still hears its keys released.
        m_held.remove_all_matching([](auto const& record) { return record.type != KEY || record.action != KEY_RELEASE; });
        m_focus_address = m_focus_find = false;
        m_focus_prompt = m_questions.first().kind == Dialog::Prompt;
        m_focus_frames = 0;
    }
    ImGui::SetNextWindowPos({ m_width / 2.0f, m_height / 3.0f }, ImGuiCond_Appearing, { 0.5f, 0.5f });
    if (!ImGui::BeginPopupModal("dialog", nullptr, ImGuiWindowFlags_AlwaysAutoResize | ImGuiWindowFlags_NoTitleBar))
        return;
    bool gone = m_questions.is_empty() || m_questions.first().view != m_asked;  // Its tab closed.
    Optional<bool> answer;
    if (!gone) {
        auto& question = m_questions.first();
        ImGui::PushTextWrapPos(480 * m_scale);
        ImGui::TextUnformatted(question.text.characters());
        ImGui::PopTextWrapPos();
        if (question.kind == Dialog::Prompt) {
            if (m_focus_prompt && m_focus_frames == 0)
                ImGui::SetKeyboardFocusHere();
            ImGui::SetNextItemWidth(480 * m_scale);
            if (ImGui::InputText("##prompt", question.prompt, sizeof question.prompt, ImGuiInputTextFlags_EnterReturnsTrue))
                answer = true;
            if (m_focus_prompt && (ImGui::IsItemActive() || ++m_focus_frames > FOCUS_FRAMES)) {
                m_focus_prompt = false;
                release_held();
            }
        } else if (ImGui::IsKeyPressed(ImGuiKey_Enter) || ImGui::IsKeyPressed(ImGuiKey_KeypadEnter)) {
            answer = true;
        }
        if (ImGui::Button("OK"))
            answer = true;
        if (question.kind != Dialog::Alert) {
            ImGui::SameLine();
            if (ImGui::Button("Cancel") || ImGui::IsKeyPressed(ImGuiKey_Escape))
                answer = false;
        } else if (ImGui::IsKeyPressed(ImGuiKey_Escape)) {
            answer = true;
        }
    }
    if (gone || answer.has_value()) {
        m_asked = nullptr;
        if (m_focus_prompt) {
            m_focus_prompt = false;
            release_held();
        }
        ImGui::CloseCurrentPopup();
        m_dirty = true;  // The next question's frame.
    }
    ImGui::EndPopup();
    if (answer.has_value()) {
        auto question = m_questions.take_first();
        if (question.kind == Dialog::Alert)
            question.view->alert_closed();
        else if (question.kind == Dialog::Confirm)
            question.view->confirm_closed(*answer);
        else
            question.view->prompt_closed(*answer ? Optional<String> { string_of(question.prompt) } : Optional<String> {});
    }
}

void BrowserWindow::draw_hover()
{
    // A link's address under the pointer, at the page's bottom left.
    if (m_hover.is_empty())
        return;
    ImGui::SetNextWindowPos({ 0, static_cast<float>(m_height - m_bottom) }, ImGuiCond_Always, { 0, 1 });
    ImGui::Begin("hover", nullptr, PIECE | ImGuiWindowFlags_NoInputs | ImGuiWindowFlags_AlwaysAutoResize | ImGuiWindowFlags_NoFocusOnAppearing);
    ImGui::TextUnformatted(m_hover.characters());
    ImGui::End();
}

void BrowserWindow::set_title(StringView title)
{
    // A ctl line: no line breaks in it.
    StringBuilder line;
    line.append("title "sv);
    for (auto character : title)
        line.append(character == '\n' || character == '\r' ? ' ' : character);
    whitney_command(m_window, line.to_byte_string().characters());
}

void BrowserWindow::set_cursor(Gfx::Cursor const& cursor)
{
    auto name = cursor.visit(
        [](Gfx::StandardCursor standard) -> StringView {
            switch (standard) {
            case Gfx::StandardCursor::Hidden:
                return "hidden"sv;
            case Gfx::StandardCursor::IBeam:
                return "text"sv;
            case Gfx::StandardCursor::Crosshair:
                return "crosshair"sv;
            case Gfx::StandardCursor::Hand:
                return "pointer"sv;
            case Gfx::StandardCursor::ResizeHorizontal:
            case Gfx::StandardCursor::ResizeColumn:
                return "ew-resize"sv;
            case Gfx::StandardCursor::ResizeVertical:
            case Gfx::StandardCursor::ResizeRow:
                return "ns-resize"sv;
            case Gfx::StandardCursor::ResizeDiagonalTLBR:
                return "nwse-resize"sv;
            case Gfx::StandardCursor::ResizeDiagonalBLTR:
                return "nesw-resize"sv;
            case Gfx::StandardCursor::Move:
                return "move"sv;
            case Gfx::StandardCursor::Wait:
                return "wait"sv;
            case Gfx::StandardCursor::Disallowed:
                return "not-allowed"sv;
            case Gfx::StandardCursor::Help:
                return "help"sv;
            default:
                return "default"sv;
            }
        },
        [](Gfx::ImageCursor const&) -> StringView { return "default"sv; });
    if (name == m_cursor)
        return;
    m_cursor = name;
    whitney_command(m_window, ByteString::formatted("cursor {}", name).characters());
}

}
