/* The machines: each is a process, each cable a pipe between two of them, and the wall shows the bytes that reach it. What is broken here breaks there: a blow
 * kills the process, a cut cable ends what its reader reads; and a process killed from any shell bursts its machine here. Part of furor.c. */
#pragma once
#include "cable.h"
#include <signal.h>
#include <sys/stat.h>
#define OFFICE "/tmp/office"
enum { MACHINES = 2, WALL = MACHINES, NOBODY = -1, MOST_CABLES = 32, MOST_LINKS = 128, HOLDS = 1 << 16, WALL_WIDE = 320, WALL_HIGH = 180, WALL_BYTES = WALL_WIDE * WALL_HIGH * 3 };
static const float LINK = 0.07f, THICK = 0.012f;
static struct machine {
  const char *name, *first; char line[200]; box *runs; /* What it runs stands in the file NAME in OFFICE; whoever writes another line there has another program in it. */
  int solid, thing, board, lamp, plate; vec in, out; /* Its sockets, in its own frame. */
  float hurt; int pid, burst, since; vec heart; /* SINCE: the step it burst in, and where. */ atomic_int ended; /* The code it ended with, plus one. */
} machines[MACHINES] = {{.name = "left", .first = "flight"}, {.name = "right", .first = "amber"}};
/* LINKS: bodies from the source's end to the reader's; joint i lies before link i, the last behind them all. */
typedef struct { int count, links[MOST_LINKS], thing, from, to; b3JointId joint[MOST_LINKS + 1]; int joined[MOST_LINKS + 1]; char *held; int at, size, over, settles; float fuse; /* FUSE: the end of the reader runs up the cable as a spark, so many links from the source; when it is there the pipe closes, and the writer dies of its next byte. Cut before it, the writer lives. */ /* SETTLES: until this step a new joint draws together. */ atomic_llong moved; } cable;
static cable cables[MOST_CABLES]; static int cable_count;
static struct { int solid, thing, bars, frame, broken, fell; vec in[2]; int dot, met; atomic_int low, top; float spare; } wall_;
static int swing_hits; /* All that breaks counts as a blow: it can be seen again and put back. */
static pthread_mutex_t wires = PTHREAD_MUTEX_INITIALIZER; /* Who runs, who is joined to whom, and the bytes between them. */
static atomic_llong calls_; /* Reads and writes of pipes, for -v. */
static int reader_gone = NOBODY; /* The machine or the wall whose end last sent a spark up its cable. */
static struct { int cable, sink, late; } carried_end = {.cable = NOBODY}; /* SINK: the end that wants a reader. */

static void other_boxes(void), processes_read(void), desk_says(const char *text, int count);
static atomic_int refused, refusal; /* A machine whose program did not start, plus one; and the error. */
/* The wall: the next byte is the next dot's next colour, whatever it means; only a picture's head sets it back to the first. */
static uint8_t *wall_dots(void) { return (uint8_t *)&cell_rows[MOST_CELLS]; }
static void wall_reads(const char *bytes, int count) {
  static const char head[] = "P6\n320 180\n255\n"; uint8_t *dots = wall_dots(); static int bright; int low = wall_.dot / 3 / WALL_WIDE, top = low;
  for (int i = 0; i < count; i++) {
    if (bytes[i] == head[wall_.met]) { if (++wall_.met == sizeof head - 1) { wall_.met = wall_.dot = low = 0; continue; } } else wall_.met = bytes[i] == 'P';
    dots[wall_.dot / 3 * 4 + wall_.dot % 3] = bytes[i]; const int row = wall_.dot / 3 / WALL_WIDE; if (row > top) top = row;
    bright += (uint8_t)bytes[i]; if (++wall_.dot % (WALL_WIDE * 3) == 0) hummed[(hums + 1) % 8192] = bright / (WALL_WIDE * 3 * 255.f), hums++, bright = 0;
    if (wall_.dot == WALL_BYTES) wall_.dot = low = 0;
  }
  if (low < wall_.low) wall_.low = low;
  if (top >= wall_.top) wall_.top = top + 1;
}
static int others_feed(int c, int to) { for (int i = 0; i < cable_count; i++) if (i != c && cables[i].to == to && cables[i].from != NOBODY && !cables[i].over) return 1; return 0; }
static void starts(int m);
/* What stands in a machine's file: another line is another program. */
static void lines_read(void) {
  for (int m = 0; m < MACHINES; m++) {
    struct machine *a = &machines[m]; char path[64], line[200] = ""; snprintf(path, sizeof path, OFFICE "/%s", a->name); FILE *f = fopen(path, "r"); if (!f) continue;
    if (!fgets(line, sizeof line, f)) line[0] = 0;
    fclose(f), line[strcspn(line, "\n")] = 0; if (line[0] && strcmp(line, a->line)) strcpy(a->line, line), starts(m);
  }
}
static void lines_put(void) {
  mkdir(OFFICE, 0777);
  for (int m = 0; m < MACHINES; m++) { char path[64]; snprintf(path, sizeof path, OFFICE "/%s", machines[m].name), strcpy(machines[m].line, machines[m].first); FILE *f = fopen(path, "w"); if (f) fprintf(f, "%s\n", machines[m].line), fclose(f); }
}
/* As fast as the wall shows thirty pictures a second; whoever writes faster waits. */
static void *carry_bytes(void *unused) {
  double before = now(), read = before;
  for (;;) {
    pthread_mutex_lock(&wires); if (now() - read > 0.2) read = now(), lines_read(), processes_read();
    const double t = now(); wall_.spare = fminf(WALL_BYTES / 4.f, wall_.spare + (float)(t - before) * 30 * (WALL_BYTES + 15)), before = t;
    for (int i = 0; i < MACHINES; i++) if (machines[i].runs && box_turn(machines[i].runs)) {
      box_state s; box_look(machines[i].runs, &s), machines[i].ended = s.code + 1;
      char told[256]; desk_says(told, snprintf(told, sizeof told, "%s: %.180s has ended with %d\n", machines[i].name, machines[i].line, s.code));
    }
    long went = 1; for (int round = 0; round < 3 && went; round++) for (int i = went = 0; i < cable_count; i++) { /* Again only while bytes went: every try is a call of the kernel that takes the pictures too. */
      cable *c = &cables[i]; if (!c->held) continue;
      if (c->from != NOBODY && !c->over && c->at + c->size < HOLDS) {
        const long got = box_take(machines[c->from].runs, c->held + c->at + c->size, HOLDS - c->at - c->size); calls_++; if (got < 0) c->over = 1; else c->size += got, went += got;
      }
      long put = 0;
      if (c->to == WALL) { put = fminf(c->size, wall_.spare); if (wall_.broken) put = 0; else if (put > 0) wall_reads(c->held + c->at, put), wall_.spare -= put; }
      else if (c->to != NOBODY && c->size) put = box_put(machines[c->to].runs, c->held + c->at, c->size), calls_++;
      /* A machine whose program has ended may get another: until then the bytes wait. */
      if (put > 0) went += put, c->at += put, c->size -= put, c->moved += put;
      if (c->size == 0) c->at = 0; else if (c->at > HOLDS / 2) memmove(c->held, c->held + c->at, c->size), c->at = 0;
      if (c->over && !c->size && c->to >= 0 && c->to < WALL && !others_feed(i, c->to)) box_no_input(machines[c->to].runs);
    }
    other_boxes(), pthread_mutex_unlock(&wires), nanosleep(&(struct timespec){0, 5000000}, NULL);
  }
  return unused;
}

static vec link_end(int solid_, int end) { return onto(&solids[solid_], at3(0, end ? LINK / 2 : -LINK / 2, 0)); }
static void join(cable *c, int i, int a, vec at_a, int b, vec at_b) { /* Joint I of C; the points in the bodies' own frames. */
  b3SphericalJointDef def = b3DefaultSphericalJointDef();
  def.base.bodyIdA = solids[a].id, def.base.bodyIdB = solids[b].id, def.base.localFrameA = (b3Transform){b3(at_a), {{0, 0, 0}, 1}}, def.base.localFrameB = (b3Transform){b3(at_b), {{0, 0, 0}, 1}};
  if (i > 0 && i < c->count) def.enableSpring = 1, def.hertz = 2.2f, def.dampingRatio = 1.2f, def.targetRotation = (b3Quat){{0, 0, 0}, 1}; /* It would rather be straight. */
  c->joint[i] = b3CreateSphericalJoint(world, &def), c->joined[i] = 1;
}
static void join_links(cable *c, int i) { join(c, i, c->links[i - 1], at3(0, LINK / 2, 0), c->links[i], at3(0, -LINK / 2, 0)); }
static vec socket_of(int who, int in, vec near_) { return who == WALL ? wall_.in[near_.x > 0] : in ? machines[who].in : machines[who].out; }
static int body_of(int who) { return who == WALL ? wall_.solid : machines[who].solid; }
static void plug(cable *c, int sink, int who) {
  const vec at = link_end(c->links[sink ? c->count - 1 : 0], sink);
  if (sink) join(c, c->count, c->links[c->count - 1], at3(0, LINK / 2, 0), body_of(who), socket_of(who, 1, at)), c->to = who;
  else join(c, 0, body_of(who), socket_of(who, 0, at), c->links[0], at3(0, -LINK / 2, 0)), c->from = who;
}
static void rope_meets(int s, uint64_t whom) { b3Shape_SetFilter(cells[solids[s].cells[0]].shape, (b3Filter){.categoryBits = 128, .maskBits = whom, .groupIndex = 0}, true); }
enum { ALL_BUT_THIN = ~(128 | 4 | 2), ONLY_FIXED = 32 };
static void calm_rope(int s) { b3Body_SetLinearDamping(solids[s].id, 0.5f), b3Body_SetAngularDamping(solids[s].id, 2.5f), rope_meets(s, (uint64_t)(int64_t)ALL_BUT_THIN); } /* It lets itself through, and paper and splinters. */
/* In a hand it is not to catch on the furniture. */
static void take_end(int c, int sink) { carried_end.cable = c, carried_end.sink = sink, carried_end.late = 0; for (int i = 0; i < cables[c].count; i++) rope_meets(cables[c].links[i], ONLY_FIXED); }
static void let_end_go(void) { cable *c = &cables[carried_end.cable]; carried_end.cable = NOBODY; for (int i = 0; i < c->count; i++) rope_meets(c->links[i], (uint64_t)(int64_t)ALL_BUT_THIN); }
/* A cable of so many metres hangs from socket to socket. */
static void hang(int from, int to, float metres) {
  cable *c = &cables[cable_count++]; const vec a = onto(&solids[body_of(from)], socket_of(from, 0, at3(0, 0, 0))), b = onto(&solids[body_of(to)], socket_of(to, 1, a)); const int count = (int)(metres / LINK);
  *c = (cable){.count = count, .from = from, .to = to, .held = c->held ? c->held : malloc(HOLDS), .thing = begin_thing(29, 1, 0.05f, 0.05f, 0.055f, 0.6f)}; things[c->thing].round = 2, things[c->thing].paint_at = at3(0, 0, 0);
#define HANGS(T, SAG) add(add(a, scale(sub(b, a), T)), at3(0, -4 * (SAG) * (T) * (1 - (T)), 0))
  float low = 0, high = metres; /* How deep a bow is as long as that. */
  for (int k = 0; k < 24; k++) { const float sag = (low + high) / 2; float l = 0; for (int i = 0; i < 200; i++) l += length_of(sub(HANGS((i + 1) / 200.f, sag), HANGS(i / 200.f, sag))); if (l > count * LINK) high = sag; else low = sag; }
  float t = 0; vec at = a;
  for (int i = 0; i < count; i++) {
    vec next = b; for (; t < 1; t += 0.0004f) { next = HANGS(t, low); if (length_of(sub(next, at)) >= LINK) break; }
    const vec way = unit(sub(next, at)), x = unit(cross(way, fabsf(way.z) < 0.9f ? at3(0, 0, 1) : at3(1, 0, 0))); float turn[4], ring[8][2]; turn_from(x, way, cross(x, way), turn);
    for (int k = 0; k < 8; k++) ring[k][0] = cosf(k * 0.785398f) * THICK, ring[k][1] = sinf(k * 0.785398f) * THICK;
    const int s = c->links[i] = new_solid(add(at, scale(way, LINK / 2)), turn, 0, (vec){0}, (vec){0});
    along = (i + 0.5f) * LINK, add_cell(s, c->thing, RUBBER, bar_hull(ring, 8, 1, -LINK / 2 - 0.003f, LINK / 2 + 0.003f)), calm_rope(s), at = add(at, scale(way, LINK));
  }
  along = 0; for (int i = 1; i < count; i++) join_links(c, i);
  plug(c, 0, from), plug(c, 1, to); for (int i = 0; i < count; i++) end_solid(c->links[i]);
}
/* Where it is cut before link I the bytes stop: its reader's input has ended, and what the writer writes stays in its half until somebody takes it. */
static void sever(int which, int i) {
  cable *c = &cables[which]; if (i < 0 || i > c->count) return;
  crackles = c->from == NOBODY ? 0.2f : 0.7f;
  if (c->joined[i] && b3Joint_IsValid(c->joint[i])) b3DestroyJoint(c->joint[i], true);
  c->joined[i] = 0; const int to = c->to, from = c->from; if (i < c->count && c->fuse >= i) c->fuse = 0;
  pthread_mutex_lock(&wires);
  if (i == 0) { c->from = NOBODY; if (from != NOBODY && !c->over) box_no_reader(machines[from].runs); }
  else {
    c->to = NOBODY;
    if (i < c->count && cable_count < MOST_CABLES) {
      cable *d = &cables[cable_count++]; char *had = d->held; *d = (cable){.count = c->count - i, .from = NOBODY, .to = to, .held = had ? had : malloc(HOLDS), .over = 1, .thing = begin_thing(29, 1, 0.05f, 0.05f, 0.055f, 0.6f)};
      memcpy(d->links, c->links + i, d->count * sizeof *d->links), memcpy(d->joint + 1, c->joint + i + 1, d->count * sizeof *d->joint), memcpy(d->joined + 1, c->joined + i + 1, d->count * sizeof *d->joined);
      things[d->thing].round = 2, thing_row_of(d->thing); for (int k = 0; k < d->count; k++) { const int cell = solids[d->links[k]].cells[0]; cells[cell].thing = d->thing, row_of(cell); }
      c->count = i;
    }
  }
  if (to >= 0 && to < WALL && !others_feed(-1, to)) box_no_input(machines[to].runs);
  pthread_mutex_unlock(&wires);
}
static void starts(int m) { /* With the wires held. */
  struct machine *a = &machines[m]; if (a->burst) return;
  if (!a->runs) a->runs = box_make(41 + m);
  box_live(a->runs, a->line), a->ended = 0; box_state s; box_look(a->runs, &s), a->pid = s.pid, a->hurt = 0; if (a->line[0]) refusal = errno, refused = s.pid ? 0 : m + 1;
  for (int i = 0; i < cable_count; i++) if (cables[i].from == m) cables[i].over = 0;
}
/* The end carried meets what it fits: another loose end, or a socket. A machine that had ended runs again. */
static int meets_end(vec at, int cable_, int sink) {
  cable *c = &cables[cable_];
  for (int i = 0; i < cable_count; i++) {
    cable *d = &cables[i]; if (i == cable_ || !d->count || (sink ? d->from : d->to) != NOBODY || length_of(sub(link_end(d->links[sink ? 0 : d->count - 1], !sink), at)) > 0.16f) continue;
    cable *first = sink ? c : d, *last = sink ? d : c; if (first->count + last->count > MOST_LINKS) continue;
    pthread_mutex_lock(&wires);
    const int seam = first->count; memcpy(first->links + seam, last->links, last->count * sizeof *last->links), memcpy(first->joint + seam + 1, last->joint + 1, last->count * sizeof *last->joint), memcpy(first->joined + seam + 1, last->joined + 1, last->count * sizeof *last->joined);
    for (int k = 0; k < last->count; k++) { const int cell = solids[last->links[k]].cells[0]; cells[cell].thing = first->thing, row_of(cell); }
    first->fuse = 0, first->count += last->count, first->to = last->to, last->count = 0, last->from = last->to = NOBODY, last->size = 0, first->settles = step_now + 60, join_links(first, seam);
    const int to = first->to; if (to >= 0 && to < WALL) starts(to);
    pthread_mutex_unlock(&wires); return 1;
  }
  for (int m = 0; m <= (sink ? WALL : WALL - 1); m++) {
    if (m == WALL ? wall_.broken : machines[m].burst) continue;
    if (length_of(sub(onto(&solids[body_of(m)], socket_of(m, sink, at)), at)) > 0.26f) continue;
    int taken = 0; if (!sink) for (int i = 0; i < cable_count; i++) taken |= cables[i].from == m; /* Many may write into one pipe; one reads. */
    if (taken) continue;
    pthread_mutex_lock(&wires); c->settles = step_now + 60, c->fuse = 0, plug(c, sink, m); if (m < WALL && (!sink || !others_feed(cable_, m))) starts(m); pthread_mutex_unlock(&wires); return 1;
  }
  return 0;
}
/* The loose end nearest to where one looks. */
static int loose_end(vec from, vec way, int *cable_, int *sink) {
  float best = 0.35f;
  for (int i = 0; i < cable_count; i++) for (int e = 0; e < 2; e++) {
    const cable *c = &cables[i]; if (!c->count || (e ? c->to : c->from) != NOBODY) continue;
    const vec to = sub(link_end(c->links[e ? c->count - 1 : 0], e), from); const float far = length_of(to), off = acosf(fminf(1, dot(to, way) / far)); if (far > 2.3f || off - (c->from != NOBODY ? 0.15f : 0) > best || off > 0.35f) continue; /* Rather the one in which bytes wait. */
    best = off - (c->from != NOBODY ? 0.15f : 0), *cable_ = i, *sink = e;
  }
  return best < 0.35f;
}
/* What the carried end would fit and one looks at: there the hand goes by itself. */
static int fits(int cable_, int sink, vec from, vec way, vec *there) {
  float best = 0.42f;
#define MAY(P) do { const vec p_ = (P), d_ = sub(p_, from); const float far_ = length_of(d_), off_ = acosf(fminf(1, dot(d_, way) / far_)); if (far_ < 2.2f && off_ < best) best = off_, *there = p_; } while (0)
  for (int i = 0; i < cable_count; i++) if (i != cable_ && cables[i].count && (sink ? cables[i].from : cables[i].to) == NOBODY) MAY(link_end(cables[i].links[sink ? 0 : cables[i].count - 1], !sink));
  for (int m = 0; m <= (sink ? WALL : WALL - 1); m++) if (!(m == WALL ? wall_.broken : machines[m].burst)) for (int k = 0; k < (m == WALL ? 2 : 1); k++) MAY(onto(&solids[body_of(m)], m == WALL ? wall_.in[k] : socket_of(m, sink, from)));
  return best < 0.42f;
}
static void clicks(vec at, float hard) { struck_hit(3, &(struck_thing){STRUCK_PLASTIC, STRUCK_LOOSE, {0.03f, 0.03f, 0.05f}}, NULL, 0, &(struck_thing){STRUCK_STEEL, STRUCK_HELD, {0.1f, 0.1f, 0.01f}}, NULL, hard, (float[]){at.x, at.y, at.z}, 0); }
static const float spark_[] = {1, 0.8f, 0.45f};
static void carry_end(vec eye_, vec way) { /* One step of the world: the hand draws it, as hard as a hand does. */
  if (carried_end.cable == NOBODY) return;
  if (step_now % 14 == 0) for (int m = 0; m <= (carried_end.sink ? WALL : WALL - 1); m++) if (!(m == WALL ? wall_.broken : machines[m].burst)) for (int k = 0; k < (m == WALL ? 2 : 1); k++) /* Where it could go it sparkles. */
    fling(onto(&solids[body_of(m)], m == WALL ? wall_.in[k] : socket_of(m, carried_end.sink, eye_)), at3(0, 0.3f, 0.3f), 5, 0.0016f, spark_, 1, 0.7f);
  cable *c = &cables[carried_end.cable]; const int s = c->links[carried_end.sink ? c->count - 1 : 0]; vec to = add(add(eye_, scale(way, 0.80f)), at3(0, -0.05f, 0)); fits(carried_end.cable, carried_end.sink, eye_, way, &to); const vec at = link_end(s, carried_end.sink), d = sub(to, at); const float far = length_of(d);
  if (far > 0.8f) { if (++carried_end.late > 100) { if (talks) fprintf(stderr, "  machines: the end slips from the hand, %.2f m behind at %.2f %.2f %.2f\n", far, at.x, at.y, at.z); let_end_go(); return; } } else carried_end.late = 0;
  b3Body_SetAwake(solids[s].id, true), b3Body_SetLinearVelocity(solids[s].id, b3(scale(d, fminf(16, 4.5f / fmaxf(0.01f, far))))), b3Body_SetAngularVelocity(solids[s].id, (b3Vec3){0, 0, 0});
  const int which = carried_end.cable, end = carried_end.sink; int mine[MOST_LINKS]; const int many = c->count; memcpy(mine, c->links, many * sizeof *mine);
  if (meets_end(at, which, end)) talks ? fprintf(stderr, "  machines: joined at %.2f %.2f %.2f\n", at.x, at.y, at.z) : 0, ({ carried_end.cable = NOBODY; for (int i = 0; i < many; i++) rope_meets(mine[i], (uint64_t)(int64_t)ALL_BUT_THIN); }), clicks(at, 2.4f), fling(at, at3(0, 0.6f, 0), 26, 0.0014f, spark_, 1, 1.6f);
}
static int machine_of(int thing_) { for (int i = 0; i < MACHINES; i++) if (machines[i].thing == thing_ || machines[i].board == thing_) return i; return NOBODY; }
static int cable_with(int cell, int *link) { for (int i = 0; i < cable_count; i++) if (cables[i].thing == cells[cell].thing) for (int k = 0; k < cables[i].count; k++) if (cables[i].links[k] == cells[cell].body) { *link = k; return i; } return NOBODY; }
/* The link nearest to the way from A to B, if within so many metres of it. */
static int cable_near(vec a, vec b, float within_, int *link, vec *at) {
  int best = NOBODY; const vec d = sub(b, a); const float l = dot(d, d);
  for (int i = 0; i < cable_count; i++) for (int k = 0; k < cables[i].count; k++) {
    const vec m = solids[cables[i].links[k]].at; const float t = fmaxf(0, fminf(1, dot(sub(m, a), d) / l)), far = length_of(sub(m, add(a, scale(d, t)))); if (far < within_) within_ = far, best = i, *link = k, *at = m;
  }
  return best;
}
/* A blow on a machine is one on its process. */
static void hurt_machine(int which, float hard) {
  const int m = machine_of(cells[which].thing); if (m == NOBODY || machines[m].burst) return;
  if ((machines[m].hurt += hard) >= 0.3f && machines[m].pid) kill(machines[m].pid, SIGKILL), talks ? fprintf(stderr, "  machines: %s, process %d, killed by a blow\n", machines[m].line, machines[m].pid) : 0;
}
static void lamp_shows(int m, float r, float g_, float b, float shine) { thing *t = &things[machines[m].lamp]; t->colour[0] = r, t->colour[1] = g_, t->colour[2] = b, t->shine = shine, thing_row_of(machines[m].lamp); }
/* What became of the processes since the last step. */
static void fuses_burn(void) {
  for (int i = 0; i < cable_count; i++) {
    cable *c = &cables[i]; if (!(c->fuse > 0) || c->from == NOBODY) continue;
    const vec at = solids[c->links[(int)fminf(c->fuse, c->count - 1)]].at; c->fuse -= 0.6f, crackles = fmaxf(crackles, 0.5f), fling(at, at3(0, 0.9f, 0), 7, 0.0018f, spark_, 1, 1.4f);
    if (c->fuse <= 0) { pthread_mutex_lock(&wires); if (!c->over) box_no_reader(machines[c->from].runs); c->over = 1, c->size = 0, pthread_mutex_unlock(&wires); if (talks) fprintf(stderr, "  machines: the spark is at %s\n", machines[c->from].line); }
  }
}
static void machines_on(void) {
  fuses_burn();
  for (int m = 0; m < MACHINES; m++) {
    struct machine *a = &machines[m]; const int ended = atomic_exchange(&a->ended, 0), ago = a->burst ? step_now - a->since : 999;
    if (a->pid && !a->burst && things[a->lamp].shine == 0) lamp_shows(m, 0.15f, 1, 0.3f, 5);
    if (ago < 260 && ago % 9 == 0) puff(add(a->heart, at3(0.06f * (any() - 0.5f), 0.05f + 0.0012f * ago, 0.06f * (any() - 0.5f))), 0.16f * (1 - ago / 260.f)); /* It smokes, and now and then it sparks. */
    if (ago < 150 && any() < 0.05f) fling(a->heart, at3(0, 1.5f, 0.3f), 24, 0.0015f, spark_, 1, 2), crackles = 0.4f; if (!ended || a->burst) continue;
    a->pid = 0; if (talks) fprintf(stderr, "  machines: %s has ended with %d\n", a->line, ended - 1);
    if (ended <= 128) { lamp_shows(m, 0.02f, 0.02f, 0.02f, 0); continue; } /* By itself: its light goes out. */
    swing_hits++, a->since = step_now, a->burst = 1, lamp_shows(m, 1, 0.05f, 0.02f, 5);
    solid *s = &solids[a->solid]; const vec at = onto(s, cells[s->cells[0]].middle), heart = from3(b3Body_GetWorldCenterOfMass(s->id));
    a->heart = heart, s->bond_count = 0, blown = 0, carries = 1, part(a->solid, heart, at3(0, 2.6f, 0.8f), 0.5f), carries = 0.06f;
    b3Body_SetLinearVelocity(solids[a->solid].id, (b3Vec3){0.6f * (any() - 0.5f), 1.6f, 0.9f}), b3Body_SetAngularVelocity(solids[a->solid].id, (b3Vec3){2 * any(), any() - 0.5f, 3 * (any() - 0.5f)});
    fling(heart, at3(0, 2.4f, 0.8f), 420, 0.0021f, spark_, 1, 2.2f), fling(heart, at3(0, 1.4f, 0.8f), 120, 0.004f, (float[]){0.03f, 0.10f, 0.05f}, 0, 1.6f); for (int k = 0; k < 4; k++) puff(add(heart, at3(0, 0.12f * k, 0)), 0.34f);
    struck_break(&(struck_thing){STRUCK_STEEL, STRUCK_LOOSE, {0.22f, 0.42f, 0.4f}}, 30, (float[]){at.x, at.y, at.z}, 0), shake_speed[1] += 0.7f, crackles = 1.6f;
    for (int i = 0; i < cable_count; i++) { if (cables[i].from == m) sever(i, 0); if (cables[i].to == m) { sever(i, cables[i].count); if (cables[i].from != NOBODY) cables[i].fuse = cables[i].count, reader_gone = m; } }
  }
  for (int i = 0; i < cable_count; i++) for (int k = 0; k <= cables[i].count && step_.awake; k++) /* What is pulled too hard tears. */
    if (cables[i].joined[k] && i != carried_end.cable && step_now > cables[i].settles && b3Joint_GetLinearSeparation(cables[i].joint[k]) > 0.06f) { if (talks) fprintf(stderr, "  machines: cable %d torn at link %d of %d\n", i, k, cables[i].count); sever(i, k); break; }
}
static void show_cables(double time) { /* The light in them goes as the bytes go; and where nothing comes any more, the wall shows the dot at which it stopped. */
  static int dot_was; static double came; static float stands; if (wall_.dot != dot_was) dot_was = wall_.dot, came = time;
  stands += ((time - came > 0.12) - stands) * 0.12f; thing_row *w = &thing_rows[wall_.thing]; w->colour[0] = dot_was / 3, w->spare = stands, TOUCH(fresh_things, wall_.thing, wall_.thing + 1);
  for (int i = 0; i < cable_count; i++) if (cables[i].count) { thing_row *r = &thing_rows[cables[i].thing]; r->spare = fmodf((float)(cables[i].moved % (long long)(WALL_BYTES * 30)) / (WALL_BYTES * 6.f), 1000), r->bends = 0, r->shine = cables[i].from == NOBODY ? 0 : 1, r->struck[0] = cables[i].to == NOBODY ? cables[i].links[cables[i].count - 1] : -1, r->struck[1] = cables[i].from == NOBODY ? cables[i].links[0] : -1; /* Its loose ends. */ TOUCH(fresh_things, cables[i].thing, cables[i].thing + 1); }
}

static int tower(vec at, struct machine *m) { /* A computer's case, its front towards +z, and what is in it. */
  const float w = 0.105f, h = 0.21f, d = 0.20f, th = 0.003f; const int s = begin_solid(0), t = m->thing = begin_thing(6, 1, 0.52f, 0.50f, 0.45f, 0.7f), b = m->board = begin_thing(4, 0, 0.02f, 0.13f, 0.06f, 0.6f), dark = begin_thing(4, 2, 0.02f, 0.02f, 0.023f, 0.8f), l = m->lamp = begin_thing(17, 2, 0.15f, 1, 0.3f, 5);
  things[t].bends = 1; const vec o = at3(at.x, at.y + h, at.z);
  add_cell(s, t, METAL, box_hull(at3(o.x - w + th, o.y, o.z), at3(th, h, d))), add_cell(s, t, METAL, box_hull(at3(o.x + w - th, o.y, o.z), at3(th, h, d)));
  add_cell(s, t, METAL, box_hull(at3(o.x, o.y + h - th, o.z), at3(w - 2 * th, th, d))), add_cell(s, t, METAL, box_hull(at3(o.x, o.y - h + th, o.z), at3(w - 2 * th, th, d))), add_cell(s, t, METAL, box_hull(at3(o.x, o.y, o.z - d + th), at3(w - 2 * th, h - 2 * th, th)));
  add_cell(s, t, METAL, box_hull(at3(o.x, o.y, o.z + d - th), at3(w - 2 * th, h - 2 * th, th)));
  add_cell(s, b, PLASTIC, box_hull(at3(o.x - w + 2 * th + 0.004f, o.y + 0.03f, o.z), at3(0.004f, 0.14f, 0.15f)));
  add_cell(s, dark, PLASTIC, box_hull(at3(o.x - 0.02f, o.y - h + 2 * th + 0.045f, o.z - 0.08f), at3(0.065f, 0.045f, 0.07f)));
  for (int i = 0; i < 2; i++) add_cell(s, dark, PLASTIC, box_hull(at3(o.x, o.y + 0.165f - 0.048f * i, o.z + d + 0.003f), at3(0.078f, 0.021f, 0.003f)));
  add_cell(s, l, PLASTIC, box_hull(at3(o.x + 0.06f, o.y - 0.02f, o.z + d + 0.004f), at3(0.022f, 0.010f, 0.004f)));
  /* On the board and in the cage: what flies when it bursts. */
  const int chip = begin_thing(4, 0, 0.015f, 0.015f, 0.018f, 0.9f), silver = begin_thing(14, 1, 0.55f, 0.56f, 0.58f, 1), green = begin_thing(4, 0, 0.03f, 0.22f, 0.08f, 0.7f); const float board = o.x - w + 2 * th + 0.008f;
  for (int i = 0; i < 4; i++) add_cell(s, green, PLASTIC, box_hull(at3(board + 0.016f, o.y + 0.10f, o.z + 0.02f + 0.022f * i), at3(0.016f, 0.055f, 0.0025f)));
  for (int i = 0; i < 6; i++) add_cell(s, chip, PLASTIC, box_hull(at3(board + 0.004f, o.y - 0.08f + 0.05f * (i / 2), o.z - 0.10f + 0.06f * (i % 2)), at3(0.004f, 0.016f, 0.018f)));
  add_cell(s, silver, METAL, box_hull(at3(board + 0.022f, o.y + 0.09f, o.z - 0.07f), at3(0.022f, 0.034f, 0.034f)));
  for (int i = 0; i < 2; i++) add_cell(s, silver, METAL, box_hull(at3(o.x + 0.03f, o.y - 0.10f + 0.045f * i, o.z + 0.10f), at3(0.050f, 0.013f, 0.072f)));
  m->plate = begin_thing(32, 2, m - machines, 0, 0, 0.6f), things[m->plate].paint_at = at3(o.x - 0.012f, o.y + 0.045f, o.z + d + 0.004f), things[m->plate].paint_half = at3(0.076f, 0.019f, 1);
  add_cell(s, m->plate, SCREEN, box_hull(things[m->plate].paint_at, at3(0.076f, 0.019f, 0.004f)));
  end_solid(s); return s;
}
enum { STAND_CM = 62 };
static void stand(vec at) { /* Of wood: with a leg sawn through it goes over, and what stands on it. */
  const int s = begin_solid(0), top = begin_thing(3, 0, 0.56f, 0.36f, 0.19f, 0.9f), leg = begin_thing(3, 1, 0.50f, 0.32f, 0.17f, 0.7f); const float w = 0.23f, d = 0.25f, high_ = STAND_CM / 100.f, t = 0.012f, l = 0.022f;
  add_cell(s, top, WOOD, box_hull(at3(at.x, high_ - t, at.z), at3(w, t, d))), add_cell(s, top, WOOD, box_hull(at3(at.x, 0.30f, at.z), at3(w - 2 * l, t, d - 2 * l)));
  for (int i = 0; i < 4; i++) {
    const float x = at.x + (i & 1 ? 1 : -1) * (w - l), z = at.z + (i & 2 ? 1 : -1) * (d - l);
    const int c = add_cell(s, leg, WOOD, box_hull(at3(x, high_ / 2 - t, z), at3(l, high_ / 2 - t, l))); put_bond(&solids[s], (bond){c, solids[s].cells[1], 0.0011f, at3(x, 0.30f, z), 0});
  }
  for (int i = -1; i < 2; i += 2) add_cell(s, leg, WOOD, box_hull(at3(at.x + i * (w - l), high_ - 2 * t - 0.03f, at.z), at3(0.008f, 0.03f, d - 2 * l)));
  end_solid(s);
}
static void build_machines(void) {
  pthread_mutex_lock(&wires);
  carried_end.cable = NOBODY, cable_count = 0, memset(wall_dots(), 0, WALL_WIDE * WALL_HIGH * 4), wall_.dot = wall_.met = wall_.broken = wall_.fell = 0, wall_.low = 0, wall_.top = WALL_HIGH;
  static const float at[MACHINES] = {-1.50f, 1.80f}, deep[MACHINES] = {-0.50f, -0.22f};
  for (int m = 0; m < MACHINES; m++) {
    struct machine *a = &machines[m]; stand(at3(at[m], 0, deep[m])), a->hurt = a->burst = 0, a->solid = tower(at3(at[m], STAND_CM / 100.f + 0.0005f, deep[m]), a);
    const vec o = at3(at[m], STAND_CM / 100.f + 0.0005f, deep[m]); a->in = add(o, at3(-0.107f, 0.10f, 0.12f)), a->out = add(o, m ? at3(0.02f, 0.422f, -0.10f) : at3(0.107f, 0.10f, 0.12f));
  }
  /* The wall's screen hangs from the ceiling by two bars. */
  const vec m = {0.55f, 1.90f, -1.80f}; const float w = 0.80f, h = 0.45f; const int s = wall_.solid = begin_solid(1), face = wall_.thing = begin_thing(30, 2, 0, 0, 0, 1), dark = begin_thing(4, 2, 0.018f, 0.018f, 0.020f, 0.8f), bars = wall_.bars = begin_thing(6, 1, 0.055f, 0.055f, 0.06f, 0.8f);
  things[face].paint_at = m, things[face].paint_half = at3(w, h, 1), things[face].front = 1, add_cell(s, face, SCREEN, box_hull(add(m, at3(0, 0, 0.005f)), at3(w, h, 0.005f)));
  for (int i = 0; i < 4; i++) for (int j = 0; j < 3; j++) add_cell(s, dark, PLASTIC, box_hull(at3(m.x + (i - 1.5f) * w / 2, m.y + (j - 1) * h * 2 / 3, m.z - 0.012f), at3(w / 4, h / 3, 0.012f)));
  for (int i = -1; i < 2; i += 2) {
    wall_.frame = i < 0 ? cell_count : wall_.frame, add_cell(s, dark, PLASTIC, box_hull(at3(m.x, m.y + i * (h + 0.008f), m.z - 0.002f), at3(w + 0.016f, 0.008f, 0.022f))), add_cell(s, dark, PLASTIC, box_hull(at3(m.x + i * (w + 0.008f), m.y, m.z - 0.002f), at3(0.008f, h, 0.022f)));
    const vec bar = at3(m.x + i * 0.55f, (m.y + CEILING) / 2 + 0.1f, m.z - 0.034f); const float half = (CEILING - m.y) / 2 + 0.1f; hold(bars, at3(bar.x, CEILING - 0.01f, bar.z), at3(0.02f, 0.01f, 0.02f)), add_cell(s, bars, METAL, box_hull(bar, at3(0.014f, half, 0.010f)));
  }
  for (int i = 0; i < 2; i++) wall_.in[i] = at3(m.x + (i ? 1 : -1) * w * 0.86f, m.y - h - 0.018f, m.z);
  hang(0, 1, 3.25f), hang(1, WALL, 2.5f);
  lines_put(); for (int i = 0; i < MACHINES; i++) starts(i);
  pthread_mutex_unlock(&wires);
  things[desk_screen].pattern = 31, thing_row_of(desk_screen);
  static int carries_; pthread_t pump; if (!carries_ && !pthread_create(&pump, NULL, carry_bytes, NULL)) carries_ = 1, pthread_detach(pump);
}
