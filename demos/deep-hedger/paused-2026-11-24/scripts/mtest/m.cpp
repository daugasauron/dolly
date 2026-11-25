#include <algorithm>
#include <cmath>
#include <cstdio>
#include <random>
#include <string>
#include <vector>
// The stock's own past: its daily closes of the last fifteen years, from the same service. How
// volatility clusters is read off them and nothing else (THEORY.md, decision 34): the state's
// three numbers, which dh-fit holds while it fits the rest to the quotes.
struct History {
  std::string symbol;
  std::vector<double> closes;
  std::vector<long> days;  // days since 1970
  bool estimated = false;
  double keep = 0, swing = 0, lean = 0;  // the volatility state's numbers
  double level = 0, tails = 0;           // beside them: the usual day's deviation, the days' degrees of freedom
  // The days with the clustering taken out: each over the volatility the state gave it, times the usual day's.
  std::vector<double> calmed;
} history;

// Minus the logarithm of the likelihood of the days `moved` under the paths' own state equation,
// log s' = keep log s + swing (|e| - 0.798) + lean e with e = move / (level s), the days being
// Student's with unit deviation. at: keep's logit, swing, lean, log level, log(tails - 2).
static double unlikelihood(const std::vector<double> &moved, const double at[5]) {
  double keep = 1 / (1 + exp(-at[0])), level = exp(at[3]), tails = 2 + exp(at[4]), state = 0, total = 0;
  for (double move : moved) {
    double e = move / (level * exp(state));
    total += state + (tails + 1) / 2 * log(1 + e * e / (tails - 2));
    state = std::clamp(keep * state + at[1] * (fabs(e) - 0.7978846) + at[2] * e, -3.0, 3.0);
  }
  return total + moved.size() * (at[3] + lgamma(tails / 2) - lgamma((tails + 1) / 2) + 0.5 * log(M_PI * (tails - 2)));
}

// Nelder and Mead's simplex: from `at` and a step of `spread` along each axis, to where f is least,
// until its values differ by less than `stop` or `steps` steps are taken; the point is left in `at`.
template <int n, class Function> static void simplex(Function f, double at[n], double spread, double stop, int steps) {
  double points[n + 1][n], values[n + 1];
  for (int i = 0; i <= n; i++) {
    std::copy(at, at + n, points[i]);
    if (i < n) points[i][i] += spread;
    values[i] = f(points[i]);
  }
  for (int step = 0; step < steps; step++) {
    int order[n + 1];
    for (int i = 0; i <= n; i++) order[i] = i;
    std::sort(order, order + n + 1, [&](int a, int b) { return values[a] < values[b]; });
    int best = order[0], worst = order[n];
    if (values[worst] - values[best] < stop) break;
    double centre[n] = {}, tried[n], further[n];
    for (int i = 0; i < n; i++)
      for (int j = 0; j < n; j++) centre[j] += points[order[i]][j] / n;
    for (int j = 0; j < n; j++) tried[j] = 2 * centre[j] - points[worst][j], further[j] = 3 * centre[j] - 2 * points[worst][j];
    double value = f(tried);
    if (value < values[best]) {
      double beyond = f(further);
      if (beyond < value) std::copy(further, further + n, tried), value = beyond;
    } else if (value >= values[order[n - 1]]) {
      for (int j = 0; j < n; j++) tried[j] = (centre[j] + points[worst][j]) / 2;
      value = f(tried);
      if (value >= values[worst]) {
        for (int i = 1; i <= n; i++) {
          for (int j = 0; j < n; j++) points[order[i]][j] = (points[best][j] + points[order[i]][j]) / 2;
          values[order[i]] = f(points[order[i]]);
        }
        continue;
      }
    }
    std::copy(tried, tried + n, points[worst]), values[worst] = value;
  }
  std::copy(points[std::min_element(values, values + n + 1) - values], points[std::min_element(values, values + n + 1) - values] + n, at);
}

static double correlation(const double *x, const double *y, size_t count) {
  double mx = 0, my = 0, xy = 0, xx = 0, yy = 0;
  for (size_t i = 0; i < count; i++) mx += x[i] / count, my += y[i] / count;
  for (size_t i = 0; i < count; i++) xy += (x[i] - mx) * (y[i] - my), xx += (x[i] - mx) * (x[i] - mx), yy += (y[i] - my) * (y[i] - my);
  return xy / sqrt(xx * yy);
}

// How a run of days clusters: the correlation of a day's size with the size 1, 5, 20 and 60 days
// later, the leverage (a day's move against the size of each of the ten days after it, the ten
// correlations summed), and the logarithm of the days' kurtosis.
static const int CLUSTERING = 6;
static void clustering_moments(const std::vector<double> &moved, double out[CLUSTERING]) {
  size_t n = moved.size();
  std::vector<double> size(n);
  double mean = 0, size_mean = 0, variance = 0, size_variance = 0, fourth = 0;
  for (size_t i = 0; i < n; i++) size[i] = fabs(moved[i]), mean += moved[i] / n, size_mean += size[i] / n;
  for (size_t i = 0; i < n; i++) {
    double d = moved[i] - mean, s = size[i] - size_mean;
    variance += d * d / n, size_variance += s * s, fourth += d * d * d * d / n;
  }
  const int lags[4] = {1, 5, 20, 60};
  for (int j = 0; j < 4; j++) {
    double sum = 0;
    for (size_t i = 0; i + lags[j] < n; i++) sum += (size[i] - size_mean) * (size[i + lags[j]] - size_mean);
    out[j] = sum / size_variance;
  }
  out[4] = 0;
  for (int k = 1; k <= 10; k++) out[4] += correlation(moved.data(), size.data() + k, n - k);
  out[5] = log(fourth / (variance * variance));
}

// Days drawn from the state equation with `at` (keep's logit, swing, lean, log(tails - 2.2)), from
// fixed pairs of normal numbers: a Student day of `tails` degrees of freedom, its chi-square by
// Wilson and Hilferty's cube, so that the days move smoothly with the numbers.
static void drawn_days(const double at[4], double level, const double *normals, std::vector<double> &days) {
  double keep = 1 / (1 + exp(-at[0])), tails = 2.2 + exp(at[3]), unit = sqrt((tails - 2) / tails), c = 2 / (9 * tails), state = 0;
  for (size_t i = 0; i < days.size(); i++) {
    double e = normals[2 * i] / sqrt(pow(std::max(1 - c + normals[2 * i + 1] * sqrt(c), 0.05), 3)) * unit;
    days[i] = level * exp(state) * e;
    state = std::clamp(keep * state + at[1] * (fabs(e) - 0.7978846) + at[2] * e, -3.0, 3.0);
  }
}

// The state's numbers for the history's days (THEORY.md): the usual day by likelihood, then keep,
// swing, lean and the days' degrees of freedom such that days drawn from the equation cluster as
// the stock's own do, by the moments above, from the likeliest numbers on.
static void estimate_state() {
  std::vector<double> moved;
  double mean = 0, squares = 0;
  for (size_t i = 1; i < history.closes.size(); i++) moved.push_back(log(history.closes[i] / history.closes[i - 1])), mean += moved.back();
  mean /= moved.size();
  for (double &move : moved) move -= mean, squares += move * move;
  double at[5] = {3.5, 0.1, 0, 0.5 * log(squares / moved.size()), 1.5};
  simplex<5>([&](const double *p) { return unlikelihood(moved, p); }, at, 0.3, 1e-7, 2000);
  history.level = exp(at[3]);
  double own[CLUSTERING];
  clustering_moments(moved, own);
  const int runs = 6;
  std::vector<double> normals(2 * runs * moved.size());
  std::mt19937_64 random(7);
  std::normal_distribution<double> normal;
  for (double &number : normals) number = normal(random);
  std::vector<double> days(moved.size());
  auto distance = [&](const double *p) {
    if (!(p[1] > 0 && p[1] < 1 && fabs(p[2]) < 1 && p[0] < 9 && p[3] < 6)) return 1e9;
    double got[CLUSTERING], sum[CLUSTERING] = {}, total = 0;
    for (int run = 0; run < runs; run++) {
      drawn_days(p, history.level, normals.data() + 2 * run * moved.size(), days);
      clustering_moments(days, got);
      for (int j = 0; j < CLUSTERING; j++) sum[j] += got[j] / runs;
    }
    const double scale[CLUSTERING] = {0.03, 0.03, 0.03, 0.03, 0.1, 0.1};
    for (int j = 0; j < CLUSTERING; j++) total += (sum[j] - own[j]) * (sum[j] - own[j]) / (scale[j] * scale[j]);
    return total;
  };
  double clustering[4] = {at[0], at[1], at[2], log(std::max(exp(at[4]) - 0.2, 0.2))};
  simplex<4>(distance, clustering, 0.2, 1e-4, 300);
  simplex<4>(distance, clustering, 0.05, 1e-4, 300);
  history.keep = 1 / (1 + exp(-clustering[0])), history.swing = clustering[1], history.lean = clustering[2], history.tails = 2.2 + exp(clustering[3]);
  history.estimated = true;
  double state = 0;
  for (double move : moved) {
    double e = move / (history.level * exp(state));
    history.calmed.push_back(e * history.level);
    state = std::clamp(history.keep * state + history.swing * (fabs(e) - 0.7978846) + history.lean * e, -3.0, 3.0);
  }
}


int main() {
  double close;
  while (scanf("%lf", &close) == 1) history.closes.push_back(close);
  estimate_state();
  printf("keep %.4f swing %.4f lean %+.4f level %.5f tails %.2f\n", history.keep, history.swing, history.lean, history.level, history.tails);
}
