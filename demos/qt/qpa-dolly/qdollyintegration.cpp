// The integration: the page's leases, its one screen, fonts by fontconfig, the clipboard.
// SPDX-License-Identifier: LGPL-3.0-only OR GPL-2.0-only OR GPL-3.0-only

#include "qdolly.h"

#include <QtCore/QMimeData>
#include <QtGui/private/qgenericunixeventdispatcher_p.h>
#include <QtGui/private/qgenericunixfontdatabase_p.h>
#include <QtGui/private/qgenericunixtheme_p.h>
#include <QtGui/private/qguiapplication_p.h>
#include <qpa/qplatformnativeinterface.h>
#include <qpa/qwindowsysteminterface.h>

#include <dolly/clipboard.h>

#include <fcntl.h>
#include <stdlib.h>
#include <termios.h>
#include <unistd.h>

QT_BEGIN_NAMESPACE

// While the program has the page's keys, Ctrl+C is Copy, as in a window on a desktop: its
// terminal makes no signal of the interrupt key (ISIG off) until the page is the terminal's again.
static int terminal = -1;
static struct termios terminalModes;

static void terminalKeysBack()
{
    if (terminal < 0)
        return;
    tcsetattr(terminal, TCSANOW, &terminalModes);
    close(terminal);
    terminal = -1;
}

// A program may end without destroying its application, so its end gives the key back too.
static void terminalKeysMine()
{
    static bool atExit;
    if ((terminal = open("/dev/tty", O_RDWR | O_NOCTTY | O_CLOEXEC)) < 0)
        return;
    if (tcgetattr(terminal, &terminalModes) == 0 && (terminalModes.c_lflag & ISIG)) {
        struct termios modes = terminalModes;
        modes.c_lflag &= ~ISIG;
        if (tcsetattr(terminal, TCSANOW, &modes) == 0) {
            if (!atExit)
                atExit = atexit(terminalKeysBack) == 0;
            return;
        }
    }
    close(terminal);
    terminal = -1;
}

QDollyIntegration *QDollyIntegration::create()
{
    // The page's one frame: a process that is not the terminal's foreground command has none.
    dolly_display_surface lease;
    uint64_t input;
    if (dolly_display_acquire(&lease) != 0)
        return nullptr;
    if (dolly_input_acquire(&input) != 0) {
        dolly_display_release(lease.generation);
        return nullptr;
    }
    return new QDollyIntegration(lease, input);
}

QDollyIntegration::QDollyIntegration(const dolly_display_surface &lease, uint64_t input)
    : m_page(new QDollyScreen(lease)), m_input(input)
{
    uint64_t clipboard;
    if (dolly_clipboard_acquire(&clipboard) == 0)
        m_clipboard = std::make_unique<QDollyClipboard>(clipboard);
    terminalKeysMine();
}

QDollyIntegration::~QDollyIntegration()
{
    m_clipboard.reset();
    delete m_page->input;
    m_page->input = nullptr;
    QWindowSystemInterface::handleScreenRemoved(m_page);
    terminalKeysBack();
}

void QDollyIntegration::initialize()
{
    QWindowSystemInterface::handleScreenAdded(m_page, true);
    m_page->input = new QDollyInput(m_page, m_input);
}

QDollyScreen *QDollyIntegration::page()
{
    return static_cast<QDollyIntegration *>(QGuiApplicationPrivate::platformIntegration())->m_page;
}

bool QDollyIntegration::hasCapability(Capability capability) const
{
    switch (capability) {
    case ThreadedPixmaps:
    case MultipleWindows:
    case NonFullScreenWindows:
    case WindowActivation:
        return true;
    default:
        return QPlatformIntegration::hasCapability(capability);
    }
}

QPlatformWindow *QDollyIntegration::createPlatformWindow(QWindow *window) const
{
    return new QDollyWindow(window);
}

QPlatformBackingStore *QDollyIntegration::createPlatformBackingStore(QWindow *window) const
{
    return new QDollyBackingStore(window);
}

QAbstractEventDispatcher *QDollyIntegration::createEventDispatcher() const
{
    return createUnixEventDispatcher();
}

QPlatformFontDatabase *QDollyIntegration::fontDatabase() const
{
    if (!m_fontDatabase)
        m_fontDatabase = std::make_unique<QGenericUnixFontDatabase>();
    return m_fontDatabase.get();
}

QPlatformClipboard *QDollyIntegration::clipboard() const
{
    // Without the page's clipboard a copy stays in the program.
    if (!m_clipboard)
        m_clipboard = std::make_unique<QPlatformClipboard>();
    return m_clipboard.get();
}

QPlatformNativeInterface *QDollyIntegration::nativeInterface() const
{
    if (!m_nativeInterface)
        m_nativeInterface = std::make_unique<QPlatformNativeInterface>();
    return m_nativeInterface.get();
}

// A caret that blinks is a whole frame handed to the page twice a second: it stays.
QVariant QDollyIntegration::styleHint(StyleHint hint) const
{
    if (hint == CursorFlashTime)
        return 0;
    return QPlatformIntegration::styleHint(hint);
}

Qt::KeyboardModifiers QDollyIntegration::queryKeyboardModifiers() const
{
    return m_page->input ? m_page->input->modifiers : Qt::NoModifier;
}

QStringList QDollyIntegration::themeNames() const
{
    return { QString::fromLatin1(QGenericUnixTheme::name) };
}

QPlatformTheme *QDollyIntegration::createPlatformTheme(const QString &name) const
{
    return QGenericUnixTheme::createUnixTheme(name);
}

// The clipboard: the page's text. What the program copied in other formats it reads back while
// the page still holds the text it wrote.

QDollyClipboard::~QDollyClipboard()
{
    dolly_clipboard_release(m_generation);
}

QMimeData *QDollyClipboard::mimeData(QClipboard::Mode mode)
{
    if (mode != QClipboard::Clipboard)
        return nullptr;
    QByteArray text(DOLLY_CLIPBOARD_CAPACITY, Qt::Uninitialized);
    const int64_t length = dolly_clipboard_read(m_generation, text.data(), size_t(text.size()));
    text.resize(length < 0 ? 0 : qMin<int64_t>(length, text.size()));
    if (m_own && text == m_written)
        return m_own.get();
    if (!m_page)
        m_page = std::make_unique<QMimeData>();
    if (m_page->text().toUtf8() != text)
        m_page->setText(QString::fromUtf8(text));
    return m_page.get();
}

void QDollyClipboard::setMimeData(QMimeData *data, QClipboard::Mode mode)
{
    if (mode != QClipboard::Clipboard)
        return;
    if (data != m_own.get())
        m_own.reset(data);
    m_written = m_own && m_own->hasText() ? m_own->text().toUtf8() : QByteArray();
    if (m_written.size() <= DOLLY_CLIPBOARD_CAPACITY)
        dolly_clipboard_write(m_generation, m_written.constData(), size_t(m_written.size()));
    emitChanged(mode);
}

bool QDollyClipboard::ownsMode(QClipboard::Mode mode) const
{
    return mode == QClipboard::Clipboard && m_own;
}

QT_END_NAMESPACE
