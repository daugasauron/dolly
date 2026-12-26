// draw-me-model check: "card NAME", the graphics card it would run on, or "none".
// draw-me-model MODEL.gguf: a language model writes several answers at once, and says of each word how sure it was and
// what else it held possible.
// Lines on stdin, TEXT with blanks and the like percent-escaped:
//     user TEXT, assistant TEXT           the conversation it answers, one line a message; "new" forgets it
//     begin TEXT                          what its answers begin with, not its own words
//     must NAME NAME ...                  what each answer calls, from its third line on, a line each: the name is given to it,
//                                         the rest of the line is its own
//     write WIDTH SEED WARMTH MOST END    WIDTH answers, of up to MOST words each, or until END is written; WARMTH 0 takes
//                                         the likeliest word. The WIDTH likeliest first words, no two alike but for capitals,
//                                         each go on to an answer of their own
//     fork WIDTH ID ID ...                the same, from the place after these words
//     stop                                any line stops what is being written
// Lines on stdout:
//     loading PART                        0 to 1
//     ready CARD LAYERS BYTES             CARD: f16, f32, or cpu; BYTES: the weights
//     read WORDS MS                       the conversation, or the words that stay, were read
//     word B MS ID P TEXT  ID P TEXT ...  the word answer B took and how likely that was, then the likeliest ones, the best
//                                         first; MS: since the last step, in which every answer took its word
//     end B WHY                           done, most, stopped, again: it repeated a line
//     idle                                no answer is being written
//     error TEXT
// How likely is the model's own number, before WARMTH: the softmax of its scores.
#include "chat.h"
#include "common.h"
#include "log.h"
#include "ggml-backend.h"
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <memory>
#include <poll.h>
#include <random>
#include <sstream>
#include <stdexcept>
#include <string>
#include <unistd.h>
#include <utility>
#include <vector>

#ifdef __dolly__
extern "C" bool dolly_webgpu_f16(); // Whether the card has numbers of 16 bits (demos/local-llm/webgpu.cpp).
#endif

constexpr int SHOWN = 8, CANDIDATES = 40, WIDEST = 8, BATCH = 512, CONTEXT = 8192;

static std::string escaped(const std::string &text) {
  std::string out;
  for (unsigned char c : text) {
    if (c > 32 && c != '%' && c != 127) out += (char)c;
    else { char code[4]; snprintf(code, sizeof code, "%%%02x", c); out += code; }
  }
  return out.empty() ? "%" : out;
}

static std::string plain(const std::string &text) {
  std::string out;
  for (size_t i = 0; i < text.size(); i++) {
    if (text[i] == '%' && i + 2 < text.size() + 0 && isxdigit((unsigned char)text[i + 1])) out += (char)strtol(text.substr(i + 1, 2).c_str(), nullptr, 16), i += 2;
    else if (text[i] != '%') out += text[i];
  }
  return out;
}

struct Likely { llama_token id; float p; };

// One answer: its own words, and where the scores for its next one stand in the last batch.
struct Answer { std::vector<llama_token> words; std::string text; std::vector<llama_token> given; std::mt19937 dice; int scores = 0; bool open = true; };

// What was asked, and how the answers are to be written.
struct Asked {
  std::vector<common_chat_msg> said;
  std::string begun, until;
  std::vector<std::string> musts;
  float warmth = 0;
  unsigned seed = 0;
  int most = 0;
};

struct Writer : Asked {
  std::unique_ptr<Asked> kept;
  common_params params;
  llama_model *model = nullptr;
  llama_context *ctx = nullptr;
  const llama_vocab *vocab = nullptr;
  common_chat_templates_ptr templates;
  // The conversation with what the answers begin with. Sequence 0 holds the state before its last word and is never written
  // on, as this kind of model can't step back word by word; answer B is sequence B + 1.
  std::vector<llama_token> root;
  std::vector<Answer> answers;
  std::string line;
  common_batch batch;

  bool interrupted() { pollfd in = {0, POLLIN, 0}; return poll(&in, 1, 0) > 0; }

  void decode() {
    if (batch.size() && llama_process(ctx, LLAMA_PROCESS_TYPE_DECODE, batch.get()) != 0) throw std::runtime_error("the model could not go on");
    batch.clear();
  }

  void decode(const std::vector<llama_token> &tokens, int at, int sequence, bool scores) {
    for (size_t i = 0; i < tokens.size(); i++) {
      batch.add(tokens[i], at + (int)i, sequence, scores && i + 1 == tokens.size());
      if (batch.size() == BATCH || i + 1 == tokens.size()) decode();
    }
  }

  // The next line that must stand in an answer and does not yet, once it has its two first lines or wants to end.
  std::string missing(const Answer &answer, const std::string &next) {
    const bool ends = next.empty() || next.find_first_of("}`") != std::string::npos, line = answer.text.empty() || answer.text.back() == '\n';
    if (!ends && (!line || std::count(answer.text.begin(), answer.text.end(), '\n') < 2)) return "";
    for (auto &name : musts) if (answer.text.find(" " + name + "(") == std::string::npos) return (line ? "    " : "\n    ") + name + "(";
    return "";
  }

  // The likeliest words, the best first, with the model's own probabilities. The one more than CANDIDATES is WORD, if there is one.
  std::vector<Likely> likeliest(int at, llama_token given = -1) {
    const float *scores = llama_get_logits_ith(ctx, at);
    const int n = llama_vocab_n_tokens(vocab);
    const float top = *std::max_element(scores, scores + n);
    double all = 0;
    for (int i = 0; i < n; i++) all += std::exp(scores[i] - top);
    std::vector<Likely> best(n);
    for (int i = 0; i < n; i++) best[i] = {i, scores[i]};
    std::partial_sort(best.begin(), best.begin() + CANDIDATES, best.end(), [](const Likely &a, const Likely &b) { return a.p > b.p; });
    best.resize(CANDIDATES);
    if (given >= 0) best.push_back({given, scores[given]});
    for (Likely &word : best) word.p = (float)(std::exp(word.p - top) / all);
    return best;
  }

  // The likeliest at no warmth; else one of those that hold 95 of 100 parts, drawn by their probability to the power 1 / warmth.
  Likely choose(const std::vector<Likely> &best, std::mt19937 &dice) {
    if (warmth <= 0) return best[0];
    std::vector<double> share;
    double held = 0;
    for (const Likely &word : best) {
      if (!share.empty() && held > 0.95) break;
      share.push_back(std::pow((double)word.p / best[0].p, 1.0 / warmth)), held += word.p;
    }
    return best[std::discrete_distribution<size_t>(share.begin(), share.end())(dice)];
  }

  // The likeliest WIDTH, no two alike but for capitals and blanks, and no signs alone while there are words.
  std::vector<Likely> different(const std::vector<Likely> &best, int width) {
    std::vector<Likely> taken;
    std::vector<std::string> seen;
    for (const bool words : {true, false}) for (const Likely &word : best) {
      std::string name;
      for (unsigned char c : common_token_to_piece(ctx, word.id, false)) if (isalnum(c)) name += (char)tolower(c);
      if (words == name.empty() || (int)taken.size() == width || std::find(seen.begin(), seen.end(), name) != seen.end()) continue;
      taken.push_back(word);
      if (words) seen.push_back(name);
    }
    return taken;
  }

  void prepare() {
    common_chat_templates_inputs inputs;
    inputs.messages = said, inputs.enable_thinking = false;
    const auto tokens = common_tokenize(vocab, common_chat_templates_apply(templates.get(), inputs).prompt.str() + begun, true, true);
    if (tokens == root) return;
    root.clear(), llama_memory_clear(llama_get_memory(ctx), true);
    decode({tokens.begin(), tokens.end() - 1}, 0, 0, false), root = tokens;
  }

  // Whether the last whole line, but for signs alone, was written before: a small model can go round in a circle.
  static bool repeats(const std::string &text) {
    const size_t end = text.rfind('\n'), start = end ? text.rfind('\n', end - 1) : std::string::npos;
    if (start == std::string::npos) return false;
    const std::string line = text.substr(start, end + 1 - start);
    return std::any_of(line.begin(), line.end(), isalnum) && text.find(line) < start;
  }

  // WIDTH answers that begin with WORDS, each with a next word of its own; after that each draws its words.
  void write(const std::vector<llama_token> &words, int width) {
    const auto started = ggml_time_us();
    prepare();
    const auto memory = llama_get_memory(ctx);
    for (int s = 1; s <= WIDEST; s++) llama_memory_seq_rm(memory, s, -1, -1);
    llama_memory_seq_cp(memory, 0, 1, -1, -1);
    std::vector<llama_token> first = {root.back()};
    first.insert(first.end(), words.begin(), words.end());
    decode(first, (int)root.size() - 1, 1, true);
    answers.assign(width, {});
    for (int b = 0; b < width; b++) {
      Answer &answer = answers[b];
      if (b) llama_memory_seq_cp(memory, 1, b + 1, -1, -1);
      answer.words = words, answer.dice.seed(seed + b), answer.scores = -1;
      for (llama_token word : words) answer.text += common_token_to_piece(ctx, word, false);
    }
    printf("read %d %.1f\n", (int)(root.size() + words.size()), (double)(ggml_time_us() - started) / 1000), fflush(stdout);
    std::vector<Likely> own;
    for (auto since = ggml_time_us();;) {
      if (interrupted()) for (int b = 0; b < width; b++) end(b, "stopped");
      const auto now = ggml_time_us();
      for (int b = 0; b < width; b++) {
        Answer &answer = answers[b];
        if (!answer.open) continue;
        const auto best = likeliest(answer.scores, answer.given.empty() ? -1 : answer.given.front());
        if (own.empty()) own = different(best, width);
        Likely word = answer.words.size() == words.size() ? own[b] : answer.given.empty() ? choose(best, answer.dice) : best.back();
        if (!answer.given.empty()) answer.given.erase(answer.given.begin());
        else if (answer.words.size() > words.size()) {
          const std::string line = missing(answer, llama_vocab_is_eog(vocab, word.id) ? "" : common_token_to_piece(ctx, word.id, false));
          if (!line.empty()) answer.given = common_tokenize(vocab, line, false, false), word = likeliest(answer.scores, answer.given.front()).back(), answer.given.erase(answer.given.begin());
        }
        if (llama_vocab_is_eog(vocab, word.id)) { end(b, "done"); continue; }
        const std::string piece = common_token_to_piece(ctx, word.id, false);
        printf("word %d %.1f %d %.4f %s", b, (double)(now - since) / 1000, word.id, word.p, escaped(piece).c_str());
        for (int i = 0; i < SHOWN; i++) printf(" %d %.4f %s", best[i].id, best[i].p, escaped(common_token_to_piece(ctx, best[i].id, false)).c_str());
        putchar('\n');
        answer.words.push_back(word.id), answer.text += piece;
        if (!until.empty() && answer.text.find(until) != std::string::npos) end(b, "done");
        else if (piece.find('\n') != std::string::npos && repeats(answer.text)) end(b, "again");
        else if ((int)answer.words.size() >= most) end(b, "most");
        else answer.scores = batch.add(word.id, (int)(root.size() + answer.words.size()) - 1, b + 1, true);
      }
      fflush(stdout), since = now;
      if (!batch.size()) break;
      decode();
    }
    puts("idle"), fflush(stdout);
  }

  void end(int b, const char *why) {
    if (answers[b].open) printf("end %d %s\n", b, why);
    answers[b].open = false;
  }

  void command() {
    std::istringstream in(line);
    std::string what, rest;
    int width = 0;
    in >> what;
    if (what == "aside") kept = std::make_unique<Asked>(static_cast<Asked &>(*this));
    else if (what == "new") said.clear(), begun.clear(), musts.clear();
    else if (what == "user" || what == "assistant") in >> rest, said.emplace_back(), said.back().role = what, said.back().content = plain(rest);
    else if (what == "begin") in >> rest, begun = plain(rest);
    else if (what == "must") while (in >> rest) musts.push_back(rest);
    else if (what == "write") {
      in >> width >> seed >> warmth >> most >> rest, until = plain(rest);
      write({}, std::clamp(width, 1, WIDEST));
      if (kept) static_cast<Asked &>(*this) = *std::exchange(kept, nullptr); // that was a question by the way: a fork goes on from the one before it
    } else if (what == "fork") {
      std::vector<llama_token> words;
      in >> width;
      for (llama_token id; in >> id;) {
        if (id < 0 || id >= llama_vocab_n_tokens(vocab)) throw std::runtime_error("there is no such word");
        words.push_back(id);
      }
      seed += WIDEST, write(words, std::clamp(width, 1, WIDEST));
    }
  }
};

int main(int argc, char **argv) {
  if (argc != 2) return fputs("usage: draw-me-model MODEL.gguf|check\n", stderr), 2;
  common_log_set_verbosity_thold(-1);
  llama_log_set([](ggml_log_level level, const char *text, void *) { if (level >= GGML_LOG_LEVEL_WARN) fputs(text, stderr); }, nullptr);
  llama_backend_init();
  if (!strcmp(argv[1], "check")) {
    const auto card = ggml_backend_dev_by_type(GGML_BACKEND_DEVICE_TYPE_GPU);
    return puts(card ? ("card " + escaped(ggml_backend_dev_description(card))).c_str() : "none"), 0;
  }
  Writer w;
  auto &params = w.params;
  const char *card = "cpu";
  params.model.path = argv[1], params.n_ctx = CONTEXT, params.n_batch = params.n_ubatch = BATCH, params.n_parallel = WIDEST + 1, params.kv_unified = true, params.fit_params = false, params.warmup = false;
#ifdef __dolly__
  if (!ggml_backend_dev_by_type(GGML_BACKEND_DEVICE_TYPE_GPU)) return puts("error no%20graphics%20card%20for%20WebGPU"), 1;
  params.n_gpu_layers = 999, params.load_mode = LLAMA_LOAD_MODE_NONE, params.cpuparams.n_threads = params.cpuparams_batch.n_threads = 1;
  card = dolly_webgpu_f16() ? "f16" : "f32";
  // f32 shaders cannot store f16: as in demos/local-llm/main.cpp.
  if (!dolly_webgpu_f16()) params.cache_type_k = params.cache_type_v = GGML_TYPE_F32, params.flash_attn_type = LLAMA_FLASH_ATTN_TYPE_DISABLED;
#else
  params.cpuparams.n_threads = params.cpuparams_batch.n_threads = 4;
#endif
  params.load_progress_callback = [](float part, void *) { printf("loading %.3f\n", part), fflush(stdout); return true; };
  auto loaded = common_init_from_params(params);
  w.model = loaded->model(), w.ctx = loaded->context();
  if (!w.ctx) return puts("error the%20model%20did%20not%20load"), 1;
  w.batch = common_batch(w.ctx), w.vocab = llama_model_get_vocab(w.model), w.templates = common_chat_templates_init(w.model, "");
  printf("ready %s %d %llu\n", card, llama_model_n_layer(w.model), (unsigned long long)llama_model_size(w.model)), fflush(stdout);
  char *line = nullptr;
  size_t room = 0;
  while (getline(&line, &room, stdin) >= 0) {
    w.line = line;
    try { w.command(); } catch (const std::exception &wrong) { w.batch.clear(), w.root.clear(), printf("error %s\n", escaped(wrong.what()).c_str()), fflush(stdout); }
  }
  free(line), w.batch = {}, loaded.reset(), llama_backend_free();
}
