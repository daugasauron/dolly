/*
 * Ladybird on Dolly's whitney: `ladybird [URL...]`, one window under whatever manager runs.
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#include <stdio.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#include <AK/Format.h>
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

// LibMain's main, here: the first program object's, so that the linker takes it before the entry of
// the Mojo runtime whitney links (libmojo-rt.a's, which a Mojo program's main needs).
int main(int argc, char** argv)
{
    tzset();
    Vector<StringView> arguments;
    arguments.ensure_capacity(argc);
    for (int i = 0; i < argc; ++i)
        arguments.unchecked_append({ argv[i], strlen(argv[i]) });
    auto result = ladybird_main({ .argc = argc, .argv = argv, .strings = arguments.span() });
    if (result.is_error()) {
        warnln("\033[31;1mRuntime error\033[0m: {}", result.release_error());
        return Main::return_code_for_errors();
    }
    return result.value();
}
