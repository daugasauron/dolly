/*
 * Ladybird's frontend on Dolly's whitney: the page's view, the newest bitmap WebContent painted drawn
 * into the window below the chrome, and the window's input given to the page.
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#pragma once

#include <AK/Function.h>
#include <AK/Time.h>
#include <AK/Vector.h>
#include <LibGfx/Point.h>
#include <LibGfx/Size.h>
#include <LibWeb/UIEvents/MouseButton.h>
#include <LibWebView/ViewImplementation.h>

#include <whitney.h>

namespace Ladybird {

class WebContentView final : public WebView::ViewImplementation {
public:
    // A page of its own, or one a page opened (`window.open`) in its WebContent: the opener's client
    // and the new page's index there.
    explicit WebContentView(whitney_window*, RefPtr<WebView::WebContentClient> opener = nullptr, u64 page_index = 0);
    virtual ~WebContentView() override;

    // Its place in the window: from row `top`, `width` by `height` of the window's pixels, which are
    // the page's device pixels at the ratio.
    void set_geometry(int top, int width, int height, double device_pixel_ratio);

    // The newest bitmap into the frame being made (taken up only when it is new), the page's
    // background where the bitmap does not reach.
    void draw();

    void key(whitney_record const&);
    void text(whitney_record const&);
    void pointer(whitney_record const&);
    void scroll(whitney_record const&);
    void set_has_focus(bool);

    // A new bitmap to show (the window draws its next frame).
    Function<void()> on_paint;
    // WebContent has painted the page once.
    bool painted() const { return m_painted > 1; }

private:
    virtual Web::DevicePixelSize viewport_size() const override;
    virtual Gfx::IntPoint to_content_position(Gfx::IntPoint) const override;
    virtual Gfx::IntPoint to_widget_position(Gfx::IntPoint) const override;

    void upload(Gfx::Bitmap const&, Gfx::IntSize);

    whitney_window* m_window { nullptr };
    int m_top { 0 };
    Gfx::IntSize m_viewport_size;
    // whitney's image of the bitmap, BGRA premultiplied, the painted size; taken up again when
    // WebContent has painted since (m_painted against m_uploaded).
    int m_image { -1 };
    Gfx::IntSize m_image_size;
    u64 m_painted { 1 };
    u64 m_uploaded { 0 };
    Vector<u32> m_rows;  // A bitmap's rows side by side, where its pitch is wider than they are.

    Gfx::IntPoint m_pointer;
    Web::UIEvents::MouseButton m_buttons { Web::UIEvents::MouseButton::None };
    // A press near the one before within half a second counts as its second (or third).
    int m_clicks { 0 };
    MonotonicTime m_last_press { MonotonicTime::now_coarse() };
    Gfx::IntPoint m_last_press_at;
};

}
