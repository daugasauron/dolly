// ---- what is drawn ----
//
// One vocabulary on every tab:
//   market bid, market ask   the chain's quotes
//   model bid, model ask     a break-even less or plus the risk charge
//   break-even               the price at which a trade, hedged to expiry, gains nothing on average
//   inside                   a model quote between the market's bid and ask
//   risk                     one deviation of a hedged trade's result; "risk left" is its share of the unhedged
//   worst 1 in 20            the mean result of the worst twentieth of the paths
//   days paid for            the days of that risk a market spread pays for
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

// One meaning a colour. Grey is the market. Blue is the bid's side: the model's bid, a sale at the
// market's bid. Orange is the ask's side: the model's ask, a purchase at the market's ask. Green is
// a gain, red a failure. What is none of these (closures, periods, paths, signs) takes a series colour.
static const ImU32 market_colour = IM_COL32(205, 205, 205, 255), bid_colour = IM_COL32(64, 156, 255, 255), ask_colour = IM_COL32(255, 138, 48, 255),
                   gain_colour = IM_COL32(110, 200, 120, 255), error_colour = IM_COL32(240, 96, 96, 255),
                   series_colours[3] = {IM_COL32(178, 132, 255, 255), IM_COL32(70, 200, 190, 255), IM_COL32(230, 200, 80, 255)},
                   line_colour = IM_COL32(225, 225, 225, 255), faint_colour = IM_COL32(110, 110, 110, 255),
                   frame_colour = IM_COL32(90, 90, 90, 255), text_colour = IM_COL32(170, 170, 170, 255), grid_colour = IM_COL32(45, 45, 45, 255);

static std::string text(const char *format, ...) {
  char buffer[256];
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
static std::string number_of_log10(double value, double) { return text("%.2g", pow(10, value)); }
struct Axis {
  const char *name;
  std::string (*label)(double value, double unit);
  double unit = 1;
};

// The words every tab starts with: what it answers and how to read it.
static void explain(const char *words) {
  ImGui::PushStyleColor(ImGuiCol_Text, text_colour);
  ImGui::TextWrapped("%s", words);
  ImGui::PopStyleColor();
}

struct Plot {
  ImVec2 origin, size;
  double x0, x1, y0, y1;
  ImDrawList *draw;
  bool hovered, clicked;
  // Three faint lines across with their values, the ends of the x axis with theirs and its name
  // between them; under the pointer, in the name's place, the pointer's own values.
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
    draw->AddText(ImVec2(origin.x + 6, origin.y + size.y - 17), text_colour, low.c_str());
    draw->AddText(ImVec2(origin.x + size.x - 6 - ImGui::CalcTextSize(high.c_str()).x, origin.y + size.y - 17), text_colour, high.c_str());
    ImVec2 pointer = ImGui::GetIO().MousePos;
    const float margin = 14;
    if (hovered && readout) {
      double px = x0 + (pointer.x - origin.x - margin) / (size.x - 2 * margin) * (x1 - x0), py = y0 + (origin.y + size.y - 20 - pointer.y) / (size.y - 42) * (y1 - y0);
      if (px >= x0 && px <= x1 && py >= y0 && py <= y1) {
        middle = std::string(x.name) + " " + x.label(px, x.unit) + ", " + y.name + " " + y.label(py, y.unit);
        draw->AddLine(ImVec2(pointer.x, origin.y + 22), ImVec2(pointer.x, origin.y + size.y - 20), grid_colour);
        draw->AddLine(ImVec2(origin.x + 1, pointer.y), ImVec2(origin.x + size.x - 1, pointer.y), grid_colour);
      }
    }
    draw->AddText(ImVec2(origin.x + (size.x - ImGui::CalcTextSize(middle.c_str()).x) / 2, origin.y + size.y - 17), hovered && readout ? line_colour : text_colour, middle.c_str());
  }
  ImVec2 at(double x, double y) const {
    const float margin = 14;
    return ImVec2(origin.x + margin + (float)((std::min(std::max(x, x0), x1) - x0) / (x1 - x0)) * (size.x - 2 * margin),
                  origin.y + size.y - 20 - (float)((std::min(std::max(y, y0), y1) - y0) / (y1 - y0)) * (size.y - 42));
  }
};

enum { CHAIN, WHOLE, OUT };
static const char *closure_names[3] = {"a chain of dealers", "held to expiry", "out after some days"};
// What a closure's number for an expiry is.
static const char *closure_numbers[3] = {"charge per day's deviation", "charge per deviation", "days to get out"};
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
    ImGui::Text("model       bid %8.3f   ask %8.3f   volatility %s to %s", bid, ask, vol(bid).c_str(), vol(ask).c_str());
    ImGui::Text("break-even  buy %8.3f  sell %8.3f   hedged to expiry, on average", c.model[0] * unit, c.model[1] * unit);
    ImGui::Text("risk left %.0f%% of the unhedged risk; hedge cost %.3f", c.model[7] > 0 ? 50 * (c.model[4] + c.model[5]) / c.model[7] : 0.0, (c.model[2] + c.model[3]) * unit);
    if (c.model[10] < 0) ImGui::TextUnformatted("days paid for: more than to expiry");
    else ImGui::Text("days paid for: %.2g", c.model[10]);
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
  Plot plot(title.c_str(), size, x0, x1, low, top, {"strike", strike_of_log, expiry.forward}, volatility ? Axis{"volatility", percent} : Axis{"price", dollars}, false);
  plot.draw->AddLine(plot.at(0, low), plot.at(0, top), frame_colour);
  std::vector<ImVec2> bids, asks;
  for (const Contract &c : state.contracts) {
    if (c.expiry != expiry_index || c.call != call) continue;
    double strike = c.strike / expiry.forward, x = log(strike);
    auto shown = [&](double price_over_unit) { return volatility ? implied_volatility(price_over_unit, strike, call, years) : price_over_unit * unit; };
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
  explain("Is the model where the market is? Each plot is one expiry's calls or puts by strike: a grey bar runs from the market's bid to its ask, the lines are the model's bid "
          "and ask, the upright line is the forward. A faint bar: the bid is under the option's value at expiry and has no volatility. Point at a contract for its numbers; "
          "click it to select it.");
  ImGui::TextColored(ImColor(market_colour), "| market bid to ask");
  ImGui::SameLine(), ImGui::TextColored(ImColor(bid_colour), "  model bid");
  ImGui::SameLine(), ImGui::TextColored(ImColor(ask_colour), "  model ask");
  ImGui::SameLine(0, 32), ImGui::TextColored(ImColor(text_colour), "as");
  ImGui::SameLine(), ImGui::RadioButton("implied volatility", &volatility, 1);
  ImGui::SameLine(), ImGui::RadioButton("price", &volatility, 0);
  ImGui::SameLine(0, 32), choose_expiry();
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
    // to the highest ask; volatilities from half the median ask's to twice it.
    std::vector<double> values;
    for (const Contract &c : state.contracts)
      if (c.expiry == e) {
        double strike = c.strike / expiry.forward, unit = expiry.discount * expiry.forward;
        double value = volatility ? implied_volatility(c.ask / unit, strike, c.call, expiry.calendar_days / 365.0) : c.ask;
        if (!std::isnan(value)) values.push_back(value);
      }
    std::sort(values.begin(), values.end());
    double median = values.empty() ? 1 : values[values.size() / 2];
    double low = volatility ? 0.5 * median : 0, top = values.empty() ? 1 : volatility ? 2 * median : 1.05 * values.back();
    for (int call : {1, -1}) {
      quotes_plot(e, call, volatility, size, x0, x1, low, top);
      if (cell++ % columns != columns - 1) ImGui::SameLine(0, 8);
    }
  }
}

static void law_tab() {
  if (state.nodes.empty() || state.expiries[0].law.empty()) {
    explain("What the model takes the stock to do: shown once the fit has reported.");
    return;
  }
  // What the state does to the next day's scale after a shock of two units, down and up.
  auto after = [](double e) { return 100 * (exp(state.swing * (fabs(e) - 0.7978846) + state.lean * e) - 1); };
  explain(text("What the model takes the stock to do, as fitted to the chain. A day's return is a shock, drawn from the period's density (left), times the path's scale (right), "
               "which is the path's own volatility: its logarithm keeps %.2f of itself a day, a shock of two units down moves the next day's scale by %+.0f%%, two up by %+.0f%%. "
               "A period runs from one expiry to the next. The table is the last batch's days.", state.keep, after(-2), after(2)).c_str());
  ImGui::TextColored(ImColor(series_colours[0]), "periods, early dark to late light");
  ImGui::SameLine(), ImGui::TextColored(ImColor(text_colour), "  28 paths as they come");
  ImGui::SameLine(), ImGui::TextColored(ImColor(series_colours[1]), "  the 10 lowest");
  ImGui::SameLine(), ImGui::TextColored(ImColor(series_colours[2]), "  the 10 highest");
  ImVec2 available = ImGui::GetContentRegionAvail();
  ImVec2 size((available.x - 16) / 3, std::max(200.0f, available.y - 40 - 20 * (float)state.expiries.size()));
  double peak = 0;
  for (const Expiry &expiry : state.expiries)
    for (int k = 0; k < KERNELS; k++) peak = std::max(peak, expiry.law[k] * 2 / (state.nodes[k + 2] - state.nodes[k]));
  Plot density("density of a day's shock, a line a period", size, -0.08, 0.08, 0, peak * 1.05, {"shock", percent}, {"density", plain});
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
  float largest = 2;
  for (const std::vector<float> &scale : state.scales) largest = std::max(largest, *std::max_element(scale.begin(), scale.end()));
  Plot scales("the scale of the same paths' days", size, 0, days, 0, largest, {"business day", whole}, {"scale", plain});
  for (size_t index = 0; index < state.scales.size(); index++) {
    std::vector<ImVec2> line;
    for (size_t t = 0; t < state.scales[index].size(); t++) line.push_back(scales.at((double)t, state.scales[index][t]));
    scales.draw->AddPolyline(line.data(), (int)line.size(), path_colour(index), 1.0f);
  }
  if (ImGui::BeginTable("law", 8, ImGuiTableFlags_Borders | ImGuiTableFlags_RowBg)) {
    for (const char *column : {"period ends", "business day", "mean of a day, bp", "deviation of a day", "the same, a year", "skewness", "excess kurtosis",
                               "size with the day before's"})
      ImGui::TableSetupColumn(column);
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
    }
    ImGui::EndTable();
  }
}

// A trade at the market's price, hedged to expiry: its result on every path, as a histogram.
struct Outcome {
  std::vector<double> results;  // in dollars, sorted
  double mean = 0, worst = 0;   // the mean, and the mean of the worst twentieth
  explicit Outcome(std::vector<double> values) : results(std::move(values)) {
    std::sort(results.begin(), results.end());
    size_t tail = std::max<size_t>(1, results.size() / 20);
    for (double result : results) mean += result / results.size();
    for (size_t i = 0; i < tail; i++) worst += results[i] / tail;
  }
  std::vector<int> counts(double low, double high, int bins) const {
    std::vector<int> counts(bins);
    for (double result : results) counts[std::min(bins - 1, std::max(0, (int)((result - low) / (high - low) * bins)))]++;
    return counts;
  }
  void draw(const Plot &plot, int bins, ImU32 colour) const {
    std::vector<int> counts = this->counts(plot.x0, plot.x1, bins);
    for (int bin = 0; bin < bins; bin++) {
      double left = plot.x0 + (plot.x1 - plot.x0) * bin / bins, right = plot.x0 + (plot.x1 - plot.x0) * (bin + 1) / bins;
      ImVec2 low = plot.at(left, 0), high = plot.at(right, (double)counts[bin] / results.size());
      plot.draw->AddRectFilled(ImVec2(low.x, high.y), ImVec2(high.x, low.y), (colour & 0x00FFFFFF) | 0x90000000);
    }
    plot.draw->AddLine(plot.at(mean, 0), plot.at(mean, plot.y1), colour, 2);
  }
};

// The selected contracts, or three calls of the middle expiry. Above: the stock the hedger
// holds, short one, along the first paths of the Law tab. Below: what selling it at the market's
// bid, or buying it at the market's ask, and hedging to expiry came to on every path of the last batch.
static void hedge_tab() {
  explain("How the model hedges a contract, and what a hedged trade risks. Above: the stock held against one option sold, day by day, on twelve of the model's paths. "
          "Below: over all the paths, the result at expiry of a trade at the market's price, hedged that way; an upright line is a trade's average. "
          "It shows the selected contracts, three at most: click a contract on the Chain, Table, Picks or Spreads tab.");
  if (state.hedges.empty()) {
    ImGui::TextUnformatted("The hedges are shown once the fit has reported.");
    return;
  }
  // A column a contract: dh-fit's hedges come contract by contract.
  std::vector<int> shown;
  for (size_t at = 0; at < state.hedges.size(); at++)
    if (at == 0 || state.hedges[at][0] != state.hedges[at - 1][0]) shown.push_back((int)state.hedges[at][0]);
  ImGui::TextColored(ImColor(line_colour), "above: paths that end in the money");
  ImGui::SameLine(), ImGui::TextColored(ImColor(faint_colour), "  paths that end out of it");
  ImGui::SameLine(), ImGui::TextColored(ImColor(bid_colour), "    below: sell at bid");
  ImGui::SameLine(), ImGui::TextColored(ImColor(ask_colour), "  buy at ask");
  ImGui::SameLine(0, 32);
  if (selected.empty()) ImGui::TextColored(ImColor(text_colour), "none selected: three calls of the middle expiry");
  else if (std::vector<int>(selected.begin(), selected.end()) != shown && !(selected.size() == shown.size() && std::is_permutation(selected.begin(), selected.end(), shown.begin())))
    ImGui::TextColored(ImColor(text_colour), "the selection is shown from the fit's next report, while it runs");
  ImVec2 available = ImGui::GetContentRegionAvail();
  int count = (int)shown.size();
  ImVec2 size((available.x - 8 * (count - 1)) / count, (available.y - 16) / 2);
  for (size_t at = 0, plot_index = 0; at < state.hedges.size(); plot_index++) {
    const Contract &c = state.contracts[(size_t)state.hedges[at][0]];
    const Expiry &expiry = state.expiries[c.expiry];
    Plot plot(text("%s sold: stock held, forward %s", name(c).c_str(), dollars(expiry.forward).c_str()).c_str(), size, 0, expiry.business_days, 0, 1,
              {"business day", whole}, {"shares held per option share", plain});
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
    if (low - margin < 0 && high + margin > 0) plot.draw->AddText(ImVec2(zero.x + 3, zero.y + 34), text_colour, "$0");
    selling.draw(plot, bins, bid_colour);
    buying.draw(plot, bins, ask_colour);
    plot.draw->AddText(ImVec2(plot.origin.x + 6, plot.origin.y + 22), bid_colour,
                       text("sell at bid %.2f: average %+.3f, worst 1 in 20 %+.2f", c.bid, selling.mean, selling.worst).c_str());
    plot.draw->AddText(ImVec2(plot.origin.x + 6, plot.origin.y + 38), ask_colour,
                       text("buy at ask %.2f: average %+.3f, worst 1 in 20 %+.2f", c.ask, buying.mean, buying.worst).c_str());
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

// Every contract: the market's bid and ask and the model's, in dollars a share.
static void table_tab() {
  explain("Every contract, in dollars a share. Inside: which of the model's bid and ask lie between the market's. Risk left: what the hedge leaves, as a share of the unhedged "
          "risk. Days paid for: the days of that risk the market's spread pays for. Buy at ask, sell at bid: a trade at the market's price, hedged to expiry by the model: "
          "its average result over the model's paths, a gain in green, and its worst 1 in 20, the mean of the worst twentieth of the paths. Click a row to select the contract.");
  if (!ImGui::BeginTable("table", 15, ImGuiTableFlags_Borders | ImGuiTableFlags_RowBg | ImGuiTableFlags_ScrollY)) return;
  ImGui::TableSetupScrollFreeze(0, 1);
  for (const char *column : {"expiry", "type", "strike", "market bid", "market ask", "model bid", "model ask", "inside", "hedge cost", "risk left", "days paid for",
                             "buy at ask: average", "worst 1 in 20##buy", "sell at bid: average", "worst 1 in 20##sell"})
    ImGui::TableSetupColumn(column);
  ImGui::TableHeadersRow();
  for (const Contract &c : state.contracts) {
    double unit = state.expiries[c.expiry].discount * state.expiries[c.expiry].forward;
    contract_cells(c, index_of(c));
    ImGui::TableNextColumn(), ImGui::Text("%.2f", c.bid);
    ImGui::TableNextColumn(), ImGui::Text("%.2f", c.ask);
    if (!c.fitted) continue;
    double bid = model_bid(c, best_closure()) * unit, ask = model_ask(c, best_closure()) * unit;
    ImGui::TableNextColumn(), ImGui::Text("%.3f", bid);
    ImGui::TableNextColumn(), ImGui::Text("%.3f", ask);
    ImGui::TableNextColumn(), ImGui::TextUnformatted(inside(bid, c) && inside(ask, c) ? "both" : inside(bid, c) ? "bid" : inside(ask, c) ? "ask" : "neither");
    ImGui::TableNextColumn(), ImGui::Text("%.3f", (c.model[2] + c.model[3]) * unit);
    ImGui::TableNextColumn();
    if (c.model[7] > 0) ImGui::Text("%.0f%%", 50 * (c.model[4] + c.model[5]) / c.model[7]);
    ImGui::TableNextColumn();
    if (c.model[10] < 0) ImGui::TextUnformatted("> expiry");
    else ImGui::Text("%.2f", c.model[10]);
    for (double value : {-c.ask + c.model[0] * unit, -c.ask - c.model[9] * unit, c.bid - c.model[1] * unit, c.bid - c.model[8] * unit}) result_cell(value);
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
  explain("For whoever works on the model, not needed to read its prices: what the fit holds at its last report, a cell a number. Its value, Adam's mean of its gradient (first "
          "moment), the root of Adam's mean of the gradient's square (second moment), and their ratio, which times the learning rate is the step Adam takes. Each grid has its "
          "own scale, under it: 98 in 100 of its numbers are within it. Point at a cell for its number. The hedger's rows are the units of a hidden layer: their weights from "
          "the seven inputs, their offsets (b), the second layer's weights from the first, its offsets, and each unit's weight in the position with the position's offset. "
          "The law's values are its logits read as probabilities: a period's kernels sum to one; the moments and the step are the logits'.");
  if (state.net[0][0].empty()) {
    ImGui::TextUnformatted("The network is shown once the fit has reported.");
    return;
  }
  // The hedger: 7 inputs -> 16 -> 16 -> 1. A row is a unit of a hidden layer; dh-fit's order (W1, b1, W2, b2, W3, b3).
  const int W2 = HIDDEN * INPUTS + HIDDEN, W3 = W2 + HIDDEN * HIDDEN + HIDDEN;
  const std::vector<Block> hedger = {{"in", HIDDEN, INPUTS, 0, INPUTS, 1}, {"b", HIDDEN, 1, HIDDEN * INPUTS, 1, 0}, {"hidden", HIDDEN, HIDDEN, W2, HIDDEN, 1},
                                     {"b", HIDDEN, 1, W2 + HIDDEN * HIDDEN, 1, 0}, {"o", HIDDEN, 1, W3, 1, 0}, {"b", 1, 1, W3 + HIDDEN, 0, 0}};
  const std::vector<Block> law = {{"a row a period, a column a kernel", (int)state.expiries.size(), KERNELS, 0, KERNELS, 1}};
  const std::vector<Block> vol = {{"keep, swing, lean", 1, 3, 0, 0, 1}};
  ImVec2 available = ImGui::GetContentRegionAvail();
  float width = (available.x - 24) / 4, law_height = 62 + 14.0f * state.expiries.size();
  float hedger_height = std::max(160.0f, std::min(available.y - law_height - 76 - 16, (width - 42) / (float)(INPUTS + HIDDEN + 4) * (float)HIDDEN + 58));
  const char *groups[3] = {"hedger", "law's weights", "volatility state"};
  // The law's values are shown as what they mean: each period's logits as its kernels' probabilities.
  std::vector<double> probability(state.net[1][0].size());
  for (size_t row = 0; row + KERNELS <= probability.size(); row += KERNELS) {
    double largest = *std::max_element(state.net[1][0].begin() + row, state.net[1][0].begin() + row + KERNELS), sum = 0;
    for (int k = 0; k < KERNELS; k++) sum += probability[row + k] = exp(state.net[1][0][row + k] - largest);
    for (int k = 0; k < KERNELS; k++) probability[row + k] /= sum;
  }
  const std::vector<Block> *blocks[3] = {&hedger, &law, &vol};
  float heights[3] = {hedger_height, law_height, 76};
  for (int group = 0; group < 3; group++) {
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
static const char *backtest_table = "/usr/share/deep-hedger/backtest.tsv";

static void picks_tab() {
  explain("What the model would trade. A pick is an out-of-the-money contract the market quotes on the wrong side of the model's break-even: a bid over the break-even to sell, "
          "or an ask under the break-even to buy. Average gain: the hedged trade's, a share, over the model's paths; in bp: over the forward, as the history below counts. "
          "Risk: one deviation of that result. Near the money: the strike is within 1.5 deviations of the forward, where the model fits the market. Click a row to select the "
          "contract. Under the picks: what such picks did on AAPL's history.");
  struct Pick {
    const Contract *contract;
    bool sell, near;
    double price, value, deviation;
  };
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
  auto gain = [](const Pick &pick) { return pick.sell ? pick.price - pick.value : pick.value - pick.price; };
  std::sort(picks.begin(), picks.end(), [&](const Pick &a, const Pick &b) { return gain(a) / a.deviation > gain(b) / b.deviation; });
  // The table is as high as its picks, to two fifths of the tab.
  float height = std::min(ImGui::GetContentRegionAvail().y * 0.4f, (picks.size() + 1) * ImGui::GetTextLineHeightWithSpacing() + 6);
  if (state.contracts.empty() || !state.contracts[0].fitted) ImGui::TextUnformatted("The picks are shown once the fit has reported.");
  else if (picks.empty()) ImGui::TextUnformatted("No pick: every out-of-the-money quote is on the right side of the model's break-even.");
  else if (ImGui::BeginTable("picks", 11, ImGuiTableFlags_Borders | ImGuiTableFlags_RowBg | ImGuiTableFlags_ScrollY, ImVec2(0, height))) {
    ImGui::TableSetupScrollFreeze(0, 1);
    for (const char *column : {"expiry", "type", "strike", "trade", "at", "break-even", "average gain", "the same, bp", "risk", "gain / risk", "near the money"})
      ImGui::TableSetupColumn(column);
    ImGui::TableHeadersRow();
    for (const Pick &pick : picks) {
      contract_cells(*pick.contract, (int)(&pick - picks.data()));
      ImGui::TableNextColumn(), ImGui::TextColored(ImColor(pick.sell ? bid_colour : ask_colour), pick.sell ? "sell at bid" : "buy at ask");
      ImGui::TableNextColumn(), ImGui::Text("%.2f", pick.price);
      ImGui::TableNextColumn(), ImGui::Text("%.3f", pick.value);
      result_cell(gain(pick));
      ImGui::TableNextColumn(), ImGui::Text("%+.2f", 1e4 * gain(pick) / state.expiries[pick.contract->expiry].forward);
      ImGui::TableNextColumn(), ImGui::Text("%.3f", pick.deviation);
      ImGui::TableNextColumn(), ImGui::Text("%.3f", gain(pick) / pick.deviation);
      ImGui::TableNextColumn(), ImGui::TextUnformatted(pick.near ? "yes" : "no");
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
  explain(text("How well the model fits, by expiry and as the fit goes on. Inside: the share of the model's bids and asks between the market's. Spreads are means, in dollars. "
               "A model quote is a break-even less or plus a charge for the risk; the charge is as the Spreads tab's nearest closure has it (%s), and the last column is "
               "that closure's number for the expiry. Risk left: what the hedge leaves, as a share of the unhedged risk. Days paid for: the median over the contracts. "
               "The loss is how far the break-evens lie outside the market's bid and ask, in spreads, squared, on average.", closure_names[best_closure()]).c_str());
  if (ImGui::BeginTable("fit", 13, ImGuiTableFlags_Borders | ImGuiTableFlags_RowBg)) {
    for (const char *column : {"expiry", "business days", "forward, market", "forward, model", "discount", "contracts", "inside", "market spread", "model spread", "hedge cost",
                               "risk left", "days paid for", closure_numbers[best_closure()]})
      ImGui::TableSetupColumn(column);
    ImGui::TableHeadersRow();
    for (int e = 0; e <= (int)state.expiries.size(); e++) {
      bool all = e == (int)state.expiries.size();
      int count = 0, within = 0, fitted = 0;
      double market = 0, model = 0, cost = 0, deviation = 0, unhedged = 0;
      std::vector<double> days;
      for (const Contract &c : state.contracts) {
        if (!all && c.expiry != e) continue;
        const Expiry &expiry = state.expiries[c.expiry];
        double unit = expiry.discount * expiry.forward;
        count++, market += c.ask - c.bid;
        if (!c.fitted) continue;
        fitted++;
        double quotes[2] = {model_bid(c, best_closure()) * unit, model_ask(c, best_closure()) * unit};
        for (double quote : quotes) within += inside(quote, c);
        days.push_back(c.model[10] < 0 ? 1e9 : c.model[10]);
        model += quotes[1] - quotes[0], cost += (c.model[2] + c.model[3]) * unit, deviation += (c.model[4] + c.model[5]) * unit, unhedged += 2 * c.model[7] * unit;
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
        if (expiry.model_forward > 0) ImGui::Text("%.2f", expiry.model_forward * expiry.forward);
        ImGui::TableNextColumn(), ImGui::Text("%.4f", expiry.discount);
      }
      ImGui::TableNextColumn(), ImGui::Text("%d", count);
      ImGui::TableNextColumn();
      if (fitted) ImGui::Text("%.0f%%", 50.0 * within / fitted);
      ImGui::TableNextColumn(), ImGui::Text("%.3f", market / count);
      ImGui::TableNextColumn();
      if (fitted) ImGui::Text("%.3f", model / fitted);
      ImGui::TableNextColumn();
      if (fitted) ImGui::Text("%.3f", cost / fitted);
      ImGui::TableNextColumn();
      if (fitted && unhedged > 0) ImGui::Text("%.0f%%", 100 * deviation / unhedged);
      ImGui::TableNextColumn();
      // The median over the contracts of the days of the hedged book's risk a market spread pays for.
      std::sort(days.begin(), days.end());
      if (fitted && days[days.size() / 2] > 1e8) ImGui::TextUnformatted("> expiry");
      else if (fitted) ImGui::Text("%.2f", days[days.size() / 2]);
      ImGui::TableNextColumn();
      if (!all && (size_t)e < state.closure_numbers[best_closure()].size()) ImGui::Text("%.2g", state.closure_numbers[best_closure()][e]);
    }
    ImGui::EndTable();
  }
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
    Plot share("share of the model's bids and asks inside the market", size, 0, last, 0, 1, {"iteration", whole}, {"inside", percent});
    line.clear();
    for (size_t i = 0; i < state.inside.size(); i++) line.push_back(share.at(20.0 * i, state.inside[i]));
    share.draw->AddPolyline(line.data(), (int)line.size(), line_colour, 2.0f);
  }
}

// How the fit stands, in a line: where it is, how its quotes sit inside the market,
// and whether the loss still falls (its last five reports against the five before).
static void verdict(bool running) {
  int within = 0, fitted = 0;
  for (const Contract &c : state.contracts) {
    if (!c.fitted) continue;
    double unit = state.expiries[c.expiry].discount * state.expiries[c.expiry].forward;
    fitted += 2;
    for (double quote : {model_bid(c, best_closure()) * unit, model_ask(c, best_closure()) * unit}) within += inside(quote, c);
  }
  size_t reports = state.losses.size();
  const char *trend = "";
  if (reports >= 10) {
    double recent = 0, before = 0;
    for (size_t i = 0; i < 5; i++) recent += state.losses[reports - 1 - i], before += state.losses[reports - 6 - i];
    trend = recent < 0.9 * before ? ", still improving" : recent > 1.1 * before ? ", getting worse" : ", settled";
  }
  ImGui::Text("%s: iteration %d, %.1f a second; %.0f%% of the model's bids and asks inside the market%s.", running ? "Fitting" : "Stopped", state.iteration,
              state.iteration / std::max(state.seconds, 1e-9), fitted ? 100.0 * within / fitted : 0.0, trend);
}

// The market's spreads against the model's under each closure, and the days each pays for.
static void spreads_tab() {
  explain("What do the market's spreads pay for? The model's spread is its two break-evens' distance plus a charge for the risk the hedge leaves, and three closures say how "
          "the charge is set: by a chain of dealers who each hold the risk a day, by holding it to expiry, or by getting out after some days. Each has a floor every "
          "contract pays and one number an expiry. Left of each pair: the market's spread of every contract and the model's under each closure. Right: the days of "
          "the hedged risk each market spread pays for (at the top: more than to expiry). In the money is faint; the scales are logarithmic. Click a contract to select it.");
  ImGui::TextColored(ImColor(market_colour), "o market spread");
  for (int n = 0; n < 3; n++) {
    ImGui::SameLine();
    ImGui::TextColored(ImColor(series_colours[n]), "   %s: floor %s, off by a factor of %.2f%s", closure_names[n], dollars(2 * state.closure_floor[n] * state.spot).c_str(),
                       exp(state.closure_miss[n]), n == best_closure() ? " (the nearest)" : "");
  }
  ImGui::SameLine(0, 32), choose_expiry();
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
        title += text(", %s %.2g", closure_numbers[best_closure()], state.closure_numbers[best_closure()][e]);
      Plot plot(title.c_str(), size, x0, x1, row ? -4 : -2.2, row ? 2 : 1.3, {"strike", strike_of_log, expiry.forward},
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
  int paths = 1024, fitted_paths = 0, seed = 1;
  pid_t download = -1, fit = -1;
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
      if (load_chain()) staged = state, selected.clear(), write_selected();
      else if (status != 0) state.status += " (curl ended with " + std::to_string(WEXITSTATUS(status)) + ")";
    }
    if (output) read_fit(output, pending, staged);
    if (ended(fit, status) && status != 0 && state.status.find("gpu") == std::string::npos) state.status = "dh-fit ended: " + state.status, state.failed = true;

    ImGui_ImplSDLRenderer2_NewFrame();
    ImGui_ImplSDL2_NewFrame();
    ImGui::NewFrame();
    ImGui::SetNextWindowPos(ImVec2(0, 0));
    ImGui::SetNextWindowSize(ImGui::GetIO().DisplaySize);
    ImGui::Begin("deep hedger", nullptr, ImGuiWindowFlags_NoDecoration | ImGuiWindowFlags_NoMove | ImGuiWindowFlags_NoSavedSettings);
    ImGui::SetNextItemWidth(70);
    bool load = ImGui::InputText("symbol", symbol, sizeof symbol, ImGuiInputTextFlags_CharsUppercase | ImGuiInputTextFlags_EnterReturnsTrue);
    ImGui::SameLine(), ImGui::SetNextItemWidth(150), ImGui::InputText("marketdata.app token", token, sizeof token, ImGuiInputTextFlags_Password);
    ImGui::SetItemTooltip("Without a token the service gives AAPL alone, as of its last session's close.\nA token is sent to api.marketdata.app only and kept nowhere.");
    ImGui::SameLine();
    load |= ImGui::Button("Load quotes");
    if (load && download <= 0) {
      stop(fit);
      // The contracts of the next 100 days around the money, in one request.
      time_t now = time(nullptr), until = now + 100 * 86400;
      char from[16], to[16];
      strftime(from, sizeof from, "%Y-%m-%d", gmtime(&now)), strftime(to, sizeof to, "%Y-%m-%d", gmtime(&until));
      std::vector<std::string> command = {"curl", "-s", "-m", "60", "-o", chain_json};
      if (token[0]) command.push_back("-H"), command.push_back(std::string("Authorization: Bearer ") + token);
      command.push_back(std::string("https://api.marketdata.app/v1/options/chain/") + symbol + "/?expiration=all&from=" + from + "&to=" + to + "&strikeLimit=60");
      unlink(chain_json);
      download = start(command, "/tmp/dh/curl.out");
      state.status = download > 0 ? "Loading quotes..." : "curl did not start.", state.failed = download <= 0;
    }
    ImGui::SameLine(0, 24), ImGui::SetNextItemWidth(60), ImGui::InputFloat("stock cost, bp", &cost_bp, 0, 0, "%.2f");
    ImGui::SetItemTooltip("What a trade in the stock costs the hedger, in basis points of its value.\nIt is typed: the feed has no quote of the stock. Used from the next Fit.");
    ImGui::SameLine(), ImGui::SetNextItemWidth(70), ImGui::InputInt("paths", &paths, 0);
    ImGui::SetItemTooltip("How many paths of the stock the model draws at each iteration. Used from the next Fit.");
    ImGui::SameLine();
    ImGui::BeginDisabled(state.contracts.empty());
    if (ImGui::Button(fit > 0 ? "Stop" : "Fit")) {
      if (fit > 0) stop(fit);
      else {
        paths = std::max(64, paths / 64 * 64);
        write_chain(cost_bp * 1e-4);
        for (Contract &c : state.contracts) c.fitted = false;
        state.losses.clear(), state.inside.clear(), state.iteration = 0;
        staged = state, pending.clear();
        if (output) fclose(output);
        fit = start({"dh-fit", chain_text, std::to_string(paths), std::to_string(seed++)}, fit_output);
        output = fopen(fit_output, "r");
        fitted_cost_bp = cost_bp, fitted_paths = paths;
      }
    }
    ImGui::EndDisabled();
    ImGui::SetItemTooltip(state.contracts.empty() ? "Load quotes first." : fit > 0 ? "Ends the fit; what it found stays on the tabs." :
                          "Fits the model to the loaded quotes, from the start. It has no last iteration: it runs until stopped.");
    ImGui::SameLine();
    if (ImGui::Button("Quit")) done = true;  // the fit is stopped below, and the shell is in front again
    ImGui::SetItemTooltip("Ends the program and leaves Dolly's shell; the command dh-gui starts it again.");
    if (fit > 0 && (cost_bp != fitted_cost_bp || paths != fitted_paths))
      ImGui::SameLine(), ImGui::TextColored(ImColor(text_colour), "stock cost and paths as changed: at the next Fit");
    if (state.iteration) verdict(fit > 0), ImGui::SameLine();
    ImGui::TextColored(ImColor(state.failed ? error_colour : line_colour), "%s", state.status.c_str());

    if (!state.contracts.empty()) {
      // The selection, the same on every tab.
      ImGui::TextColored(ImColor(text_colour), selected.empty() ? "No contract selected: click one on the Chain, Table, Picks or Spreads tab; the Hedge tab shows up to three." : "Selected:");
      for (size_t n = 0; n < selected.size(); n++) {
        ImGui::SameLine();
        if (ImGui::SmallButton((name(state.contracts[(size_t)selected[n]]) + "  x").c_str())) {
          select(selected[n]);
          break;
        }
      }
      if (ImGui::BeginTabBar("views")) {
        if (ImGui::BeginTabItem("Chain")) chain_tab(), ImGui::EndTabItem();
        if (ImGui::BeginTabItem("Table")) table_tab(), ImGui::EndTabItem();
        if (ImGui::BeginTabItem("Picks")) picks_tab(), ImGui::EndTabItem();
        if (ImGui::BeginTabItem("Hedge")) hedge_tab(), ImGui::EndTabItem();
        if (ImGui::BeginTabItem("Spreads")) spreads_tab(), ImGui::EndTabItem();
        if (ImGui::BeginTabItem("Law")) law_tab(), ImGui::EndTabItem();
        if (ImGui::BeginTabItem("Fit")) fit_tab(), ImGui::EndTabItem();
        if (ImGui::BeginTabItem("Network")) network_tab(), ImGui::EndTabItem();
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
  stop(fit), stop(download);
  ImGui_ImplSDLRenderer2_Shutdown();
  ImGui_ImplSDL2_Shutdown();
  ImGui::DestroyContext();
  SDL_Quit();
  return 0;
}
