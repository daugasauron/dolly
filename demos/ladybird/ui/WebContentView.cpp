/*
 * SPDX-License-Identifier: BSD-2-Clause
 */

#include <AK/Utf8View.h>
#include <LibCore/Resource.h>
#include <LibGfx/Bitmap.h>
#include <LibGfx/SystemTheme.h>
#include <LibWeb/CSS/PreferredColorScheme.h>
#include <LibWeb/Page/InputEvent.h>
#include <LibWebView/Menu.h>
#include <LibWebView/Application.h>
#include <LibWebView/WebContentClient.h>
#include <UI/Dolly/Keys.h>
#include <UI/Dolly/WebContentView.h>

namespace Ladybird {

// whitney's records (whitney.h).
static constexpr u32 KEY_RELEASE = 0, KEY_REPEAT = 2;
static constexpr u32 POINTER_RELEASE = 0, POINTER_PRESS = 1;

static u32 whitney_colour(Gfx::Color color)
{
    return (static_cast<u32>(color.alpha()) << 24) | (static_cast<u32>(color.blue()) << 16) | (static_cast<u32>(color.green()) << 8) | color.red();
}

WebContentView::WebContentView(whitney_window* window, RefPtr<WebView::WebContentClient> opener, u64 page_index)
    : m_window(window)
{
    m_client_state.client = opener;
    m_client_state.page_index = page_index;
    set_page_background_color_to_system_canvas(true);
    initialize_client(opener ? CreateNewClient::No : CreateNewClient::Yes);

    // Dolly's palette is the terminal's, dark: the pages' own colour scheme follows it.
    auto theme_ini = MUST(Core::Resource::load_from_uri("resource://themes/Dark.ini"sv));
    if (auto theme = Gfx::load_system_theme(theme_ini->filesystem_path().to_byte_string()); !theme.is_error()) {
        set_preferred_color_scheme(Web::CSS::PreferredColorScheme::Dark);
        client().async_update_system_theme(page_id(), theme.release_value());
    }

    on_ready_to_paint = [this] {
        ++m_painted;
        if (on_paint)
            on_paint();
    };
    on_finish_handling_key_event = [](Web::KeyEvent const& event) {
        // The page did not take the key: the browser's own copy, cut, paste and select all.
        if (event.type != Web::KeyEvent::Type::KeyDown || !(event.modifiers & Web::UIEvents::Mod_Ctrl))
            return;
        auto& app = WebView::Application::the();
        if (event.key == Web::UIEvents::Key_C)
            app.copy_selection_action().activate();
        else if (event.key == Web::UIEvents::Key_X)
            app.cut_selection_action().activate();
        else if (event.key == Web::UIEvents::Key_V)
            app.paste_action().activate();
        else if (event.key == Web::UIEvents::Key_A)
            app.select_all_action().activate();
    };
}

WebContentView::~WebContentView()
{
    release_image();
}

void WebContentView::release_image()
{
    if (m_image >= 0)
        whitney_image_release(m_window, m_image);
    m_image = -1;
    m_image_size = {};
}

void WebContentView::set_geometry(int top, int width, int height, double device_pixel_ratio)
{
    m_top = top;
    m_device_pixel_ratio = device_pixel_ratio;
    m_viewport_size = { max(width, 1), max(height, 1) };
    handle_resize();
    Vector<Web::DevicePixelRect> screens { Web::DevicePixelRect { 0, 0, width, height + top } };
    client().async_update_screen_rects(page_id(), screens, 0);
}

Web::DevicePixelSize WebContentView::viewport_size() const
{
    return { m_viewport_size.width(), m_viewport_size.height() };
}

Gfx::IntPoint WebContentView::to_content_position(Gfx::IntPoint widget_position) const
{
    return widget_position;
}

Gfx::IntPoint WebContentView::to_widget_position(Gfx::IntPoint content_position) const
{
    return content_position;
}

bool WebContentView::upload(Gfx::Bitmap const& bitmap, Gfx::IntSize size)
{
    if (m_image < 0) {
        m_image = whitney_image_format(m_window, size.width(), size.height(), WHITNEY_BGRA_PREMULTIPLIED);
        if (m_image < 0)
            return false;
    } else if (size != m_image_size && whitney_image_resize(m_window, m_image, size.width(), size.height()) < 0) {
        return false;
    }
    auto const* first = reinterpret_cast<u32 const*>(bitmap.scanline_u8(0));
    if (bitmap.pitch() != static_cast<size_t>(size.width()) * 4) {
        m_rows.resize(static_cast<size_t>(size.width()) * size.height());
        for (int row = 0; row < size.height(); ++row)
            memcpy(m_rows.data() + static_cast<size_t>(row) * size.width(), bitmap.scanline_u8(row), static_cast<size_t>(size.width()) * 4);
        first = m_rows.data();
    }
    return whitney_image_rows(m_window, m_image, 0, size.height(), first) == 0;
}

void WebContentView::draw()
{
    Gfx::Bitmap const* bitmap = nullptr;
    Gfx::IntSize size;
    if (m_client_state.has_usable_bitmap) {
        bitmap = m_client_state.front_bitmap.shared_image_buffer->bitmap().ptr();
        size = m_client_state.front_bitmap.last_painted_size.to_type<int>();
    } else if (m_backup_shared_image_buffer) {
        bitmap = m_backup_shared_image_buffer->bitmap().ptr();
        size = m_backup_bitmap_size.to_type<int>();
    }
    auto background = whitney_colour(page_background_color());
    if (bitmap && !size.is_empty()) {
        size = { min(size.width(), bitmap->width()), min(size.height(), bitmap->height()) };
        if (m_uploaded != m_painted || size != m_image_size) {
            if (upload(*bitmap, size)) {
                m_image_size = size;
                m_uploaded = m_painted;
            } else {
                // The image may have changed size. Retry this paint on the next draw.
                release_image();
            }
        }
    }
    if (m_image < 0) {
        whitney_fill(m_window, 0, m_top, m_viewport_size.width(), m_viewport_size.height(), background);
        return;
    }
    // Keep the last upload visible while WebContent is painting a new bitmap.
    size = m_image_size;
    whitney_blit(m_window, 0, m_top, size.width(), size.height(), m_image, 0);
    if (size.width() < m_viewport_size.width())
        whitney_fill(m_window, size.width(), m_top, m_viewport_size.width() - size.width(), m_viewport_size.height(), background);
    if (size.height() < m_viewport_size.height())
        whitney_fill(m_window, 0, m_top + size.height(), size.width(), m_viewport_size.height() - size.height(), background);
}

void WebContentView::key(whitney_record const& record)
{
    StringView key { reinterpret_cast<char const*>(record.data), record.key_length };
    StringView code { reinterpret_cast<char const*>(record.data) + record.key_length, record.code_length };
    auto modifiers = modifiers_from_whitney(record.modifiers);
    auto type = record.action == KEY_RELEASE ? Web::KeyEvent::Type::KeyUp : Web::KeyEvent::Type::KeyDown;
    auto code_point = code_point_from_dom(key);
    enqueue_input_event(Web::KeyEvent {
        .type = type,
        .key = key_code_from_dom(key, code),
        .modifiers = modifiers,
        .code_point = code_point,
        .repeat = record.action == KEY_REPEAT,
        .should_insert_text = type == Web::KeyEvent::Type::KeyDown && code_point >= 0x20 && code_point != 0x7F
            && !(modifiers & (Web::UIEvents::Mod_Ctrl | Web::UIEvents::Mod_Alt | Web::UIEvents::Mod_Super)),
        .browser_data = {},
    });
}

void WebContentView::text(whitney_record const& record)
{
    // Text no key typed (a composition, a paste of the page's): each character as a key that inserts it.
    StringView text { reinterpret_cast<char const*>(record.data) + record.key_length + record.code_length, record.text_length };
    for (auto code_point : Utf8View { text }) {
        for (auto type : { Web::KeyEvent::Type::KeyDown, Web::KeyEvent::Type::KeyUp }) {
            enqueue_input_event(Web::KeyEvent {
                .type = type,
                .key = Web::UIEvents::Key_Invalid,
                .modifiers = Web::UIEvents::Mod_None,
                .code_point = code_point,
                .repeat = false,
                .should_insert_text = type == Web::KeyEvent::Type::KeyDown,
                .browser_data = {},
            });
        }
    }
}

static Web::UIEvents::MouseButton button_of(whitney_record const& record)
{
    // As a browser numbers them: 0 the primary, 1 the middle, 2 the secondary.
    switch (record.flags >> 8) {
    case 0:
        return Web::UIEvents::MouseButton::Primary;
    case 1:
        return Web::UIEvents::MouseButton::Middle;
    case 2:
        return Web::UIEvents::MouseButton::Secondary;
    case 3:
        return Web::UIEvents::MouseButton::Backward;
    case 4:
        return Web::UIEvents::MouseButton::Forward;
    default:
        return Web::UIEvents::MouseButton::None;
    }
}

void WebContentView::pointer(whitney_record const& record)
{
    m_pointer = { record.x, record.y - m_top };
    auto position = Web::DevicePixelPoint { m_pointer.x(), m_pointer.y() };
    auto modifiers = modifiers_from_whitney(record.modifiers);
    auto type = Web::MouseEvent::Type::MouseMove;
    auto button = Web::UIEvents::MouseButton::None;
    if (record.action == POINTER_PRESS || record.action == POINTER_RELEASE) {
        button = button_of(record);
        type = record.action == POINTER_PRESS ? Web::MouseEvent::Type::MouseDown : Web::MouseEvent::Type::MouseUp;
    }
    if (type == Web::MouseEvent::Type::MouseDown) {
        auto now = MonotonicTime::now_coarse();
        auto apart = m_pointer - m_last_press_at;
        auto near = apart.x() >= -4 && apart.x() <= 4 && apart.y() >= -4 && apart.y() <= 4;
        m_clicks = near && (now - m_last_press) < AK::Duration::from_milliseconds(500) ? min(m_clicks + 1, 3) : 1;
        m_last_press = now;
        m_last_press_at = m_pointer;
        m_buttons = static_cast<Web::UIEvents::MouseButton>(to_underlying(m_buttons) | to_underlying(button));
    } else if (type == Web::MouseEvent::Type::MouseUp) {
        m_buttons = static_cast<Web::UIEvents::MouseButton>(to_underlying(m_buttons) & ~to_underlying(button));
    }
    enqueue_input_event(Web::MouseEvent {
        .type = type,
        .position = position,
        .screen_position = position,
        .button = button,
        .buttons = type == Web::MouseEvent::Type::MouseUp ? m_buttons : (type == Web::MouseEvent::Type::MouseMove ? m_buttons : button),
        .modifiers = modifiers,
        .wheel_delta_x = 0,
        .wheel_delta_y = 0,
        .click_count = type == Web::MouseEvent::Type::MouseMove ? 0 : m_clicks,
        .browser_data = {},
    });
}

void WebContentView::scroll(whitney_record const& record)
{
    // Thousandths of its unit, down positive: a pixel, a line (40 pixels, as browsers take one), a page.
    double unit = record.action == 0 ? 1.0 : record.action == 1 ? 40.0 : m_viewport_size.height();
    auto position = Web::DevicePixelPoint { m_pointer.x(), m_pointer.y() };
    enqueue_input_event(Web::MouseEvent {
        .type = Web::MouseEvent::Type::MouseWheel,
        .position = position,
        .screen_position = position,
        .button = Web::UIEvents::MouseButton::None,
        .buttons = m_buttons,
        .modifiers = modifiers_from_whitney(record.modifiers),
        .wheel_delta_x = record.x / 1000.0 * unit,
        .wheel_delta_y = record.y / 1000.0 * unit,
        .click_count = 0,
        .browser_data = {},
    });
}

void WebContentView::set_has_focus(bool has_focus)
{
    client().async_set_has_focus(page_id(), has_focus);
}

}
