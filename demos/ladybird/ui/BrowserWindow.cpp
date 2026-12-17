/*
 * SPDX-License-Identifier: BSD-2-Clause
 */

#include <AK/StringBuilder.h>
#include <LibCore/EventLoop.h>
#include <LibGfx/Cursor.h>
#include <LibWeb/HTML/VisibilityState.h>
#include <LibWebView/Application.h>
#include <LibWebView/URL.h>
#include <UI/Dolly/BrowserWindow.h>
#include <UI/Dolly/Keys.h>

namespace Ladybird {

// whitney's records (whitney.h).
static constexpr u32 KEY = 1, TEXT = 2, FOCUS = 4, POINTER = 6, SCROLL = 7, RESIZE = 12, CLOSE = 64, FRAME = 65, SHOWN = 67;
static constexpr u32 KEY_RELEASE = 0;

// The terminal's palette, as cher's (RGBA words, red in the low byte).
static constexpr u32 CHROME = 0xFF262626, TEXT_COLOUR = 0xFFD7E3E8, ACCENT = 0xFF5CD4F2, QUIET = 0xFF6C7377;
static constexpr int CHROME_LINES = 16;  // The address's text, in pixels at scale 1; the chrome is 1.5 lines.

ErrorOr<NonnullOwnPtr<BrowserWindow>> BrowserWindow::create(Vector<URL::URL> const& urls)
{
    auto* window = whitney_open("Ladybird", 1280, 800);
    if (!window)
        return Error::from_string_literal("whitney: no window");
    return adopt_own(*new BrowserWindow(window, urls));
}

BrowserWindow::BrowserWindow(whitney_window* window, Vector<URL::URL> const& urls)
    : m_window(window)
{
    // It fills the screen below the manager's bar: the manager says the size (RESIZE).
    whitney_command(m_window, "fill 1");
    m_view = make<WebContentView>(m_window);
    m_view->on_paint = [this] { changed(); };
    m_view->on_title_change = [this](Utf16String const& title) {
        auto utf8 = title.to_utf8();
        set_title(utf8.bytes_as_string_view());
    };
    m_view->on_url_change = [this](URL::URL const& url) {
        m_address = url.serialize().to_byte_string();
        changed();
    };
    m_view->on_load_start = [this](URL::URL const& url, bool) {
        m_address = url.serialize().to_byte_string();
        m_loading = true;
        changed();
    };
    m_view->on_load_finish = [this](URL::URL const&) {
        m_loading = false;
        changed();
    };
    m_view->on_cursor_change = [this](Gfx::Cursor const& cursor) { set_cursor(cursor); };
    // Shown until the manager says otherwise (SHOWN 0, its window on another workspace): a page
    // starts hidden, and a hidden one does not paint.
    m_view->set_system_visibility_state(Web::HTML::VisibilityState::Visible);
    resize(whitney_width(m_window), whitney_height(m_window), 0);

    m_notifier = Core::Notifier::construct(whitney_fd(m_window), Core::Notifier::Type::Read);
    m_notifier->on_activation = [this] { read_records(); };

    m_view->load(urls.is_empty() ? WebView::Application::settings().new_tab_page_url() : urls.first());
    changed();
}

BrowserWindow::~BrowserWindow()
{
    m_notifier->set_enabled(false);
    m_view = nullptr;
    whitney_close(m_window);
}

void BrowserWindow::resize(int width, int height, u32 scale)
{
    if (scale != 0)
        m_scale = scale / 1000.0;
    m_width = width;
    m_height = height;
    m_chrome = static_cast<int>(CHROME_LINES * m_scale * 1.5);
    m_view->set_geometry(m_chrome, width, max(height - m_chrome, 1), m_scale);
    m_dirty = true;
}

void BrowserWindow::read_records()
{
    whitney_record records[32];
    int count;
    while ((count = whitney_read(m_window, records, 32)) > 0) {
        for (int i = 0; i < count; ++i) {
            auto const& record = records[i];
            switch (record.type) {
            case KEY:
                if (!chrome_key(record))
                    m_view->key(record);
                break;
            case TEXT:
                if (m_editing)
                    edit(record, {});
                else
                    m_view->text(record);
                break;
            case FOCUS:
                m_view->set_has_focus(record.action != 0);
                break;
            case SHOWN:
                // A page hidden (its window on another workspace) is not painted, as a browser's
                // background tab.
                m_view->set_system_visibility_state(record.action != 0 ? Web::HTML::VisibilityState::Visible : Web::HTML::VisibilityState::Hidden);
                break;
            case POINTER:
                m_view->pointer(record);
                break;
            case SCROLL:
                m_view->scroll(record);
                break;
            case RESIZE:
                if (record.x > 0 && record.y > 0 && whitney_resize(m_window, record.x, record.y) == 0)
                    resize(record.x, record.y, record.a);
                changed();
                break;
            case CLOSE:
                Core::EventLoop::current().quit(0);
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

void BrowserWindow::changed()
{
    m_dirty = true;
    if (!m_waiting)
        draw_frame();
}

void BrowserWindow::draw_frame()
{
    m_dirty = false;
    whitney_fill(m_window, 0, 0, m_width, m_chrome, CHROME);
    auto pixels = static_cast<int>(CHROME_LINES * m_scale);
    auto x = static_cast<int>(8 * m_scale);
    auto baseline = (m_chrome + pixels) / 2 - static_cast<int>(3 * m_scale);
    if (m_editing) {
        auto text = m_line.text();
        auto before = m_line.before_cursor();
        auto colour = m_line.selected() ? ACCENT : TEXT_COLOUR;
        auto cursor = whitney_text(m_window, x, baseline, before.characters(), colour, pixels);
        whitney_text(m_window, cursor, baseline, text.substring_view(before.length()).to_byte_string().characters(), colour, pixels);
        whitney_fill(m_window, cursor, (m_chrome - pixels) / 2, max(1, static_cast<int>(m_scale * 2)), pixels, ACCENT);
    } else {
        whitney_text(m_window, x, baseline, m_address.characters(), m_loading ? QUIET : TEXT_COLOUR, pixels);
    }
    m_view->draw();
    whitney_present(m_window, 0, 0, m_width, m_height);
    m_waiting = true;
}

bool BrowserWindow::chrome_key(whitney_record const& record)
{
    StringView key { reinterpret_cast<char const*>(record.data), record.key_length };
    bool control = record.modifiers & 2, alt = record.modifiers & 4;
    if (m_editing) {
        if (record.action != KEY_RELEASE)
            edit(record, key);
        return true;
    }
    if (record.action == KEY_RELEASE)
        return false;
    if (control && (key == "l"sv || key == "L"sv)) {
        m_line.begin(m_address);
        m_editing = true;
        changed();
        return true;
    }
    if ((control && (key == "r"sv || key == "R"sv)) || key == "F5"sv) {
        m_view->reload();
        return true;
    }
    if (alt && (key == "ArrowLeft"sv || key == "ArrowRight"sv)) {
        (void)m_view->traverse_the_history_by_delta(key == "ArrowLeft"sv ? -1 : 1);
        return true;
    }
    return false;
}

void BrowserWindow::edit(whitney_record const& record, StringView key)
{
    bool control = record.modifiers & 2;
    if (record.type == TEXT) {
        m_line.insert({ reinterpret_cast<char const*>(record.data) + record.key_length + record.code_length, record.text_length });
    } else if (key == "Enter"sv) {
        m_editing = false;
        if (auto url = WebView::sanitize_url(m_line.text(), WebView::Application::settings().search_engine()); url.has_value())
            m_view->load(url.release_value());
    } else if (key == "Escape"sv) {
        m_editing = false;
    } else if (key == "Backspace"sv) {
        m_line.backspace();
    } else if (key == "Delete"sv) {
        m_line.erase();
    } else if (key == "ArrowLeft"sv) {
        m_line.left();
    } else if (key == "ArrowRight"sv) {
        m_line.right();
    } else if (key == "Home"sv) {
        m_line.home();
    } else if (key == "End"sv) {
        m_line.end();
    } else if (control && (key == "a"sv || key == "A"sv)) {
        m_line.select_all();
    } else if (control && (key == "v"sv || key == "V"sv)) {
        char text[4096];
        if (auto length = whitney_clip_read(text, sizeof text); length > 0)
            m_line.insert({ text, static_cast<size_t>(length) });
    } else if (!control && !(record.modifiers & (4 | 8)) && code_point_from_dom(key) >= 0x20) {
        m_line.insert(key);
    }
    changed();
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
