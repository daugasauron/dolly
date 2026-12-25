#include "screen.hpp"
#include "colours.hpp"
#include <algorithm>
#include <format>
#include <sys/ioctl.h>
size terminal() {
  winsize now{};
  return ioctl(1, TIOCGWINSZ, &now) == 0 && now.ws_col > 0 && now.ws_row > 2 ? size{now.ws_col, now.ws_row - 1} : size{76, 26};
}
// A light's colour, between the two of colours.hpp it lies between.
static std::array<int, 3> shade(double light) {
  const double at = std::clamp((light + 0.75) / 1.6, 0.0, 0.999) * (colours.size() - 1), part = at - int(at);
  std::array<int, 3> mixed;
  for (int i = 0; i < 3; ++i) mixed[i] = int(colours[int(at)][i] * (1 - part) + colours[int(at) + 1][i] * part);
  return mixed;
}
// Each character is two pixels: its upper half in one colour, its lower half in the other.
std::string picture(const std::vector<spot> &spots, size of) {
  const int wide = of.columns, high = of.rows * 2;
  const double scale = std::min(wide, high) * 0.75;
  std::vector<double> near(wide * high, 0), light(wide * high, -9);
  for (const auto &[at, bright] : spots) {
    const double by = 1 / (at.z + 5);
    const int x = int(wide / 2.0 + at.x * by * scale), y = int(high / 2.0 - at.y * by * scale), i = y * wide + x;
    if (x >= 0 && y >= 0 && x < wide && y < high && by > near[i]) near[i] = by, light[i] = bright;
  }
  std::string text = "\x1b[H";
  for (int y = 0; y < high; y += 2) {
    for (int x = 0; x < wide; ++x) {
      const double upper = light[y * wide + x], lower = light[(y + 1) * wide + x];
      if (upper < -5 && lower < -5) { text += "\x1b[0m "; continue; }
      const auto [r, g, b] = shade(upper < -5 ? lower : upper);
      text += std::format("\x1b[0;38;2;{};{};{}", r, g, b);
      if (upper > -5 && lower > -5) {
        const auto [red, green, blue] = shade(lower);
        text += std::format(";48;2;{};{};{}", red, green, blue);
      }
      text += upper < -5 ? "m▄" : "m▀";
    }
    text += "\x1b[0m\r\n";
  }
  return text;
}
