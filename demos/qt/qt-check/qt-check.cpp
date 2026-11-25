// qt-check: a Qt Widgets window of the parts a browser's front end uses (Ladybird's): a menu
// bar, a location entry, a dialog, and a view that paints where it is clicked, typed at and
// scrolled. Each thing that happens is a line on standard output.
// SPDX-License-Identifier: MIT

#include <QApplication>
#include <QKeyEvent>
#include <QKeySequence>
#include <QLineEdit>
#include <QMainWindow>
#include <QMenuBar>
#include <QMessageBox>
#include <QPainter>
#include <QToolBar>
#include <QVBoxLayout>
#include <QWheelEvent>
#include <QWindow>

#include <stdio.h>

static void say(const QString &line)
{
    printf("%s\n", qPrintable(line));
    fflush(stdout);
}

// The view: a picture the program paints, as a browser paints its page.
class View : public QWidget
{
public:
    View()
    {
        setFocusPolicy(Qt::StrongFocus);
        setAttribute(Qt::WA_OpaquePaintEvent);
    }

protected:
    void resizeEvent(QResizeEvent *) override
    {
        m_picture = QImage(size(), QImage::Format_RGB32);
        m_picture.fill(QColor(0x20, 0x28, 0x30));
    }
    void paintEvent(QPaintEvent *) override
    {
        QPainter(this).drawImage(0, 0, m_picture);
    }
    void mousePressEvent(QMouseEvent *event) override
    {
        const QPoint at = event->position().toPoint();
        say(QStringLiteral("press %1 %2 %3").arg(int(event->button())).arg(at.x()).arg(at.y()));
        mark(QRect(at - QPoint(8, 8), QSize(16, 16)), QColor(0xe0, 0x60, 0x40));
    }
    void mouseReleaseEvent(QMouseEvent *event) override
    {
        say(QStringLiteral("release %1").arg(int(event->button())));
    }
    void keyPressEvent(QKeyEvent *event) override
    {
        const QString text = event->text();
        say(QStringLiteral("key %1").arg(text.isEmpty() || !text.at(0).isPrint() ? QKeySequence(event->key()).toString() : text));
        mark(QRect(8 + 20 * (m_keys++ % 60), 8, 16, 16), QColor(0x60, 0xc0, 0x60));
    }
    void wheelEvent(QWheelEvent *event) override
    {
        say(QStringLiteral("scroll %1").arg(event->angleDelta().y()));
        m_scrolled += event->angleDelta().y();
        mark(QRect(width() - 24, height() / 2 - m_scrolled / 4, 16, 16), QColor(0x40, 0x80, 0xe0));
    }
    void focusInEvent(QFocusEvent *) override { say(QStringLiteral("focus in")); }
    void focusOutEvent(QFocusEvent *) override { say(QStringLiteral("focus out")); }
    void enterEvent(QEnterEvent *) override { say(QStringLiteral("enter")); }
    void leaveEvent(QEvent *) override { say(QStringLiteral("leave")); }

private:
    void mark(const QRect &rect, const QColor &colour)
    {
        QPainter(&m_picture).fillRect(rect, colour);
        update(rect);
    }

    QImage m_picture;
    int m_keys = 0;
    int m_scrolled = 0;
};

class Window : public QMainWindow
{
public:
    Window()
    {
        setWindowTitle(QStringLiteral("qt-check"));
        QMenu *menu = menuBar()->addMenu(QStringLiteral("Menu"));
        menu->addAction(QStringLiteral("New Tab"), QKeySequence::AddTab, this, [this] {
            say(QStringLiteral("tab %1").arg(++m_tabs));
        });
        menu->addAction(QStringLiteral("Show a Dialog"), this, &Window::showDialog);
        menu->addAction(QStringLiteral("Fullscreen"), QKeySequence::FullScreen, this, [this] {
            setWindowState(windowState() ^ Qt::WindowFullScreen);
        });
        menu->addSeparator();
        menu->addAction(QStringLiteral("Quit"), QKeySequence::Quit, this, [] {
            say(QStringLiteral("quit"));
            QApplication::quit();
        });
        QToolBar *toolbar = addToolBar(QStringLiteral("Location"));
        toolbar->setMovable(false);
        m_location = new QLineEdit;
        m_location->setPlaceholderText(QStringLiteral("Where to"));
        connect(m_location, &QLineEdit::returnPressed, this, [this] {
            say(QStringLiteral("entry %1").arg(m_location->text()));
        });
        toolbar->addWidget(m_location);
        setCentralWidget(new View);
    }

protected:
    void showEvent(QShowEvent *) override
    {
        if (!m_shown++)
            say(QStringLiteral("mapped %1").arg(QGuiApplication::platformName()));
    }
    void changeEvent(QEvent *event) override
    {
        if (event->type() == QEvent::WindowStateChange) {
            const bool fullscreen = windowState() & Qt::WindowFullScreen;
            if (fullscreen != m_fullscreen)
                say(QStringLiteral("fullscreen %1").arg(m_fullscreen = fullscreen));
        }
        QMainWindow::changeEvent(event);
    }

private:
    void showDialog()
    {
        auto *box = new QMessageBox(QMessageBox::Question, QStringLiteral("A dialog"),
                                    QStringLiteral("Does the dialog show over the window?"),
                                    QMessageBox::Ok | QMessageBox::Cancel, this);
        box->setAttribute(Qt::WA_DeleteOnClose);
        connect(box, &QMessageBox::finished, this, [](int result) {
            say(QStringLiteral("dialog %1").arg(result == QMessageBox::Ok ? QStringLiteral("ok") : QStringLiteral("cancel")));
        });
        box->open();
        say(QStringLiteral("dialog shown"));
    }

    QLineEdit *m_location;
    int m_tabs = 0;
    int m_shown = 0;
    bool m_fullscreen = false;
};

int main(int argc, char **argv)
{
    QApplication application(argc, argv);
    Window window;
    window.resize(900, 600);
    window.show();
    return application.exec();
}
