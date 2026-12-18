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
#include <LibWebView/BrowserProcess.h>
#include <LibWebView/Process.h>
#include <UI/Dolly/Application.h>

// A window of its own for URLs another `ladybird` gave this one.
static void open_window(Ladybird::Application& app, Vector<URL::URL> const& urls)
{
    if (auto result = app.new_window(urls); result.is_error())
        warnln("ladybird: no new window: {}", result.error());
}

// Whether a live `ladybird` holds the profile (its PID file, upstream's BrowserProcess).
static bool another_holds_the_profile()
{
    auto paths = WebView::Process::paths_for_process("Ladybird"sv);
    if (paths.is_error())
        return false;
    auto pid = WebView::Process::get_process_pid("Ladybird"sv, paths.value().pid_path);
    return !pid.is_error() && pid.value().has_value();
}

ErrorOr<int> ladybird_main(Main::Arguments arguments)
{
    // The application opens the profile's database as it starts, which Dolly's SQLite finds locked
    // while another holds it: this one, on its way to handing its URLs over, opens none (as
    // upstream's --force-new-process does).
    Vector<StringView> strings;
    Vector<char*> argv;
    for (int i = 0; i < arguments.argc; ++i) {
        strings.append(arguments.strings[i]);
        argv.append(arguments.argv[i]);
    }
    if (another_holds_the_profile()) {
        for (auto flag : { "--disable-sql-database"sv, "--disable-http-disk-cache"sv }) {
            strings.append(flag);
            argv.append(const_cast<char*>(flag.characters_without_null_termination()));
        }
    }
    argv.append(nullptr);
    auto app = TRY(Ladybird::Application::create({ .argc = static_cast<int>(strings.size()), .argv = argv.data(), .strings = strings.span() }));

    // One process holds the profile (its database, which a second would find locked): a second
    // `ladybird` gives its URLs to the first (upstream's BrowserProcess), which opens them in a window
    // of its own, a tab asked or not: under a window manager a launch is a window.
    WebView::BrowserProcess browser_process;
    if (auto const& options = Ladybird::Application::browser_options(); !options.headless_mode.has_value()) {
        if (options.force_new_process == WebView::ForceNewProcess::No) {
            auto disposition = browser_process.connect(options.raw_urls, options.new_window);
            if (disposition.is_error()) {
                warnln("ladybird: no other to hand the URLs to: {}", disposition.error());
            } else if (disposition.value() == WebView::BrowserProcess::ProcessDisposition::ExitProcess) {
                outln("Opening in existing process");
                fflush(nullptr);
                _exit(0);
            }
        }
        browser_process.on_new_tab = [&app](Vector<URL::URL> const& urls) { open_window(*app, urls); };
        browser_process.on_new_window = [&app](Vector<URL::URL> const& urls) { open_window(*app, urls); };
        TRY(app->new_window(options.urls));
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
