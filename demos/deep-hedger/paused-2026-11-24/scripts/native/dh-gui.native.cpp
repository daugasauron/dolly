// dh-gui: loads a live option chain, shows its quotes, starts dh-fit on it and
// shows the model's bids and asks against the market's while it fits.
// The model is THEORY.md; this program only prepares its input and draws.
#include "imgui.h"
#include "imgui_impl_sdl2.h"
#include "imgui_impl_sdlrenderer2.h"
#include <SDL.h>
#include <algorithm>
#include <cmath>
#include <csignal>
#include <cstdarg>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fcntl.h>
#include <map>
#include <spawn.h>
#include <string>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>
#include <vector>

extern char **environ;

static const char *history_json = "/tmp/dh/history.json";
static const char *chain_json = "/tmp/dh/chain.json", *chain_text = "/tmp/dh/chain.txt", *fit_output = "/tmp/dh/fit.out",
                  *selected_text = "/tmp/dh/chain.txt.shown", *hold_text = "/tmp/dh/chain.txt.hold";
enum { MAX_DAYS = 64, MAX_EXPIRIES = 8, STRIKES_PER_SIDE = 13, KERNELS = 49, INPUTS = 7, HIDDEN = 16 };

struct Contract {
  int expiry;          // index into expiries
  double strike;       // in currency
  int call;            // +1 or -1
  double bid, ask;     // in currency
  // dh-fit's report of the contract, in forward units: the two middles (what replicating the long
  // and the short book costs on average), the two hedges' costs, the two residuals' deviations,
  // the loss, the payoff's deviation, the two books' worst twentieths, the days its market spread
  // pays for (-1: more than to its expiry), and its charge under each closure (CHAIN, WHOLE, OUT).
  double model[14] = {};
  bool fitted = false;
};
struct Expiry {
  long day;            // days since 1970
  int business_days, calendar_days;
  double forward, discount;
  double whole[3] = {};  // the batch's move from today to the expiry: deviation, skewness, excess kurtosis of the stock's logarithm
  double days[6] = {};  // the batch's days in the interval: mean, deviation, skewness, excess kurtosis, and how a day's size goes with the day before's
  std::vector<double> law;  // the interval's kernel weights
};
struct State {
  std::vector<Contract> contracts;
  std::vector<Expiry> expiries;
  std::vector<double> nodes;
  std::vector<std::vector<float>> paths, scales;  // the shown paths' log levels by day, and their days' scales
  std::vector<std::vector<float>> hedges;  // contract, then the position bought each day, a path each
  std::vector<std::vector<float>> moves;   // contract, then what the hedger would hold today were the stock 1% lower, as it is, 1% higher
  bool held = false;                       // dh-fit waits after this report (Pause)
  std::vector<std::vector<float>> residuals;  // contract, side (0 short, 1 long), then what the hedge left on each path
  // By report: the loss, the share of the model's bids and asks between the market's, and that of its break-evens.
  std::vector<float> losses, inside, break_evens;
  // What the market's spreads imply under each closure of THEORY.md, section 4: a floor every
  // contract pays (over the forward), each expiry's number (the price of a day's deviation, of
  // the whole residual's, the days to get out), and how far those leave the model's spreads
  // from the market's.
  double closure_floor[3] = {}, closure_miss[3] = {};
  std::vector<double> closure_numbers[3];
  double keep = 0, swing = 0, lean = 0;  // the volatility state's numbers, as the fit was given them
  // dh-fit's "DH net" lines: by group (the hedger's network, the law's logits),
  // the values, then Adam's first and second moments of their gradients.
  std::vector<double> net[2][3];
  double spot = 0;
  long quoted = 0;      // epoch seconds of the newest quote
  int iteration = 0;
  double seconds = 0;
  std::string status = "Load quotes to begin.";
  bool failed = false;  // the status is of something that went wrong
  std::string symbol, about;  // the chain shown: its symbol, and a line on where its quotes are from
} state;
static int fit_paths = 0;  // the batch of the fit shown
enum { REPORT = 20 };      // dh-fit reports every 20 iterations; a quote is their mean

// The selected contracts, three at most, the same on every tab: a click on a contract anywhere
// selects it, another unselects it. dh-fit reads them at its next report, for the Hedge tab.
static std::vector<int> selected;
static int index_of(const Contract &c) { return (int)(&c - state.contracts.data()); }
static bool is_selected(int contract) { return std::find(selected.begin(), selected.end(), contract) != selected.end(); }
static void write_selected() {
  FILE *file = fopen(selected_text, "w");
  for (int contract : selected) fprintf(file, "%d ", contract);
  fclose(file);
}
static void select(int contract) {
  auto at = std::find(selected.begin(), selected.end(), contract);
  if (at != selected.end()) selected.erase(at);
  else selected.push_back(contract);
  if (selected.size() > 3) selected.erase(selected.begin());
  write_selected();
}

// ---- the chain: one request, columns of JSON ----

static std::string read_file(const char *path) {
  std::string text;
  if (FILE *file = fopen(path, "rb")) {
    char block[65536];
    for (size_t got; (got = fread(block, 1, sizeof block, file)) > 0;) text.append(block, got);
    fclose(file);
  }
  return text;
}

// The values of "key":[...] as text; a string value keeps its quotes off.
static std::vector<std::string> column(const std::string &json, const char *key) {
  std::vector<std::string> values;
  size_t at = json.find(std::string("\"") + key + "\":[");
  if (at == std::string::npos) return values;
  at = json.find('[', at) + 1;
  std::string value;
  for (; at < json.size() && json[at] != ']'; at++) {
    if (json[at] == ',') values.push_back(value), value.clear();
    else if (json[at] != '"' && json[at] != ' ') value += json[at];
  }
  values.push_back(value);
  return values;
}

static int business_days_between(long from, long to) {
  int count = 0;
  for (long day = from + 1; day <= to; day++) {
    int weekday = (int)((day + 4) % 7);  // 0 is Sunday
    if (weekday != 0 && weekday != 6) count++;
  }
  return count;
}

// An expiry's carry from its own quotes: a call less a put at one strike is
// worth D (F - K), and D F is the spot while no dividend falls before the
// expiry, which is assumed. So D = (S - (C - P)) / K, here the mean over the
// strikes near the money, on the centres of the bands; F = S / D.
static bool carry(const std::vector<Contract> &quotes, int expiry, double spot, double &forward, double &discount) {
  std::map<double, double> calls, puts;
  for (const Contract &c : quotes)
    if (c.expiry == expiry && fabs(c.strike / spot - 1) < 0.05) (c.call > 0 ? calls : puts)[c.strike] = (c.bid + c.ask) / 2;
  double pairs = 0, sum = 0;
  for (auto &[strike, call] : calls)
    if (puts.count(strike)) pairs++, sum += (spot - (call - puts[strike])) / strike;
  if (pairs < 3) return false;
  discount = std::min(1.0, std::max(0.9, sum / pairs));
  forward = spot / discount;
  return true;
}

static std::vector<Contract> thinned(std::vector<Contract> side) {
  std::sort(side.begin(), side.end(), [](const Contract &a, const Contract &b) { return a.strike < b.strike; });
  if ((int)side.size() <= STRIKES_PER_SIDE) return side;
  std::vector<Contract> kept;
  for (int i = 0; i < STRIKES_PER_SIDE; i++) kept.push_back(side[(size_t)llround(i * (side.size() - 1.0) / (STRIKES_PER_SIDE - 1))]);
  return kept;
}

// Reads the downloaded chain into state: expiries of 2 to MAX_DAYS business
// days, at most MAX_EXPIRIES of them, quotes with a bid of three ticks or more.
static bool load_chain(const char *symbol, bool with_token) {
  std::string json = read_file(chain_json);
  auto strikes = column(json, "strike"), bids = column(json, "bid"), asks = column(json, "ask"), sides = column(json, "side"),
       expirations = column(json, "expiration"), updated = column(json, "updated"), underlying = column(json, "underlyingPrice");
  size_t count = strikes.size();
  if (count < 10 || bids.size() != count || asks.size() != count || sides.size() != count || expirations.size() != count) {
    // The service's own words, when it says why.
    std::string reason = json.substr(0, 200);
    size_t at = json.find("\"errmsg\":\"");
    if (at != std::string::npos) reason = json.substr(at + 10, json.find('"', at + 10) - at - 10);
    state.status = json.empty() ? std::string(symbol) + ": no answer; the request was blocked or the service is unreachable."
                                : std::string(symbol) + ": the service gave no chain: \"" + reason + "\"";
    if (!with_token) state.status += " Without a token it gives AAPL alone.";
    if (!state.symbol.empty()) state.status += " Still showing " + state.symbol + ".";
    state.failed = true;
    return false;
  }
  state = State();
  state.spot = atof(underlying[0].c_str());
  for (auto &time : updated) state.quoted = std::max(state.quoted, atol(time.c_str()));
  long today = state.quoted / 86400;
  std::map<long, int> expiry_of_day;
  std::vector<Contract> quotes;
  for (size_t i = 0; i < count; i++) {
    double bid = atof(bids[i].c_str()), ask = atof(asks[i].c_str());
    long day = atol(expirations[i].c_str()) / 86400;
    int business = business_days_between(today, day);
    if (business < 2 || business > MAX_DAYS || bid < 0.03 || ask <= bid) continue;
    if (!expiry_of_day.count(day)) {
      expiry_of_day[day] = (int)state.expiries.size();
      state.expiries.push_back({day, business, (int)(day - today), 0, 1});
    }
    quotes.push_back({expiry_of_day[day], atof(strikes[i].c_str()), sides[i] == "call" ? 1 : -1, bid, ask});
  }
  // Expiries in order, with their carry; then at most MAX_EXPIRIES, evenly.
  std::vector<int> order;
  for (auto &[day, index] : expiry_of_day)
    if (carry(quotes, index, state.spot, state.expiries[index].forward, state.expiries[index].discount)) order.push_back(index);
  std::vector<int> chosen = order;
  if ((int)order.size() > MAX_EXPIRIES) {
    chosen.clear();
    for (int i = 0; i < MAX_EXPIRIES; i++) chosen.push_back(order[(size_t)llround(i * (order.size() - 1.0) / (MAX_EXPIRIES - 1))]);
  }
  std::vector<Expiry> expiries;
  for (int index : chosen) {
    const Expiry &expiry = state.expiries[index];
    for (int call : {1, -1}) {
      std::vector<Contract> side;
      for (const Contract &c : quotes) {
        bool near = fabs(log(c.strike / expiry.forward)) <= 0.06 + 0.2 * sqrt(expiry.business_days / (double)MAX_DAYS);
        // The model prices the payoff at expiry. A listed put can be exercised before,
        // which is worth at most the interest on its strike until then: an in-the-money
        // put stays while that is under half its band.
        bool european = call > 0 || c.strike <= expiry.forward || (1 - expiry.discount) * c.strike <= (c.ask - c.bid) / 2;
        if (c.expiry == index && c.call == call && near && european) side.push_back(c);
      }
      for (Contract c : thinned(side)) c.expiry = (int)expiries.size(), state.contracts.push_back(c);
    }
    expiries.push_back(expiry);
  }
  state.expiries = expiries;
  if (state.contracts.empty()) {
    state.status = std::string(symbol) + ": the chain has no quoted contracts within 64 business days.";
    state.failed = true;
    return false;
  }
  char text[160], price[32];
  time_t quoted = state.quoted;
  strftime(text, sizeof text, ", quotes of %a %b %d %H:%M UTC", gmtime(&quoted));
  snprintf(price, sizeof price, " at $%.2f", state.spot);
  state.symbol = symbol;
  state.about = state.symbol + price + text;
  // A feed without a token is the last session's, not the market now: say how old.
  long age = (time(nullptr) - state.quoted) / 3600;
  if (age >= 1) state.about += age < 48 ? ", " + std::to_string(age) + " hours old" : ", " + std::to_string(age / 24) + " days old";
  if (!with_token) state.about += " (without a token the service gives the last session's close, not live quotes)";
  state.about += ". " + std::to_string(state.contracts.size()) + " contracts of " + std::to_string(state.expiries.size()) + " expiries are kept.";
  state.status = "Fit gives the model's prices.";
  return true;
}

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

static void load_history(const char *symbol) {
  std::string json = read_file(history_json);
  auto closes = column(json, "c"), times = column(json, "t");
  history = History();
  if (closes.size() < 30 || times.size() != closes.size()) return;
  history.symbol = symbol;
  for (size_t i = 0; i < closes.size(); i++) {
    double close = atof(closes[i].c_str());
    // A close a quarter away from both its neighbours is a bad print, not a day: left out.
    if (i > 0 && i + 1 < closes.size() && fabs(log(close / history.closes.back())) > 0.25 && fabs(log(close / atof(closes[i + 1].c_str()))) > 0.25) continue;
    history.closes.push_back(close), history.days.push_back(atol(times[i].c_str()) / 86400);
  }
  // A year of days at the least, to say how volatility clusters.
  if (history.closes.size() > 250) estimate_state();
}

// The year the history begins.
static std::string history_since() {
  if (history.days.empty()) return "";
  char since[16];
  time_t first = history.days.front() * 86400;
  strftime(since, sizeof since, "%Y", gmtime(&first));
  return since;
}

// The moments of the last `count` daily returns of the history, as dh-fit counts the law's days:
// mean, deviation, skewness, excess kurtosis, and how a day's size goes with the day before's.
static void days_moments(const std::vector<double> &moved, double moments[5]) {
  double sums[4] = {}, sizes[4] = {};
  for (size_t i = 0; i < moved.size(); i++) {
    double power = 1;
    for (double &sum : sums) power *= moved[i], sum += power / moved.size();
    if (i) sizes[0] += fabs(moved[i]), sizes[1] += fabs(moved[i - 1]), sizes[2] += fabs(moved[i]) * fabs(moved[i - 1]), sizes[3] += moved[i] * moved[i] + moved[i - 1] * moved[i - 1];
  }
  double mean = sums[0], variance = sums[1] - mean * mean, pairs = (double)moved.size() - 1, size = (sizes[0] + sizes[1]) / (2 * pairs);
  moments[0] = mean, moments[1] = sqrt(variance);
  moments[2] = (sums[2] - 3 * mean * sums[1] + 2 * mean * mean * mean) / (variance * moments[1]);
  moments[3] = (sums[3] - 4 * mean * sums[2] + 6 * mean * mean * sums[1] - 3 * mean * mean * mean * mean) / (variance * variance) - 3;
  moments[4] = (sizes[2] / pairs - size * size) / (sizes[3] / (2 * pairs) - size * size);
}

static bool past_days(size_t count, double moments[5]) {
  if (history.closes.size() < count + 1) return false;
  std::vector<double> moved;
  for (size_t i = history.closes.size() - count; i < history.closes.size(); i++) moved.push_back(log(history.closes[i] / history.closes[i - 1]));
  days_moments(moved, moments);
  return true;
}

// What dh-fit reads: prices over D F, strikes over F (dh-fit.mojo, Chain).
static void write_chain(double cost) {
  FILE *file = fopen(chain_text, "w");
  // The options' tick is a cent.
  fprintf(file, "cost %.9g tick %.9g\nstate %.9g %.9g %.9g %.9g\ndays", cost, 0.01 / state.spot, history.keep, history.swing, history.lean, history.level);
  for (const Expiry &expiry : state.expiries) fprintf(file, " %d", expiry.business_days);
  fprintf(file, "\ncalm");
  // The stock's own days with the clustering taken out, as the share of them at each kernel.
  double nodes[KERNELS + 2];  // dh-fit.mojo's grid
  for (int j = 0; j < KERNELS + 2; j++) nodes[j] = 0.01019 * sinh(3.68 * (2.0 * j / (KERNELS + 1) - 1));
  for (int k = 0; k < KERNELS; k++) {
    double lower = (nodes[k] + nodes[k + 1]) / 2, upper = (nodes[k + 1] + nodes[k + 2]) / 2;
    size_t inside = std::count_if(history.calmed.begin(), history.calmed.end(), [&](double move) { return move >= lower && move < upper; });
    fprintf(file, " %.9g", std::max((double)inside, 0.5) / history.calmed.size());
  }
  fprintf(file, "\n");
  for (const Contract &c : state.contracts) {
    const Expiry &expiry = state.expiries[c.expiry];
    double unit = expiry.discount * expiry.forward;
    fprintf(file, "%.9g %d %d %.9g %.9g\n", c.strike / expiry.forward, c.expiry, c.call, c.bid / unit, c.ask / unit);
  }
  fclose(file);
}

// ---- processes: curl for the chain, dh-fit for the model ----

static pid_t start(std::vector<std::string> arguments, const char *output) {
  std::vector<char *> argv;
  for (std::string &argument : arguments) argv.push_back(argument.data());
  argv.push_back(nullptr);
  posix_spawn_file_actions_t actions;
  posix_spawn_file_actions_init(&actions);
  posix_spawn_file_actions_addopen(&actions, 1, output, O_WRONLY | O_CREAT | O_TRUNC, 0644);
  posix_spawn_file_actions_adddup2(&actions, 1, 2);
  pid_t pid = -1;
  if (posix_spawnp(&pid, argv[0], &actions, nullptr, argv.data(), environ) != 0) pid = -1;
  posix_spawn_file_actions_destroy(&actions);
  return pid;
}

static bool ended(pid_t &pid, int &status) {
  if (pid <= 0 || waitpid(pid, &status, WNOHANG) != pid) return false;
  pid = -1;
  return true;
}

static void stop(pid_t &pid) {
  if (pid <= 0) return;
  int status;
  kill(pid, SIGTERM);
  waitpid(pid, &status, 0);
  pid = -1;
}

// Of the contracts of an expiry (-1: all) that are out of the money (side 1), in it (-1) or either (0),
// the share of the model's break-evens between the market's bid and ask: the model's quotes less their charge.
static double break_evens_inside(const State &of, int expiry_index, int side) {
  int inside = 0, count = 0;
  for (const Contract &c : of.contracts) {
    const Expiry &expiry = of.expiries[c.expiry];
    bool out_of_the_money = (c.strike >= expiry.forward) == (c.call > 0);
    if (!c.fitted || (expiry_index >= 0 && c.expiry != expiry_index) || (side && (side > 0) != out_of_the_money)) continue;
    double unit = expiry.discount * expiry.forward;
    for (double break_even : {c.model[0] * unit, c.model[1] * unit}) count++, inside += break_even >= c.bid - 1e-9 && break_even <= c.ask + 1e-9;
  }
  return count ? (double)inside / count : 0;
}

// The number after a word of a report's line, or zero.
static double named(const std::string &line, const char *word) {
  size_t at = line.find(word);
  return at == std::string::npos ? 0 : atof(line.c_str() + at + strlen(word));
}

// One report of dh-fit is shown when its last line has come.
static void read_fit(FILE *output, std::string &pending, State &staged) {
  char block[65536];
  for (size_t got; (got = fread(block, 1, sizeof block, output)) > 0;) pending.append(block, got);
  clearerr(output);
  for (size_t end; (end = pending.find('\n')) != std::string::npos; pending.erase(0, end + 1)) {
    std::string line = pending.substr(0, end);
    char kind[32] = "";
    int index = 0, used = 0;
    if (sscanf(line.c_str(), "DH %31s%n", kind, &used) != 1) {
      if (!line.empty() && line.find("warning") == std::string::npos) state.status = line, state.failed = true;
      continue;
    }
    const char *rest = line.c_str() + used;
    std::vector<double> numbers;
    for (char *next; ; rest = next) {
      double value = strtod(rest, &next);
      if (next == rest) break;
      numbers.push_back(value);
    }
    std::string name = kind;
    if (name == "nodes") state.nodes = numbers;
    else if (double loss, seconds; name == "iteration" && sscanf(line.c_str(), "DH iteration %d loss %lf seconds %lf", &index, &loss, &seconds) == 3)
      staged.iteration = index, staged.losses.push_back((float)loss), staged.inside.push_back((float)named(line, " inside ")), staged.seconds = seconds, staged.residuals.clear(),
      staged.moves.clear(), staged.held = false,
      staged.keep = named(line, " keep "), staged.swing = named(line, " swing "), staged.lean = named(line, " lean ");
    else if (name == "shown") staged.residuals.clear(), staged.moves.clear();  // the hedges of another selection follow, from the same report
    else if (name == "held") staged.held = state.held = true;
    else if (name == "move" && numbers.size() == 4) staged.moves.emplace_back(numbers.begin(), numbers.end());
    else if (name == "residual" && numbers.size() > 2) staged.residuals.emplace_back(numbers.begin(), numbers.end());
    else if (name == "net" && numbers.size() > 2 && numbers[0] >= 0 && numbers[0] < 2 && numbers[1] >= 0 && numbers[1] < 3)
      staged.net[(int)numbers[0]][(int)numbers[1]].assign(numbers.begin() + 2, numbers.end());
    else if (name == "closure" && numbers.size() == 3 * (2 + staged.expiries.size()))
      for (size_t n = 0, at = 0; n < 3; n++, at += 2 + staged.expiries.size()) {
        staged.closure_floor[n] = numbers[at], staged.closure_miss[n] = numbers[at + 1];
        staged.closure_numbers[n].assign(numbers.begin() + at + 2, numbers.begin() + at + 2 + staged.expiries.size());
      }
    else if (name == "quote" && numbers.size() == 15 && numbers[0] < staged.contracts.size()) {
      Contract &c = staged.contracts[(size_t)numbers[0]];
      std::copy(numbers.begin() + 1, numbers.end(), c.model);
      c.fitted = true;
    } else if (name == "law" && numbers.size() == KERNELS + 1 && numbers[0] < staged.expiries.size())
      staged.expiries[(size_t)numbers[0]].law.assign(numbers.begin() + 1, numbers.end());
    else if (name == "whole" && numbers.size() == 4 && numbers[0] < staged.expiries.size())
      std::copy(numbers.begin() + 1, numbers.end(), staged.expiries[(size_t)numbers[0]].whole);
    else if (name == "forward" && numbers.size() == 7 && numbers[0] < staged.expiries.size()) {
      Expiry &expiry = staged.expiries[(size_t)numbers[0]];
      std::copy(numbers.begin() + 2, numbers.end(), expiry.days);
    }
    else if (name == "path" && numbers.size() > 2) {
      if (numbers[0] == 0) staged.paths.clear();
      staged.paths.emplace_back(numbers.begin() + 1, numbers.end());
    } else if (name == "scale" && numbers.size() > 2) {
      if (numbers[0] == 0) staged.scales.clear();
      staged.scales.emplace_back(numbers.begin() + 1, numbers.end());
    } else if (name == "hedge" && numbers.size() > 2) {
      if (numbers[0] == 0) staged.hedges.clear();
      staged.hedges.emplace_back(numbers.begin() + 1, numbers.end());
    } else if (name == "end") {
      if (staged.break_evens.size() < staged.losses.size()) staged.break_evens.push_back((float)break_evens_inside(staged, -1, 0));
      std::string status = state.status;
      bool failed = state.failed;
      std::vector<double> nodes = state.nodes;
      state = staged;
      state.nodes = nodes;
      state.status = status == "Fit gives the model's prices." ? "" : status, state.failed = failed;
    }
  }
}

// ---- what is drawn ----
//
// One vocabulary on every tab:
//   market bid, market ask   the chain's quotes
//   model bid, model ask     a break-even less or plus the risk charge
//   break-even               the price at which a trade, hedged to expiry, gains nothing on average
//   inside                   a model quote between the market's bid and ask
//   risk                     one standard deviation of a hedged trade's result; "risk left" is its share of the unhedged
//   noise                    one standard error of an average over the model's paths
//   worst 1 in 20            the mean result of the worst twentieth of the paths
//   days paid for            (the Internals tab) the days of that risk a market spread pays for
//   sell at bid, buy at ask  a trade at the market's price

static double normal_cdf(double x) { return 0.5 * erfc(-x / sqrt(2.0)); }

// The Black volatility of a price over D F at strike over F: for the plots
// only, the model has none (THEORY.md, decision 4).
static double implied_volatility(double price, double strike, int call, double years) {
  double intrinsic = std::max(call * (1 - strike), 0.0);
  if (price <= intrinsic + 1e-7 || price >= (call > 0 ? 1.0 : strike)) return NAN;
  double low = 1e-4, high = 5;
  for (int i = 0; i < 60; i++) {
    double vol = (low + high) / 2, s = vol * sqrt(years), d1 = -log(strike) / s + s / 2;
    double value = call > 0 ? normal_cdf(d1) - strike * normal_cdf(d1 - s) : strike * normal_cdf(s - d1) - normal_cdf(-d1);
    (value > price ? high : low) = vol;
  }
  return (low + high) / 2;
}

// The Black delta at that volatility, a trader's yardstick for the hedger's holding.
static double black_delta(double volatility, double strike, int call, double years) {
  double s = volatility * sqrt(years);
  return normal_cdf(-log(strike) / s + s / 2) - (call > 0 ? 0 : 1);
}

// One meaning a colour. Grey is the market. Blue is the bid's side: the model's bid, a sale at the
// market's bid. Orange is the ask's side: the model's ask, a purchase at the market's ask. Green is
// a gain, red a failure. What is none of these (closures, periods, paths, signs) takes a series colour.
static const ImU32 market_colour = IM_COL32(205, 205, 205, 255), bid_colour = IM_COL32(64, 156, 255, 255), ask_colour = IM_COL32(255, 138, 48, 255),
                   gain_colour = IM_COL32(110, 200, 120, 255), error_colour = IM_COL32(240, 96, 96, 255),
                   series_colours[3] = {IM_COL32(178, 132, 255, 255), IM_COL32(70, 200, 190, 255), IM_COL32(230, 200, 80, 255)},
                   line_colour = IM_COL32(225, 225, 225, 255), faint_colour = IM_COL32(110, 110, 110, 255),
                   frame_colour = IM_COL32(90, 90, 90, 255), text_colour = IM_COL32(170, 170, 170, 255), grid_colour = IM_COL32(45, 45, 45, 255);

static std::string text(const char *format, ...) {
  char buffer[2048];
  va_list arguments;
  va_start(arguments, format);
  vsnprintf(buffer, sizeof buffer, format, arguments);
  va_end(arguments);
  return buffer;
}

// A date is "Dec 11" and a contract "Dec 11 300 call", everywhere.
static std::string date(const Expiry &expiry) {
  char buffer[32];
  time_t day = expiry.day * 86400;
  strftime(buffer, sizeof buffer, "%b %d", gmtime(&day));
  return buffer;
}
static std::string name(const Contract &c) { return date(state.expiries[c.expiry]) + text(" %.5g %s", c.strike, c.call > 0 ? "call" : "put"); }

// How a value on an axis reads; `unit` is the axis's own (a forward, for strikes).
static std::string plain(double value, double) { return text("%.3g", value); }
static std::string whole(double value, double) { return text("%.0f", value); }
static std::string percent(double value, double) { return text("%.3g%%", 100 * value); }
static std::string dollars(double value, double = 1) {
  double size = fabs(value);
  return text(size >= 100 ? "%s$%.0f" : size >= 1 ? "%s$%.2f" : "%s$%.3g", value < 0 ? "-" : "", size);
}
static std::string strike_of_log(double value, double forward) { return dollars(exp(value) * forward); }
static std::string dollars_of_log10(double value, double) { return dollars(pow(10, value)); }
static std::string number_of_log10(double value, double) { return text("%.3g", pow(10, value)); }
struct Axis {
  const char *name;
  std::string (*label)(double value, double unit);
  double unit = 1;
};

// The words every tab starts with: what it answers and how to read it, in a line or two.
// The button before them opens the rest, the definitions, under them, and closes it again.
static void explain(const char *words, const char *more) {
  static std::map<const char *, bool> opened;
  bool &open = opened[words];
  ImGui::PushID(words);
  if (ImGui::SmallButton(open ? "less" : "more")) open = !open;
  ImGui::PopID();
  ImGui::SameLine();
  ImGui::PushStyleColor(ImGuiCol_Text, text_colour);
  ImGui::TextWrapped("%s", words);
  ImGui::PopStyleColor();
  if (open) ImGui::TextWrapped("%s", more);
}

// One standard error of a report's average of a result that deviates by `deviation`:
// a quote is the mean of a report's iterations, each of a batch of paths.
static double noise_of(double deviation) { return deviation / sqrt((double)REPORT * std::max(fit_paths, 1)); }

struct Plot {
  ImVec2 origin, size;
  double x0, x1, y0, y1;
  ImDrawList *draw;
  bool hovered, clicked;
  // Three faint lines across with their values, the ends of the x axis with theirs and its name
  // between them; at the pointer, in a box, the pointer's own values.
  Plot(const char *title, ImVec2 size, double x0, double x1, double y0, double y1, Axis x, Axis y, bool readout = true) : size(size), x0(x0), x1(x1), y0(y0), y1(y1) {
    origin = ImGui::GetCursorScreenPos();
    draw = ImGui::GetWindowDrawList();
    ImGui::InvisibleButton(title, size);
    hovered = ImGui::IsItemHovered(), clicked = ImGui::IsItemClicked();
    draw->AddRect(origin, ImVec2(origin.x + size.x, origin.y + size.y), frame_colour);
    for (int line = 0; line <= 2; line++) {
      double level = y0 + (y1 - y0) * line / 2;
      ImVec2 left = at(x0, level);
      draw->AddLine(ImVec2(origin.x + 1, left.y), ImVec2(origin.x + size.x - 1, left.y), grid_colour);
      std::string label = y.label(level, y.unit);
      draw->AddText(ImVec2(origin.x + size.x - 6 - ImGui::CalcTextSize(label.c_str()).x, left.y - (line ? 0 : 14)), text_colour, label.c_str());
    }
    draw->PushClipRect(origin, ImVec2(origin.x + size.x, origin.y + size.y), true);
    draw->AddText(ImVec2(origin.x + 6, origin.y + 3), text_colour, title, strstr(title, "##"));
    draw->PopClipRect();
    std::string low = x.label(x0, x.unit), high = x.label(x1, x.unit), middle = x.name;
    if (x.label == strike_of_log) middle += " (upright line: the forward, " + dollars(x.unit) + ")";
    draw->AddText(ImVec2(origin.x + 6, origin.y + size.y - 17), text_colour, low.c_str());
    draw->AddText(ImVec2(origin.x + size.x - 6 - ImGui::CalcTextSize(high.c_str()).x, origin.y + size.y - 17), text_colour, high.c_str());
    ImVec2 pointer = ImGui::GetIO().MousePos;
    const float margin = 14;
    if (hovered && readout) {
      double px = x0 + (pointer.x - origin.x - margin) / (size.x - 2 * margin) * (x1 - x0), py = y0 + (origin.y + size.y - 20 - pointer.y) / (size.y - 42) * (y1 - y0);
      if (px >= x0 && px <= x1 && py >= y0 && py <= y1) {
        draw->AddLine(ImVec2(pointer.x, origin.y + 22), ImVec2(pointer.x, origin.y + size.y - 20), grid_colour);
        draw->AddLine(ImVec2(origin.x + 1, pointer.y), ImVec2(origin.x + size.x - 1, pointer.y), grid_colour);
        ImGui::SetTooltip("%s %s, %s %s", x.name, x.label(px, x.unit).c_str(), y.name, y.label(py, y.unit).c_str());
      }
    }
    draw->AddText(ImVec2(origin.x + (size.x - ImGui::CalcTextSize(middle.c_str()).x) / 2, origin.y + size.y - 17), text_colour, middle.c_str());
  }
  ImVec2 at(double x, double y) const {
    const float margin = 14;
    return ImVec2(origin.x + margin + (float)((std::min(std::max(x, x0), x1) - x0) / (x1 - x0)) * (size.x - 2 * margin),
                  origin.y + size.y - 20 - (float)((std::min(std::max(y, y0), y1) - y0) / (y1 - y0)) * (size.y - 42));
  }
};

enum { CHAIN, WHOLE, OUT };
static const char *closure_names[3] = {"a chain of dealers", "held to expiry", "out after some days"};
// The closure whose one number leaves the spreads nearest the market's.
static int best_closure() {
  int best = CHAIN;
  for (int n : {WHOLE, OUT})
    if (state.closure_miss[n] < state.closure_miss[best]) best = n;
  return best;
}
// The model's bid and ask of a contract, over D F: a break-even less or plus the charge.
static double model_bid(const Contract &c, int closure) { return c.model[0] - c.model[11 + closure]; }
static double model_ask(const Contract &c, int closure) { return c.model[1] + c.model[11 + closure]; }
static bool inside(double quote, const Contract &c) { return quote >= c.bid - 1e-9 && quote <= c.ask + 1e-9; }
// How the model's bids and asks of an expiry's contracts (-1: all) sit against the market's: the share
// inside, and how far the others lie outside, in market spreads, on average. It is what the fit's
// loss is of (dh-fit counts a market spread as three ticks at least).
struct Against {
  double inside = 0, outside = 0;
  explicit Against(int expiry_index) {
    int quotes = 0, out = 0;
    for (const Contract &c : state.contracts) {
      if (!c.fitted || (expiry_index >= 0 && c.expiry != expiry_index)) continue;
      double unit = state.expiries[c.expiry].discount * state.expiries[c.expiry].forward;
      for (double quote : {model_bid(c, best_closure()) * unit, model_ask(c, best_closure()) * unit}) {
        double beyond = quote > c.ask ? quote - c.ask : quote < c.bid ? c.bid - quote : 0;
        quotes++;
        if (beyond > 1e-9) out++, outside += beyond / std::max(c.ask - c.bid, 0.03);
      }
    }
    if (quotes) inside = 1 - (double)out / quotes;
    if (out) outside /= out;
  }
};

// The forward the model's own prices imply for an expiry, in dollars: where a strike has a call and
// a put, the middle of the call's break-evens less the put's, plus the strike, is the model's
// forward by put-call parity; the mean over those strikes (they agree to a tenth of a cent). 0 where none.
static double model_forward(int expiry_index) {
  const Expiry &expiry = state.expiries[expiry_index];
  std::map<double, double> calls, puts;
  for (const Contract &c : state.contracts)
    if (c.expiry == expiry_index && c.fitted) (c.call > 0 ? calls : puts)[c.strike] = (c.model[0] + c.model[1]) / 2 * expiry.forward;
  double sum = 0;
  int pairs = 0;
  for (auto &[strike, call] : calls)
    if (puts.count(strike)) sum += call - puts[strike] + strike, pairs++;
  return pairs ? sum / pairs : 0;
}

// How far the model's quotes sit from the market's in one region of the smile, with its sign: the
// middle of the model's bid and ask less the market's, in market spreads, over the region's
// out-of-the-money contracts. Regions: puts and calls, beyond and within 1.5 standard deviations
// of the stock's move to expiry under the law.
struct Region {
  int count = 0;
  double offset = 0;
};
static void regions(Region out[4]) {
  double variance = 0;
  std::vector<double> to_expiry;
  for (size_t e = 0; e < state.expiries.size(); e++) {
    int days = state.expiries[e].business_days - (e ? state.expiries[e - 1].business_days : 0);
    variance += days * state.expiries[e].days[1] * state.expiries[e].days[1];
    to_expiry.push_back(sqrt(variance));
  }
  for (const Contract &c : state.contracts) {
    const Expiry &expiry = state.expiries[c.expiry];
    if (!c.fitted || (c.strike >= expiry.forward) != (c.call > 0)) continue;
    double unit = expiry.discount * expiry.forward;
    bool far = fabs(log(c.strike / expiry.forward)) > 1.5 * to_expiry[c.expiry];
    Region &region = out[c.call > 0 ? (far ? 3 : 2) : (far ? 0 : 1)];
    double model = (model_bid(c, best_closure()) + model_ask(c, best_closure())) / 2 * unit;
    region.count++, region.offset += (model - (c.bid + c.ask) / 2) / std::max(c.ask - c.bid, 0.03);
  }
  for (int n = 0; n < 4; n++)
    if (out[n].count) out[n].offset /= out[n].count;
}

// A model bid in dollars: none where the charge is more than the break-even, and the model would not bid.
static std::string bid_text(double bid) { return bid > 0 ? text("%8.3f", bid) : std::string("    none"); }

// A contract's numbers, under the pointer: the same box on every tab.
static void contract_tooltip(const Contract &c) {
  const Expiry &expiry = state.expiries[c.expiry];
  double years = expiry.calendar_days / 365.0, unit = expiry.discount * expiry.forward, strike = c.strike / expiry.forward;
  // A price under the option's value at expiry has no volatility.
  auto vol = [&](double price) {
    double volatility = implied_volatility(price / unit, strike, c.call, years);
    return std::isnan(volatility) ? std::string("none") : text("%.1f%%", 100 * volatility);
  };
  ImGui::BeginTooltip();
  ImGui::Text("%s    forward %s", name(c).c_str(), dollars(expiry.forward).c_str());
  ImGui::TextColored(ImColor(market_colour), "market      bid %8.3f   ask %8.3f   volatility %s to %s", c.bid, c.ask, vol(c.bid).c_str(), vol(c.ask).c_str());
  if (c.fitted) {
    double bid = model_bid(c, best_closure()) * unit, ask = model_ask(c, best_closure()) * unit;
    ImGui::Text("model       bid %s   ask %8.3f   volatility %s to %s", bid_text(bid).c_str(), ask, vol(bid).c_str(), vol(ask).c_str());
    ImGui::Text("  of which  break-even to buy %.3f, to sell %.3f (hedged to expiry, on average)", c.model[0] * unit, c.model[1] * unit);
    ImGui::Text("            and a charge for the risk of %.3f a side", c.model[11 + best_closure()] * unit);
    ImGui::Text("risk left %.0f%% of the unhedged risk; hedge cost %.3f; Black delta at the market's middle %+.2f",
                c.model[7] > 0 ? 50 * (c.model[4] + c.model[5]) / c.model[7] : 0.0, (c.model[2] + c.model[3]) * unit,
                black_delta(implied_volatility((c.bid + c.ask) / 2 / unit, strike, c.call, years), strike, c.call, years));
    ImGui::TextColored(ImColor(bid_colour), "sell at bid, hedged: average %+.3f, worst 1 in 20 %+.2f", c.bid - c.model[1] * unit, c.bid - c.model[8] * unit);
    ImGui::TextColored(ImColor(ask_colour), "buy at ask, hedged:  average %+.3f, worst 1 in 20 %+.2f", -c.ask + c.model[0] * unit, -c.ask - c.model[9] * unit);
  }
  ImGui::TextColored(ImColor(text_colour), is_selected(index_of(c)) ? "click: unselect it" : "click: select it for the Hedge tab");
  ImGui::EndTooltip();
}

// The contract of a plot nearest the pointer, among one expiry's calls, puts or both (call 0).
static const Contract *nearest_contract(const Plot &plot, int expiry_index, int call) {
  const Contract *nearest = nullptr;
  float distance = 1e9f, pointer = ImGui::GetIO().MousePos.x;
  for (const Contract &c : state.contracts) {
    if (c.expiry != expiry_index || (call && c.call != call)) continue;
    float x = plot.at(log(c.strike / state.expiries[expiry_index].forward), plot.y0).x;
    if (fabsf(x - pointer) < distance) distance = fabsf(x - pointer), nearest = &c;
  }
  return nearest;
}

// What a plot of contracts does with the pointer, on every tab: the nearest contract's box,
// and a click selects it.
static void point_at(const Plot &plot, const Contract *nearest) {
  if (!plot.hovered || !nearest) return;
  double x = log(nearest->strike / state.expiries[nearest->expiry].forward);
  plot.draw->AddLine(plot.at(x, plot.y0), plot.at(x, plot.y1), grid_colour);
  contract_tooltip(*nearest);
  if (plot.clicked) select(index_of(*nearest));
}

// The expiries the plots of contracts show: all, or one alone.
static int one_expiry = -1;
static void choose_expiry() {
  if (one_expiry >= (int)state.expiries.size()) one_expiry = -1;
  ImGui::TextColored(ImColor(text_colour), "expiry");
  for (int e = -1; e < (int)state.expiries.size(); e++) {
    ImGui::SameLine();
    if (ImGui::RadioButton(e < 0 ? "all" : date(state.expiries[e]).c_str(), one_expiry == e)) one_expiry = e;
  }
}

// The strikes' axis of the expiries shown, as log(strike / forward).
static void strike_range(double &x0, double &x1) {
  x0 = x1 = 0;
  for (const Contract &c : state.contracts) {
    if (one_expiry >= 0 && c.expiry != one_expiry) continue;
    double x = log(c.strike / state.expiries[c.expiry].forward);
    x0 = std::min(x0, x), x1 = std::max(x1, x);
  }
}

// One expiry's calls or puts: the market's bid to ask a bar, the model's bid and ask lines.
static void quotes_plot(int expiry_index, int call, bool volatility, ImVec2 size, double x0, double x1, double low, double top) {
  const Expiry &expiry = state.expiries[expiry_index];
  double years = expiry.calendar_days / 365.0, unit = expiry.discount * expiry.forward;
  std::string title = (call > 0 ? "calls " : "puts ") + date(expiry) + (volatility ? ": implied volatility" : ": price");
  Plot plot(title.c_str(), size, x0, x1, low, top, {"strike", strike_of_log, expiry.forward}, volatility ? Axis{"volatility", percent} : Axis{"price", dollars_of_log10}, false);
  plot.draw->AddLine(plot.at(0, low), plot.at(0, top), frame_colour);
  std::vector<ImVec2> bids, asks;
  for (const Contract &c : state.contracts) {
    if (c.expiry != expiry_index || c.call != call) continue;
    double strike = c.strike / expiry.forward, x = log(strike);
    // A price is on a logarithmic axis, so that a cent on a far option shows as a dollar on a near one does.
    auto shown = [&](double price_over_unit) {
      return volatility ? implied_volatility(price_over_unit, strike, call, years) : price_over_unit > 0 ? log10(price_over_unit * unit) : NAN;
    };
    double bar_low = shown(c.bid / unit), bar_high = shown(c.ask / unit);
    // A bid under the option's value at expiry has no volatility: the bar is faint and starts at the axis.
    if (!std::isnan(bar_high)) {
      plot.draw->AddLine(plot.at(x, std::isnan(bar_low) ? low : bar_low), plot.at(x, bar_high), std::isnan(bar_low) ? frame_colour : market_colour, 3);
      if (is_selected(index_of(c))) plot.draw->AddCircle(plot.at(x, bar_high), 7, line_colour, 0, 2);
    }
    if (!c.fitted) continue;
    double bid = shown(model_bid(c, best_closure())), ask = shown(model_ask(c, best_closure()));
    if (!std::isnan(bid)) bids.push_back(plot.at(x, bid));
    if (!std::isnan(ask)) asks.push_back(plot.at(x, ask));
  }
  if (bids.size() > 1) plot.draw->AddPolyline(bids.data(), (int)bids.size(), bid_colour, 2.0f);
  if (asks.size() > 1) plot.draw->AddPolyline(asks.data(), (int)asks.size(), ask_colour, 2.0f);
  point_at(plot, nearest_contract(plot, expiry_index, call));
}

static void chain_tab() {
  static int volatility = 1;
  explain("Is the model where the market is? A plot for each expiry's calls and puts, by strike: a grey bar runs from the market's bid to its ask, the lines are the model's "
          "bid and ask. Point at a contract for its numbers; click it to select it.",
          "A faint bar is not a high volatility: the market's bid is under the option's value at expiry, so it has none, and the bar runs from the plot's floor to "
          "the ask's volatility. Where the model's bid line stops, the model would not bid: its "
          "charge for the risk is more than its break-even. The volatility is Black's at the forward the quotes imply; the model itself has none. The upright line is "
          "the forward. In a contract's box: the model's bid is its break-even to buy less the charge, its ask the break-even to sell plus it; a break-even is the price "
          "at which the trade, hedged to expiry by the model, gains nothing on average.");
  ImGui::TextColored(ImColor(market_colour), "| market bid to ask");
  ImGui::SameLine(), ImGui::TextColored(ImColor(frame_colour), "  | faint: no volatility at the bid");
  ImGui::SameLine(), ImGui::TextColored(ImColor(bid_colour), "  model bid");
  ImGui::SameLine(), ImGui::TextColored(ImColor(ask_colour), "  model ask");
  ImGui::SameLine(0, 16), ImGui::RadioButton("volatility", &volatility, 1);
  ImGui::SameLine(), ImGui::RadioButton("price (log)", &volatility, 0);
  ImGui::SameLine(0, 16), choose_expiry();
  double x0, x1;
  strike_range(x0, x1);
  int shown = one_expiry >= 0 ? 1 : (int)state.expiries.size();
  int columns = one_expiry >= 0 ? 2 : 4, rows = (shown * 2 + columns - 1) / columns;
  ImVec2 available = ImGui::GetContentRegionAvail();
  ImVec2 size((available.x - 8 * (columns - 1)) / columns, std::max(120.0f, (available.y - 8 * rows) / rows));
  for (int e = 0, cell = 0; e < (int)state.expiries.size(); e++) {
    if (one_expiry >= 0 && e != one_expiry) continue;
    const Expiry &expiry = state.expiries[e];
    // The axis is the market's alone, so it does not move while the model fits: prices
    // from a cent to the highest ask; volatilities from half the median ask's to twice it.
    std::vector<double> values;
    for (const Contract &c : state.contracts)
      if (c.expiry == e) {
        double strike = c.strike / expiry.forward, unit = expiry.discount * expiry.forward;
        double value = volatility ? implied_volatility(c.ask / unit, strike, c.call, expiry.calendar_days / 365.0) : log10(c.ask);
        if (!std::isnan(value)) values.push_back(value);
      }
    std::sort(values.begin(), values.end());
    double median = values.empty() ? 1 : values[values.size() / 2];
    double low = volatility ? 0.5 * median : -2, top = values.empty() ? 1 : volatility ? 2 * median : values.back() + 0.1;
    for (int call : {1, -1}) {
      quotes_plot(e, call, volatility, size, x0, x1, low, top);
      if (cell++ % columns != columns - 1) ImGui::SameLine(0, 8);
    }
  }
}

// ---- the Smile tab: the smile's level, slope and curvature by expiry, the market's against the model's ----

// One curve of an expiry's smile: the volatility of its out-of-the-money contracts' market bids, market
// asks, model bids or model asks (which 0 to 3), by log(strike / forward).
static std::vector<std::pair<double, double>> smile_curve(int expiry_index, int which) {
  const Expiry &expiry = state.expiries[expiry_index];
  double years = expiry.calendar_days / 365.0, unit = expiry.discount * expiry.forward;
  std::vector<std::pair<double, double>> curve;
  for (const Contract &c : state.contracts) {
    if (c.expiry != expiry_index || (c.strike >= expiry.forward) != (c.call > 0) || (which > 1 && !c.fitted)) continue;
    double strike = c.strike / expiry.forward;
    double price = which == 0 ? c.bid / unit : which == 1 ? c.ask / unit : which == 2 ? model_bid(c, best_closure()) : model_ask(c, best_closure());
    double volatility = implied_volatility(price, strike, c.call, years);
    if (!std::isnan(volatility)) curve.push_back({log(strike), volatility});
  }
  std::sort(curve.begin(), curve.end());
  return curve;
}

// What a trader reads off a smile: the volatility at the money, and at each of two deltas the risk
// reversal (the put's volatility less the call's: the slope) and the butterfly (their mean less the
// at-the-money: the curvature). NAN where the curve does not reach.
struct Smile {
  double at_the_money = NAN, reversal[2] = {NAN, NAN}, butterfly[2] = {NAN, NAN};  // at 25 and at 10 delta
  Smile(const std::vector<std::pair<double, double>> &curve, double years) {
    for (size_t n = 0; n + 1 < curve.size(); n++)
      if (curve[n].first <= 0 && curve[n + 1].first >= 0)
        at_the_money = curve[n].second + (curve[n + 1].second - curve[n].second) * (0 - curve[n].first) / (curve[n + 1].first - curve[n].first);
    const double deltas[2] = {0.25, 0.10};
    for (int wing = 0; wing < 2; wing++) {
      // The volatility where a call's Black delta is the wing's (the call's side), and one less it (the put's).
      double put = NAN, call = NAN;
      for (size_t n = 0; n + 1 < curve.size(); n++) {
        double d0 = black_delta(curve[n].second, exp(curve[n].first), 1, years), d1 = black_delta(curve[n + 1].second, exp(curve[n + 1].first), 1, years);
        for (double target : {1 - deltas[wing], deltas[wing]})
          if ((d0 - target) * (d1 - target) <= 0 && d0 != d1)
            (target > 0.5 ? put : call) = curve[n].second + (curve[n + 1].second - curve[n].second) * (d0 - target) / (d0 - d1);
      }
      reversal[wing] = put - call, butterfly[wing] = (put + call) / 2 - at_the_money;
    }
  }
};

static void smile_tab() {
  explain("Is the model's smile the market's? For each expiry, what a trader reads off a smile: its level (volatility at the money), its slope (risk reversal: the "
          "put's volatility less the call's, at 25 and at 10 delta) and its curvature (butterfly: their mean less the at-the-money), in volatility points, from "
          "the bids to the asks, the market's beside the model's. A model's figure is red where its range lies outside the market's by more than a quarter of a point.",
          "Out-of-the-money contracts only, puts under the forward and calls over it. The deltas are Black's at each curve's own volatility, and the volatility "
          "between two strikes is taken on the line between them; a dash where a curve does not reach that delta (a bid too low to have a volatility ends the "
          "bid's curve early). The model's bid and ask are its break-evens less and plus its charge for risk; where the model's spread is as wide as the "
          "market's, the two ranges can overlap without either lying inside the other. The plots are the table's first and second pairs of columns.");
  if (state.contracts.empty() || !state.contracts[0].fitted) {
    ImGui::TextUnformatted("The model's smile is shown once the fit has reported.");
    return;
  }
  std::vector<Smile> smiles[4];
  for (int e = 0; e < (int)state.expiries.size(); e++)
    for (int which = 0; which < 4; which++) smiles[which].emplace_back(smile_curve(e, which), state.expiries[e].calendar_days / 365.0);
  // A measure of an expiry, of one of the four curves: 0 at the money, 1 and 2 the 25-delta reversal and butterfly, 3 and 4 the 10-delta ones.
  auto measure = [&](int which, int e, int n) {
    const Smile &smile = smiles[which][(size_t)e];
    return n == 0 ? smile.at_the_money : n % 2 ? smile.reversal[n / 2] : smile.butterfly[n / 2 - 1];
  };
  if (ImGui::BeginTable("smile", 12, ImGuiTableFlags_Borders | ImGuiTableFlags_RowBg)) {
    for (const char *column : {"expiry", "days", "at the money", "model's##atm", "25-delta risk reversal", "model's##rr25", "25-delta butterfly", "model's##fly25",
                               "10-delta risk reversal", "model's##rr10", "10-delta butterfly", "model's##fly10"})
      ImGui::TableSetupColumn(column, ImGuiTableColumnFlags_WidthStretch, strchr(column, ' ') ? 1.5f : 0.8f);
    ImGui::TableHeadersRow();
    for (int e = 0; e < (int)state.expiries.size(); e++) {
      ImGui::TableNextRow();
      ImGui::TableNextColumn(), ImGui::TextUnformatted(date(state.expiries[e]).c_str());
      ImGui::TableNextColumn(), ImGui::Text("%d", state.expiries[e].business_days);
      for (int n = 0; n < 5; n++) {
        // A range runs from the smaller of the bid's and the ask's figure to the larger.
        double market[2] = {measure(0, e, n), measure(1, e, n)}, model[2] = {measure(2, e, n), measure(3, e, n)};
        for (double *range : {market, model}) {
          ImGui::TableNextColumn();
          if (std::isnan(range[0]) || std::isnan(range[1])) {
            ImGui::TextColored(ImColor(faint_colour), "-");
            continue;
          }
          // Apart: by more than a quarter of a volatility point.
          bool apart = range == model && !std::isnan(market[0]) && !std::isnan(market[1]) &&
                       (std::max(model[0], model[1]) < std::min(market[0], market[1]) - 0.0025 || std::min(model[0], model[1]) > std::max(market[0], market[1]) + 0.0025);
          ImGui::TextColored(ImColor(apart ? error_colour : line_colour), "%.1f to %.1f", 100 * std::min(range[0], range[1]), 100 * std::max(range[0], range[1]));
        }
      }
    }
    ImGui::EndTable();
  }
  // The term structure of the level and of the slope: the market's bid to ask a bar, the model's bid and ask lines.
  ImVec2 available = ImGui::GetContentRegionAvail();
  ImVec2 size((available.x - 8) / 2, std::max(160.0f, available.y - 8));
  int days = state.expiries.back().business_days;
  for (int n = 0; n < 2; n++) {
    double low = 1e9, high = -1e9;
    for (int which = 0; which < 4; which++)
      for (int e = 0; e < (int)state.expiries.size(); e++)
        if (double value = measure(which, e, n); !std::isnan(value)) low = std::min(low, value), high = std::max(high, value);
    if (low > high) continue;
    double margin = 0.1 * (high - low) + 1e-4;
    Plot plot(n ? "the slope by expiry: 25-delta risk reversal" : "the level by expiry: volatility at the money", size, 0, days, low - margin, high + margin,
              {"business days to expiry", whole}, {n ? "risk reversal" : "volatility", percent});
    std::vector<ImVec2> bids, asks;
    for (int e = 0; e < (int)state.expiries.size(); e++) {
      double x = state.expiries[e].business_days, market[2] = {measure(0, e, n), measure(1, e, n)}, model[2] = {measure(2, e, n), measure(3, e, n)};
      if (!std::isnan(market[0]) && !std::isnan(market[1])) plot.draw->AddLine(plot.at(x, market[0]), plot.at(x, market[1]), market_colour, 3);
      if (!std::isnan(model[0])) bids.push_back(plot.at(x, model[0]));
      if (!std::isnan(model[1])) asks.push_back(plot.at(x, model[1]));
    }
    if (bids.size() > 1) plot.draw->AddPolyline(bids.data(), (int)bids.size(), bid_colour, 2.0f);
    if (asks.size() > 1) plot.draw->AddPolyline(asks.data(), (int)asks.size(), ask_colour, 2.0f);
    if (n == 0) ImGui::SameLine(0, 8);
  }
}

static void stock_tab() {
  if (state.nodes.empty() || state.expiries[0].law.empty()) {
    ImGui::TextUnformatted("What the model takes the stock to do is shown once the fit has reported.");
    return;
  }
  // What the state does to the next day's scale after a shock of two units, down and up.
  auto after = [](double e) { return 100 * (exp(state.swing * (fabs(e) - 0.7978846) + state.lean * e) - 1); };
  explain("What the model takes the stock to do: every price and hedge on the other tabs comes from paths like these. How volatility clusters is the stock's own past; the rest is fitted to the chain. The table has the days' moments by period (a period runs "
          "from one expiry to the next) and the moments of the stock's whole move to each expiry; under them, in grey, the stock's own days of the last one and two years: is the model's stock this stock?",
          text("A day's return is a move drawn from the period's distribution (left), times the path's own volatility multiple (right), which clusters: its logarithm "
               "keeps %.2f of itself a day, a move of two usual sizes down raises the next day's volatility by %+.0f%%, two up by %+.0f%%. Those three numbers are not "
               "fitted to the option quotes: today's quotes do not say how volatility clusters. They are the likeliest ones for the stock's own daily closes of the "
               "last fifteen years under the same rule, and the fit holds them. From the quotes come each period's distribution of a day and its level of volatility. Option quotes say little about the shape of one day: many shapes give the same prices. Of those, the fit takes the one nearest the bell "
               "curve it starts from, so the left plot is flatter on top than a stock's day and its fat tails come mostly from the volatility's bursts. The table is the last report's days by period. Skewness and excess kurtosis are of a day's return; a first period of two days has few days to "
               "show fat tails with. Volatility a year counts 252 business days a year, where the Chain's and the Smile's "
               "Black volatility counts calendar days: over a weekend the two differ. The grey rows are the stock's own daily closes from the same service, counted as the model's days are: its last one and two years, all "
               "fifteen, and last its days with the clustering taken out (each day over the volatility the rule gave it), which is what the left plot's "
               "grey curve shows and what a period's distribution there is to be set beside. They are there for the eye. A distribution fitted to option prices need not have the past's moments: options are priced "
               "for what may come and for the risk of it, so a steeper skew and fatter tails than history's are usual, and a volatility a year at this month's level, "
               "not the last year's. Clustering: how a day's size goes with the day before's, as a correlation. The last three columns are of the stock's whole move from today to the expiry (its "
               "logarithm): what a density drawn from the expiry's smile would have as volatility, skewness and excess kurtosis.", state.keep, after(-2), after(2)).c_str());
  // The state's dynamics as a trader would check them, and the typical path's volatility at the end.
  std::vector<float> last_scales;
  for (size_t index = 0; index < state.scales.size() && index < 28; index++)
    if (!state.scales[index].empty()) last_scales.push_back(state.scales[index].back());
  std::sort(last_scales.begin(), last_scales.end());
  ImGui::TextWrapped("How the model's volatility answers a day is %s's own, not the quotes': the likeliest numbers for its %d days since %s, used as they are. So for the "
                     "stock and for the model alike: after a fall of two usual days' size the next day's volatility is %+.0f%%; after such a rise, %+.0f%%; a burst of "
                     "volatility is half gone in %.1f days. From the quotes: each period's distribution (left) and level. "
                     "The typical path's volatility on the last day: %.2f of the start's (the median of the 28 paths as they come).",
                     history.symbol.c_str(), (int)history.calmed.size(), history_since().c_str(), after(-2), after(2),
                     state.keep > 0 && state.keep < 1 ? log(0.5) / log(state.keep) : 0.0, last_scales.empty() ? 0.0f : last_scales[last_scales.size() / 2]);
  ImGui::TextColored(ImColor(series_colours[0]), "periods, early dark to late light");
  ImGui::SameLine(), ImGui::TextColored(ImColor(market_colour), "  broad grey: %s's own days, the clustering taken out", history.symbol.c_str());
  ImGui::SameLine(), ImGui::TextColored(ImColor(text_colour), "  28 paths as they come");
  ImGui::SameLine(), ImGui::TextColored(ImColor(series_colours[1]), "  the 10 lowest of the batch");
  ImGui::SameLine(), ImGui::TextColored(ImColor(series_colours[2]), "  the 10 highest (middle plot)");
  ImVec2 available = ImGui::GetContentRegionAvail();
  ImVec2 size((available.x - 16) / 3, std::max(200.0f, available.y - 40 - 20 * (float)(state.expiries.size() + (history.estimated ? 2 : 0))));
  double peak = 0;
  for (const Expiry &expiry : state.expiries)
    for (int k = 0; k < KERNELS; k++) peak = std::max(peak, expiry.law[k] * 2 / (state.nodes[k + 2] - state.nodes[k]));
  Plot density("one day's move at the starting volatility: how likely each size is", size, -0.08, 0.08, 0, peak * 1.05, {"move", percent}, {"density", plain});
  // The stock's own days with the clustering taken out, on the kernels' grid: what a period's law is to be set beside.
  if (history.estimated) {
    std::vector<ImVec2> line;
    for (int k = 0; k < KERNELS; k++) {
      double lower = (state.nodes[k] + state.nodes[k + 1]) / 2, upper = (state.nodes[k + 1] + state.nodes[k + 2]) / 2;
      if (fabs(state.nodes[k + 1]) > 0.08) continue;
      size_t inside = std::count_if(history.calmed.begin(), history.calmed.end(), [&](double move) { return move >= lower && move < upper; });
      line.push_back(density.at(state.nodes[k + 1], std::min(peak * 1.05, inside / (history.calmed.size() * (upper - lower)))));
    }
    density.draw->AddPolyline(line.data(), (int)line.size(), IM_COL32(150, 150, 150, 150), 5.0f);
  }
  for (size_t e = 0; e < state.expiries.size(); e++) {
    std::vector<ImVec2> line;
    for (int k = 0; k < KERNELS; k++)
      if (fabs(state.nodes[k + 1]) <= 0.08) line.push_back(density.at(state.nodes[k + 1], state.expiries[e].law[k] * 2 / (state.nodes[k + 2] - state.nodes[k])));
    float late = state.expiries.size() > 1 ? (float)e / (state.expiries.size() - 1) : 1;
    density.draw->AddPolyline(line.data(), (int)line.size(), IM_COL32(90 + 135 * late, 60 + 140 * late, 150 + 105 * late, 255), 2.0f);
  }
  ImGui::SameLine(0, 8);
  int days = state.expiries.back().business_days;
  auto path_colour = [](size_t index) { return index < 28 ? IM_COL32(170, 170, 170, 120) : index < 38 ? series_colours[1] : series_colours[2]; };
  Plot paths("the stock over its forward", size, 0, days, 0.6, 1.4, {"business day", whole}, {"stock / forward", plain});
  for (size_t index = 0; index < state.paths.size(); index++) {
    const std::vector<float> &path = state.paths[index];
    std::vector<ImVec2> line;
    for (size_t t = 0; t < path.size(); t++) line.push_back(paths.at((double)t, exp(path[t])));
    // dh-fit's order: 28 drawn at random, then the lowest ten, then the highest ten.
    paths.draw->AddPolyline(line.data(), (int)line.size(), path_colour(index), 1.0f);
  }
  ImGui::SameLine(0, 8);
  // The volatility of the 28 paths as they come, and their median by day: the extreme paths of the
  // middle plot are the stock's extremes, whose volatility is not the typical one.
  size_t typical = std::min<size_t>(28, state.scales.size());
  float largest = 2;
  for (size_t index = 0; index < typical; index++) largest = std::max(largest, *std::max_element(state.scales[index].begin(), state.scales[index].end()));
  Plot scales("28 paths as they come: volatility by day (start: 1); bright, their median", size, 0, days, 0, largest, {"business day", whole}, {"volatility multiple", plain});
  std::vector<ImVec2> median;
  for (size_t index = 0; index < typical; index++) {
    std::vector<ImVec2> line;
    for (size_t t = 0; t < state.scales[index].size(); t++) line.push_back(scales.at((double)t, state.scales[index][t]));
    scales.draw->AddPolyline(line.data(), (int)line.size(), path_colour(0), 1.0f);
  }
  for (size_t t = 0; typical && t < state.scales[0].size(); t++) {
    std::vector<float> on_day;
    for (size_t index = 0; index < typical; index++)
      if (t < state.scales[index].size()) on_day.push_back(state.scales[index][t]);
    std::sort(on_day.begin(), on_day.end());
    median.push_back(scales.at((double)t, on_day[on_day.size() / 2]));
  }
  scales.draw->AddPolyline(median.data(), (int)median.size(), line_colour, 2.0f);
  if (ImGui::BeginTable("law", 11, ImGuiTableFlags_Borders | ImGuiTableFlags_RowBg)) {
    for (const char *column : {"period ends", "business day", "mean of a day, bp", "volatility, a day", "volatility, a year", "skewness", "excess kurtosis",
                               "clustering", "vol to expiry", "skewness##whole", "excess kurtosis##whole"})
      ImGui::TableSetupColumn(column, ImGuiTableColumnFlags_WidthStretch, strstr(column, "period") ? 1.8f : 1.0f);
    ImGui::TableHeadersRow();
    for (const Expiry &expiry : state.expiries) {
      ImGui::TableNextRow();
      ImGui::TableNextColumn(), ImGui::TextUnformatted(date(expiry).c_str());
      ImGui::TableNextColumn(), ImGui::Text("%d", expiry.business_days);
      ImGui::TableNextColumn(), ImGui::Text("%.2f", expiry.days[0] * 1e4);
      ImGui::TableNextColumn(), ImGui::Text("%.2f%%", expiry.days[1] * 100);
      ImGui::TableNextColumn(), ImGui::Text("%.1f%%", expiry.days[1] * sqrt(252.0) * 100);
      ImGui::TableNextColumn(), ImGui::Text("%.2f", expiry.days[2]);
      ImGui::TableNextColumn(), ImGui::Text("%.1f", expiry.days[3]);
      ImGui::TableNextColumn(), ImGui::Text("%.2f", expiry.days[4]);
      ImGui::TableNextColumn(), ImGui::Text("%.1f%%", 100 * expiry.whole[0] * sqrt(252.0 / expiry.business_days));
      ImGui::TableNextColumn(), ImGui::Text("%.2f", expiry.whole[1]);
      ImGui::TableNextColumn(), ImGui::Text("%.1f", expiry.whole[2]);
    }
    // The stock's own days, for the eye: the last year's and the last two years'.
    for (size_t count : {(size_t)250, (size_t)500, history.closes.size() - 1, (size_t)0}) {
      double moments[5];
      if (!history.estimated && count == 0) continue;
      if (count == 0) days_moments(history.calmed, moments);
      else if (!past_days(count, moments)) continue;
      char since[32];
      time_t first = history.days[history.days.size() - std::max(count, (size_t)1)] * 86400;
      strftime(since, sizeof since, "%b %d %Y", gmtime(&first));
      ImGui::TableNextRow();
      ImGui::PushStyleColor(ImGuiCol_Text, market_colour);
      ImGui::TableNextColumn();
      if (count) ImGui::Text("%s itself, since %s", history.symbol.c_str(), since);
      else ImGui::Text("its days, clustering out");
      ImGui::TableNextColumn(), ImGui::Text("%d days", (int)(count ? count : history.calmed.size()));
      ImGui::TableNextColumn(), ImGui::Text("%.2f", moments[0] * 1e4);
      ImGui::TableNextColumn(), ImGui::Text("%.2f%%", moments[1] * 100);
      ImGui::TableNextColumn(), ImGui::Text("%.1f%%", moments[1] * sqrt(252.0) * 100);
      ImGui::TableNextColumn(), ImGui::Text("%.2f", moments[2]);
      ImGui::TableNextColumn(), ImGui::Text("%.1f", moments[3]);
      ImGui::TableNextColumn(), ImGui::Text("%.2f", moments[4]);
      ImGui::PopStyleColor();
    }
    ImGui::EndTable();
  }
}

// A trade at the market's price, hedged to expiry: its result on every path, as a histogram.
struct Outcome {
  std::vector<double> results;  // in dollars, sorted
  double worst = 0;             // the mean of the worst twentieth
  explicit Outcome(std::vector<double> values) : results(std::move(values)) {
    std::sort(results.begin(), results.end());
    size_t tail = std::max<size_t>(1, results.size() / 20);
    for (size_t i = 0; i < tail; i++) worst += results[i] / tail;
  }
  std::vector<int> counts(double low, double high, int bins) const {
    std::vector<int> counts(bins);
    for (double result : results) counts[std::min(bins - 1, std::max(0, (int)((result - low) / (high - low) * bins)))]++;
    return counts;
  }
  // The histogram, and an upright line at `average`.
  void draw(const Plot &plot, int bins, ImU32 colour, double average) const {
    std::vector<int> counts = this->counts(plot.x0, plot.x1, bins);
    for (int bin = 0; bin < bins; bin++) {
      double left = plot.x0 + (plot.x1 - plot.x0) * bin / bins, right = plot.x0 + (plot.x1 - plot.x0) * (bin + 1) / bins;
      ImVec2 low = plot.at(left, 0), high = plot.at(right, (double)counts[bin] / results.size());
      plot.draw->AddRectFilled(ImVec2(low.x, high.y), ImVec2(high.x, low.y), (colour & 0x00FFFFFF) | 0x90000000);
    }
    plot.draw->AddLine(plot.at(average, 0), plot.at(average, plot.y1), colour, 2);
  }
};

// The selected contracts, or three calls of the middle expiry. Above: the stock the hedger
// holds, short one, along the first paths of the Stock tab. Below: what selling it at the market's
// bid, or buying it at the market's ask, and hedging to expiry came to on every path of the last batch.
static void hedge_tab() {
  explain("How the model hedges a selected contract, and what the hedged trade risks. Above: the shares of stock held against one share of the option sold, by day, on "
          "twelve of the model's paths. Below: the result at expiry of a trade at the market's price, hedged that way: its average over the report, and a histogram of "
          "the report's last batch of paths. No vega or theta: the model has neither, and nothing here stands for them (more says why).",
          "No vega and no theta, and nothing on this screen that does their job. Vega answers what a price does if the market's volatility rises a point. This model has no "
          "volatility to raise: it has paths, fitted to today's quotes. Were the market's volatility a point higher, the quotes would be other quotes and the fit to "
          "them another fit; one fit cannot say what the next would give. Each path does carry a volatility of its own (the Stock tab), and a price already "
          "averages over the quiet paths and the wild ones. Vega's use, setting one option against another, is done in this model by how two contracts' hedged "
          "results move together across the paths; the screen does not show that yet. Theta answers what a day costs. The model prices a contract held and hedged "
          "from today to its expiry; it does not make tomorrow's price of the same contract, so it has no difference of the two to show, and the same strike at the "
          "next expiry is a calendar spread, not decay. Risk left and worst 1 in 20 are what the stock cannot hedge away: the model's measure of what is left, not a "
          "vega. Black's volatility (Chain, Smile) and Black's delta (Hedge) are shown as Black's, to compare with; they are not in the model. "
          "Above zero is stock bought (against a call sold), below zero stock sold short (against a put sold). The title has the holding now and the Black delta at the "
          "market's middle to compare; under it, what the model would hold were the stock 1% lower or higher today, which is how fast the hedge moves (a trader's gamma), "
          "and the risk left: what the hedge leaves, as a share of the unhedged risk. Far from the money the model holds next to nothing where Black holds a few "
          "hundredths: it starts those options unhedged and takes stock as a path nears the strike. The averages and their noise are the report's, over its twenty batches of "
          "paths, the same numbers as on the Table and Picks tabs; the histogram is the last of those batches, and worst 1 in 20 is its worst twentieth's mean. "
          "Results are dollars a share: a listed contract is 100 shares, and a commission of 65 cents a contract would take 0.0065 off. Up to three contracts are "
          "shown: click one on the Chain, Table or Picks tab. With none selected: three calls of the middle expiry.");
  if (state.hedges.empty()) {
    ImGui::TextUnformatted("The hedges are shown once the fit has reported.");
    return;
  }
  // A column a contract: dh-fit's hedges come contract by contract.
  std::vector<int> shown;
  for (size_t at = 0; at < state.hedges.size(); at++)
    if (at == 0 || state.hedges[at][0] != state.hedges[at - 1][0]) shown.push_back((int)state.hedges[at][0]);
  ImGui::TextColored(ImColor(line_colour), "bright: paths that end in the money");
  ImGui::SameLine(), ImGui::TextColored(ImColor(faint_colour), "  faint: paths that end out of it");
  if (selected.empty()) ImGui::SameLine(0, 32), ImGui::TextColored(ImColor(text_colour), "none selected: three calls of the middle expiry, as examples");
  else if (selected.size() != shown.size() || !std::is_permutation(selected.begin(), selected.end(), shown.begin()))
    ImGui::SameLine(0, 32), ImGui::TextColored(ImColor(text_colour), "the selection is shown from the fit's next report, while it runs");
  ImVec2 available = ImGui::GetContentRegionAvail();
  int count = (int)shown.size();
  ImVec2 size((available.x - 8 * (count - 1)) / count, (available.y - 16) / 2);
  for (size_t at = 0, plot_index = 0; at < state.hedges.size(); plot_index++) {
    const Contract &c = state.contracts[(size_t)state.hedges[at][0]];
    const Expiry &expiry = state.expiries[c.expiry];
    double strike = c.strike / expiry.forward, years = expiry.calendar_days / 365.0;
    double volatility = implied_volatility((c.bid + c.ask) / 2 / (expiry.discount * expiry.forward), strike, c.call, years);
    double delta = black_delta(volatility, strike, c.call, years);
    // Against a call sold the hedger holds stock, zero to one; against a put sold it is short
    // stock, minus one to zero; the axis is wider where a holding is outside that by more than a fiftieth.
    double lowest = c.call > 0 ? 0 : -1, highest = lowest + 1;
    for (size_t row = at; row < state.hedges.size() && state.hedges[row][0] == state.hedges[at][0]; row++)
      for (size_t u = 1; u < state.hedges[row].size(); u++)
        lowest = std::min(lowest, floor((state.hedges[row][u] + 0.02) * 4.0) / 4), highest = std::max(highest, ceil((state.hedges[row][u] - 0.02) * 4.0) / 4);
    Plot plot(text("%s sold: stock held, now %+.2f (Black delta %+.2f)", name(c).c_str(), state.hedges[at].size() > 1 ? state.hedges[at][1] : 0.0f, delta).c_str(), size,
              0, expiry.business_days - 1, lowest, highest, {"business day", whole}, {"shares held", plain});
    for (const std::vector<float> &move : state.moves)
      if (move[0] == state.hedges[at][0])
        plot.draw->AddText(ImVec2(plot.origin.x + 6, plot.origin.y + 22), text_colour,
                           text("stock 1%% lower: %+.2f (Black %+.2f); 1%% higher: %+.2f (Black %+.2f)", move[1], black_delta(volatility, strike * 1.01, c.call, years),
                                move[3], black_delta(volatility, strike / 1.01, c.call, years)).c_str()),
        plot.draw->AddText(ImVec2(plot.origin.x + 6, plot.origin.y + 38), text_colour,
                           text("risk left %.0f%%", c.model[7] > 0 ? 50 * (c.model[4] + c.model[5]) / c.model[7] : 0.0).c_str());
    for (size_t path = 0; at < state.hedges.size() && state.hedges[at][0] == state.hedges[at - path][0]; at++, path++) {
      const std::vector<float> &held = state.hedges[at];
      // held[1 + u] is the position bought at day u's close.
      std::vector<ImVec2> line;
      for (size_t u = 1; u < held.size(); u++) line.push_back(plot.at((double)(u - 1), held[u]));
      bool in_the_money = path < state.paths.size() && (int)state.paths[path].size() > expiry.business_days &&
                          c.call * (exp(state.paths[path][(size_t)expiry.business_days]) * expiry.forward - c.strike) > 0;
      plot.draw->AddPolyline(line.data(), (int)line.size(), in_the_money ? line_colour : faint_colour, 1.5f);
    }
    if (plot_index + 1 < (size_t)count) ImGui::SameLine(0, 8);
  }
  for (size_t index = 0; index < shown.size(); index++) {
    const Contract &c = state.contracts[(size_t)shown[index]];
    double unit = state.expiries[c.expiry].discount * state.expiries[c.expiry].forward;
    std::vector<double> sold, bought;
    for (const std::vector<float> &row : state.residuals) {
      if ((int)row[0] != shown[index]) continue;
      // The short book's residual is what the buyer is owed less the hedge's gains; the long book's the reverse.
      for (size_t p = 2; p < row.size(); p++) (row[1] == 0 ? sold : bought).push_back(row[1] == 0 ? c.bid - row[p] * unit : -c.ask - row[p] * unit);
    }
    if (sold.empty() || bought.empty()) continue;
    Outcome selling(sold), buying(bought);
    // The axis holds all but the hundredth at either end of both.
    size_t cut = sold.size() / 100;
    double low = std::min(selling.results[cut], buying.results[cut]), high = std::max(selling.results[sold.size() - 1 - cut], buying.results[bought.size() - 1 - cut]);
    double margin = 0.05 * (high - low) + 1e-9;
    const int bins = 48;
    int tallest = 1;
    for (const Outcome *outcome : {&selling, &buying})
      for (int count : outcome->counts(low - margin, high + margin, bins)) tallest = std::max(tallest, count);
    Plot plot(text("%s: result at expiry, a share##%d", name(c).c_str(), shown[index]).c_str(), size, low - margin, high + margin, 0, 1.3 * tallest / sold.size(),
              {"result", dollars}, {"share of the paths", percent});
    ImVec2 zero = plot.at(0, plot.y1);
    plot.draw->AddLine(plot.at(0, 0), zero, frame_colour);
    if (low - margin < 0 && high + margin > 0) plot.draw->AddText(ImVec2(zero.x + 3, plot.at(0, 0).y - 16), text_colour, "$0");
    // The averages are the report's, as on the Table and Picks tabs: this batch is one of its twenty.
    double sell = c.bid - c.model[1] * unit, buy = -c.ask + c.model[0] * unit;
    selling.draw(plot, bins, bid_colour, sell);
    buying.draw(plot, bins, ask_colour, buy);
    plot.draw->AddText(ImVec2(plot.origin.x + 6, plot.origin.y + 22), bid_colour,
                       text("sell at bid %.2f: average %+.3f (noise %.3f), worst 1 in 20 %+.2f", c.bid, sell, noise_of(c.model[4] * unit), selling.worst).c_str());
    plot.draw->AddText(ImVec2(plot.origin.x + 6, plot.origin.y + 38), ask_colour,
                       text("buy at ask %.2f: average %+.3f (noise %.3f), worst 1 in 20 %+.2f", c.ask, buy, noise_of(c.model[5] * unit), buying.worst).c_str());
    if (index + 1 < shown.size()) ImGui::SameLine(0, 8);
  }
}

// A result in a table's cell: a gain in the gain's colour.
static void result_cell(double value) {
  ImGui::TableNextColumn();
  if (value > 0) ImGui::TextColored(ImColor(gain_colour), "%+.3f", value);
  else ImGui::Text("%+.3f", value);
}

// A table's first cells: the contract, its row a click selects.
static void contract_cells(const Contract &c, int id) {
  ImGui::TableNextRow();
  ImGui::TableNextColumn();
  ImGui::PushID(id);
  if (ImGui::Selectable(date(state.expiries[c.expiry]).c_str(), is_selected(index_of(c)), ImGuiSelectableFlags_SpanAllColumns)) select(index_of(c));
  ImGui::PopID();
  ImGui::TableNextColumn(), ImGui::TextUnformatted(c.call > 0 ? "call" : "put");
  ImGui::TableNextColumn(), ImGui::Text("%.5g", c.strike);
}

// Every contract: the market's bid and ask and the model's, in dollars a share. A row is
// its cells' numbers, by which a click on a header sorts; NAN is an empty cell.
static void table_tab() {
  explain("Every contract kept, in dollars a share. Buy at ask, sell at bid: the average result of a trade at the market's price, hedged to expiry by the model; a gain "
          "is green, and is a row of the Picks tab, whose first words say what it is worth. Risk left over 100%: the hedge adds risk. No vega or theta columns: the model has neither, and nothing "
          "here stands for them (more says why). Click a header to sort, a row to select the contract.",
          "No vega and no theta, and nothing on this screen that does their job. Vega answers what a price does if the market's volatility rises a point. This model has no "
          "volatility to raise: it has paths, fitted to today's quotes. Were the market's volatility a point higher, the quotes would be other quotes and the fit to "
          "them another fit; one fit cannot say what the next would give. Each path does carry a volatility of its own (the Stock tab), and a price already "
          "averages over the quiet paths and the wild ones. Vega's use, setting one option against another, is done in this model by how two contracts' hedged "
          "results move together across the paths; the screen does not show that yet. Theta answers what a day costs. The model prices a contract held and hedged "
          "from today to its expiry; it does not make tomorrow's price of the same contract, so it has no difference of the two to show, and the same strike at the "
          "next expiry is a calendar spread, not decay. Risk left and worst 1 in 20 are what the stock cannot hedge away: the model's measure of what is left, not a "
          "vega. Black's volatility (Chain, Smile) and Black's delta (Hedge) are shown as Black's, to compare with; they are not in the model. "
          "Inside: which of the model's bid and ask lie between the market's. Hedge cost: what the hedge's stock trades cost. Risk left: what the hedge leaves, as a share of "
          "the unhedged risk (over 100%: the hedge adds risk). Its worst 1 in 20: the mean of the worst twentieth of the paths. A model bid of none: the model would not "
          "bid. A listed contract is 100 shares. Kept are expiries 2 to 64 business days out, 13 strikes a side around the forward, bids of three cents or more; options "
          "are priced as exercised at expiry only, so in-the-money puts whose early exercise matters are left out, and no dividend is assumed before expiry.");
  choose_expiry();
  if (!ImGui::BeginTable("table", 14, ImGuiTableFlags_Borders | ImGuiTableFlags_RowBg | ImGuiTableFlags_ScrollY | ImGuiTableFlags_Sortable)) return;
  ImGui::TableSetupScrollFreeze(0, 1);
  for (const char *column : {"expiry", "type", "strike", "market bid", "market ask", "model bid", "model ask", "inside", "hedge cost", "risk left",
                             "buy at ask", "worst 1 in 20##buy", "sell at bid", "worst 1 in 20##sell"})
    ImGui::TableSetupColumn(column);
  ImGui::TableHeadersRow();
  struct Row {
    const Contract *contract;
    double cells[14];
  };
  std::vector<Row> rows;
  for (const Contract &c : state.contracts) {
    if (one_expiry >= 0 && c.expiry != one_expiry) continue;
    double unit = state.expiries[c.expiry].discount * state.expiries[c.expiry].forward;
    Row row = {&c, {(double)c.expiry, (double)c.call, c.strike, c.bid, c.ask, NAN, NAN, NAN, NAN, NAN, NAN, NAN, NAN, NAN}};
    if (c.fitted) {
      double bid = model_bid(c, best_closure()) * unit, ask = model_ask(c, best_closure()) * unit;
      double fitted[9] = {bid, ask, (double)(inside(bid, c) + 2 * inside(ask, c)), (c.model[2] + c.model[3]) * unit,
                          c.model[7] > 0 ? 50 * (c.model[4] + c.model[5]) / c.model[7] : NAN,
                          -c.ask + c.model[0] * unit, -c.ask - c.model[9] * unit, c.bid - c.model[1] * unit, c.bid - c.model[8] * unit};
      std::copy(fitted, fitted + 9, row.cells + 5);
    }
    rows.push_back(row);
  }
  if (const ImGuiTableSortSpecs *sort = ImGui::TableGetSortSpecs(); sort && sort->SpecsCount > 0) {
    int column = sort->Specs[0].ColumnIndex;
    bool down = sort->Specs[0].SortDirection == ImGuiSortDirection_Descending;
    // An empty cell sorts last either way.
    std::stable_sort(rows.begin(), rows.end(), [&](const Row &a, const Row &b) {
      double x = a.cells[column], y = b.cells[column];
      return std::isnan(y) ? !std::isnan(x) : !std::isnan(x) && (down ? x > y : x < y);
    });
  }
  for (const Row &row : rows) {
    const Contract &c = *row.contract;
    const double *cell = row.cells;
    contract_cells(c, index_of(c));
    ImGui::TableNextColumn(), ImGui::Text("%.2f", c.bid);
    ImGui::TableNextColumn(), ImGui::Text("%.2f", c.ask);
    if (!c.fitted) continue;
    ImGui::TableNextColumn(), ImGui::TextUnformatted(cell[5] > 0 ? text("%.3f", cell[5]).c_str() : "none");
    ImGui::TableNextColumn(), ImGui::Text("%.3f", cell[6]);
    static const char *sides[4] = {"neither", "bid", "ask", "both"};
    ImGui::TableNextColumn(), ImGui::TextUnformatted(sides[(int)cell[7]]);
    ImGui::TableNextColumn(), ImGui::Text("%.3f", cell[8]);
    ImGui::TableNextColumn();
    if (!std::isnan(cell[9])) ImGui::Text("%.0f%%", cell[9]);
    for (int n = 10; n < 14; n++) result_cell(cell[n]);
  }
  ImGui::EndTable();
}

// ---- the Network tab: the parameters and Adam's moments as coloured cells ----

// One series colour below zero, another above, dark at zero; `share` is the value over the grid's scale.
static ImU32 cell_colour(double share) {
  float t = (float)std::min(1.0, fabs(share));
  ImColor to(series_colours[share < 0 ? 1 : 2]);
  const float dark = 22 / 255.0f;
  return ImColor(dark + (to.Value.x - dark) * t, dark + (to.Value.y - dark) * t, dark + (to.Value.z - dark) * t);
}

// One block of cells: rows by columns, the value of (row, column) at values[first + row * row_step + column * column_step].
struct Block {
  const char *name;
  int rows, columns, first, row_step, column_step;
};

// A grid of blocks side by side, on one scale, with the scale under it: the size 98 in 100 of its values are
// within, so that one large number does not darken the rest; the few beyond it show at full colour.
// `raw`, when given, is the number behind each cell where the cell shows another reading of it.
static void grid(const char *title, const std::vector<double> &values, const std::vector<Block> &blocks, ImVec2 size, bool square, const std::vector<double> *raw = nullptr) {
  ImVec2 origin = ImGui::GetCursorScreenPos();
  ImDrawList *draw = ImGui::GetWindowDrawList();
  ImGui::InvisibleButton(title, size);
  draw->AddRect(origin, ImVec2(origin.x + size.x, origin.y + size.y), frame_colour);
  draw->AddText(ImVec2(origin.x + 6, origin.y + 3), text_colour, title);
  if (values.empty()) return;
  std::vector<double> sizes;
  for (double value : values) sizes.push_back(fabs(value));
  std::sort(sizes.begin(), sizes.end());
  double scale = sizes[(sizes.size() - 1) * 98 / 100];
  if (scale == 0) scale = sizes.back();
  if (scale == 0) return;
  int rows = 0, columns = 0;
  for (const Block &block : blocks) rows = std::max(rows, block.rows), columns += block.columns;
  const float gap = 6, top = 36, bottom = 22;
  float cell_w = (size.x - 12 - gap * (blocks.size() - 1)) / columns, cell_h = (size.y - top - bottom) / rows;
  if (square) cell_w = cell_h = std::min(cell_w, cell_h);
  float x = origin.x + 6;
  ImVec2 mouse = ImGui::GetMousePos();
  for (const Block &block : blocks) {
    if (ImGui::CalcTextSize(block.name).x <= block.columns * cell_w + gap) draw->AddText(ImVec2(x, origin.y + 19), text_colour, block.name);
    for (int row = 0; row < block.rows; row++)
      for (int column = 0; column < block.columns; column++) {
        size_t at = (size_t)(block.first + row * block.row_step + column * block.column_step);
        if (at >= values.size()) continue;
        ImVec2 a(x + column * cell_w, origin.y + top + row * cell_h), b(a.x + cell_w, a.y + cell_h);
        draw->AddRectFilled(a, ImVec2(b.x - (cell_w > 3 ? 1 : 0), b.y - (cell_h > 3 ? 1 : 0)), cell_colour(values[at] / scale));
        if (mouse.x >= a.x && mouse.x < b.x && mouse.y >= a.y && mouse.y < b.y) {
          if (raw && at < raw->size()) ImGui::SetTooltip("%s, row %d, column %d: %.4g (logit %.4g)", block.name, row, column, values[at], (*raw)[at]);
          else ImGui::SetTooltip("%s, row %d, column %d: %.4g", block.name, row, column, values[at]);
        }
      }
    x += block.columns * cell_w + gap;
  }
  // The scale: the colours from minus it to plus it.
  float y = origin.y + size.y - bottom + 5;
  for (int step = 0; step < 40; step++)
    draw->AddRectFilled(ImVec2(origin.x + 70 + step * 4, y), ImVec2(origin.x + 74 + step * 4, y + 12), cell_colour(step / 19.5 - 1));
  draw->AddText(ImVec2(origin.x + 6, y - 2), text_colour, text("%.2g", -scale).c_str());
  draw->AddText(ImVec2(origin.x + 236, y - 2), text_colour, text("%+.2g", scale).c_str());
}

static void network_tab() {
  explain("For whoever works on the model; not needed to read its prices. What the fit holds at its last report, a cell a number; point at a cell for its number.",
          "Its value, Adam's mean of its gradient (first moment), the root of Adam's mean of the gradient's square (second moment), and their ratio, which times the "
          "learning rate is the step Adam takes. Each grid has its own scale, under it: 98 in 100 of its numbers are within it. The hedger's rows are the units of a "
          "hidden layer: their weights from the seven inputs, their offsets (b), the second layer's weights from the first, its offsets, and each unit's weight in the "
          "position with the position's offset. The law's values are its logits read as probabilities: a period's kernels sum to one; the moments and the step are "
          "the logits'.");
  if (state.net[0][0].empty()) {
    ImGui::TextUnformatted("The network is shown once the fit has reported.");
    return;
  }
  // The hedger: 7 inputs -> 16 -> 16 -> 1. A row is a unit of a hidden layer; dh-fit's order (W1, b1, W2, b2, W3, b3).
  const int W2 = HIDDEN * INPUTS + HIDDEN, W3 = W2 + HIDDEN * HIDDEN + HIDDEN;
  const std::vector<Block> hedger = {{"in", HIDDEN, INPUTS, 0, INPUTS, 1}, {"b", HIDDEN, 1, HIDDEN * INPUTS, 1, 0}, {"hidden", HIDDEN, HIDDEN, W2, HIDDEN, 1},
                                     {"b", HIDDEN, 1, W2 + HIDDEN * HIDDEN, 1, 0}, {"o", HIDDEN, 1, W3, 1, 0}, {"b", 1, 1, W3 + HIDDEN, 0, 0}};
  const std::vector<Block> law = {{"a row a period, a column a kernel", (int)state.expiries.size(), KERNELS, 0, KERNELS, 1}};
  ImVec2 available = ImGui::GetContentRegionAvail();
  float width = (available.x - 24) / 4, law_height = 62 + 14.0f * state.expiries.size();
  float hedger_height = std::max(160.0f, std::min(available.y - law_height - 8, (width - 42) / (float)(INPUTS + HIDDEN + 4) * (float)HIDDEN + 58));
  const char *groups[2] = {"hedger", "law's weights"};
  // The law's values are shown as what they mean: each period's logits as its kernels' probabilities.
  std::vector<double> probability(state.net[1][0].size());
  for (size_t row = 0; row + KERNELS <= probability.size(); row += KERNELS) {
    double largest = *std::max_element(state.net[1][0].begin() + row, state.net[1][0].begin() + row + KERNELS), sum = 0;
    for (int k = 0; k < KERNELS; k++) sum += probability[row + k] = exp(state.net[1][0][row + k] - largest);
    for (int k = 0; k < KERNELS; k++) probability[row + k] /= sum;
  }
  const std::vector<Block> *blocks[2] = {&hedger, &law};
  float heights[2] = {hedger_height, law_height};
  for (int group = 0; group < 2; group++) {
    const std::vector<double> &value = state.net[group][0], &first = state.net[group][1], &second = state.net[group][2];
    std::vector<double> root(second.size()), step(second.size());
    for (size_t i = 0; i < second.size() && i < first.size(); i++) root[i] = sqrt(second[i]), step[i] = first[i] / (root[i] + 1e-8);
    const std::vector<double> *shown[4] = {group == 1 ? &probability : &value, &first, &root, &step};
    const char *names[4] = {group == 1 ? "probability of each kernel" : "value", "first moment", "root of second moment", "step, over the learning rate"};
    for (int kind = 0; kind < 4; kind++) {
      if (kind) ImGui::SameLine(0, 8);
      grid(text("%s: %s", groups[group], names[kind]).c_str(), *shown[kind], *blocks[group], ImVec2(width, heights[group]), group == 0, group == 1 && kind == 0 ? &value : nullptr);
    }
  }
}

// ---- the Picks tab: what the model would trade on this chain, and what such trades did ----

// The backtest's table, written by the backtest and shipped with the image: a line of tab-separated
// cells is a row, a line starting with # is text.
static const char *backtest_table = "/home/daug/dev/dolly/work/dh-ui/demos/deep-hedger/backtest.tsv";

// A pick: a contract and the side to trade at the market's price.
struct Pick {
  const Contract *contract;
  bool sell, near;
  double price, value, deviation;
  double gain() const { return sell ? price - value : value - price; }
  int key() const { return 2 * index_of(*contract) + sell; }
};
static std::vector<Pick> find_picks() {
  std::vector<Pick> picks;
  // Each expiry's deviation to its expiry under the law: its periods' daily deviations over their days.
  std::vector<double> to_expiry;
  double variance = 0;
  for (size_t e = 0; e < state.expiries.size(); e++) {
    int days = state.expiries[e].business_days - (e ? state.expiries[e - 1].business_days : 0);
    variance += days * state.expiries[e].days[1] * state.expiries[e].days[1];
    to_expiry.push_back(sqrt(variance));
  }
  for (const Contract &c : state.contracts) {
    const Expiry &expiry = state.expiries[c.expiry];
    if (!c.fitted || c.call * (c.strike - expiry.forward) < 0) continue;
    double unit = expiry.discount * expiry.forward, width = to_expiry[c.expiry];
    bool near = width > 0 && fabs(log(c.strike / expiry.forward)) <= 1.5 * width;
    if (c.bid > c.model[1] * unit) picks.push_back({&c, true, near, c.bid, c.model[1] * unit, c.model[4] * unit});
    if (c.ask < c.model[0] * unit) picks.push_back({&c, false, near, c.ask, c.model[0] * unit, c.model[5] * unit});
  }
  std::sort(picks.begin(), picks.end(), [&](const Pick &a, const Pick &b) { return a.gain() / a.deviation > b.gain() / b.deviation; });
  return picks;
}
// The picks of the last ten reports, so that a pick shows how long it has been one.
static std::vector<std::vector<int>> picks_before;
static void remember_picks() {
  std::vector<int> keys;
  for (const Pick &pick : find_picks()) keys.push_back(pick.key());
  picks_before.push_back(keys);
  if (picks_before.size() > 10) picks_before.erase(picks_before.begin());
}

static void picks_tab() {
  explain("Where the model disagrees with the market: not an edge, and not advice. Each row is an out-of-the-money contract whose market bid is over the model's break-even "
          "to sell, or whose ask is under its break-even to buy: these are the contracts the fit misses. On AAPL's history, trading them lost (the table below). "
          "A gain is one report's: it moves by about its noise from one report to the next, so two looks can differ by two or three times that.",
          "The market may be dear there or the model wrong, and the screen cannot tell which; the history says the model. Average gain: the hedged trade's, in dollars a "
          "share, over the paths of this report (a listed contract is 100 shares; a commission of 65 cents a contract would take 0.0065 off). In bp of stock: the same "
          "gain over the forward, the unit the history counts in. Risk: one standard deviation of that result. Noise: one standard error of the average gain from the "
          "paths drawn for this report, and nothing else: it does not count that the model may be wrong. Two looks a few reports apart can differ by two or three "
          "times the noise (measured on AAPL: a gain's deviation over ten reports is 0.9 of its noise; a second fit, from other random paths, had seven of the "
          "first one's eight rows, their ten-report means within a third of a noise). A row within twice its noise is faint. Seen (this fit): of the last ten reports of this one fit, how many had the row; it is not a second "
          "opinion. Near the money: the strike is within 1.5 standard deviations of the stock's move to expiry. Click a row to select the contract.");
  std::vector<Pick> picks = find_picks();
  // The table is as high as its picks, to two fifths of the tab.
  float height = std::min(ImGui::GetContentRegionAvail().y * 0.4f, (picks.size() + 1) * ImGui::GetTextLineHeightWithSpacing() + 6);
  if (state.contracts.empty() || !state.contracts[0].fitted) ImGui::TextUnformatted("The picks are shown once the fit has reported.");
  else if (picks.empty()) ImGui::TextUnformatted("None: every out-of-the-money quote is on the market's side of the model's break-evens.");
  else if (ImGui::BeginTable("picks", 13, ImGuiTableFlags_Borders | ImGuiTableFlags_RowBg | ImGuiTableFlags_ScrollY, ImVec2(0, height))) {
    ImGui::TableSetupScrollFreeze(0, 1);
    for (const char *column : {"expiry", "type", "strike", "trade", "at", "break-even", "average gain", "in bp of stock", "risk", "noise", "gain / noise", "seen (this fit)",
                               "near the money"})
      ImGui::TableSetupColumn(column);
    ImGui::TableHeadersRow();
    for (const Pick &pick : picks) {
      // A gain within twice its noise comes and goes with the reports: its row is faint.
      double noise = noise_of(pick.deviation);
      bool weak = pick.gain() < 2 * noise;
      ImGui::PushStyleColor(ImGuiCol_Text, weak ? faint_colour : ImGui::GetColorU32(ImGuiCol_Text));
      int reports = 0;
      for (const std::vector<int> &before : picks_before) reports += std::find(before.begin(), before.end(), pick.key()) != before.end();
      contract_cells(*pick.contract, (int)(&pick - picks.data()));
      // No colour of a side or of a gain here: a row is a miss of the fit, not an offer.
      ImGui::TableNextColumn(), ImGui::TextUnformatted(pick.sell ? "sell at bid" : "buy at ask");
      ImGui::TableNextColumn(), ImGui::Text("%.2f", pick.price);
      ImGui::TableNextColumn(), ImGui::Text("%.3f", pick.value);
      ImGui::TableNextColumn(), ImGui::Text("%+.3f", pick.gain());
      ImGui::TableNextColumn(), ImGui::Text("%+.2f", 1e4 * pick.gain() / state.expiries[pick.contract->expiry].forward);
      ImGui::TableNextColumn(), ImGui::Text("%.3f", pick.deviation);
      ImGui::TableNextColumn(), ImGui::Text("%.3f", noise);
      ImGui::TableNextColumn(), ImGui::Text("%.1f", pick.gain() / noise);
      ImGui::TableNextColumn(), ImGui::Text("%d of %d", reports, (int)picks_before.size());
      ImGui::TableNextColumn(), ImGui::TextUnformatted(pick.near ? "yes" : "no");
      ImGui::PopStyleColor();
    }
    ImGui::EndTable();
  }
  static const std::string table = read_file(backtest_table);
  std::vector<std::string> lines;
  for (size_t at = 0, end; at < table.size(); at = end + 1) {
    end = table.find('\n', at);
    if (end == std::string::npos) end = table.size();
    if (end > at) lines.push_back(table.substr(at, end - at));
  }
  bool open = false;
  for (const std::string &line : lines) {
    if (line[0] == '#') {
      if (open) ImGui::EndTable(), open = false;
      ImGui::TextWrapped("%s", line.c_str() + 2);
      continue;
    }
    std::vector<std::string> cells;
    for (size_t at = 0, end; at <= line.size(); at = end + 1) {
      end = line.find('\t', at);
      if (end == std::string::npos) end = line.size();
      cells.push_back(line.substr(at, end - at));
    }
    if (!open) {
      if (!ImGui::BeginTable("backtest", (int)cells.size(), ImGuiTableFlags_Borders | ImGuiTableFlags_RowBg)) return;
      open = true;
      ImGui::TableSetupColumn(cells[0].c_str(), ImGuiTableColumnFlags_WidthStretch, 3);
      for (size_t n = 1; n < cells.size(); n++) ImGui::TableSetupColumn(cells[n].c_str(), ImGuiTableColumnFlags_WidthStretch, 1);
      ImGui::TableHeadersRow();
      continue;
    }
    ImGui::TableNextRow();
    for (const std::string &cell : cells) ImGui::TableNextColumn(), ImGui::TextWrapped("%s", cell.c_str());
  }
  if (open) ImGui::EndTable();
}

static void fit_tab() {
  explain("How well the model fits. Inside: the share of its bids and asks between the market's; out by: how far the others miss, in market spreads. Out of the money "
          "(OTM) the model's spread is set at each report to match the market's in size, so the match is arranged, not found, and about half inside is the most "
          "there can be. In the money (ITM) the market's spread is far wider than the model's. The hedge is no better than Black-Scholes' on history (Picks).",
          "Columns: forward, what the quotes imply by put-call parity; model's, the forward the model's own prices imply by the same parity, with its distance from "
          "the quotes': the model's stock is held to the quotes' forward, so the two agree to a cent (no interest rate or dividend is modelled: the forward "
          "is the quotes' own); discount, what the quotes imply from today to expiry; break-evens in, the share inside for the "
          "quotes less their charge, an easier test; spreads, means in dollars, the market's then the model's; hedge cost, what the hedge's stock trades cost; risk "
          "left, what the hedge leaves as a share of the unhedged risk. Days are business days. A model quote is a break-even less or plus a charge for the risk the "
          "hedge leaves; the charge is not fitted to prices but set from the market's own spreads, one number an expiry, so that half the expiry's out-of-the-money "
          "contracts have a wider model spread than market spread (Internals has how). Where the model's spread is as wide as the market's or wider, its bid and ask "
          "cannot both be inside. The loss is how far the model's bids and asks lie outside the market's, in spreads, squared, on average: it is what the fit lowers; "
          "it has no good value of its own, and it rises and falls from report to report with the paths drawn. Far and near: beyond and within 1.5 standard "
          "deviations of the stock's move to expiry.");
  if (ImGui::BeginTable("fit", 14, ImGuiTableFlags_Borders | ImGuiTableFlags_RowBg)) {
    for (const char *column : {"expiry", "days", "forward", "model's##forward", "discount", "inside", "out by", "break-evens in", "spread, OTM", "model's##OTM",
                               "spread, ITM", "model's##ITM", "hedge cost", "risk left"})
      ImGui::TableSetupColumn(column, ImGuiTableColumnFlags_WidthStretch, strstr(column, "##forward") ? 1.7f : strchr(column, ' ') ? 1.3f : 0.9f);
    ImGui::TableHeadersRow();
    for (int e = 0; e <= (int)state.expiries.size(); e++) {
      bool all = e == (int)state.expiries.size();
      int fitted = 0, counts[2] = {};
      double market[2] = {}, model[2] = {}, cost = 0, deviation = 0, unhedged = 0;  // spreads: out of the money, in it
      for (const Contract &c : state.contracts) {
        if (!all && c.expiry != e) continue;
        const Expiry &expiry = state.expiries[c.expiry];
        double unit = expiry.discount * expiry.forward;
        if (!c.fitted) continue;
        fitted++;
        int in_the_money = (c.strike >= expiry.forward) != (c.call > 0);
        double quotes[2] = {model_bid(c, best_closure()) * unit, model_ask(c, best_closure()) * unit};
        counts[in_the_money]++, market[in_the_money] += c.ask - c.bid, model[in_the_money] += quotes[1] - quotes[0];
        cost += (c.model[2] + c.model[3]) * unit, deviation += (c.model[4] + c.model[5]) * unit, unhedged += 2 * c.model[7] * unit;
      }
      ImGui::TableNextRow();
      if (all) {
        ImGui::TableNextColumn(), ImGui::TextUnformatted("all");
        for (int i = 0; i < 4; i++) ImGui::TableNextColumn();
      } else {
        const Expiry &expiry = state.expiries[e];
        ImGui::TableNextColumn(), ImGui::TextUnformatted(date(expiry).c_str());
        ImGui::TableNextColumn(), ImGui::Text("%d", expiry.business_days);
        ImGui::TableNextColumn(), ImGui::Text("%.2f", expiry.forward);
        ImGui::TableNextColumn();
        // Less than half a cent apart is no distance: not "-0.00".
        if (double forward = model_forward(e); forward > 0)
          ImGui::Text("%.2f (%+.2f)", forward, fabs(forward - expiry.forward) < 0.005 ? 0.0 : forward - expiry.forward);
        ImGui::TableNextColumn(), ImGui::Text("%.4f", expiry.discount);
      }
      if (!fitted) continue;
      Against against(all ? -1 : e);
      ImGui::TableNextColumn(), ImGui::Text("%.0f%%", 100 * against.inside);
      ImGui::TableNextColumn(), ImGui::Text("%.2f", against.outside);
      ImGui::TableNextColumn(), ImGui::Text("%.0f%%", 100 * break_evens_inside(state, all ? -1 : e, 0));
      for (int in_the_money : {0, 1}) {
        ImGui::TableNextColumn();
        if (counts[in_the_money]) ImGui::Text("%.3f", market[in_the_money] / counts[in_the_money]);
        ImGui::TableNextColumn();
        if (counts[in_the_money]) ImGui::Text("%.3f", model[in_the_money] / counts[in_the_money]);
      }
      ImGui::TableNextColumn(), ImGui::Text("%.3f", cost / fitted);
      ImGui::TableNextColumn();
      if (unhedged > 0) ImGui::Text("%.0f%%", 100 * deviation / unhedged);
    }
    ImGui::EndTable();
  }
  // Where the model is off, and which way.
  Region where[4];
  regions(where);
  ImGui::TextColored(ImColor(text_colour), "The model's middle less the market's, out of the money, in market spreads (above zero: the model is dear):");
  static const char *names[4] = {"far puts", "near puts", "near calls", "far calls"};
  for (int n = 0; n < 4; n++)
    if (where[n].count) ImGui::SameLine(), ImGui::Text("  %s (%d) %+.2f", names[n], where[n].count, where[n].offset);
  if (state.losses.size() > 1) {
    ImVec2 available = ImGui::GetContentRegionAvail();
    double low = 1e30, high = -1e30;
    for (float loss : state.losses) low = std::min(low, log10(loss + 1e-12)), high = std::max(high, log10(loss + 1e-12));
    ImVec2 size((available.x - 8) / 2, std::max(160.0f, available.y - 8));
    double last = 20.0 * (state.losses.size() - 1);
    Plot plot("the loss, on a logarithmic scale", size, 0, last, low - 0.1, high + 0.1, {"iteration", whole}, {"loss", number_of_log10});
    std::vector<ImVec2> line;
    for (size_t i = 0; i < state.losses.size(); i++) line.push_back(plot.at(20.0 * i, log10(state.losses[i] + 1e-12)));
    plot.draw->AddPolyline(line.data(), (int)line.size(), line_colour, 2.0f);
    ImGui::SameLine(0, 8);
    Plot share("share inside the market's bid and ask: the model's bids and asks; faint, its break-evens", size, 0, last, 0, 1, {"iteration", whole}, {"inside", percent});
    for (const std::vector<float> *series : {&state.break_evens, &state.inside}) {
      line.clear();
      for (size_t i = 0; i < series->size(); i++) line.push_back(share.at(20.0 * i, (*series)[i]));
      share.draw->AddPolyline(line.data(), (int)line.size(), series == &state.inside ? line_colour : faint_colour, 2.0f);
    }
  }
}

// How the fit stands, in a line: where it is, how its quotes sit against the market's,
// and whether the loss still falls (its last five reports against the five before).
static void verdict(bool running, bool paused) {
  if (!state.iteration) {
    if (running) ImGui::TextUnformatted("Fitting: the first prices come with the first report, after 20 iterations.");
    return;
  }
  size_t reports = state.losses.size();
  const char *trend = running && !paused ? " Just started: these are not fitted prices yet." : "";
  if (reports >= 10 && running && !paused) {
    double recent = 0, before = 0;
    for (size_t i = 0; i < 5; i++) recent += state.losses[reports - 1 - i], before += state.losses[reports - 6 - i];
    trend = recent < 0.9 * before ? " Still improving." : recent > 1.1 * before ? " The loss rose lately, as it does between falls: wait." :
            " No longer improving: Pause holds the numbers still.";
  }
  Against against(-1);
  ImGui::TextWrapped("%s: iteration %d, %.1f a second; inside the market's bid and ask: %.0f%% of the model's bids and asks (the others out by %.2f of a spread), %.0f%% of its break-evens.%s",
              paused ? state.held ? "Paused" : "Pausing at the next report" : running ? "Fitting" : "Ended", state.iteration, state.iteration / std::max(state.seconds, 1e-9), 100 * against.inside, against.outside, 100 * break_evens_inside(state, -1, 0), trend);
}

// The market's spreads against the model's under each closure, and the days each pays for.
static void spreads_tab() {
  explain("For whoever works on the model; not needed to read its prices. How the model's charge for risk is set, from the market's spreads. Left of each pair: every contract's market spread (circles; in the money faint) and the model's under three closures "
          "(lines). Right: the days of the hedged risk each market spread pays for. The scales are logarithmic. Click a contract to select it.",
          "What do the market's spreads pay for? The model's spread is its two break-evens' distance plus, on each side, a charge for the risk the hedge leaves. A "
          "closure is a rule for that charge: a chain of "
          "dealers who each hold the risk a day (the charge is a share of one day's risk), holding it to expiry (a share of the whole risk to expiry), or getting "
          "out after some days (the risk of that many days). Each closure has a floor, a part of the spread every contract pays whatever its risk, as a tick is, and "
          "one number an expiry, in the title of its plot; both are found from the market's spreads at each report. Off by a factor: how far the closure's spreads "
          "then lie from the market's, typically; the nearest closure's charge is the one the model's quotes carry on every tab. Days paid for: the days of the "
          "hedged risk a market spread pays for, the unit in which a spread in the money and one at the money compare; at the top edge, more than the days to expiry.");
  choose_expiry();
  ImGui::TextColored(ImColor(market_colour), "o market spread");
  for (int n = 0; n < 3; n++) {
    ImGui::SameLine();
    ImGui::TextColored(ImColor(series_colours[n]), "  %s: floor %.1f cents, off by a factor of %.2f%s", closure_names[n], 200 * state.closure_floor[n] * state.spot,
                       exp(state.closure_miss[n]), n == best_closure() ? " (the nearest)" : "");
  }
  double x0, x1;
  strike_range(x0, x1);
  const int columns = one_expiry >= 0 ? 2 : 4;
  int rows = one_expiry >= 0 ? 1 : ((int)state.expiries.size() * 2 + columns - 1) / columns;
  ImVec2 available = ImGui::GetContentRegionAvail();
  ImVec2 size((available.x - 8 * (columns - 1)) / columns, std::max(120.0f, (available.y - 8 * rows) / rows));
  for (int e = 0, cell = 0; e < (int)state.expiries.size(); e++)
    for (int row = 0; row < 2; row++) {
      if (one_expiry >= 0 && e != one_expiry) continue;
      const Expiry &expiry = state.expiries[e];
      double unit = expiry.discount * expiry.forward;
      std::string title = date(expiry) + (row ? ": days paid for" : ": spread");
      // The expiry's number under the nearest closure.
      if (row == 0 && (size_t)e < state.closure_numbers[best_closure()].size())
        title += text(best_closure() == CHAIN ? " (charge: %.2g of a day's risk)" : best_closure() == WHOLE ? " (charge: %.2g of the risk to expiry)" : " (out after %.2g days)",
                      state.closure_numbers[best_closure()][e]);
      Plot plot(title.c_str(), size, x0, x1, row ? -4 : -2, row ? 2 : 1, {"strike", strike_of_log, expiry.forward},
                row ? Axis{"days", number_of_log10} : Axis{"spread", dollars_of_log10}, false);
      plot.draw->AddLine(plot.at(0, plot.y0), plot.at(0, plot.y1), frame_colour);
      std::vector<ImVec2> lines[3];
      for (const Contract &c : state.contracts) {
        if (c.expiry != e) continue;
        double x = log(c.strike / expiry.forward);
        bool in_the_money = (c.strike < expiry.forward) == (c.call > 0);
        ImU32 colour = in_the_money ? frame_colour : market_colour;
        ImVec2 point = plot.at(x, row == 0 ? log10(c.ask - c.bid) : c.model[10] < 0 ? 2 : log10(std::max(c.model[10], 1e-9)));
        if (row == 0 || c.fitted) {
          plot.draw->AddCircle(point, 3, colour);
          if (is_selected(index_of(c))) plot.draw->AddCircle(point, 7, line_colour, 0, 2);
        }
        if (row == 0 && c.fitted && !in_the_money)
          for (int n = 0; n < 3; n++) lines[n].push_back(plot.at(x, log10(std::max((model_ask(c, n) - model_bid(c, n)) * unit, 1e-9))));
      }
      for (int n = 0; n < 3; n++) {
        std::sort(lines[n].begin(), lines[n].end(), [](const ImVec2 &a, const ImVec2 &b) { return a.x < b.x; });
        if (lines[n].size() > 1) plot.draw->AddPolyline(lines[n].data(), (int)lines[n].size(), series_colours[n], n == best_closure() ? 2.5f : 1.0f);
      }
      point_at(plot, nearest_contract(plot, e, 0));
      if (cell++ % columns != columns - 1) ImGui::SameLine(0, 8);
    }
}

int main(int, char **) {
  mkdir("/tmp/dh", 0755);
  write_selected();
  unlink(hold_text);
  if (SDL_Init(SDL_INIT_VIDEO) != 0) return fprintf(stderr, "dh-gui: %s\n", SDL_GetError()), 1;
  SDL_Window *window = SDL_CreateWindow("deep hedger", SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED, 1600, 900, SDL_WINDOW_RESIZABLE);
  SDL_Renderer *renderer = window ? SDL_CreateRenderer(window, -1, 0) : nullptr;
  if (!renderer) return fprintf(stderr, "dh-gui: %s\n", SDL_GetError()), 1;
  ImGui::CreateContext();
  ImGui::GetIO().IniFilename = nullptr;
  ImGui::StyleColorsDark();
  ImGui_ImplSDL2_InitForSDLRenderer(window, renderer);
  ImGui_ImplSDLRenderer2_Init(renderer);

  char symbol[16] = "AAPL", token[128] = "";
  float cost_bp = 0.25f, fitted_cost_bp = 0;
  int paths = 1024, seed = 1;
  bool paused = false;
  pid_t download = -1, past = -1, fit = -1;
  // curl for a URL of the service into a file, with the token when one is typed.
  auto request = [&](const std::string &url, const char *into) {
    std::vector<std::string> command = {"curl", "-s", "-m", "60", "-o", into};
    if (token[0]) command.push_back("-H"), command.push_back(std::string("Authorization: Bearer ") + token);
    command.push_back(url);
    return command;
  };
  FILE *output = nullptr;
  std::string pending;
  State staged;
  for (bool done = false; !done;) {
    for (SDL_Event event; SDL_PollEvent(&event);) {
      ImGui_ImplSDL2_ProcessEvent(&event);
      if (event.type == SDL_QUIT) done = true;
    }
    int status;
    if (ended(download, status)) {
      // The fit of the chain before goes on until another chain is there.
      if (load_chain(symbol, token[0] != 0)) {
        stop(fit), paused = false, staged = state, selected.clear(), write_selected(), picks_before.clear();
        // And the stock's own last fifteen years of days, for the Stock tab.
        time_t now = time(nullptr), since = now - 15 * 365 * 86400L;
        char from[16], to[16];
        strftime(from, sizeof from, "%Y-%m-%d", gmtime(&since)), strftime(to, sizeof to, "%Y-%m-%d", gmtime(&now));
        unlink(history_json), history = History();
        past = start(request(std::string("https://api.marketdata.app/v1/stocks/candles/D/") + symbol + "/?from=" + from + "&to=" + to, history_json), "/tmp/dh/curl.out");
      } else {
        if (status != 0) state.status += " (curl ended with " + std::to_string(WEXITSTATUS(status)) + ")";
        // The field names what is shown again.
        if (!state.symbol.empty()) snprintf(symbol, sizeof symbol, "%s", state.symbol.c_str());
      }
    }
    if (ended(past, status)) {
      load_history(state.symbol.c_str());
      if (!history.estimated) state.status = "The stock's own past days did not load, and the model takes how volatility clusters from them: no fit without. Load quotes again.";
      else state.status = text("Fit gives the model's prices. How volatility clusters is read off %s's %d days since %s.", history.symbol.c_str(), (int)history.closes.size() - 1, history_since().c_str());
    }
    int reported = state.iteration;
    if (output) read_fit(output, pending, staged);
    if (state.iteration != reported) remember_picks();
    if (ended(fit, status)) {
      paused = false;
      if (status != 0 && state.status.find("gpu") == std::string::npos) state.status = "dh-fit ended: " + state.status, state.failed = true;
    }

    ImGui_ImplSDLRenderer2_NewFrame();
    ImGui_ImplSDL2_NewFrame();
    ImGui::NewFrame();
    ImGui::SetNextWindowPos(ImVec2(0, 0));
    ImGui::SetNextWindowSize(ImGui::GetIO().DisplaySize);
    ImGui::Begin("deep hedger", nullptr, ImGuiWindowFlags_NoDecoration | ImGuiWindowFlags_NoMove | ImGuiWindowFlags_NoSavedSettings);
    ImGui::SetNextItemWidth(70);
    bool load = ImGui::InputText("symbol", symbol, sizeof symbol, ImGuiInputTextFlags_CharsUppercase | ImGuiInputTextFlags_EnterReturnsTrue);
    ImGui::SameLine(), ImGui::SetNextItemWidth(150), ImGui::InputTextWithHint("marketdata.app token", "none needed for AAPL", token, sizeof token, ImGuiInputTextFlags_Password);
    ImGui::SetItemTooltip("Without a token the service gives AAPL alone, as of its last session's close.\nA token is sent to api.marketdata.app only and kept nowhere.");
    ImGui::SameLine();
    load |= ImGui::Button("Load quotes");
    if (load && download <= 0) {
      // The contracts of the next 100 days around the money, in one request.
      time_t now = time(nullptr), until = now + 100 * 86400;
      char from[16], to[16];
      strftime(from, sizeof from, "%Y-%m-%d", gmtime(&now)), strftime(to, sizeof to, "%Y-%m-%d", gmtime(&until));
      unlink(chain_json);
      download = start(request(std::string("https://api.marketdata.app/v1/options/chain/") + symbol + "/?expiration=all&from=" + from + "&to=" + to + "&strikeLimit=60",
                               chain_json), "/tmp/dh/curl.out");
      state.status = download > 0 ? std::string("Loading ") + symbol + "'s quotes..." : "curl did not start.", state.failed = download <= 0;
    }
    ImGui::SameLine(0, 24), ImGui::SetNextItemWidth(60), ImGui::InputFloat("stock cost, bp", &cost_bp, 0, 0, "%.2f");
    ImGui::SetItemTooltip("What a trade in the stock costs the hedger, in basis points of its value.\nIt is typed: the feed has no quote of the stock. Used from the next fit that starts.");
    ImGui::SameLine(), ImGui::SetNextItemWidth(70), ImGui::InputInt("paths", &paths, 0);
    ImGui::SetItemTooltip("How many paths of the stock the model draws at each iteration. Used from the next fit that starts.");
    ImGui::SameLine();
    // Fit starts a fit; Pause holds it at its next report, Resume lets it go on; Start over ends it for a new one.
    bool start_fit = false;
    ImGui::BeginDisabled(state.contracts.empty() || !history.estimated);
    if (ImGui::Button(fit <= 0 ? "Fit" : paused ? "Resume" : "Pause")) {
      if (fit <= 0) start_fit = true;
      else if ((paused = !paused)) fclose(fopen(hold_text, "w"));
      else unlink(hold_text), state.held = staged.held = false;
    }
    ImGui::EndDisabled();
    if (ImGui::IsItemHovered(ImGuiHoveredFlags_AllowWhenDisabled | ImGuiHoveredFlags_ForTooltip))
      ImGui::SetTooltip("%s", state.contracts.empty() ? "Load quotes first." : !history.estimated ? "The stock's own past days are not here yet." :
                        fit <= 0 ? "Fits the model to the loaded quotes, from the start. It has no last iteration: it runs until paused." :
                        paused ? "Goes on fitting from where it paused." :
                        "Holds the fit at its next report (20 iterations): the numbers on every tab then stay still,\nand a contract selected is still shown on the Hedge tab.");
    ImGui::SameLine();
    if (ImGui::Button("Quit")) done = true;  // the fit is stopped below, and the shell is in front again
    ImGui::SetItemTooltip("Ends the program and leaves Dolly's shell; the command dh-gui starts it again.");
    // Away from Pause: it throws the fit away.
    if (fit > 0) {
      ImGui::SameLine(0, 48);
      if (ImGui::Button("Start over")) stop(fit), start_fit = true;
      ImGui::SetItemTooltip("Throws this fit away and fits again from the start, with other random paths.");
    }
    if (start_fit) {
      paths = std::max(64, paths / 64 * 64);
      write_chain(cost_bp * 1e-4);
      for (Contract &c : state.contracts) c.fitted = false;
      state.losses.clear(), state.inside.clear(), state.break_evens.clear(), state.iteration = 0, state.status.clear(), state.failed = false, state.held = false;
      staged = state, pending.clear(), picks_before.clear();
      if (output) fclose(output);
      unlink(hold_text), paused = false;
      fit = start({"dh-fit", chain_text, std::to_string(paths), std::to_string(seed++)}, fit_output);
      output = fopen(fit_output, "r");
      fitted_cost_bp = cost_bp, fit_paths = paths;
    }
    if (fit > 0 && (cost_bp != fitted_cost_bp || paths != fit_paths))
      ImGui::SameLine(), ImGui::TextColored(ImColor(text_colour), "stock cost and paths as changed: from the next Start over");
    if (!state.about.empty()) ImGui::TextUnformatted(state.about.c_str());
    verdict(fit > 0, paused);
    if (!state.status.empty()) {
      ImGui::PushStyleColor(ImGuiCol_Text, state.failed ? error_colour : line_colour);
      ImGui::TextWrapped("%s", state.status.c_str());
      ImGui::PopStyleColor();
    }

    if (!state.contracts.empty()) {
      // The selection, the same on every tab.
      ImGui::TextColored(ImColor(text_colour), selected.empty() ? "No contract selected: click one on the Chain, Table or Picks tab; the Hedge tab shows up to three." : "Selected:");
      for (size_t n = 0; n < selected.size(); n++) {
        ImGui::SameLine();
        if (ImGui::SmallButton((name(state.contracts[(size_t)selected[n]]) + "  x").c_str())) {
          select(selected[n]);
          break;
        }
      }
      if (ImGui::BeginTabBar("views")) {
        if (ImGui::BeginTabItem("Chain")) chain_tab(), ImGui::EndTabItem();
        if (ImGui::BeginTabItem("Smile")) smile_tab(), ImGui::EndTabItem();
        if (ImGui::BeginTabItem("Table")) table_tab(), ImGui::EndTabItem();
        if (ImGui::BeginTabItem("Picks")) picks_tab(), ImGui::EndTabItem();
        if (ImGui::BeginTabItem("Hedge")) hedge_tab(), ImGui::EndTabItem();
        if (ImGui::BeginTabItem("Stock")) stock_tab(), ImGui::EndTabItem();
        if (ImGui::BeginTabItem("Fit")) fit_tab(), ImGui::EndTabItem();
        if (ImGui::BeginTabItem("Internals")) {
          // For whoever works on the model: how its charge is set, and what the fit holds.
          if (ImGui::BeginTabBar("internals")) {
            if (ImGui::BeginTabItem("Spreads")) spreads_tab(), ImGui::EndTabItem();
            if (ImGui::BeginTabItem("Network")) network_tab(), ImGui::EndTabItem();
            ImGui::EndTabBar();
          }
          ImGui::EndTabItem();
        }
        ImGui::EndTabBar();
      }
    }
    ImGui::End();
    ImGui::Render();
    SDL_SetRenderDrawColor(renderer, 18, 18, 18, 255);
    SDL_RenderClear(renderer);
    ImGui_ImplSDLRenderer2_RenderDrawData(ImGui::GetDrawData(), renderer);
    SDL_RenderPresent(renderer);
    SDL_Delay(30);
  }
  stop(fit), stop(download), stop(past);
  ImGui_ImplSDLRenderer2_Shutdown();
  ImGui_ImplSDL2_Shutdown();
  ImGui::DestroyContext();
  SDL_Quit();
  return 0;
}
