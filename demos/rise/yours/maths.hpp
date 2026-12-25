#pragma once
#include <cmath>
struct point { double x, y, z; };
// Turned about x by a, then about y by b.
struct turn {
  double sine_a, cosine_a, sine_b, cosine_b;
  turn(double a, double b) : sine_a(std::sin(a)), cosine_a(std::cos(a)), sine_b(std::sin(b)), cosine_b(std::cos(b)) {}
  point operator()(point p) const {
    const double y = p.y * cosine_a - p.z * sine_a, z = p.y * sine_a + p.z * cosine_a;
    return {p.x * cosine_b - z * sine_b, y, p.x * sine_b + z * cosine_b};
  }
};
