// The pointer and the keyboard: input@0's records become Qt's events for the window an X server
// would send them to (the one under the pointer, the one a button was pressed in, a popup's
// grab, the toplevel with the keys).
// SPDX-License-Identifier: LGPL-3.0-only OR GPL-2.0-only OR GPL-3.0-only

#include "qdolly.h"

#include <QtCore/QCoreApplication>
#include <QtCore/QElapsedTimer>
#include <QtCore/QMutex>
#include <QtGui/QWindow>
#include <qpa/qwindowsysteminterface.h>

#include <string.h>

QT_BEGIN_NAMESPACE

static const QEvent::Type RecordEvent = QEvent::Type(QEvent::registerEventType());

struct DollyRecord : QEvent
{
    explicit DollyRecord(const dolly_input_event &record) : QEvent(RecordEvent), record(record) {}
    dolly_input_event record;
};

// The reader posts to the input while it lives.
struct QDollyInput::Shared
{
    QMutex mutex;
    QDollyInput *receiver;
};

static ulong timestamp()
{
    static QElapsedTimer clock;
    if (!clock.isValid())
        clock.start();
    return ulong(clock.elapsed());
}

static Qt::KeyboardModifiers modifiersOf(uint32_t modifiers)
{
    Qt::KeyboardModifiers result;
    if (modifiers & DOLLY_INPUT_MOD_SHIFT)
        result |= Qt::ShiftModifier;
    if (modifiers & DOLLY_INPUT_MOD_CONTROL)
        result |= Qt::ControlModifier;
    if (modifiers & DOLLY_INPUT_MOD_ALT)
        result |= Qt::AltModifier;
    if (modifiers & DOLLY_INPUT_MOD_META)
        result |= Qt::MetaModifier;
    return result;
}

QDollyInput::QDollyInput(QDollyScreen *page, uint64_t generation)
    : m_page(page), m_generation(generation), m_shared(std::make_shared<Shared>())
{
    m_shared->receiver = this;
    // input@0 has a call that waits, not a descriptor: a thread waits in it and posts each record.
    m_reader = std::thread([generation, shared = m_shared] {
        for (;;) {
            dolly_input_event record;
            const int status = dolly_input_next_event(generation, &record, -1);
            if (status < 0)
                return;
            if (status == 0)
                continue;
            QMutexLocker locker(&shared->mutex);
            if (!shared->receiver)
                return;
            QCoreApplication::postEvent(shared->receiver, new DollyRecord(record));
        }
    });
}

QDollyInput::~QDollyInput()
{
    {
        QMutexLocker locker(&m_shared->mutex);
        m_shared->receiver = nullptr;
    }
    dolly_input_release(m_generation);
    m_reader.detach();
}

bool QDollyInput::event(QEvent *event)
{
    if (event->type() != RecordEvent)
        return QObject::event(event);
    record(static_cast<DollyRecord *>(event)->record);
    return true;
}

void QDollyInput::record(const dolly_input_event &record)
{
    switch (record.type) {
    case DOLLY_INPUT_EVENT_KEY:
        keyRecord(record);
        break;
    case DOLLY_INPUT_EVENT_TEXT:
        textRecord(record);
        break;
    case DOLLY_INPUT_EVENT_POINTER:
        pointerRecord(record);
        break;
    case DOLLY_INPUT_EVENT_SCROLL:
        scrollRecord(record);
        break;
    case DOLLY_INPUT_EVENT_POINTER_PRESENCE:
        m_present = record.action != 0;
        pointerChanged();
        break;
    case DOLLY_INPUT_EVENT_FOCUS:
        if (!record.action)
            releaseButtons();
        m_page->setPageFocused(record.action != 0);
        break;
    case DOLLY_INPUT_EVENT_DROPPED:
        releaseButtons();
        break;
    case DOLLY_INPUT_EVENT_SURFACE:
        m_page->resizePage(uint32_t(record.x), uint32_t(record.y));
        break;
    default:
        break;
    }
}

// The window the pointer's events go to: a popup's grab, else the one a button was pressed in
// while one is held, else the one under the pointer.
QDollyWindow *QDollyInput::pointerTarget() const
{
    if (m_page->mouseGrab)
        return m_page->mouseGrab;
    if (m_pressed)
        return m_pressed;
    return m_present ? m_page->windowAt(position) : nullptr;
}

void QDollyInput::pointerChanged()
{
    if (m_buttons)
        return;
    bool inTitle = false;
    QDollyWindow *under = m_present ? m_page->windowAt(position, &inTitle) : nullptr;
    QWindow *now = under && !inTitle ? under->window() : nullptr;
    if (now == m_entered)
        return;
    QWindow *old = m_entered;
    m_entered = now;
    const QPointF local = now ? QPointF(position - now->handle()->mapToGlobal(QPoint())) : QPointF();
    QWindowSystemInterface::handleEnterLeaveEvent(now, old, local, QPointF(position));
}

void QDollyInput::windowGone(QDollyWindow *window)
{
    if (m_pressed == window)
        m_pressed = nullptr;
    if (m_moving == window)
        m_moving = nullptr;
    if (m_entered == window->window())
        m_entered = nullptr;
}

void QDollyInput::sendMouse(QDollyWindow *window, Qt::MouseButton button, QEvent::Type type)
{
    const QPoint local = position - window->mapToGlobal(QPoint());
    QWindowSystemInterface::handleMouseEvent(window->window(), timestamp(), QPointF(local), QPointF(position),
                                             m_buttons, button, type, modifiers);
}

// The page stopped telling: a button whose release may be lost is let go.
void QDollyInput::releaseButtons()
{
    m_moving = nullptr;
    for (Qt::MouseButton button : { Qt::LeftButton, Qt::MiddleButton, Qt::RightButton, Qt::BackButton, Qt::ForwardButton }) {
        if (!(m_buttons & button))
            continue;
        m_buttons &= ~button;
        if (QDollyWindow *target = pointerTarget())
            sendMouse(target, button, QEvent::MouseButtonRelease);
    }
    m_pressed = nullptr;
    pointerChanged();
}

bool QDollyInput::startMove(QDollyWindow *window)
{
    if (window->fills() || !window->isToplevel() || window->isPopupLike() || !(m_buttons & Qt::LeftButton))
        return false;
    m_moving = window;
    m_closing = false;
    m_moveOffset = position - window->geometry().topLeft();
    return true;
}

void QDollyInput::pointerRecord(const dolly_input_event &record)
{
    static const Qt::MouseButton buttons[] = { Qt::LeftButton, Qt::MiddleButton, Qt::RightButton,
                                               Qt::BackButton, Qt::ForwardButton };
    const uint32_t index = (record.flags >> 8) & 7;
    const Qt::MouseButton button = index < 5 ? buttons[index] : Qt::NoButton;
    modifiers = modifiersOf(record.modifiers);
    position = QPoint(record.x, record.y);
    m_present = true;

    // A toplevel being moved follows the pointer until the release; a press on its title's box
    // closes it at a release there.
    if (m_moving) {
        QDollyWindow *window = m_moving;
        if (record.action != DOLLY_POINTER_ACTION_RELEASE) {
            if (!m_closing) {
                const QRect rect(position - m_moveOffset, window->geometry().size());
                window->window()->setPosition(rect.topLeft());
            }
            return;
        }
        if (!(m_buttons & button))
            return;
        m_moving = nullptr;
        m_buttons &= ~button;
        const QRect frame = window->frameRect();
        if (m_closing && frame.contains(position) && position.y() < frame.top() + DollyTitleHeight
            && position.x() >= frame.right() + 1 - DollyTitleHeight) {
            QWindowSystemInterface::handleCloseEvent(window->window());
        } else if (!m_closing && m_pressed) {
            sendMouse(m_pressed, button, QEvent::MouseButtonRelease);
        }
        m_pressed = nullptr;
        pointerChanged();
        return;
    }

    if (record.action == DOLLY_POINTER_ACTION_PRESS && button != Qt::NoButton) {
        bool inTitle = false;
        QDollyWindow *hit = m_page->windowAt(position, &inTitle);
        // A press on a toplevel brings it and its keys forward, unless a popup's grab decides what the press means.
        if (hit && !m_page->mouseGrab && hit->takesFocus()) {
            m_page->raise(hit);
            m_page->setFocus(hit);
        }
        if (hit && inTitle && button == Qt::LeftButton && !m_page->mouseGrab) {
            m_buttons |= button;
            startMove(hit);
            m_closing = position.x() >= hit->frameRect().right() + 1 - DollyTitleHeight;
            return;
        }
        pointerChanged();
        QDollyWindow *target = pointerTarget();
        if (target && !m_pressed && !m_page->mouseGrab)
            m_pressed = target;
        m_buttons |= button;
        if (target)
            sendMouse(target, button, QEvent::MouseButtonPress);
    } else if (record.action == DOLLY_POINTER_ACTION_RELEASE && button != Qt::NoButton) {
        QDollyWindow *target = pointerTarget();
        m_buttons &= ~button;
        if (target)
            sendMouse(target, button, QEvent::MouseButtonRelease);
        if (!m_buttons)
            m_pressed = nullptr;
        pointerChanged();
    } else {
        pointerChanged();
        if (QDollyWindow *target = pointerTarget())
            sendMouse(target, Qt::NoButton, QEvent::MouseMove);
    }
}

// A notch of a wheel: 100 pixels as Chromium counts it, three lines as Firefox does.
void QDollyInput::scrollRecord(const dolly_input_event &record)
{
    QDollyWindow *target = pointerTarget();
    if (!target)
        return;
    double notches = record.y / 1000.0;
    if (record.action == DOLLY_SCROLL_UNIT_PIXEL)
        notches /= 100.0;
    else if (record.action == DOLLY_SCROLL_UNIT_LINE)
        notches /= 3.0;
    else
        notches *= 10.0;
    const QPoint local = position - target->mapToGlobal(QPoint());
    QWindowSystemInterface::handleWheelEvent(target->window(), timestamp(), QPointF(local), QPointF(position),
                                             QPoint(), QPoint(0, -qRound(notches * 120)), modifiers);
}

// The keys a browser names by a word.
static const struct { const char *name; int key; const char *text; } namedKeys[] = {
    { "Enter", Qt::Key_Return, "\r" }, { "Tab", Qt::Key_Tab, "\t" }, { "Backspace", Qt::Key_Backspace, "\b" },
    { "Escape", Qt::Key_Escape, "\x1b" }, { "Delete", Qt::Key_Delete, "\x7f" }, { "Insert", Qt::Key_Insert, "" },
    { "Home", Qt::Key_Home, "" }, { "End", Qt::Key_End, "" }, { "PageUp", Qt::Key_PageUp, "" },
    { "PageDown", Qt::Key_PageDown, "" }, { "ArrowLeft", Qt::Key_Left, "" }, { "ArrowRight", Qt::Key_Right, "" },
    { "ArrowUp", Qt::Key_Up, "" }, { "ArrowDown", Qt::Key_Down, "" }, { "Clear", Qt::Key_Clear, "" },
    { "Shift", Qt::Key_Shift, "" }, { "Control", Qt::Key_Control, "" }, { "Alt", Qt::Key_Alt, "" },
    { "Meta", Qt::Key_Meta, "" }, { "OS", Qt::Key_Meta, "" }, { "AltGraph", Qt::Key_AltGr, "" },
    { "CapsLock", Qt::Key_CapsLock, "" }, { "NumLock", Qt::Key_NumLock, "" }, { "ScrollLock", Qt::Key_ScrollLock, "" },
    { "Pause", Qt::Key_Pause, "" }, { "PrintScreen", Qt::Key_Print, "" }, { "ContextMenu", Qt::Key_Menu, "" },
    { "Help", Qt::Key_Help, "" }, { "BrowserBack", Qt::Key_Back, "" }, { "BrowserForward", Qt::Key_Forward, "" },
    { "BrowserRefresh", Qt::Key_Refresh, "" }, { "BrowserHome", Qt::Key_HomePage, "" },
};

static QString recordString(const dolly_input_event &record, size_t start, size_t length)
{
    if (start + length > sizeof record.data)
        return QString();
    return QString::fromUtf8(reinterpret_cast<const char *>(record.data) + start, qsizetype(length));
}

void QDollyInput::keyRecord(const dolly_input_event &record)
{
    modifiers = modifiersOf(record.modifiers);
    // What a composition writes comes as text when it ends.
    if (record.flags & DOLLY_INPUT_FLAG_COMPOSING)
        return;
    QDollyWindow *target = m_page->keyboardGrab ? m_page->keyboardGrab : m_page->focus();
    if (!target)
        return;
    const QString name = recordString(record, 0, record.key_length);
    const QString code = recordString(record, record.key_length, record.code_length);
    Qt::KeyboardModifiers state = modifiers;
    if (code.startsWith(QLatin1StringView("Numpad")))
        state |= Qt::KeypadModifier;
    int key = 0;
    QString text;
    const QList<uint> characters = name.toUcs4();
    if (characters.size() == 1) {
        // A key that writes a character: Qt names it by the character's upper case, as X does.
        const char32_t character = characters.first();
        key = int(QChar::toUpper(character));
        if (!(modifiers & (Qt::ControlModifier | Qt::MetaModifier)))
            text = name;
        else if (character < 0x80 && QChar::isLetter(character))
            text = QChar(char16_t(QChar::toUpper(character) & 0x1f));
    } else {
        const QByteArray utf8 = name.toUtf8();
        for (const auto &named : namedKeys) {
            if (utf8 == named.name) {
                key = named.key;
                text = QString::fromLatin1(named.text);
                break;
            }
        }
        if (!key && utf8.size() >= 2 && utf8.size() <= 3 && utf8[0] == 'F') {
            const int number = utf8.mid(1).toInt();
            if (number >= 1 && number <= 35)
                key = Qt::Key_F1 + number - 1;
        }
        if (key == Qt::Key_Tab && (modifiers & Qt::ShiftModifier))
            key = Qt::Key_Backtab;
    }
    if (!key)
        return;
    const QEvent::Type type = record.action == DOLLY_KEY_ACTION_RELEASE ? QEvent::KeyRelease : QEvent::KeyPress;
    QWindowSystemInterface::handleKeyEvent(target->window(), timestamp(), type, key, state, text,
                                           record.action == DOLLY_KEY_ACTION_REPEAT);
}

// Text that no key wrote, a composition's: each character as a key of its own.
void QDollyInput::textRecord(const dolly_input_event &record)
{
    QDollyWindow *target = m_page->keyboardGrab ? m_page->keyboardGrab : m_page->focus();
    if (!target)
        return;
    const QString text = recordString(record, size_t(record.key_length) + record.code_length, record.text_length);
    for (const char32_t character : text.toUcs4()) {
        const QString one = QString::fromUcs4(&character, 1);
        const int key = character == '\n' || character == '\r' ? Qt::Key_Return : int(QChar::toUpper(character));
        QWindowSystemInterface::handleKeyEvent(target->window(), timestamp(), QEvent::KeyPress, key, modifiers & Qt::ShiftModifier, one);
        QWindowSystemInterface::handleKeyEvent(target->window(), timestamp(), QEvent::KeyRelease, key, modifiers & Qt::ShiftModifier, one);
    }
}

QT_END_NAMESPACE
