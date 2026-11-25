// A window: where this plugin places it on the page, and the picture Qt paints it in.
// SPDX-License-Identifier: LGPL-3.0-only OR GPL-2.0-only OR GPL-3.0-only

#include "qdolly.h"

#include <QtGui/QPainter>
#include <QtGui/QWindow>
#include <qpa/qwindowsysteminterface.h>

QT_BEGIN_NAMESPACE

static WId nextId = 1;

QDollyWindow::QDollyWindow(QWindow *window)
    : QPlatformWindow(window), m_id(nextId++), m_state(window->windowStates()),
      m_requested(window->geometry())
{
}

QDollyWindow::~QDollyWindow()
{
    if (m_mapped)
        page()->damage(frameRect());
    page()->windowGone(this);
}

QDollyScreen *QDollyWindow::page() const
{
    return QDollyIntegration::page();
}

bool QDollyWindow::isPopupLike() const
{
    const Qt::WindowType type = window()->type();
    return type == Qt::Popup || type == Qt::ToolTip;
}

bool QDollyWindow::takesFocus() const
{
    return isToplevel() && !isPopupLike() && !(window()->flags() & Qt::WindowDoesNotAcceptFocus);
}

bool QDollyWindow::fills() const
{
    if (!isToplevel() || isPopupLike())
        return false;
    if (m_state & (Qt::WindowFullScreen | Qt::WindowMaximized))
        return true;
    return window()->type() == Qt::Window && !window()->transientParent();
}

bool QDollyWindow::decorated() const
{
    const Qt::WindowType type = window()->type();
    return isToplevel() && !fills() && !isPopupLike() && type != Qt::SplashScreen
        && !(window()->flags() & Qt::FramelessWindowHint);
}

QMargins QDollyWindow::frameMargins() const
{
    return decorated() ? QMargins(DollyBorder, DollyTitleHeight, DollyBorder, DollyBorder) : QMargins();
}

QRect QDollyWindow::frameRect() const
{
    return geometry().marginsAdded(frameMargins());
}

// A window that fills the page has all of it; a floating one keeps where Qt put it, its title
// on the page; a popup is where Qt put it.
void QDollyWindow::place()
{
    const QRect old = frameRect(), area = page()->geometry();
    QRect rect = m_requested;
    if (fills()) {
        rect = area;
    } else if (isToplevel() && !isPopupLike()) {
        const QMargins margins = frameMargins();
        rect.setSize(rect.size().boundedTo(area.marginsRemoved(margins).size()));
        rect.moveLeft(qBound(area.left() + margins.left(), rect.left(), area.right() - margins.right() - rect.width() + 1));
        rect.moveTop(qBound(area.top() + margins.top(), rect.top(), area.bottom() - margins.bottom() - rect.height() + 1));
    }
    const bool resized = rect.size() != geometry().size();
    QPlatformWindow::setGeometry(rect);
    QWindowSystemInterface::handleGeometryChange(window(), rect);
    // A window that fills the page is maximized, as GDK's backend says of its own: a program
    // then offers no edges to resize it by.
    const Qt::WindowStates state = fills() && !(m_state & Qt::WindowFullScreen) ? (m_state | Qt::WindowMaximized) : m_state;
    if (isToplevel() && state != m_state) {
        m_state = state;
        QWindowSystemInterface::handleWindowStateChanged(window(), state);
    }
    if (!m_mapped)
        return;
    page()->damage(old);
    page()->damage(frameRect());
    if (resized)
        QWindowSystemInterface::handleExposeEvent(window(), QRect(QPoint(), rect.size()));
}

void QDollyWindow::setGeometry(const QRect &rect)
{
    m_requested = rect;
    place();
}

void QDollyWindow::setVisible(bool visible)
{
    if (visible == m_mapped)
        return;
    QPlatformWindow::setVisible(visible);
    m_mapped = visible;
    if (isToplevel()) {
        if (visible) {
            place();
            page()->map(this);
        } else {
            page()->unmap(this);
        }
    }
    QWindowSystemInterface::handleExposeEvent(window(), visible ? QRegion(QRect(QPoint(), geometry().size())) : QRegion());
}

void QDollyWindow::setWindowState(Qt::WindowStates state)
{
    QPlatformWindow::setWindowState(state);
    m_state = state;
    place();
}

void QDollyWindow::setWindowFlags(Qt::WindowFlags flags)
{
    QPlatformWindow::setWindowFlags(flags);
    if (m_mapped)
        place();
}

void QDollyWindow::setWindowTitle(const QString &title)
{
    this->title = title;
    if (m_mapped && decorated())
        page()->damage(frameRect());
}

bool QDollyWindow::isActive() const
{
    return page()->focus() == this && page()->pageFocused();
}

void QDollyWindow::raise()
{
    if (m_mapped && isToplevel())
        page()->raise(this);
}

void QDollyWindow::lower()
{
    if (m_mapped && isToplevel())
        page()->lower(this);
}

void QDollyWindow::requestActivateWindow()
{
    if (m_mapped && takesFocus())
        page()->setFocus(this);
}

bool QDollyWindow::setMouseGrabEnabled(bool grab)
{
    if (grab)
        page()->mouseGrab = this;
    else if (page()->mouseGrab == this)
        page()->mouseGrab = nullptr;
    return true;
}

bool QDollyWindow::setKeyboardGrabEnabled(bool grab)
{
    if (grab)
        page()->keyboardGrab = this;
    else if (page()->keyboardGrab == this)
        page()->keyboardGrab = nullptr;
    return true;
}

bool QDollyWindow::startSystemMove()
{
    return page()->input && page()->input->startMove(this);
}

// The backing store: an image of the toplevel, which the page's frame is composed of.

QDollyBackingStore::QDollyBackingStore(QWindow *window)
    : QPlatformBackingStore(window)
{
    if (auto *handle = static_cast<QDollyWindow *>(window->handle()))
        handle->backingStore = this;
}

QDollyBackingStore::~QDollyBackingStore()
{
    if (auto *handle = static_cast<QDollyWindow *>(window()->handle()))
        if (handle->backingStore == this)
            handle->backingStore = nullptr;
}

void QDollyBackingStore::resize(const QSize &size, const QRegion &)
{
    if (auto *handle = static_cast<QDollyWindow *>(window()->handle()))
        handle->backingStore = this;
    // A window is opaque unless it asked for an alpha channel (a translucent background).
    const QImage::Format format = window()->format().hasAlpha() ? QImage::Format_ARGB32_Premultiplied
                                                                 : QImage::Format_RGB32;
    if (image.size() != size || image.format() != format)
        image = QImage(size, format);
}

void QDollyBackingStore::beginPaint(const QRegion &region)
{
    if (!image.hasAlphaChannel())
        return;
    QPainter painter(&image);
    painter.setCompositionMode(QPainter::CompositionMode_Source);
    for (const QRect &rect : region)
        painter.fillRect(rect, Qt::transparent);
}

// What changed of a window, in its coordinates; a native child's pixels are its toplevel's.
void QDollyBackingStore::flush(QWindow *window, const QRegion &region, const QPoint &)
{
    auto *handle = static_cast<QDollyWindow *>(window->handle());
    if (!handle)
        return;
    const QPoint origin = handle->mapToGlobal(QPoint());
    for (const QRect &rect : region)
        handle->page()->damage(rect.translated(origin));
}

QT_END_NAMESPACE
