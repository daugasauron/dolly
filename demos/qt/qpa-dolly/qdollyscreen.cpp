// The page: its frame, the windows composed on it and its cursor.
// SPDX-License-Identifier: LGPL-3.0-only OR GPL-2.0-only OR GPL-3.0-only

#include "qdolly.h"

#include <QtCore/QCoreApplication>
#include <QtGui/QCursor>
#include <QtGui/QGuiApplication>
#include <QtGui/QPainter>
#include <QtGui/private/qguiapplication_p.h>
#include <qpa/qwindowsysteminterface.h>

#include <errno.h>
#include <string.h>

QT_BEGIN_NAMESPACE

static const QColor background(0x10, 0x10, 0x10);
static const QColor border(0x5c, 0x5c, 0x5c);
static const QColor titleFocused(0x3a, 0x3a, 0x3a);
static const QColor titleUnfocused(0x24, 0x24, 0x24);
static const QColor titleText(0xe6, 0xe6, 0xe6);

QDollyScreen::QDollyScreen(const dolly_display_surface &lease)
    : m_lease(lease), m_frame(int(lease.width), int(lease.height), QImage::Format_RGBX8888),
      m_cursor(std::make_unique<QDollyCursor>(this))
{
}

QDollyScreen::~QDollyScreen()
{
    dolly_display_release(m_lease.generation);
}

QSizeF QDollyScreen::physicalSize() const
{
    return QSizeF(m_lease.width * 25.4 / 96, m_lease.height * 25.4 / 96);
}

QWindow *QDollyScreen::topLevelAt(const QPoint &point) const
{
    QDollyWindow *window = windowAt(point);
    return window ? window->window() : nullptr;
}

QDollyWindow *QDollyScreen::windowAt(const QPoint &point, bool *inTitle) const
{
    for (auto it = m_stack.crbegin(); it != m_stack.crend(); ++it) {
        QDollyWindow *window = *it;
        if (!window->frameRect().contains(point))
            continue;
        if (inTitle)
            *inTitle = window->decorated() && point.y() < window->geometry().top();
        return window;
    }
    return nullptr;
}

// Popups and tooltips are above every other window, the latest highest; a window's dialogs
// (the windows transient for it) stay above it, as a window manager keeps them.
void QDollyScreen::raise(QDollyWindow *window)
{
    if (!m_stack.removeOne(window))
        return;
    qsizetype at = m_stack.size();
    if (!window->isPopupLike())
        while (at > 0 && m_stack.at(at - 1)->isPopupLike())
            at--;
    m_stack.insert(at, window);
    damage(window->frameRect());
    const QList<QDollyWindow *> above = m_stack;
    for (QDollyWindow *other : above)
        if (other != window && !other->isPopupLike() && other->window()->transientParent() == window->window())
            raise(other);
}

void QDollyScreen::lower(QDollyWindow *window)
{
    if (window->isPopupLike() || !m_stack.removeOne(window))
        return;
    m_stack.prepend(window);
    damage(window->frameRect());
    if (m_focus == window)
        setFocus(topFocusable());
}

void QDollyScreen::map(QDollyWindow *window)
{
    if (!m_stack.contains(window))
        m_stack.append(window);
    raise(window);
    if (window->takesFocus())
        setFocus(window);
    if (input)
        input->pointerChanged();
}

void QDollyScreen::unmap(QDollyWindow *window)
{
    if (!m_stack.removeOne(window))
        return;
    damage(window->frameRect());
    windowGone(window);
}

void QDollyScreen::windowGone(QDollyWindow *window)
{
    m_stack.removeOne(window);
    if (mouseGrab == window)
        mouseGrab = nullptr;
    if (keyboardGrab == window)
        keyboardGrab = nullptr;
    if (input)
        input->windowGone(window);
    if (m_focus == window) {
        m_focus = nullptr;
        setFocus(topFocusable());
    }
}

QDollyWindow *QDollyScreen::topFocusable() const
{
    for (auto it = m_stack.crbegin(); it != m_stack.crend(); ++it)
        if ((*it)->takesFocus())
            return *it;
    return nullptr;
}

// The toplevel with the keys, and with it the decoration of a focused title. A window a modal
// dialog blocks gives them to the dialog.
void QDollyScreen::setFocus(QDollyWindow *window)
{
    QWindow *blocking = nullptr;
    if (window && QGuiApplicationPrivate::instance()->isWindowBlocked(window->window(), &blocking) && blocking
        && blocking->handle())
        window = static_cast<QDollyWindow *>(blocking->handle());
    QDollyWindow *old = m_focus;
    m_focus = window;
    if (old && old != window && old->decorated())
        damage(old->frameRect());
    if (window && window->decorated())
        damage(window->frameRect());
    if (m_pageFocused && (old != window || window))
        QWindowSystemInterface::handleFocusWindowChanged(window ? window->window() : nullptr,
                                                         Qt::ActiveWindowFocusReason);
}

void QDollyScreen::setPageFocused(bool focused)
{
    if (focused == m_pageFocused)
        return;
    m_pageFocused = focused;
    QWindowSystemInterface::handleFocusWindowChanged(focused && m_focus ? m_focus->window() : nullptr,
                                                     Qt::ActiveWindowFocusReason);
    // The page may have been another program's meanwhile.
    if (focused)
        damageAll();
}

void QDollyScreen::setCursorShape(uint32_t shape)
{
    dolly_display_set_cursor(m_lease.generation, shape);
}

void QDollyScreen::resizePage(uint32_t width, uint32_t height)
{
    dolly_display_surface lease;
    if (width == 0 || height == 0 || (width == m_lease.width && height == m_lease.height))
        return;
    if (dolly_display_set_size(m_lease.generation, width, height, &lease) != 0)
        return;
    m_lease = lease;
    m_frame = QImage(int(lease.width), int(lease.height), QImage::Format_RGBX8888);
    QWindowSystemInterface::handleScreenGeometryChange(screen(), geometry(), availableGeometry());
    const QList<QDollyWindow *> windows = m_stack;
    for (QDollyWindow *window : windows)
        window->place();
    damageAll();
}

void QDollyScreen::damage(const QRect &rect)
{
    m_damage += rect.intersected(geometry());
    // After the paints of this turn of the loop, so that one frame holds them all.
    if (!m_presentPosted) {
        m_presentPosted = true;
        QCoreApplication::postEvent(this, new QEvent(QEvent::UpdateRequest), Qt::LowEventPriority);
    }
}

void QDollyScreen::damageAll()
{
    m_stale = true;
    damage(geometry());
}

bool QDollyScreen::event(QEvent *event)
{
    if (event->type() != QEvent::UpdateRequest)
        return QObject::event(event);
    m_presentPosted = false;
    present();
    return true;
}

// A floating toplevel's title, with the box that closes it and its line around, as an image as
// wide as its frame.
QImage QDollyScreen::titleImage(QDollyWindow *window) const
{
    const QRect frame = window->frameRect();
    const QRect bar(0, 0, frame.width(), DollyTitleHeight);
    QImage image(bar.size(), QImage::Format_RGB32);
    QPainter painter(&image);
    painter.fillRect(bar, border);
    painter.fillRect(bar.adjusted(DollyBorder, DollyBorder, -DollyBorder, 0),
                     m_focus == window ? titleFocused : titleUnfocused);
    const QPointF box(bar.right() + 1 - DollyTitleHeight / 2.0, bar.center().y() + 0.5);
    painter.setPen(QPen(titleText, 1.5));
    painter.setRenderHint(QPainter::Antialiasing, true);
    painter.drawLine(box + QPointF(-4, -4), box + QPointF(4, 4));
    painter.drawLine(box + QPointF(4, -4), box + QPointF(-4, 4));
    painter.setRenderHint(QPainter::Antialiasing, false);
    if (!window->title.isEmpty()) {
        QFont font = QGuiApplication::font();
        font.setPixelSize(13);
        painter.setFont(font);
        painter.drawText(QRect(8, 0, bar.width() - 8 - DollyTitleHeight, bar.height()),
                         Qt::AlignLeft | Qt::AlignVCenter, window->title);
    }
    painter.end();
    return image;
}

// Each of these writes the frame's pixels in a rectangle and says whether any of them changed.
// A frame pixel has red lowest; a QImage's RGB32 and ARGB32_Premultiplied have blue lowest.
static inline uint32_t framePixel(uint32_t argb)
{
    return 0xff000000u | (argb & 0xff00) | ((argb >> 16) & 0xff) | ((argb & 0xff) << 16);
}

static uint32_t *frameRow(QImage &frame, const QRect &rect, int y)
{
    return reinterpret_cast<uint32_t *>(frame.scanLine(y)) + rect.x();
}

static const uint32_t *imageRow(const QImage &image, const QPoint &origin, const QRect &rect, int y)
{
    return reinterpret_cast<const uint32_t *>(image.constScanLine(y - origin.y())) + (rect.x() - origin.x());
}

// Two pixels at a time: half the loads, stores and bounds checks of a 64-bit memory.
static inline uint64_t framePixels(uint64_t argb)
{
    return 0xff000000ff000000ull | (argb & 0x0000ff000000ff00ull) | ((argb >> 16) & 0x000000ff000000ffull)
        | ((argb & 0x000000ff000000ffull) << 16);
}

// An opaque image whose top left is at origin.
static bool blit(QImage &frame, const QImage &image, const QPoint &origin, const QRect &rect)
{
    uint64_t changed = 0;
    for (int y = rect.top(); y <= rect.bottom(); y++) {
        const uint32_t *from = imageRow(image, origin, rect, y);
        uint32_t *to = frameRow(frame, rect, y);
        int x = 0;
        for (; x + 1 < rect.width(); x += 2) {
            uint64_t source, old;
            memcpy(&source, from + x, sizeof source);
            memcpy(&old, to + x, sizeof old);
            const uint64_t pixels = framePixels(source);
            changed |= old ^ pixels;
            memcpy(to + x, &pixels, sizeof pixels);
        }
        if (x < rect.width()) {
            const uint32_t pixel = framePixel(from[x]);
            changed |= to[x] ^ pixel;
            to[x] = pixel;
        }
    }
    return changed != 0;
}

// An image with alpha over what is under it; its colours hold their alpha already.
static bool blend(QImage &frame, const QImage &image, const QPoint &origin, const QRect &rect)
{
    uint32_t changed = 0;
    for (int y = rect.top(); y <= rect.bottom(); y++) {
        const uint32_t *from = imageRow(image, origin, rect, y);
        uint32_t *to = frameRow(frame, rect, y);
        for (int x = 0; x < rect.width(); x++) {
            const uint32_t s = from[x], alpha = s >> 24, t = to[x];
            uint32_t pixel = t;
            if (alpha == 0xff) {
                pixel = framePixel(s);
            } else if (alpha != 0) {
                const uint32_t rest = 255 - alpha;
                const uint32_t red = ((s >> 16) & 0xff) + ((t & 0xff) * rest + 127) / 255;
                const uint32_t green = ((s >> 8) & 0xff) + (((t >> 8) & 0xff) * rest + 127) / 255;
                const uint32_t blue = (s & 0xff) + (((t >> 16) & 0xff) * rest + 127) / 255;
                pixel = 0xff000000u | (qMin(blue, 255u) << 16) | (qMin(green, 255u) << 8) | qMin(red, 255u);
            }
            changed |= t ^ pixel;
            to[x] = pixel;
        }
    }
    return changed != 0;
}

static bool fill(QImage &frame, const QColor &colour, const QRect &rect)
{
    const uint32_t pixel = framePixel(colour.rgb());
    uint32_t changed = 0;
    for (int y = rect.top(); y <= rect.bottom(); y++) {
        uint32_t *to = frameRow(frame, rect, y);
        for (int x = 0; x < rect.width(); x++) {
            changed |= to[x] ^ pixel;
            to[x] = pixel;
        }
    }
    return changed != 0;
}

static bool fill(QImage &frame, const QColor &colour, const QRegion &region)
{
    bool changed = false;
    for (const QRect &rect : region)
        changed |= fill(frame, colour, rect);
    return changed;
}

// What the window's picture covers of it, when the picture has no alpha: no window under it shows.
static QRegion opaqueArea(const QDollyWindow *window)
{
    const QDollyBackingStore *store = window->backingStore;
    QRegion area = window->decorated() ? QRegion(window->frameRect()) - window->geometry() : QRegion();
    if (store && !store->image.isNull() && !store->image.hasAlphaChannel())
        area += QRect(window->geometry().topLeft(), store->image.size()) & window->geometry();
    return area;
}

// What changed of the frame: from the highest window down, each has what no opaque window above
// it covers; then from the lowest up they are drawn, so that a picture with alpha finds what is
// under it. A paint that left every pixel as it was (a caret drawn where it was) is not handed
// over; display@0 takes a whole frame. While a program this one started has the page (EAGAIN),
// the change waits for the page to come back.
void QDollyScreen::present()
{
    if (m_stale)
        m_damage = QRegion(geometry());
    m_damage &= geometry();
    if (m_damage.isEmpty())
        return;
    QRegion rest = m_damage;
    QList<std::pair<QDollyWindow *, QRegion>> parts;
    for (auto it = m_stack.crbegin(); it != m_stack.crend() && !rest.isEmpty(); ++it) {
        const QRegion part = rest & (*it)->frameRect();
        if (part.isEmpty())
            continue;
        parts.prepend({*it, part});
        rest -= opaqueArea(*it);
    }
    bool changed = fill(m_frame, background, rest);
    for (auto &[window, part] : parts) {
        if (window->decorated()) {
            const QRect frame = window->frameRect();
            const QRect bar(frame.topLeft(), QSize(frame.width(), DollyTitleHeight));
            const QRegion title = part & bar;
            if (!title.isEmpty()) {
                const QImage image = titleImage(window);
                for (const QRect &rect : title)
                    changed |= blit(m_frame, image, bar.topLeft(), rect);
            }
            changed |= fill(m_frame, border, part - bar - window->geometry());
            part &= window->geometry();
        }
        const QDollyBackingStore *store = window->backingStore;
        if (!store || store->image.isNull())
            continue;
        const QPoint origin = window->geometry().topLeft();
        for (const QRect &rect : part & QRect(origin, store->image.size()))
            changed |= (store->image.hasAlphaChannel() ? blend : blit)(m_frame, store->image, origin, rect);
    }
    int status = 0;
    if (changed || m_stale) {
        dolly_display_frame frame;
        status = dolly_display_begin_frame(m_lease.generation, &frame);
        if (status == 0 && (frame.width != m_lease.width || frame.height != m_lease.height))
            status = -EINVAL;
        if (status == 0) {
            // display@0's client sends a frame from one buffer of the process, which keeps the last frame
            // presented: only the rows that changed go into it, unless it is another buffer than last time.
            int top = 0, bottom = int(frame.height) - 1;
            if (frame.pixels == m_presented) {
                const QRect rows = m_damage.boundingRect();
                top = rows.top();
                bottom = rows.bottom();
            }
            memcpy(frame.pixels + size_t(top) * frame.stride, m_frame.constScanLine(top), size_t(frame.stride) * size_t(bottom - top + 1));
            status = dolly_display_present(m_lease.generation, frame.buffer_index);
            m_presented = status == 0 ? frame.pixels : nullptr;
        }
    }
    m_stale = status != 0;
    if (status == 0)
        m_damage = QRegion();
}

// The page's cursors, which it names: a cursor of the program's own picture is its arrow.
void QDollyCursor::changeCursor(QCursor *cursor, QWindow *)
{
    uint32_t shape = DOLLY_DISPLAY_CURSOR_DEFAULT;
    switch (cursor ? cursor->shape() : Qt::ArrowCursor) {
    case Qt::IBeamCursor: shape = DOLLY_DISPLAY_CURSOR_TEXT; break;
    case Qt::PointingHandCursor: shape = DOLLY_DISPLAY_CURSOR_POINTER; break;
    case Qt::CrossCursor: shape = DOLLY_DISPLAY_CURSOR_CROSSHAIR; break;
    case Qt::BlankCursor: shape = DOLLY_DISPLAY_CURSOR_HIDDEN; break;
    case Qt::WaitCursor: shape = DOLLY_DISPLAY_CURSOR_WAIT; break;
    case Qt::BusyCursor: shape = DOLLY_DISPLAY_CURSOR_PROGRESS; break;
    case Qt::WhatsThisCursor: shape = DOLLY_DISPLAY_CURSOR_HELP; break;
    case Qt::SizeAllCursor: case Qt::OpenHandCursor: case Qt::ClosedHandCursor: case Qt::DragMoveCursor:
        shape = DOLLY_DISPLAY_CURSOR_MOVE; break;
    case Qt::ForbiddenCursor: shape = DOLLY_DISPLAY_CURSOR_NOT_ALLOWED; break;
    case Qt::SizeVerCursor: case Qt::SplitVCursor: shape = DOLLY_DISPLAY_CURSOR_NS_RESIZE; break;
    case Qt::SizeHorCursor: case Qt::SplitHCursor: shape = DOLLY_DISPLAY_CURSOR_EW_RESIZE; break;
    case Qt::SizeFDiagCursor: shape = DOLLY_DISPLAY_CURSOR_NWSE_RESIZE; break;
    case Qt::SizeBDiagCursor: shape = DOLLY_DISPLAY_CURSOR_NESW_RESIZE; break;
    default: break;
    }
    if (shape != m_shape) {
        m_shape = shape;
        m_page->setCursorShape(shape);
    }
}

QPoint QDollyCursor::pos() const
{
    return m_page->input ? m_page->input->position : QPoint();
}

QT_END_NAMESPACE
