// plain: the WGSL in a program, with ifs and loops in place of a block number.
//
// Mojo prints a kernel's control flow as `loop { switch bb { case N { ... bb = M; } } }`, which says any graph and which a
// graphics card runs badly: every thread goes round the loop for every block. This reads that graph back, finds its
// loops and what dominates what, and writes each block once, where it runs: a block with one way in stands where it is
// gone to; one with several stands after the ifs that lead there; a loop's exits stand after the loop. A way that must
// pass over a block that stands in between says so in `skip`. (Ramsey's "Beyond Relooper", ICFP 2022, with `skip` for the
// breaks out of several levels that WGSL does not have.)
// Every value stands there as a `var` at the kernel's top. One written once, and read only after that in the same braces,
// becomes a `let` where it is written: a quarter less text, and hundreds of variables for the browser to follow, not thousands.
//
// Usage, in a recipe after the program is linked:   SLOP cc -O2 plain.c -o plain && ./plain /usr/bin/PROGRAM
// It rewrites every kernel's text inside the program in place, a file of WGSL alone too, and prints a line for each. One
// it can't handle (a barrier, a switch of its own, a loop entered in two places, a text that would be longer) it leaves
// as it was and says "stays as it is"; it ends with 0 then, and with another number only where the file can't be used.
#include <ctype.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct { char *text; size_t size, room; } Text;
typedef struct { const char *from, *to; int next[8], count, last, dominator, order, waysIn; int *inLoop; } Block;
enum { FOLLOW, LOOP };
typedef struct { int kind, block, crossed, aimed, escapes[64], escaped; } Level;

static Block *blocks;
static int count, *orders, reached, failed;
static Level levels[512];
static int depth;
static Text out;

static void put(const char *text, size_t size) {
  if (out.size + size + 1 > out.room) out.text = realloc(out.text, out.room = (out.size + size) * 2 + 4096);
  memcpy(out.text + out.size, text, size);
  out.text[out.size += size] = 0;
}
static void say(const char *text) { put(text, strlen(text)); }
static void sayNumber(const char *format, int number) { char line[96]; snprintf(line, sizeof line, format, number); say(line); }

static int dominates(int a, int b) {
  while (blocks[b].order > blocks[a].order) b = blocks[b].dominator;
  return a == b;
}
static int back(int from, int to) { return blocks[to].order <= blocks[from].order; }

static void visit(int block, int *left, char *seen) {
  seen[block] = 1;
  for (int i = 0; i < blocks[block].count; i++)
    if (!seen[blocks[block].next[i]]) visit(blocks[block].next[i], left, seen);
  orders[--*left] = block;
}

static int byOrder(const void *a, const void *b) { return blocks[*(const int *)a].order - blocks[*(const int *)b].order; }

// The header of the outermost loop that B's dominator is in and B is not, -1 where there is none: B stands after that loop.
static int leaves(int b) {
  int header = -1, d = blocks[b].dominator;
  for (int k = 0; k < reached; k++) {
    int h = orders[k];
    if (blocks[h].inLoop && blocks[h].inLoop[d] && !blocks[h].inLoop[b]) { header = h; break; }  // The outermost comes first.
  }
  return header;
}

// Goes to T from where the text stands. PENDING: `skip` names T already.
static void go(int t, int pending) {
  Level *top = &levels[depth - 1];
  if (top->block == t) return;
  int loop = -1, at = depth - 1;
  for (; at >= 0 && levels[at].block != t; at--)
    if (levels[at].kind == LOOP && loop < 0) loop = at;
  if (at < 0) { failed = 1; return; }
  if (loop >= 0) {
    if (levels[loop - 1].block == t) { say(pending ? "skip = 0u; break;" : "break;"); return; }
    if (!pending) sayNumber("skip = %du; ", t + 1);
    say("break;");
    Level *l = &levels[loop];
    for (int i = 0; i < l->escaped; i++) if (l->escapes[i] == t) return;
    if (l->escaped == 64) failed = 1; else l->escapes[l->escaped++] = t;
  } else if (levels[at].kind == LOOP) {
    say(pending ? "skip = 0u; continue;" : "continue;");
  } else {
    if (!pending) sayNumber("skip = %du;", t + 1);
    for (int i = at + 1; i < depth; i++) levels[i].crossed = 1;
    levels[at].aimed = 1;
  }
}

static void tree(int block);

// Block's own lines; where it names the next block, that block or the way to it.
static void own(int block) {
  const char *p = blocks[block].from, *end = blocks[block].to;
  while (p < end) {
    const char *jump = strstr(p, "bb = ");
    if (!jump || jump >= end) { put(p, end - p); break; }
    put(p, jump - p);
    int to = atoi(jump + 5);
    p = strchr(jump, ';') + 1;
    if (!back(block, to) && blocks[to].waysIn == 1 && blocks[to].dominator == block && leaves(to) < 0) { say("\n"); tree(to); }
    else go(to, 0);
  }
}

static void push(int kind, int block) {
  if (depth == 512) { failed = 1; depth--; }
  levels[depth++] = (Level){ kind, block };
}

static void inside(int block);

// BLOCK (its loop, where LOOPS) and after it the N blocks of AFTER, in order.
static void followed(int block, const int *after, int n, int loops) {
  if (n > 0) {
    int next = after[n - 1];
    push(FOLLOW, next);
    followed(block, after, n - 1, loops);
    Level level = levels[--depth];
    if (level.crossed && level.aimed) sayNumber("if (skip == 0u || skip == %du) {\n", next + 1);
    else if (level.crossed) say("if (skip == 0u) {\n");
    if (level.aimed) say("skip = 0u;\n");
    tree(next);
    if (level.crossed) say("}\n");
    return;
  }
  if (!loops) { own(block); return; }
  say("loop {\n");
  push(LOOP, block);
  inside(block);
  Level level = levels[--depth];
  say("}\n");
  for (int i = 0; i < level.escaped; i++) {
    sayNumber("if (skip == %du) { ", level.escapes[i] + 1);
    go(level.escapes[i], 1);
    say(" }\n");
  }
}

static void inside(int block) {
  int *after = malloc(sizeof(int) * reached), n = 0;
  for (int k = 0; k < reached; k++) {
    int b = orders[k];
    if (b != orders[0] && blocks[b].dominator == block && blocks[b].waysIn > 1 && leaves(b) < 0) after[n++] = b;
  }
  qsort(after, n, sizeof(int), byOrder);
  followed(block, after, n, 0);
  free(after);
}

static void tree(int block) {
  if (failed) return;
  if (!blocks[block].inLoop) { inside(block); return; }
  int *after = malloc(sizeof(int) * reached), n = 0;
  for (int k = 1; k < reached; k++) if (leaves(orders[k]) == block) after[n++] = orders[k];
  qsort(after, n, sizeof(int), byOrder);
  followed(block, after, n, 1);
  free(after);
}

static void collect(int header, int from) {
  if (blocks[header].inLoop[from]) return;
  blocks[header].inLoop[from] = 1;
  for (int k = 0; k < reached; k++)
    for (int i = 0; i < blocks[orders[k]].count; i++)
      if (blocks[orders[k]].next[i] == from) collect(header, orders[k]);
}

// TEXT written anew into OUT; 0 where it is to stay as it is.
static int rewrite(const char *text) {
  static const char opening[] = "  var bb: u32 = 0u;\n  loop {\n    switch bb {\n", closing[] = "    default { return; }\n    }\n  }\n}\n";
  const char *begin = strstr(text, opening), *end = begin ? strstr(begin, closing) : NULL;
  if (!end || strstr(text, "Barrier(")) return 0;
  count = 0;
  for (const char *p = begin; (p = strstr(p, "\n    case ")) && p < end; p++) count++;
  blocks = calloc(count, sizeof(Block));
  orders = calloc(count, sizeof(int));
  const char *p = begin + sizeof opening - 1;
  for (int i = 0; i < count; i++) {
    Block *b = &blocks[i];
    if (strncmp(p, "    case ", 9) || atoi(p + 9) != i) return 0;
    b->from = strchr(p, '\n') + 1;
    p = strstr(b->from, "\n    }\n");
    if (!p) return 0;
    b->to = ++p;
    p += 6;
    for (const char *jump = b->from; (jump = strstr(jump, "bb = ")) && jump < b->to; jump++) {
      int to = atoi(jump + 5), known = 0;
      for (int k = 0; k < b->count; k++) known |= b->next[k] == to;
      if (to >= count || b->count == 8 || known) return 0;
      b->next[b->count++] = to;
    }
    const char *inner = strstr(b->from, "switch ");
    if (inner && inner < b->to) return 0;
  }
  char *seen = calloc(count, 1);
  int left = count;
  visit(0, &left, seen);
  reached = count - left;
  memmove(orders, orders + left, reached * sizeof(int));
  for (int k = 0; k < reached; k++) { blocks[orders[k]].order = k; blocks[orders[k]].dominator = -1; }
  blocks[0].dominator = 0;
  for (int changed = 1; changed;) {
    changed = 0;
    for (int k = 1; k < reached; k++) {
      int one = -1;
      for (int m = 0; m < reached; m++) for (int i = 0; i < blocks[orders[m]].count; i++) {
        int from = orders[m];
        if (blocks[from].next[i] != orders[k] || blocks[from].dominator < 0) continue;
        if (one < 0) { one = from; continue; }
        int a = one, b = from;
        while (a != b) {
          while (blocks[a].order > blocks[b].order) a = blocks[a].dominator;
          while (blocks[b].order > blocks[a].order) b = blocks[b].dominator;
        }
        one = a;
      }
      if (blocks[orders[k]].dominator != one) { blocks[orders[k]].dominator = one; changed = 1; }
    }
  }
  for (int k = 0; k < reached; k++) for (int i = 0; i < blocks[orders[k]].count; i++) {
    int from = orders[k], to = blocks[from].next[i];
    if (!back(from, to)) { blocks[to].waysIn++; continue; }
    if (!dominates(to, from)) return 0;
    if (!blocks[to].inLoop) { blocks[to].inLoop = calloc(count, sizeof(int)); blocks[to].inLoop[to] = 1; }
    collect(to, from);
  }
  out.size = 0;
  failed = 0;
  depth = 0;
  put(text, begin - text);
  say("  var skip: u32 = 0u;\n");
  push(FOLLOW, -1);
  tree(0);
  say("}\n");
  say(end + sizeof closing - 1);
  return !failed;
}

typedef struct { const char *type, *line, *written; size_t typed; int block, kept; } Value;

// The number of the value at P, -1 where none stands there.
static int valueAt(const char *text, const char *p, int values) {
  if (*p != 'v' || p[1] < '0' || p[1] > '9' || (p > text && (isalnum((unsigned char)p[-1]) || p[-1] == '_'))) return -1;
  char *after;
  long number = strtol(p + 1, &after, 10);
  return number < values && !isalnum((unsigned char)*after) && *after != '_' ? number : -1;
}

// OUT with each `var` that is written once, and read only after it in the same braces, as a `let` in that place.
static void settle(void) {
  static const char declared[] = "\n  var v";
  char *text = out.text;
  int values = 0, deep = 0, blockCount = 1, open[1024] = { 0 };
  for (const char *p = text; (p = strstr(p, declared)); p++) if (atoi(p + sizeof declared - 1) >= values) values = atoi(p + sizeof declared - 1) + 1;
  if (!values) return;
  Value *all = calloc(values, sizeof(Value));
  for (const char *p = text; *p; p++) {
    if (*p == '{') { if (++deep == 1024) { free(all); return; } open[deep] = blockCount++; continue; }
    if (*p == '}') { deep--; continue; }
    int number = valueAt(text, p, values);
    if (number < 0) continue;
    Value *v = &all[number];
    const char *after = p + 1 + strspn(p + 1, "0123456789");
    int writes = !strncmp(after, " = ", 3), begins = p[-1] == ' ' && p - text > 7 && !strncmp(p - 7, "\n  var ", 7);
    if (begins && !v->type && after[0] == ':') { v->line = p - 7; v->type = after; v->typed = strchr(after, ';') - after; }
    else if (writes && !v->written) { v->written = p; v->block = open[deep]; }
    else {
      int seen = 0;
      for (int i = 1; i <= deep; i++) seen |= open[i] == v->block;
      if (writes || !v->written || !seen || *after == '[' || *after == '.' || p[-1] == '&') v->kept = 1;
    }
  }
  Text old = out;
  out = (Text){ 0 };
  const char *from = text;
  for (const char *p = text; *p; p++) {
    int number = valueAt(text, p, values);
    if (number < 0 || all[number].kept || !all[number].type || !all[number].written) continue;
    Value *v = &all[number];
    if (p == v->type - (strspn(p + 1, "0123456789") + 1)) {
      put(from, v->line + 1 - from);
      from = v->type + v->typed + 2;  // The line's end too.
    } else if (p == v->written) {
      const char *after = p + 1 + strspn(p + 1, "0123456789"), *end = strchr(after, ';');
      int told = 0;  // Whether what is written has a type of its own; a bare number may have none.
      for (const char *q = after; q < end; q++) told |= isalpha((unsigned char)*q) != 0;
      put(from, p - from);
      say("let ");
      put(p, after - p);
      if (!told) put(v->type, v->typed);
      from = after;
    }
  }
  say(from);
  free(all);
  free(old.text);
}

int main(int argc, char **argv) {
  FILE *file = argc == 2 ? fopen(argv[1], "r+b") : NULL;
  if (!file) { fprintf(stderr, "usage: plain FILE\n"); return 2; }
  fseek(file, 0, SEEK_END);
  long size = ftell(file);
  char *all = malloc(size + 1);
  rewind(file);
  if (fread(all, 1, size, file) != (size_t)size) return 1;
  all[size] = 0;
  static const char mark[] = "override block_x: u32 = 1u;";
  int written = 0;
  for (char *p = all; p + sizeof mark <= all + size; p++) {
    if (*p != 'o' || memcmp(p, mark, sizeof mark - 1)) continue;
    char *from = p;
    while (from > all && from[-1]) from--;
    size_t old = strlen(from);
    int anew = rewrite(from);
    if (!anew) { out.size = reached = 0; put(from, old); }
    settle();
    if (out.size < old) {
      printf("plain: %d blocks, %zu bytes, now %zu\n", reached, old, out.size);
      memset(from, '\n', old);
      memcpy(from, out.text, out.size);
      written++;
    } else printf("plain: a kernel of %zu bytes stays as it is\n", old);
    p = from + old;
  }
  rewind(file);
  if (fwrite(all, 1, size, file) != (size_t)size || fclose(file)) return 1;
  printf("plain: %d kernels written anew\n", written);
  return 0;
}
