// whitney in a threaded program, as Ladybird is one (-pthread, C++23, no exceptions): a thread that
// allocates, takes a mutex, paints a 64 by 64 image and writes a pipe, over and over; the main
// thread owns the window, polls its records and the pipe together, and draws a fill, a line of text
// and the thread's image each time the image changed. It ends after 600 frames, or on `q`, and
// prints its frames and the thread's paints. Usage: threaded.
#include <poll.h>
#include <unistd.h>

#include <atomic>
#include <cstdint>
#include <cstdio>
#include <mutex>
#include <thread>
#include <vector>

#include "whitney.h"

namespace {
std::mutex painting;
uint32_t image[64 * 64];
std::atomic<bool> running{true};
std::atomic<long> paints{0};

void paint(int signal) {
  for (uint32_t step = 0; running; ++step) {
    std::vector<uint32_t> row(64, 0xFF000000 | step * 0x010203);  // An allocation each time.
    {
      std::lock_guard<std::mutex> held(painting);
      for (int y = 0; y < 64; ++y)
        for (int x = 0; x < 64; ++x) image[y * 64 + x] = (x + y + step) % 16 < 8 ? row[x] : 0xFFF2D45C;
    }
    ++paints;
    const char changed = 1;
    if (write(signal, &changed, 1) != 1) return;
    usleep(4000);
  }
}
}  // namespace

int main() {
  int pipe_ends[2];
  if (pipe(pipe_ends) != 0) return 1;
  whitney_window *window = whitney_open("threaded", 320, 200);
  if (!window) return 2;
  const int32_t picture = whitney_image(window, 64, 64);
  std::thread painter(paint, pipe_ends[1]);
  long frames = 0;
  for (bool quit = false; !quit && frames < 600;) {
    pollfd ready[2] = {{whitney_fd(window), POLLIN, 0}, {pipe_ends[0], POLLIN, 0}};
    poll(ready, 2, -1);
    whitney_record records[16];
    for (int32_t i = 0, count = whitney_read(window, records, 16); i < count; ++i)
      quit = quit || (records[i].type == 1 && records[i].action == 1 && records[i].key_length == 1 && records[i].data[0] == 'q');
    if (!(ready[1].revents & POLLIN)) continue;
    char drained[64];
    if (read(pipe_ends[0], drained, sizeof drained) <= 0) break;
    {
      std::lock_guard<std::mutex> held(painting);
      whitney_image_rows(window, picture, 0, 64, image);
    }
    const int32_t width = whitney_width(window), height = whitney_height(window);
    whitney_fill(window, 0, 0, width, height, 0xFF5C3A1C);
    whitney_text(window, 20, 40, "whitney, threaded", 0xFFF2D45C, 24);
    whitney_blit(window, 20, 60, 128, 128, picture, 0);
    whitney_present(window, 0, 0, width, height);
    ++frames;
  }
  running = false;
  painter.join();
  std::printf("threaded: %ld frames, %ld paints\n", frames, paints.load());
  whitney_close(window);
  return frames == 600 ? 0 : 3;
}
