// Qt's platform on Dolly's display@0, input@0 and clipboard@0: one page, one screen, the
// program's windows composed on it by this plugin, which is their window manager.
// SPDX-License-Identifier: LGPL-3.0-only OR GPL-2.0-only OR GPL-3.0-only

#ifndef QDOLLY_H
#define QDOLLY_H

#include <QtCore/QList>
#include <QtCore/QMimeData>
#include <QtCore/QObject>
#include <QtCore/QPointer>
#include <QtGui/QImage>
#include <QtGui/QRegion>
#include <qpa/qplatformbackingstore.h>
#include <qpa/qplatformclipboard.h>
#include <qpa/qplatformcursor.h>
#include <qpa/qplatformintegration.h>
#include <qpa/qplatformscreen.h>
#include <qpa/qplatformwindow.h>

#include <dolly/display.h>
#include <dolly/input.h>

#include <memory>
#include <thread>
#include <utility>

QT_BEGIN_NAMESPACE

class QDollyBackingStore;
class QDollyInput;
class QDollyScreen;

// A floating toplevel's frame: a title above it, with the box that closes it, and a line around.
constexpr int DollyTitleHeight = 24;
constexpr int DollyBorder = 1;

class QDollyWindow : public QPlatformWindow
{
public:
    explicit QDollyWindow(QWindow *window);
    ~QDollyWindow() override;

    void setGeometry(const QRect &rect) override;
    void setVisible(bool visible) override;
    void setWindowState(Qt::WindowStates state) override;
    void setWindowFlags(Qt::WindowFlags flags) override;
    void setWindowTitle(const QString &title) override;
    QMargins frameMargins() const override;
    WId winId() const override { return m_id; }
    bool isExposed() const override { return m_mapped; }
    bool isActive() const override;
    void raise() override;
    void lower() override;
    void requestActivateWindow() override;
    bool setMouseGrabEnabled(bool grab) override;
    bool setKeyboardGrabEnabled(bool grab) override;
    bool startSystemMove() override;
    // A floating window keeps the size Qt gives it: its hints are Qt's to honour.
    void propagateSizeHints() override {}

    QDollyScreen *page() const;
    bool isToplevel() const { return !window()->parent(); }
    bool isPopupLike() const;
    bool takesFocus() const;
    // A toplevel that fills the page: the program's main windows, and any fullscreen or maximized.
    bool fills() const;
    bool decorated() const;
    // The toplevel and its decoration on the page.
    QRect frameRect() const;
    // Places the window by the rules above and tells Qt where it is.
    void place();

    QDollyBackingStore *backingStore = nullptr;
    QString title;

private:
    WId m_id;
    bool m_mapped = false;
    Qt::WindowStates m_state = Qt::WindowNoState;
    QRect m_requested;
};

class QDollyBackingStore : public QPlatformBackingStore
{
public:
    explicit QDollyBackingStore(QWindow *window);
    ~QDollyBackingStore() override;

    QPaintDevice *paintDevice() override { return &image; }
    void flush(QWindow *window, const QRegion &region, const QPoint &offset) override;
    void resize(const QSize &size, const QRegion &staticContents) override;
    void beginPaint(const QRegion &region) override;
    QImage toImage() const override { return image; }

    QImage image;
};

class QDollyCursor : public QPlatformCursor
{
public:
    explicit QDollyCursor(QDollyScreen *page) : m_page(page) {}
    void changeCursor(QCursor *cursor, QWindow *window) override;
    QPoint pos() const override;

private:
    QDollyScreen *m_page;
    uint32_t m_shape = DOLLY_DISPLAY_CURSOR_DEFAULT;
};

// The page: the frame display@0 leases, the windows on it, lowest first, and what changed.
class QDollyScreen : public QObject, public QPlatformScreen
{
public:
    explicit QDollyScreen(const dolly_display_surface &lease);
    ~QDollyScreen() override;

    QRect geometry() const override { return QRect(0, 0, int(m_lease.width), int(m_lease.height)); }
    int depth() const override { return 32; }
    QImage::Format format() const override { return QImage::Format_ARGB32_Premultiplied; }
    QSizeF physicalSize() const override;
    QDpi logicalDpi() const override { return QDpi(96, 96); }
    QDpi logicalBaseDpi() const override { return QDpi(96, 96); }
    QPlatformCursor *cursor() const override { return m_cursor.get(); }
    QWindow *topLevelAt(const QPoint &point) const override;
    QString name() const override { return QStringLiteral("page"); }
    QString manufacturer() const override { return QStringLiteral("Dolly"); }
    QString model() const override { return QStringLiteral("display@0"); }

    void map(QDollyWindow *window);
    void unmap(QDollyWindow *window);
    void raise(QDollyWindow *window);
    void lower(QDollyWindow *window);
    void windowGone(QDollyWindow *window);
    // The highest mapped toplevel whose frame has the point; inTitle when the point is on its title.
    QDollyWindow *windowAt(const QPoint &point, bool *inTitle = nullptr) const;
    QDollyWindow *focus() const { return m_focus; }
    void setFocus(QDollyWindow *window);
    void setPageFocused(bool focused);
    bool pageFocused() const { return m_pageFocused; }
    void setCursorShape(uint32_t shape);
    // The page resized its canvas: the frame and the windows that fill it follow.
    void resizePage(uint32_t width, uint32_t height);
    void damage(const QRect &rect);
    // The page may show something else: all of the frame is handed over again.
    void damageAll();

    QDollyWindow *mouseGrab = nullptr;
    QDollyWindow *keyboardGrab = nullptr;
    QDollyInput *input = nullptr;
    uint64_t generation() const { return m_lease.generation; }

protected:
    bool event(QEvent *event) override;

private:
    void present();
    QImage titleImage(QDollyWindow *window) const;
    QDollyWindow *topFocusable() const;

    dolly_display_surface m_lease;
    QImage m_frame;
    QRegion m_damage;
    // display@0's buffer the last frame went out of: it holds that frame (present()).
    const unsigned char *m_presented = nullptr;
    bool m_stale = true;
    bool m_presentPosted = false;
    bool m_pageFocused = true;
    QList<QDollyWindow *> m_stack;
    QDollyWindow *m_focus = nullptr;
    std::unique_ptr<QDollyCursor> m_cursor;
};

// The page's pointer and keys: input@0's records, read by a thread that waits for them, become
// Qt's events for the window a server would send them to.
class QDollyInput : public QObject
{
public:
    QDollyInput(QDollyScreen *page, uint64_t generation);
    ~QDollyInput() override;

    QPoint position;
    Qt::KeyboardModifiers modifiers;
    // Qt's moving of a window (startSystemMove) or a press on a floating window's title.
    bool startMove(QDollyWindow *window);
    void windowGone(QDollyWindow *window);
    // The windows under the pointer changed: Qt's enter and leave follow.
    void pointerChanged();

protected:
    bool event(QEvent *event) override;

private:
    struct Shared;
    void record(const dolly_input_event &record);
    void pointerRecord(const dolly_input_event &record);
    void keyRecord(const dolly_input_event &record);
    void textRecord(const dolly_input_event &record);
    void scrollRecord(const dolly_input_event &record);
    void releaseButtons();
    QDollyWindow *pointerTarget() const;
    void sendMouse(QDollyWindow *window, Qt::MouseButton button, QEvent::Type type);

    QDollyScreen *m_page;
    uint64_t m_generation;
    std::shared_ptr<Shared> m_shared;
    std::thread m_reader;
    Qt::MouseButtons m_buttons;
    bool m_present = false;
    QPointer<QWindow> m_entered;
    QDollyWindow *m_pressed = nullptr;
    QDollyWindow *m_moving = nullptr;
    bool m_closing = false;
    QPoint m_moveOffset;
};

// The page's clipboard as text; a copy of other formats stays in the program.
class QDollyClipboard : public QPlatformClipboard
{
public:
    explicit QDollyClipboard(uint64_t generation) : m_generation(generation) {}
    ~QDollyClipboard() override;

    QMimeData *mimeData(QClipboard::Mode mode = QClipboard::Clipboard) override;
    void setMimeData(QMimeData *data, QClipboard::Mode mode = QClipboard::Clipboard) override;
    bool supportsMode(QClipboard::Mode mode) const override { return mode == QClipboard::Clipboard; }
    bool ownsMode(QClipboard::Mode mode) const override;

private:
    uint64_t m_generation;
    std::unique_ptr<QMimeData> m_own;
    std::unique_ptr<QMimeData> m_page;
    QByteArray m_written;
};

class QDollyIntegration : public QPlatformIntegration
{
public:
    // Null where this process may not have the page: then Qt tries its next platform.
    static QDollyIntegration *create();
    ~QDollyIntegration() override;

    bool hasCapability(Capability capability) const override;
    QPlatformWindow *createPlatformWindow(QWindow *window) const override;
    QPlatformBackingStore *createPlatformBackingStore(QWindow *window) const override;
    QAbstractEventDispatcher *createEventDispatcher() const override;
    void initialize() override;
    QPlatformFontDatabase *fontDatabase() const override;
    QPlatformClipboard *clipboard() const override;
    QPlatformNativeInterface *nativeInterface() const override;
    QVariant styleHint(StyleHint hint) const override;
    Qt::KeyboardModifiers queryKeyboardModifiers() const override;
    QStringList themeNames() const override;
    QPlatformTheme *createPlatformTheme(const QString &name) const override;

    static QDollyScreen *page();

private:
    QDollyIntegration(const dolly_display_surface &lease, uint64_t input);

    QDollyScreen *m_page;
    uint64_t m_input;
    mutable std::unique_ptr<QPlatformFontDatabase> m_fontDatabase;
    mutable std::unique_ptr<QPlatformClipboard> m_clipboard;
    mutable std::unique_ptr<QPlatformNativeInterface> m_nativeInterface;
};

QT_END_NAMESPACE

#endif
