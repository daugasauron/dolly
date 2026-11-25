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

// The likeliest state numbers for the history's days, by Nelder and Mead's simplex.
static void estimate_state() {
  std::vector<double> moved;
  double mean = 0, squares = 0;
  for (size_t i = 1; i < history.closes.size(); i++) moved.push_back(log(history.closes[i] / history.closes[i - 1])), mean += moved.back();
  mean /= moved.size();
  for (double &move : moved) move -= mean, squares += move * move;
  const int n = 5;
  double points[n + 1][n], values[n + 1];
  for (int i = 0; i <= n; i++) {
    double start[n] = {3.5, 0.1, 0, 0.5 * log(squares / moved.size()), 1.5};
    if (i < n) start[i] += 0.3;
    std::copy(start, start + n, points[i]), values[i] = unlikelihood(moved, points[i]);
  }
  for (int step = 0; step < 2000; step++) {
    int order[n + 1];
    for (int i = 0; i <= n; i++) order[i] = i;
    std::sort(order, order + n + 1, [&](int a, int b) { return values[a] < values[b]; });
    int best = order[0], worst = order[n];
    if (values[worst] - values[best] < 1e-7) break;
    double centre[n] = {}, tried[n], further[n];
    for (int i = 0; i < n; i++)
      for (int j = 0; j < n; j++) centre[j] += points[order[i]][j] / n;
    for (int j = 0; j < n; j++) tried[j] = 2 * centre[j] - points[worst][j], further[j] = 3 * centre[j] - 2 * points[worst][j];
    double value = unlikelihood(moved, tried);
    if (value < values[best]) {
      double beyond = unlikelihood(moved, further);
      if (beyond < value) std::copy(further, further + n, tried), value = beyond;
    } else if (value >= values[order[n - 1]]) {
      for (int j = 0; j < n; j++) tried[j] = (centre[j] + points[worst][j]) / 2;
      value = unlikelihood(moved, tried);
      if (value >= values[worst]) {
        for (int i = 1; i <= n; i++) {
          for (int j = 0; j < n; j++) points[order[i]][j] = (points[best][j] + points[order[i]][j]) / 2;
          values[order[i]] = unlikelihood(moved, points[order[i]]);
        }
        continue;
      }
    }
    std::copy(tried, tried + n, points[worst]), values[worst] = value;
  }
  const double *at = points[std::min_element(values, values + n + 1) - values];
  history.keep = 1 / (1 + exp(-at[0])), history.swing = at[1], history.lean = at[2], history.level = exp(at[3]), history.tails = 2 + exp(at[4]);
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
