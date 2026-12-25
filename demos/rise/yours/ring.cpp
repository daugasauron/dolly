#include "ring.hpp"
#include <numbers>
constexpr double wide = 1.7, thick = 0.75;
std::vector<spot> ring(double time, int across) {
  std::vector<spot> all;
  const turn turned(time, time * 0.6);
  const double round = 2 * std::numbers::pi, step = 0.85 / across;
  for (double u = 0; u < round; u += step) {
    const double sine = std::sin(u), cosine = std::cos(u);
    for (double v = 0; v < round; v += step * 2) {
      const double up = std::sin(v), out = std::cos(v), from = wide + thick * out;
      const point faces = turned({out * cosine, out * sine, up}), at = turned({from * cosine, from * sine, thick * up});
      if (faces.x * at.x + faces.y * at.y + faces.z * (at.z + 5) < 0) // the side one sees
        all.push_back({at, 0.5 * faces.y - 0.6 * faces.z - 0.4 * faces.x});
    }
  }
  return all;
}
