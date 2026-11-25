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

void QDollyScreen::drawTitle(QPainter &painter, QDollyWindow *window)
{
    const QRect frame = window->frameRect();
    const QRect bar(frame.x(), frame.y(), frame.width(), DollyTitleHeight);
    painter.fillRect(frame, border);
    painter.fillRect(bar.adjusted(DollyBorder, DollyBorder, -DollyBorder, 0),
                     m_focus == window ? titleFocused : titleUnfocused);
    const QPointF box(bar.right() + 1 - DollyTitleHeight / 2.0, bar.center().y() + 0.5);
    painter.setPen(QPen(titleText, 1.5));
    painter.setRenderHint(QPainter::Antialiasing, true);
    painter.drawLine(box + QPointF(-4, -4), box + QPointF(4, 4));
    painter.drawLine(box + QPointF(4, -4), box + QPointF(-4, 4));
    painter.setRenderHint(QPainter::Antialiasing, false);
    if (window->title.isEmpty())
        return;
    QFont font = QGuiApplication::font();
    font.setPixelSize(13);
    painter.setFont(font);
    painter.drawText(QRect(bar.x() + 8, bar.y(), bar.width() - 8 - DollyTitleHeight, bar.height()),
                     Qt::AlignLeft | Qt::AlignVCenter, window->title);
}

// The windows from the lowest up over what changed, then the whole frame to the page. While a
// program this one started has the page (EAGAIN), the frame waits for the page to come back.
void QDollyScreen::present()
{
    if (m_stale)
        m_damage = QRegion(geometry());
    if (m_damage.isEmpty())
        return;
    {
        QPainter painter(&m_frame);
        painter.setClipRegion(m_damage);
        painter.setCompositionMode(QPainter::CompositionMode_Source);
        painter.fillRect(geometry(), background);
        painter.setCompositionMode(QPainter::CompositionMode_SourceOver);
        for (QDollyWindow *window : std::as_const(m_stack)) {
            if (!window->frameRect().intersects(m_damage.boundingRect()))
                continue;
            if (window->decorated())
                drawTitle(painter, window);
            if (window->backingStore && !window->backingStore->image.isNull())
                painter.drawImage(window->geometry().topLeft(), window->backingStore->image);
        }
    }
    dolly_display_frame frame;
    int status = dolly_display_begin_frame(m_lease.generation, &frame);
    if (status == 0 && (frame.width != m_lease.width || frame.height != m_lease.height))
        status = -EINVAL;
    if (status == 0) {
        const size_t row = size_t(m_frame.width()) * 4;
        for (int y = 0; y < m_frame.height(); y++)
            memcpy(frame.pixels + size_t(y) * frame.stride, m_frame.constScanLine(y), row);
        status = dolly_display_present(m_lease.generation, frame.buffer_index);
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
