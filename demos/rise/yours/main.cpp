#include "screen.hpp"
#include <chrono>
#include <iostream>
#include <thread>
int main() {
  std::cout << "\x1b[2J\x1b[?25l";
  for (int frame = 0; frame < 600; ++frame) {
    const size now = terminal();
    std::cout << picture(ring(frame * 0.03, now.columns < now.rows * 2 ? now.columns : now.rows * 2), now) << std::flush;
    std::this_thread::sleep_for(std::chrono::milliseconds(16));
  }
  std::cout << "\x1b[?25hIts colours are in colours.hpp" << std::endl;
}
