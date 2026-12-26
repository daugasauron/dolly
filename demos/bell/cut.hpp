// K = L L^T for the cubes' matrix, by cutting the body in two again and again along the cubes' own faces: what lies on
// either side of a cut knows nothing of the other, so each part is a small dense block, and parts are done side by side.
#pragma once
#include <Eigen/Dense>
#include <Eigen/Sparse>
#include <algorithm>
#include <array>
#include <atomic>
#include <memory>
#include <thread>
#include <vector>

namespace body {
class Cut {
  using MatrixXd = Eigen::MatrixXd; using Sparse = Eigen::SparseMatrix<double>;
  struct Part {
    std::vector<int> own, over;     // the nodes it solves, and those of later parts it touches, as places in the order
    std::unique_ptr<Part> child[2];
    MatrixXd front, update;         // [L11; L21] and what it gives upwards
    int first = 0, last = 0;        // places of its own nodes
  };
  std::unique_ptr<Part> root; std::vector<int> place, order; const Sparse *K; int P; const std::vector<std::array<int, 3>> *where; std::atomic<bool> good{true};
  std::vector<std::vector<int>> later; // of each place, the later places beside it

  std::unique_ptr<Part> divide(std::vector<int> nodes) {
    auto part = std::make_unique<Part>();
    if (nodes.size() > 40) {
      // The best of the faces across each way: few on it, and as many on one side as the other.
      double least = 1e30; int way = -1, at = 0;
      for (int a = 0; a < 3; a++) {
        int lo = 1 << 30, hi = -1; for (int n : nodes) lo = std::min(lo, (*where)[(size_t)n][(size_t)a]), hi = std::max(hi, (*where)[(size_t)n][(size_t)a]);
        std::vector<int> count((size_t)(hi - lo + 1)); for (int n : nodes) count[(size_t)((*where)[(size_t)n][(size_t)a] - lo)]++;
        int below = 0; for (int c = lo; c <= hi; c++) { const int here = count[(size_t)(c - lo)], above = (int)nodes.size() - below - here; if (c % P == 0 && below && above) { const double cost = here * (1 + 2.0 * std::pow(std::abs(below - above) / (double)nodes.size(), 2)) + 0.02 * std::abs(below - above); if (cost < least) least = cost, way = a, at = c; } below += here; }
      }
      if (way >= 0) {
        std::vector<int> side[2]; for (int n : nodes) { const int c = (*where)[(size_t)n][(size_t)way]; (c == at ? part->own : side[c > at]).push_back(n); }
        part->child[0] = divide(std::move(side[0])), part->child[1] = divide(std::move(side[1])); nodes.clear();
      }
    }
    if (!nodes.empty()) part->own = std::move(nodes);
    return part;
  }
  void number(Part &p) { for (auto &c : p.child) if (c) number(*c); p.first = (int)order.size(); for (int &n : p.own) { place[(size_t)n] = (int)order.size(), order.push_back(n), n = place[(size_t)n]; } p.last = (int)order.size(); }
  void touch(Part &p) {
    for (auto &c : p.child) if (c) { touch(*c); for (int n : c->over) if (n >= p.last) p.over.push_back(n); }
    for (int n : p.own) for (int m : later[(size_t)n]) if (m >= p.last) p.over.push_back(m);
    std::sort(p.over.begin(), p.over.end()), p.over.erase(std::unique(p.over.begin(), p.over.end()), p.over.end());
  }
  void work(Part &p, int threads) {
    if (p.child[0]) { if (threads > 1) { std::thread other([&] { work(*p.child[1], threads / 2); }); work(*p.child[0], threads - threads / 2); other.join(); } else work(*p.child[0], 1), work(*p.child[1], 1); }
    const int own = 3 * (int)p.own.size(), all = own + 3 * (int)p.over.size(); MatrixXd F = MatrixXd::Zero(all, all);
    auto row = [&](int n) { return n < p.last ? 3 * (n - p.first) : own + 3 * (int)(std::lower_bound(p.over.begin(), p.over.end(), n) - p.over.begin()); };
    std::vector<int> rows((size_t)order.size() > 0 ? 0 : 0);
    for (int n : p.own) { const int from = order[(size_t)n], to = row(n); for (int c = 0; c < 3; c++) for (Sparse::InnerIterator it(*K, 3 * from + c); it; ++it) { const int m = place[(size_t)(it.row() / 3)]; if (m < n) continue; F(row(m) + it.row() % 3, to + c) = it.value(); } }
    for (auto &c : p.child) if (c) {
      const int n = (int)c->over.size(); rows.resize((size_t)n); for (int i = 0; i < n; i++) rows[(size_t)i] = row(c->over[(size_t)i]);
      for (int j = 0; j < n; j++) for (int i = j; i < n; i++) F.block<3, 3>(rows[(size_t)i], rows[(size_t)j]) += c->update.block<3, 3>(3 * i, 3 * j);
      c->update.resize(0, 0);
    }
    Eigen::Ref<MatrixXd> top = F.topLeftCorner(own, own); Eigen::LLT<Eigen::Ref<MatrixXd>> l(top); if (l.info() != Eigen::Success) good = false;
    if (all > own) {
      auto low = F.bottomLeftCorner(all - own, own); top.triangularView<Eigen::Lower>().transpose().solveInPlace<Eigen::OnTheRight>(low);
      F.bottomRightCorner(all - own, all - own).selfadjointView<Eigen::Lower>().rankUpdate(low, -1); p.update = F.bottomRightCorner(all - own, all - own);
    }
    p.front = F.leftCols(own);
  }
  void down(Part &p, MatrixXd &x) const {
    for (auto &c : p.child) if (c) down(*c, x);
    const int own = 3 * (int)p.own.size(); auto b = x.middleRows(3 * p.first, own); p.front.topRows(own).triangularView<Eigen::Lower>().solveInPlace(b);
    if (p.over.empty()) return; const MatrixXd low = p.front.bottomRows(p.front.rows() - own) * b; for (size_t i = 0; i < p.over.size(); i++) x.middleRows<3>(3 * p.over[i]) -= low.middleRows<3>(3 * (int)i);
  }
  void up(Part &p, MatrixXd &x) const {
    const int own = 3 * (int)p.own.size(); auto b = x.middleRows(3 * p.first, own);
    if (!p.over.empty()) { MatrixXd low(3 * p.over.size(), x.cols()); for (size_t i = 0; i < p.over.size(); i++) low.middleRows<3>(3 * (int)i) = x.middleRows<3>(3 * p.over[i]); b.noalias() -= p.front.bottomRows(p.front.rows() - own).transpose() * low; }
    p.front.topRows(own).triangularView<Eigen::Lower>().transpose().solveInPlace(b);
    for (auto &c : p.child) if (c) up(*c, x);
  }
public:
  // Kfull has both halves; node n stands at where[n], in the grid's steps, P a cube.
  Cut(const Sparse &full, const std::vector<std::array<int, 3>> &nodes, int order_, int threads) : K(&full), P(order_), where(&nodes) {
    const int n = (int)nodes.size(); place.resize((size_t)n); std::vector<int> all((size_t)n); for (int i = 0; i < n; i++) all[(size_t)i] = i;
    root = divide(std::move(all)); number(*root); later.resize((size_t)n);
    for (int i = 0; i < n; i++) for (Sparse::InnerIterator it(full, 3 * i); it; ++it) if (it.row() % 3 == 0) { const int m = place[(size_t)(it.row() / 3)]; if (m > place[(size_t)i]) later[(size_t)place[(size_t)i]].push_back(m); }
    touch(*root); work(*root, threads);
  }
  bool ok() const { return good; }
  MatrixXd solve(const MatrixXd &b) const {
    MatrixXd x(b.rows(), b.cols()); for (size_t i = 0; i < order.size(); i++) x.middleRows<3>(3 * (int)i) = b.middleRows<3>(3 * order[i]);
    down(*root, x), up(*root, x); MatrixXd y(b.rows(), b.cols()); for (size_t i = 0; i < order.size(); i++) y.middleRows<3>(3 * order[i]) = x.middleRows<3>(3 * (int)i); return y;
  }
};
} // namespace body
