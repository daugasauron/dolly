// bell-tones BODY TONES [CUBE] [COUNT]: how the bronze body of that skin rings. README.md has both files.
#include "body.hpp"
using body::V;
static V minus(V a, V b) { return {a.x - b.x, a.y - b.y, a.z - b.z}; }
static V cross(V a, V b) { return {a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x}; }
static double dot(V a, V b) { return a.x * b.x + a.y * b.y + a.z * b.z; }

int main(int argc, char **argv) {
  if (argc < 3) return fprintf(stderr, "usage: bell-tones BODY TONES [CUBE metres] [COUNT]\n"), 2;
  const double begun = body::now(); FILE *file = fopen(argv[1], "rb"); int32_t head[2];
  if (!file || fread(head, 4, 2, file) != 2 || head[0] < 4 || head[1] < 12) return fprintf(stderr, "bell-tones: %s is no body\n", argv[1]), 1;
  body::Skin skin; skin.points.resize((size_t)head[0]), skin.faces.resize((size_t)head[1] / 3);
  std::vector<float> places((size_t)head[0] * 3); std::vector<int32_t> corners((size_t)head[1]);
  if (fread(places.data(), 4, places.size(), file) != places.size() || fread(corners.data(), 4, corners.size(), file) != corners.size()) return fprintf(stderr, "bell-tones: %s ends early\n", argv[1]), 1;
  fclose(file);
  for (size_t i = 0; i < skin.points.size(); i++) skin.points[i] = {places[3 * i], places[3 * i + 1], places[3 * i + 2]};
  for (size_t i = 0; i < skin.faces.size(); i++) for (size_t c = 0; c < 3; c++) if ((skin.faces[i][c] = corners[3 * i + c]) < 0 || corners[3 * i + c] >= head[0]) return fprintf(stderr, "bell-tones: a corner without a point\n"), 1;
  const int count = argc > 4 ? atoi(argv[4]) : 32, points = head[0]; const double cube = argc > 3 ? atof(argv[3]) : 0.07;
  const body::Ring ring = body::ring(skin, cube, 2, count); if ((int)ring.hertz.size() < count) return 1;

  // Along the skin's normal, for the ear and the hand: there a blow lands, and that moves the air.
  std::vector<V> normal((size_t)points, V{0, 0, 0}); for (auto &f : skin.faces) { const V n = cross(minus(skin.points[(size_t)f[1]], skin.points[(size_t)f[0]]), minus(skin.points[(size_t)f[2]], skin.points[(size_t)f[0]])); for (int c : f) { V &m = normal[(size_t)c]; m = {m.x + n.x, m.y + n.y, m.z + n.z}; } }
  std::vector<double> out((size_t)points * count);
  std::vector<std::thread> hands; const int share = 4; for (int h = 0; h < share; h++) hands.emplace_back([&, h] {
    std::vector<double> move((size_t)count * 3); for (int i = h; i < points; i += share) { V n = normal[(size_t)i]; const double l = std::sqrt(dot(n, n)) + 1e-30; n = {n.x / l, n.y / l, n.z / l}; V p = skin.points[(size_t)i];
      // A cube with a sliver of metal in it does not count: there the metal just under the skin says it.
      for (int in = 0; in < 6 && !body::moves(ring, p, move.data()); in++) p = {p.x - n.x * cube / 12, p.y - n.y * cube / 12, p.z - n.z * cube / 12};
      for (int t = 0; t < count; t++) out[(size_t)t * points + i] = (move[(size_t)3 * t] * n.x + move[(size_t)3 * t + 1] * n.y + move[(size_t)3 * t + 2] * n.z); }
  }); for (auto &h : hands) h.join();

  file = fopen((std::string(argv[2]) + ".new").c_str(), "wb"); if (!file) return perror(argv[2]), 1;
  const int32_t sizes[2] = {count, points}; const float whole[2] = {(float)ring.kilograms, (float)cube}; fwrite(sizes, 4, 2, file), fwrite(whole, 4, 2, file);
  std::vector<std::array<float, 4>> tone((size_t)count);
  for (int t = 0; t < count; t++) {
    // What the skin gives the air: the more, the longer the air's wave is not beside the wave on the skin (a rule of thumb).
    const double *u = &out[(size_t)t * points]; double push = 0, slope = 0, most = 1e-30; for (int i = 0; i < points; i++) most = std::max(most, std::fabs(u[i]));
    // Three points almost in a line, as at the tip of a drawn horn, would say an endless slope: none is steeper than from most to
    // least within the 8 mm that the bench has from point to point.
    const double steepest = std::pow(2 * most / 0.008, 2);
    for (auto &f : skin.faces) {
      const V a = skin.points[(size_t)f[0]], b = minus(skin.points[(size_t)f[1]], a), c = minus(skin.points[(size_t)f[2]], a); const V n = cross(b, c); const double twice = std::sqrt(dot(n, n)); if (twice < 1e-14) continue;
      const double x = u[f[0]], y = u[f[1]], z = u[f[2]], p = y - x, q = z - x;
      push += twice / 12 * (x * x + y * y + z * z + x * y + y * z + z * x), slope += std::min(steepest * twice / 2, (p * p * dot(c, c) - 2 * p * q * dot(b, c) + q * q * dot(b, b)) / twice / 2);
    }
    // A thin tip swings many times as far as the bell, whose own places would then be stored as nothing: beyond this it is stored as this.
    std::vector<double> far((size_t)points); for (int i = 0; i < points; i++) far[(size_t)i] = std::fabs(u[i]);
    std::nth_element(far.begin(), far.begin() + points * 99 / 100, far.end()); most = std::min(most, 4 * far[(size_t)points * 99 / 100] + 1e-30);
    const double hertz = ring.hertz[(size_t)t], beside = 2 * M_PI * hertz / 343 / std::sqrt(slope / push + 1e-9), gives = std::pow(beside, 4) / (1 + std::pow(beside, 4)), air = 412 * gives * push;
    const double fades = air / 2 + M_PI * hertz * 2.2e-4; // a second: by the air, and by the bronze's own loss
    tone[(size_t)t] = {(float)hertz, (float)(6.91 / fades), (float)std::sqrt(air), (float)(most / 32704)};
    fprintf(stdout, "%.1f Hz, %.0f s, %.3f\n", hertz, 6.91 / fades, std::sqrt(air));
  }
  fwrite(tone.data(), 16, tone.size(), file);
  // In steps of 64: finer is not heard, and packs badly.
  std::vector<int16_t> row((size_t)points); for (int t = 0; t < count; t++) { for (int i = 0; i < points; i++) row[(size_t)i] = (int16_t)(64 * std::lround(std::clamp(out[(size_t)t * points + i] / tone[(size_t)t][3], -32704.0, 32704.0) / 64)); fwrite(row.data(), 2, row.size(), file); }
  if (fclose(file) || rename((std::string(argv[2]) + ".new").c_str(), argv[2])) return perror(argv[2]), 1;
  printf("%.1f kg, %d cubes, %d unknowns, %.2f s (grid %.2f put %.2f factor %.2f tones %.2f)\n", ring.kilograms, ring.cubes, ring.unknowns, body::now() - begun, ring.seconds[0], ring.seconds[1], ring.seconds[2], ring.seconds[3]);
}
