// What a picture says, written by hand: each call puts a thing into the scene. things.wgsl draws it. The model chooses and
// arranges. A line with the seconds on stdin has the program say the picture's scene, its bytes as hexadecimal digits.
#define THINGS_OWN
#include "things.h"
#include <algorithm>
#include <ctype.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <string>
#include <utility>
#include "processors.hpp"
using namespace drawn;

void picture(float t);

static bool says(const char *text, const char *words) { // whether TEXT holds one of WORDS
  char low[64]; size_t n = 0;
  for (; text && text[n] && n < 63; n++) low[n] = (char)tolower((unsigned char)text[n]);
  low[n] = 0; char list[256]; snprintf(list, sizeof list, "%s", words);
  for (char *w = strtok(list, " "); w; w = strtok(nullptr, " ")) if (strstr(low, w)) return true;
  return false;
}
static float share(float v, float least = 0) { return drawn::clamp(v, least, 1); }
static vec4f colour(const char *text, vec4f otherwise) {
  static const struct { const char *names; vec4f is; } COLOURS[] = {
    {"red crimson", {0.85f, 0.15f, 0.12f, 1}}, {"orange amber", {0.95f, 0.50f, 0.12f, 1}}, {"gold yellow", {0.98f, 0.80f, 0.25f, 1}},
    {"turquoise teal cyan aqua", {0.10f, 0.62f, 0.62f, 1}}, {"green emerald", {0.15f, 0.70f, 0.35f, 1}}, {"violet purple lilac", {0.50f, 0.25f, 0.80f, 1}},
    {"pink rose magenta", {0.95f, 0.45f, 0.65f, 1}}, {"white silver", {0.90f, 0.93f, 0.97f, 1}}, {"black dark", {0.06f, 0.09f, 0.16f, 1}},
    {"grey gray", {0.40f, 0.45f, 0.50f, 1}}, {"blue", {0.10f, 0.32f, 0.70f, 1}}};
  for (auto &c : COLOURS) if (says(text, c.names)) return c.is;
  return otherwise;
}

//= from
void from(Word place, ...) {
  static const struct { const char *names; float is, horizon; } PLACES[] = {
    {"window glass room house cabin inside door train car", WINDOW, -0.05f}, {"roof city street town balcony tower", ROOF, -0.30f}, {"beach shore coast sand", BEACH, 0.08f},
    {"boat ship deck raft", BOAT, -0.05f}, {"cliff rock lighthouse", CLIFF, 0.32f}, {"air plane above bird cloud balloon", AIR, 0.52f}, {"space orbit star", SPACE, -1.6f},
    {"forest wood tree", FOREST, -0.12f}, {"valley canyon", VALLEY, -0.10f}, {"mountain peak top", MOUNTAIN, -0.55f}, {"river stream bridge", RIVER, 0.12f},
    {"water lake pond ice", LAKE, -0.15f}, {"sea ocean wave", WATER, -0.45f}, {"hill field meadow grass ground", HILL, -0.35f}};
  for (auto &p : PLACES) if (says(place.is, p.names)) { S.place = p.is, S.horizon = p.horizon; return; }
}
//= sky
void sky(Word time, ...) {
  static const struct { const char *names; vec4f top, low; float dark; } SKIES[] = {
    {"space black", {0.01f, 0.01f, 0.03f, 1}, {0.05f, 0.03f, 0.11f, 1}, 1}, {"midnight night dark star moon", {0.02f, 0.04f, 0.14f, 1}, {0.12f, 0.20f, 0.42f, 1}, 0.85f},
    {"dusk twilight", {0.09f, 0.10f, 0.32f, 1}, {0.80f, 0.40f, 0.52f, 1}, 0.6f}, {"sunset evening gold red orange fire", {0.30f, 0.17f, 0.42f, 1}, {1.00f, 0.50f, 0.20f, 1}, 0.35f},
    {"dawn sunrise morning pink", {0.38f, 0.50f, 0.80f, 1}, {1.00f, 0.76f, 0.62f, 1}, 0.2f}, {"storm thunder lightning rain grey gray overcast", {0.13f, 0.16f, 0.21f, 1}, {0.42f, 0.48f, 0.53f, 1}, 0.5f},
    {"winter snow fog white cloud mist", {0.55f, 0.64f, 0.76f, 1}, {0.88f, 0.90f, 0.94f, 1}, 0.1f}, {"green aurora northern", {0.02f, 0.07f, 0.13f, 1}, {0.08f, 0.28f, 0.30f, 1}, 0.85f},
    {"noon day clear blue bright summer", {0.14f, 0.42f, 0.84f, 1}, {0.68f, 0.86f, 0.98f, 1}, 0}};
  for (auto &s : SKIES) if (says(time.is, s.names)) { S.top = s.top, S.low = s.low, S.dark = s.dark; return; }
}
//= .
static vec4f thing(float x, float y, float size) { return {drawn::clamp(x, -1.1f, 1.1f) * 1.6f, share(y), share(size, 0.08f), 1}; }
static vec4f *about; static bool named, sunny; // what was asked for; whether the next call is it; whether it is the sun
void asked(const char *name) { named = strstr(" fire house castle lighthouse bridge train balloon whale boat animal ", (std::string(" ") + name + " ").c_str()), sunny |= !strcmp(name, "sun"); }
static void isAbout(vec4f *it) { if (std::exchange(named, false) && !about) about = it, it->z = std::max(it->z, 0.42f); }
static void add(vec4f *things, float &count, float x, float size, float kind = 1) { if (count < 3) things[(int)count] = thing(x, 0, size), things[(int)count].w = kind, isAbout(&things[(int)count++]); }
//= stars
void stars(Number amount, ...) { S.stars = share(amount.is); }
//= moon
void moon(Number x, Number y, Number size, ...) { S.moon = thing(x.is, y.is, size.is); }
//= sun
void sun(Number x, Number y, Number size, ...) { S.sun = thing(x.is, y.is, size.is); }
//= clouds
void clouds(Number amount, ...) { S.clouds = share(amount.is); }
//= aurora
void aurora(Number amount, Word colour, ...) { S.aurora = share(amount.is, 0.2f), S.auroraIs = ::colour(colour.is, {0.15f, 0.70f, 0.35f, 1}); }
//= galaxy
void galaxy(Number x, Number y, Number size, ...) { S.galaxy = thing(x.is, y.is, size.is); }
//= hills
void hills(Number height, ...) { S.hills = share(height.is, 0.1f); }
//= trees
void trees(Number amount, ...) { S.trees = share(amount.is, 0.1f); }
//= sea
void sea(Number waves, Word colour, ...) { S.sea = share(waves.is), S.seaIs = ::colour(colour.is, {0.10f, 0.32f, 0.70f, 1}), S.hasSea = 1; }
//= fire
void fire(Number x, Number size, ...) { add(S.fires, S.fireCount, x.is, size.is); }
//= house
void house(Number x, Number size, ...) { add(S.houses, S.houseCount, x.is, size.is); }
//= castle
void castle(Number x, Number size, ...) { add(S.others, S.otherCount, x.is, size.is, CASTLE); }
//= lighthouse
void lighthouse(Number x, Number size, ...) { add(S.others, S.otherCount, x.is, size.is, LIGHTHOUSE); }
//= bridge
void bridge(Number x, Number size, ...) { add(S.others, S.otherCount, x.is, size.is, BRIDGE); }
//= train
void train(Number x, Number size, ...) { add(S.others, S.otherCount, x.is, size.is, TRAIN); }
//= balloon
void balloon(Number x, Number y, Number size, ...) { add(S.others, S.otherCount, x.is, size.is, BALLOON), S.others[(int)S.otherCount - 1].y = share(y.is, 0.25f); }
//= whale
void whale(Number x, Number size, ...) { if (!S.hasSea) sea(0.3f); add(S.others, S.otherCount, x.is, size.is, WHALE); }
//= animal
void animal(Word like, Number x, Number size, ...) {
  if (S.animalCount >= 3) return; char low[256]; size_t n = 0; for (; like.is[n] && n < 255; n++) low[n] = (char)tolower((unsigned char)like.is[n]);
  low[n] = 0; const auto has = [&](const char *word) { return strstr(low, word) != nullptr; }; vec4f *a = S.animals + (int)S.animalCount++ * 5;
  // All its legs together: "two legs, wings, four legs" are six.
  float legs = 0; static const char *COUNTS[] = {"two", "four", "six", "eight"}; for (int i = 0; i < 4; i++) for (const char *at = low; (at = strstr(at, COUNTS[i])); at++) { const char *leg = strstr(at, "leg"), *comma = strchr(at, ','); if (leg && (!comma || leg < comma)) legs += 2.0f * (float)(i + 1); }
  legs = std::min(legs, 8.0f); const bool insect = legs > 4 || has("feeler") || has("antenn");
  const vec4f is = has("black") ? vec4f(0.13f, 0.13f, 0.17f, 1) : has("brown") ? vec4f(0.47f, 0.29f, 0.16f, 1) : has("grey") || has("gray") ? vec4f(0.46f, 0.47f, 0.50f, 1) : colour(low, {0.50f, 0.36f, 0.24f, 1});
  a[0] = thing(x.is, 0, size.is), a[1] = {is.x, is.y, is.z, has("spot") || has("stripe") ? 1.0f : 0.0f};
  a[2] = {insect ? std::max(legs, 6.0f) : legs, has("short legs") ? 0.20f : has("long legs") ? (legs == 2 ? 0.30f : 0.42f) : 0.31f, has("long neck") ? 1.0f : has("hoo") && !has("short neck") ? 0.45f : 0.0f, has("heavy") || has("huge body") || has("big body") || has("large body") || has("round body") || has("thick") || has("wool") ? 1.0f : 0.0f};
  a[3] = {has("long ears") ? 3.0f : has("big ears") || has("large ears") || has("huge ears") ? 2.0f : has("ears") ? 1.0f : 0.0f, has("antler") ? 2.0f : has("one horn") || has("single horn") || has("one long horn") ? 3.0f : has("no horn") ? 0.0f : has("horn") ? 1.0f : 0.0f,
    has("no tail") ? 0.0f : has("bushy") ? 3.0f : has("long tail") || has("big tail") ? 2.0f : 1.0f, has("trunk") ? 2.0f : has("beak") ? 1.0f : has("long snout") || has("long mouth") ? 3.0f : has("whisker") ? 4.0f : has("sting") ? 5.0f : 0.0f};
  a[4] = {has("no wing") ? 0.0f : has("small wing") || has("tiny wing") || has("sting") ? 1.0f : has("wing") ? 2.0f : 0.0f, has("hump") ? 1.0f : 0.0f, has("wool") ? 3.0f : has("spike") || has("scale") ? 2.0f : has("mane") ? 1.0f : 0.0f, has("large eyes") || has("big eyes") || has("round eyes") ? 1.0f : 0.0f};
  isAbout(a);
  if (!low[0]) a[1].w = -1; // not known yet: its shadow waits
  if (legs == 0 && has("fin") && !S.hasSea) sea(0.3f);
}
void animalAs(const char *looks, Number x, Number size, ...) { animal(looks, x, size); }
void animalAs(const char *looks, Number x, Number y, Number size, ...) { const int i = (int)S.animalCount; animal(looks, x, size); if ((int)S.animalCount > i && S.animals[5 * i + 4].x > 0) S.animals[5 * i].y = std::clamp(y.is, 0.0f, 0.8f); }
void animalAs(const char *looks, const char *colour, Number x, Number size, ...) { animal(looks[0] ? (std::string(colour) + ", " + looks).c_str() : looks, x, size); }
//= desert
void desert(Number, ...) { S.sand = 1; }
//= boat
void boat(Number x, Number size, ...) { add(S.boats, S.boatCount, x.is, size.is); }
//= flowers
void flowers(Number amount, Word colour, ...) { S.flowers = share(amount.is, 0.1f), S.flowersAre = ::colour(colour.is, {0.95f, 0.45f, 0.65f, 1}); }
//= mist
void mist(Number amount, ...) { S.mist = share(amount.is); }
//= rain
void rain(Number amount, ...) { S.rain = share(amount.is, 0.1f); }
//= snow
void snow(Number amount, ...) { S.snow = share(amount.is, 0.1f); }
//= drops
void drops(Number amount, ...) { S.drops = share(amount.is, 0.2f); }

//= .
// What goes without saying: a boat floats, of rain and snow the stronger falls, and a window in the rain has drops on it.
static void settle() {
  const auto at = [](float place) { return S.place == place; };
  if (!S.hasSea && (S.boatCount || at(BEACH) || at(BOAT) || at(WATER) || at(LAKE) || at(RIVER))) sea(at(LAKE) || at(RIVER) ? 0.1f : 0.35f);
  (S.snow >= S.rain ? S.rain : S.snow) = 0;
  if (at(WINDOW) && S.rain > 0 && S.drops <= 0) S.drops = 0.5f + 0.5f * S.rain;
  if (at(MOUNTAIN)) S.hills = 1;
  if (S.sand && !S.hills) S.hills = 0.22f; // its dunes
  if (S.dark > 0.8f && S.stars <= 0 && S.clouds < 0.4f) S.stars = 0.25f;
  if (about) S.horizon = at(SPACE) ? -0.55f : at(ROOF) ? 0 : at(AIR) ? 0.30f : S.horizon;
  if (!at(SPACE)) S.horizon += own(25, -0.08f, 0.08f);
  // One light is enough: by day and at sunset the sun, at night the moon.
  if (S.sun.w && S.moon.w) (S.dark > 0.5f && !sunny ? S.sun : S.moon).w = 0;
  // Trunks stand left and right of a clearing, and what is in a forest or a valley stands where one sees it.
  S.middle = own(26, -0.5f, 0.5f), S.wide = at(VALLEY) ? own(27, 0.10f, 0.45f) : own(27, 0.45f, 0.75f);
  const float apart = own(28, 0.24f, 0.55f);
  for (int k = 0; k < 8; k++) { const float out = S.wide + apart * ((float)(k / 2) + 0.5f * own(30 + k, 0, 1)); S.trunks[k] = {S.middle + (k % 2 ? out : -out), own(40 + k, 0.04f, 0.15f), own(50 + k, -0.08f, 0.08f), 1}; }
  if (at(FOREST) || at(VALLEY)) { const auto seen = [](float x) { return drawn::clamp(x, S.middle - S.wide * 0.6f, S.middle + S.wide * 0.6f); }; for (vec4f *t : {S.fires, S.houses, S.boats, S.others}) for (int i = 0; i < 3; i++) t[i].x = seen(t[i].x); for (int i = 0; i < 3; i++) S.animals[5 * i].x = seen(S.animals[5 * i].x); }
  // A river's boats sail in its middle and its houses stand on the bank (things.wgsl draws it so), and no boat lies in front of a house.
  const auto river = [](float under) { return own(11, -0.6f, 0.6f) * (1 - under) + own(12, 0.10f, 0.45f) * sinf(under * own(13, 2, 6)) * under; };
  if (at(RIVER)) for (vec4f &h : S.houses) { const float out = 0.32f + 0.62f * (0.22f + 0.55f * h.z), x = river(0.10f); h.x = h.x < x ? std::min(h.x, x - out) : std::max(h.x, x + out); }
  for (vec4f &b : S.boats) {
    const float half = 0.36f * (0.25f + 0.65f * b.z); if (at(RIVER)) b.x = river(0.05f + 0.16f * (0.25f + 0.65f * b.z));
    else for (int i = 0; i < (int)S.houseCount; i++) { const vec4f &h = S.houses[i]; const float out = half + 0.62f * (0.22f + 0.55f * h.z) + 0.05f; if (fabsf(b.x - h.x) < out) b.x = h.x > 0 ? h.x - out : h.x + out; }
  }
  // Feet stand in the near half of the land, at the beach on the dry sand. An animal is as large as is said, and what was
  // asked for at least a quarter of the picture's height.
  S.stand = at(BEACH) ? -0.66f : at(AIR) || at(CLIFF) ? std::min(S.horizon - 0.2f, -0.10f) : S.horizon - 0.2f;
  float half = 0;
  for (int i = 0; i < (int)S.animalCount; i++) {
    vec4f *a = S.animals + 5 * i; const vec4f legs = a[2], head = a[3]; const bool two = legs.x == 2, fish = legs.x == 0 && S.hasSea; const float ry = legs.w > 0 ? 0.215f : 0.15f;
    const float tall = fish ? 0.5f : legs.x == 0 ? 0.33f : legs.x > 4 ? (a[4].x > 0 ? 1.0f : 0.45f) : legs.y + 1.2f * ry + (two ? 0.17f + 0.33f * legs.z : 0.05f + 0.44f * legs.z) + (head.y || head.x == 3 ? 0.3f : 0.1f);
    a[0].w = std::min(std::max(0.34f + 0.50f * a[0].z, a == about ? 0.50f / tall : 0), std::max(0.4f, (0.95f - S.stand) / tall)); if (a == about) half = a[0].w * (two ? 0.45f : legs.x > 4 ? 0.6f : 0.85f), S.about = ANIMAL;
  }
  const auto wide = [&](const vec4f *t) -> float { // half of it
    const auto in = [&](const vec4f *all, int many) { return t >= all && t < all + many; }; if (in(S.fires, 3)) return 0.42f * firesize(t->z); if (in(S.houses, 3)) return 0.75f * (0.22f + 0.55f * t->z); if (in(S.boats, 3)) return 0.5f * (0.25f + 0.65f * t->z);
    if (in(S.animals, 15)) return 0.85f * t->w; return (t->w == TRAIN ? 0 : t->w == LIGHTHOUSE ? 0.3f : t->w == BALLOON ? 0.45f : 1.0f) * sized(*t);
  };
  if (about) {
    vec4f &it = *about; if (!S.about) half = wide(about), S.about = about < S.houses ? FIRE : about < S.boats ? HOUSE : about < S.others ? SAIL : OTHER;
    // In the picture, off the rock at its side and off the river; trunks and walls leave its place free, and nothing stands before it.
    const float most = std::max(0.0f, (at(WINDOW) ? 1.28f : 1.5f) - half); if (at(CLIFF)) it.x = own(17, 0, 1) > 0.5f ? std::min(it.x, 0.35f - half) : std::max(it.x, half - 0.35f);
    if (at(RIVER) && S.about == ANIMAL && S.animals[2].x > 0) { const float x = river(0.2f), out = 0.45f * half + 0.35f; it.x = it.x < x ? std::min(it.x, x - out) : std::max(it.x, x + out); }
    it.x = std::clamp(it.x, -most, most); S.wide = std::max(S.wide, fabsf(it.x - S.middle) + half * 0.9f);
    for (vec4f &t : S.trunks) if (const float out = half + 0.12f; at(FOREST) && fabsf(t.x - it.x) < out) t.x = t.x < it.x ? it.x - out : it.x + out;
    const auto aside = [&](vec4f *all, int count, int each) { for (int i = 0; i < count; i++) { vec4f &t = all[each * i]; const float out = half + wide(&t); if (&t == about || !wide(&t) || fabsf(t.x - it.x) >= out) continue; const float side = t.x < it.x ? -1.0f : 1.0f, x = it.x + side * out; t.x = fabsf(x) < 1.45f ? x : it.x - side * out; } };
    if (half) aside(S.fires, (int)S.fireCount, 1), aside(S.houses, (int)S.houseCount, 1), aside(S.others, (int)S.otherCount, 1), aside(S.animals, (int)S.animalCount, 5); if (half && !at(RIVER)) aside(S.boats, (int)S.boatCount, 1);
    // A fire takes the nearest place where it stands before nothing else.
    for (int i = 0; i < (int)S.fireCount; i++) {
      vec4f &t = S.fires[i]; const auto free = [&](float x) { const auto off = [&](const vec4f *all, int count, int each) { for (int k = 0; k < count; k++) if (fabsf(all[each * k].x - x) < wide(&all[each * k]) + wide(&t)) return false; return true; }; return off(S.houses, (int)S.houseCount, 1) && off(S.animals, (int)S.animalCount, 5) && off(S.boats, (int)S.boatCount, 1) && off(S.others, (int)S.otherCount, 1); };
      if (&t != about) for (int k = 0; k < 60; k++) if (const float x = t.x + (k % 2 ? 0.05f : -0.05f) * (float)((k + 1) / 2); fabsf(x) < 1.4f && free(x)) { t.x = x; break; }
    }
  }
  // A fire stands on the ground: on its bank in the water, on the square in front of the houses, on the dry sand, else in the near grass.
  for (int i = 0; i < 3; i++) S.fires[i].y = at(ROOF) || at(BEACH) ? -0.80f : S.hasSea ? S.horizon - 0.12f : std::min(S.horizon - 0.22f, -0.42f);
}

int main(int many, char **name) {
  int number = 0; for (const char *c = many > 1 ? name[1] : ""; *c; c++) number = (number * 31 + *c) & 0xffff;
  for (float t; scanf("%f", &t) == 1;) {
    S = Scene(), S.time = t, S.number = (float)number, about = nullptr, named = sunny = false, from("hill"), sky("noon"), picture(t), settle();
    for (size_t i = 0; i < sizeof S; i++) printf("%02x", ((const unsigned char *)&S)[i]);
    puts(""), fflush(stdout);
  }
  return 0;
}
