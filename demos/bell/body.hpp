// How a solid body of metal rings, whatever its form: its closed skin lies in a grid of cubes, each a finite element of
// order P (P+1 nodes along an edge), and each counts for as much of it as the body fills. The lowest answers of
// K x = w^2 M x, the body hanging free. Metres, kilograms, seconds.
#pragma once
#include <Eigen/Dense>
#include <Eigen/Sparse>
#include "cut.hpp"
#include <algorithm>
#include <array>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <functional>
#include <vector>

namespace body {
using Eigen::MatrixXd; using Eigen::VectorXd; using Sparse = Eigen::SparseMatrix<double>;
struct V { double x, y, z; };
struct Metal { double young = 105e9, poisson = 0.34, density = 8700; }; // bell bronze
struct Skin { std::vector<V> points; std::vector<std::array<int, 3>> faces; };
constexpr int FINE = 12; // lines through the body along a cube's edge

struct Grid {
  double h; V low; int n[3]; int points; // Gauss's points along a cube's edge
  std::vector<double> weight; // what each point counts for, points^3 a cube, x fastest: of polynomials the body's own integral
  std::vector<double> part;   // how much of the cube is metal
  int cube(int i, int j, int k) const { return i + n[0] * (j + n[1] * k); }
};
// Gauss's points and weights from 0 to 1.
inline void gauss(int n, double *x, double *w) {
  for (int i = 0; i < n; i++) {
    double t = std::cos(M_PI * (i + 0.75) / (n + 0.5)), d = 1;
    for (int turn = 0; turn < 20; turn++) { double p = 1, q = 0; for (int k = 0; k < n; k++) { const double o = q; q = p, p = ((2 * k + 1) * t * q - k * o) / (k + 1); } d = n * (t * p - q) / (t * t - 1); t -= p / d; }
    x[i] = (1 - t) / 2, w[i] = 1 / ((1 - t * t) * d * d);
  }
}
// The body in cubes: lines along z through the skin, each as wide as their distance. Inside is where more faces were met from without than
// from within; so where a hand has pressed a wall through itself there is a hole.
inline Grid grid(const Skin &skin, double h, int points) {
  Grid g; g.h = h, g.points = points; V lo{1e9, 1e9, 1e9}, hi{-1e9, -1e9, -1e9};
  for (V p : skin.points) lo = {std::min(lo.x, p.x), std::min(lo.y, p.y), std::min(lo.z, p.z)}, hi = {std::max(hi.x, p.x), std::max(hi.y, p.y), std::max(hi.z, p.z)};
  const double size[3] = {hi.x - lo.x, hi.y - lo.y, hi.z - lo.z};
  for (int a = 0; a < 3; a++) g.n[a] = (int)std::ceil(size[a] / h + 1e-6);
  g.low = {(lo.x + hi.x - g.n[0] * h) / 2, (lo.y + hi.y - g.n[1] * h) / 2, (lo.z + hi.z - g.n[2] * h) / 2};
  const int nx = g.n[0] * FINE, ny = g.n[1] * FINE; const double d = h / FINE;
  struct Met { float z; int in; }; std::vector<std::vector<Met>> cross((size_t)nx * ny);
  for (auto &f : skin.faces) {
    const V a = skin.points[f[0]], b = skin.points[f[1]], c = skin.points[f[2]];
    const double area = (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x);
    if (std::fabs(area) < 1e-18) continue;
    // Lines stand a little off the middle, so that none meets an edge.
    const double ox = g.low.x + d * 0.500137, oy = g.low.y + d * 0.500271;
    const int i0 = std::max(0, (int)std::ceil((std::min({a.x, b.x, c.x}) - ox) / d)), i1 = std::min(nx - 1, (int)std::floor((std::max({a.x, b.x, c.x}) - ox) / d));
    const int j0 = std::max(0, (int)std::ceil((std::min({a.y, b.y, c.y}) - oy) / d)), j1 = std::min(ny - 1, (int)std::floor((std::max({a.y, b.y, c.y}) - oy) / d));
    for (int j = j0; j <= j1; j++) for (int i = i0; i <= i1; i++) {
      const double x = ox + i * d, y = oy + j * d;
      const double u = ((b.x - x) * (c.y - y) - (b.y - y) * (c.x - x)) / area, v = ((c.x - x) * (a.y - y) - (c.y - y) * (a.x - x)) / area, w = 1 - u - v;
      if (u >= 0 && v >= 0 && w >= 0) cross[(size_t)j * nx + i].push_back({(float)((u * a.z + v * b.z + w * c.z - g.low.z) / h), area < 0 ? 1 : -1});
    }
  }
  // The polynomial that is 1 at one point and 0 at the others, integrated from 0 to t.
  double x[9], w[9]; gauss(points, x, w); std::vector<std::array<double, 10>> whole((size_t)points);
  for (int q = 0; q < points; q++) {
    std::array<double, 10> c{}; c[0] = 1; int degree = 0;
    for (int o = 0; o < points; o++) if (o != q) { for (int e = ++degree; e >= 0; e--) c[(size_t)e] = ((e ? c[(size_t)e - 1] : 0) - x[o] * (e < degree ? c[(size_t)e] : 0)) / (x[q] - x[o]); }
    whole[(size_t)q] = {}; for (int e = 0; e <= degree; e++) whole[(size_t)q][(size_t)e + 1] = c[(size_t)e] / (e + 1);
  }
  auto upto = [&](int q, double t) { double v = 0; for (int e = points; e >= 0; e--) v = v * t + whole[(size_t)q][(size_t)e]; return v; };
  std::vector<double> across((size_t)FINE * points); for (int i = 0; i < FINE; i++) for (int q = 0; q < points; q++) across[(size_t)(i * points + q)] = upto(q, (i + 1.0) / FINE) - upto(q, (double)i / FINE);
  const int cubes = g.n[0] * g.n[1] * g.n[2], S = points * points * points; g.weight.assign((size_t)cubes * S, 0), g.part.assign((size_t)cubes, 0);
  const double v = h * h * h;
  for (int j = 0; j < ny; j++) for (int i = 0; i < nx; i++) {
    auto &c = cross[(size_t)j * nx + i]; std::sort(c.begin(), c.end(), [](Met a, Met b) { return a.z < b.z; }); int deep = 0;
    for (size_t s = 0; s + 1 < c.size(); s++) if ((deep += c[s].in) > 0) for (int k = std::max(0, (int)c[s].z); k < g.n[2] && k < c[s + 1].z; k++) {
      const double from = std::max(0.0, (double)c[s].z - k), to = std::min(1.0, (double)c[s + 1].z - k); if (to <= from) continue;
      const int cube = g.cube(i / FINE, j / FINE, k); double *out = &g.weight[(size_t)cube * S]; g.part[(size_t)cube] += (to - from) / FINE / FINE;
      const double *ax = &across[(size_t)(i % FINE * points)], *ay = &across[(size_t)(j % FINE * points)];
      for (int q = 0; q < points; q++) { const double z = (upto(q, to) - upto(q, from)) * v; for (int b = 0; b < points; b++) for (int a = 0; a < points; a++) *out++ += ax[a] * ay[b] * z; }
    }
  }
  return g;
}

struct Ring {
  double kilograms = 0; int cubes = 0, unknowns = 0; double seconds[4] = {};
  std::vector<double> hertz;
  MatrixXd shape;              // a node's three ways to move, a column a tone, of mass 1
  std::vector<V> nodes;
  std::vector<int> number;     // node of the grid -> of nodes, or -1
  Grid grid; int P;
};
inline double now() { return std::chrono::duration<double>(std::chrono::steady_clock::now().time_since_epoch()).count(); }

// Lagrange's shapes on P+1 even nodes and their slopes, t from 0 to 1.
inline void line(int P, double t, double *n, double *s) {
  for (int i = 0; i <= P; i++) {
    n[i] = 1, s[i] = 0;
    for (int j = 0; j <= P; j++) if (j != i) { const double q = P / (double)(i - j), f = (t * P - j) / (i - j); s[i] = s[i] * f + n[i] * q; n[i] *= f; }
  }
}

inline Ring ring(const Skin &skin, double h, int P, int count, const Metal &metal = {}, int threads = 4, double empty = 1e-5) {
  Ring r; double t0 = now(); r.P = P; r.grid = grid(skin, h, 2 * P + 1); const Grid &g = r.grid;
  const int N = P + 1, NN = N * N * N, D = 3 * NN, F = 2 * P + 1, S = F * F * F;
  const double E = metal.young, nu = metal.poisson, lame = E * nu / ((1 + nu) * (1 - 2 * nu)), shear = E / (2 * (1 + nu));
  // The six products of slopes and the one of shapes, for each sample and for a whole cube: K and M are made of them.
  // slope a times slope b integrated: G[a][b](i, j). Stored sample by sample as columns of slopes.
  double gx[9], gw[9]; gauss(F, gx, gw);
  MatrixXd shapes(NN, S); std::array<MatrixXd, 3> slopes{MatrixXd(NN, S), MatrixXd(NN, S), MatrixXd(NN, S)};
  auto at = [&](double x, double y, double z, auto &&put) {
    double n[3][9], s[3][9]; const double t[3] = {x, y, z}; for (int a = 0; a < 3; a++) line(P, t[a], n[a], s[a]);
    for (int k = 0; k < N; k++) for (int j = 0; j < N; j++) for (int i = 0; i < N; i++)
      put(i + N * (j + N * k), n[0][i] * n[1][j] * n[2][k], s[0][i] * n[1][j] * n[2][k] / h, n[0][i] * s[1][j] * n[2][k] / h, n[0][i] * n[1][j] * s[2][k] / h);
  };
  for (int c = 0; c < S; c++) at(gx[c % F], gx[c / F % F], gx[c / F / F],
    [&](int i, double n, double x, double y, double z) { shapes(i, c) = n, slopes[0](i, c) = x, slopes[1](i, c) = y, slopes[2](i, c) = z; });
  auto stiffness = [&](const std::array<MatrixXd, 9> &G) {
    MatrixXd K = MatrixXd::Zero(D, D); // of a's way p and b's way q: lame G[p][q] + shear (G[q][p] + (p == q) sum of G[c][c])
    for (int p = 0; p < 3; p++) for (int q = 0; q < 3; q++) for (int a = 0; a < NN; a++) for (int b = 0; b < NN; b++)
      K(3 * a + p, 3 * b + q) = lame * G[(size_t)(3 * p + q)](a, b) + shear * (G[(size_t)(3 * q + p)](a, b) + (p == q ? G[0](a, b) + G[4](a, b) + G[8](a, b) : 0));
    return K;
  };
  // A whole cube, by Gauss's points.
  std::array<MatrixXd, 9> G; for (auto &m : G) m = MatrixXd::Zero(NN, NN); MatrixXd whole = MatrixXd::Zero(NN, NN);
  for (int a = 0; a < S; a++) {
    VectorXd n(NN), s[3] = {n, n, n}; at(gx[a % F], gx[a / F % F], gx[a / F / F], [&](int i, double v, double x, double y, double z) { n[i] = v, s[0][i] = x, s[1][i] = y, s[2][i] = z; });
    const double w = gw[a % F] * gw[a / F % F] * gw[a / F / F] * h * h * h;
    whole += w * n * n.transpose(); for (int p = 0; p < 3; p++) for (int q = 0; q < 3; q++) G[(size_t)(3 * p + q)] += w * s[p] * s[q].transpose();
  }
  const MatrixXd full = stiffness(G);
  // The cubes with metal in them, and their nodes.
  std::vector<std::array<int, 3>> cubes;
  const int X = g.n[0] * P + 1, Y = g.n[1] * P + 1, Z = g.n[2] * P + 1; r.number.assign((size_t)X * Y * Z, -1);
  auto node = [&](std::array<int, 3> c, int i) { return c[0] * P + i % N + X * (c[1] * P + i / N % N + Y * (c[2] * P + i / N / N)); };
  for (int k = 0; k < g.n[2]; k++) for (int j = 0; j < g.n[1]; j++) for (int i = 0; i < g.n[0]; i++) {
    const double part = g.part[(size_t)g.cube(i, j, k)]; r.kilograms += part * h * h * h * metal.density;
    if (part < 1e-3) continue;
    cubes.push_back({i, j, k}); for (int c = 0; c < NN; c++) r.number[(size_t)node(cubes.back(), c)] = 0;
  }
  for (size_t i = 0; i < r.number.size(); i++) if (!r.number[i]) { r.number[i] = (int)r.nodes.size(); const int a = (int)i; r.nodes.push_back({g.low.x + a % X * h / P, g.low.y + a / X % Y * h / P, g.low.z + a / X / Y * h / P}); }
  const int size = 3 * (int)r.nodes.size(); r.cubes = (int)cubes.size(), r.unknowns = size; r.seconds[0] = now() - t0; t0 = now();
  std::vector<Eigen::Triplet<double>> k, m; k.reserve(cubes.size() * D * D / 2), m.reserve(cubes.size() * NN * NN / 2);
  MatrixXd A(NN, S);
  for (auto c : cubes) {
    MatrixXd Ke, Me;
    if (g.part[(size_t)g.cube(c[0], c[1], c[2])] > 0.9999) Ke = full, Me = whole;
    else {
      const Eigen::Map<const VectorXd> w(&g.weight[(size_t)g.cube(c[0], c[1], c[2]) * S], S);
      A.noalias() = shapes * w.asDiagonal(); Me.noalias() = A * shapes.transpose();
      for (int p = 0; p < 3; p++) { A.noalias() = slopes[(size_t)p] * w.asDiagonal(); for (int q = 0; q < 3; q++) G[(size_t)(3 * p + q)].noalias() = A * slopes[(size_t)q].transpose(); }
      Ke = stiffness(G) + empty * full;
    }
    for (int a = 0; a < NN; a++) for (int b = 0; b < NN; b++) {
      const int i = r.number[(size_t)node(c, a)], j = r.number[(size_t)node(c, b)]; if (j > i) continue;
      m.emplace_back(i, j, Me(a, b) * metal.density);
      for (int p = 0; p < 3; p++) for (int q = 0; q < 3; q++) if (i > j || p >= q) k.emplace_back(3 * i + p, 3 * j + q, Ke(3 * a + p, 3 * b + q));
    }
  }
  Sparse K(size, size), M(size / 3, size / 3); K.setFromTriplets(k.begin(), k.end()), M.setFromTriplets(m.begin(), m.end()); k = {}, m = {};
  // Hanging free, six ways to move cost nothing: a shift far below the first tone holds them.
  const double shift = std::pow(2 * M_PI * 60, 2); Sparse Ks = K;
  for (int j = 0; j < M.outerSize(); j++) for (Sparse::InnerIterator it(M, j); it; ++it) for (int p = 0; p < 3; p++) Ks.coeffRef(3 * it.row() + p, 3 * j + p) += shift * it.value();
  r.seconds[1] = now() - t0; t0 = now();
  std::vector<std::array<int, 3>> places(r.nodes.size()); for (size_t i = 0; i < r.number.size(); i++) if (r.number[i] >= 0) { const int a = (int)i; places[(size_t)r.number[i]] = {a % X, a / X % Y, a / X / Y}; }
  const Sparse both = Ks.selfadjointView<Eigen::Lower>(); const Cut factor(both, places, P, threads); r.seconds[2] = now() - t0; t0 = now();
  if (!factor.ok()) { fprintf(stderr, "body: the matrix does not factor\n"); return r; }
  auto mass = [&](const MatrixXd &x) { MatrixXd y(x.rows(), x.cols()); for (int c = 0; c < x.cols(); c++) { Eigen::Map<const Eigen::Matrix<double, -1, 3, Eigen::RowMajor>> a(x.col(c).data(), size / 3, 3); Eigen::Map<Eigen::Matrix<double, -1, 3, Eigen::RowMajor>> b(y.col(c).data(), size / 3, 3); b = M.selfadjointView<Eigen::Lower>() * a; } return y; };
  // Lanczos by blocks, each new one kept square to all before it; the small problem gives the tones.
  const int block = 6, most = 2 * (count + 6) + 24; MatrixXd Q(size, 0), MQ(size, 0), H = MatrixXd::Zero(most + block, most + block);
  MatrixXd W = MatrixXd::NullaryExpr(size, block, [&](Eigen::Index i, Eigen::Index j) { const double v = std::sin(12.9898 * (double)i + 78.233 * (double)j + 1) * 43758.5453; return v - std::floor(v) - 0.5; });
  W = factor.solve(mass(W));
  for (int have = 0; have < most; have += block) {
    for (int twice = 0; twice < 2; twice++) if (have) W -= Q * (MQ.transpose() * W);
    MatrixXd MW = mass(W);
    for (int twice = 0; twice < 2; twice++) { const MatrixXd s = W.transpose() * MW; const Eigen::LLT<MatrixXd> l(s); l.matrixU().solveInPlace<Eigen::OnTheRight>(W); l.matrixU().solveInPlace<Eigen::OnTheRight>(MW); }
    Q.conservativeResize(Eigen::NoChange, have + block), MQ.conservativeResize(Eigen::NoChange, have + block); Q.rightCols(block) = W, MQ.rightCols(block) = MW;
    W = factor.solve(MW); H.block(0, have, have + block, block) = MQ.transpose() * W;
  }
  MatrixXd T = H.topLeftCorner(Q.cols(), Q.cols()); T = T.selfadjointView<Eigen::Upper>();
  Eigen::SelfAdjointEigenSolver<MatrixXd> small(T); r.shape.resize(size, count);
  for (int c = 0; c < count; c++) { const int from = (int)Q.cols() - 1 - 6 - c; r.hertz.push_back(std::sqrt(std::max(0.0, 1 / small.eigenvalues()[from] - shift)) / (2 * M_PI)); r.shape.col(c).noalias() = Q * small.eigenvectors().col(from); }
  r.seconds[3] = now() - t0; return r;
}
// How each tone moves the place p, three ways, or nothing where no metal is.
inline bool moves(const Ring &r, V p, double *out) {
  const Grid &g = r.grid; const int N = r.P + 1, X = g.n[0] * r.P + 1, Y = g.n[1] * r.P + 1; const double at[3] = {(p.x - g.low.x) / g.h, (p.y - g.low.y) / g.h, (p.z - g.low.z) / g.h};
  int c[3]; double n[3][9], s[9]; for (int a = 0; a < 3; a++) c[a] = std::clamp((int)at[a], 0, g.n[a] - 1), line(r.P, std::clamp(at[a] - c[a], 0.0, 1.0), n[a], s);
  const int tones = (int)r.hertz.size(); std::fill(out, out + 3 * tones, 0.0);
  for (int i = 0; i < N * N * N; i++) {
    const int node = r.number[(size_t)(c[0] * r.P + i % N + X * (c[1] * r.P + i / N % N + Y * (c[2] * r.P + i / N / N)))]; if (node < 0) return false;
    const double w = n[0][i % N] * n[1][i / N % N] * n[2][i / N / N]; for (int t = 0; t < tones; t++) for (int a = 0; a < 3; a++) out[3 * t + a] += w * r.shape(3 * node + a, t);
  }
  return true;
}
} // namespace body
