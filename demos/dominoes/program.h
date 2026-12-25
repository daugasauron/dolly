// program.h: a command that the chain has typed, run by the shell: what it says, and how it ends.
#pragma once
#include <fcntl.h>
#include <poll.h>
#include <spawn.h>
#include <sys/wait.h>
#include <unistd.h>

#include <atomic>
#include <cerrno>
#include <csignal>
#include <cstring>
#include <cstdlib>
#include <mutex>
#include <string>
#include <thread>

extern char **environ;

class Program {
 public:
  explicit Program(const std::string &command) : thread([this, command] { run(command); }) {}
  ~Program() { stops = true, thread.join(); }                 // and what it left behind
  void stop() { stops = true; }                            // with all it has started
  Program(const Program &) = delete;
  bool ended() const { return over; }
  int status() const { return result; }                    // once it has ended
  std::string says() { std::lock_guard<std::mutex> held(saying); return said; }

 private:
  static constexpr size_t Most = 4096;                     // of what it says is kept; the rest is read and forgotten
  std::mutex saying;
  std::string said;
  std::atomic<bool> stops{false};
  std::atomic<int> result{127};
  std::atomic<bool> over{false};
  std::thread thread;
  // The shell stays when the command is through, so that what the command left behind is still the shell's: the signal that ends
  // the shell ends them too. Its answer comes over one pipe, how it ended over another.
  void run(const std::string &command) {
    int out[2], how[2], stay[2];
    if (pipe2(out, O_CLOEXEC) || pipe2(how, O_CLOEXEC) || pipe2(stay, O_CLOEXEC)) { over = true; return; }
    posix_spawn_file_actions_t to;
    posix_spawn_file_actions_init(&to);
    posix_spawn_file_actions_adddup2(&to, stay[0], 0), posix_spawn_file_actions_adddup2(&to, how[1], 1), posix_spawn_file_actions_adddup2(&to, out[1], 2);
    const char *shell = getenv("SHELL");
    const char *arguments[] = {shell ? shell : "/bin/sh", "-c", "eval \"$1\" </dev/null >&2; echo $?; read stay", "sh", command.c_str(), nullptr};
    pid_t p = 0;
    const int wrong = posix_spawn(&p, arguments[0], &to, nullptr, const_cast<char **>(arguments), environ);
    posix_spawn_file_actions_destroy(&to), close(out[1]), close(how[1]), close(stay[0]);
    if (wrong) hear(std::string(arguments[0]) + ": " + strerror(wrong));
    else {
      for (bool told = false; !stops;) {
        pollfd two[] = {{out[0], POLLIN, 0}, {how[0], POLLIN, 0}};
        poll(two, told ? 1 : 2, 20);
        char some[512];
        if (two[0].revents) {
          const ssize_t n = read(out[0], some, sizeof some);
          if (n > 0) { hear({some, size_t(n)}); continue; }
        }
        if (told) break;                                   // and nothing more to read: what still holds the pipe isn't waited for
        if (two[1].revents) {
          const ssize_t n = read(how[0], some, sizeof some - 1);
          if (n > 0) some[n] = 0, result = atoi(some);
          else {                                           // the command ended the shell itself
            int status = 0;
            waitpid(p, &status, 0), p = 0;
            result = WIFEXITED(status) ? WEXITSTATUS(status) : 128 + WTERMSIG(status);
          }
          told = true;
        }
      }
      if (stops) result = 128 + SIGKILL;
      over = true;
      while (!stops) usleep(20000);
      if (p) kill(p, SIGKILL), waitpid(p, nullptr, 0);
    }
    close(out[0]), close(how[0]), close(stay[1]);
    over = true;
  }
  void hear(const std::string &more) {
    std::lock_guard<std::mutex> held(saying);
    said.append(more, 0, Most - std::min(Most, said.size()));
  }
};
