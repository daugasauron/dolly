/*
 * Ladybird on Dolly's whitney: `ladybird [URL...]`, one window under whatever manager runs.
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#include <stdio.h>
#include <unistd.h>

#include <LibMain/Main.h>
#include <UI/Dolly/Application.h>
#include <UI/Dolly/BrowserWindow.h>

ErrorOr<int> ladybird_main(Main::Arguments arguments)
{
    auto app = TRY(Ladybird::Application::create(arguments));

    OwnPtr<Ladybird::BrowserWindow> window;
    if (auto const& options = Ladybird::Application::browser_options(); !options.headless_mode.has_value()) {
        window = TRY(Ladybird::BrowserWindow::create(options.urls));
        app->set_window(window.ptr());
    }

    // The helpers are threads of this process on Dolly, still running: the process ends as it would
    // when they were processes, without the application's teardown or static destructors under them.
    auto result = app->execute();
    fflush(nullptr);
    _exit(result.is_error() ? 1 : result.value());
}
