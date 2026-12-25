// A box is a shell's line run as a process of its own, with a pipe on its standard input and one on its standard output; a cable is what
// carries one box's output to the next one's input. Whoever shows a box calls box_turn a few times a second: it never waits.
//
// What a box puts out is kept in a file, so a cable plugged in late carries everything from the first byte. A box's folder,
// /tmp/cable/NUMBER, tells the others how it stands, in `run`, one line that is replaced whole:
//     RUN STATE CODE IN OUT PATH
// RUN rises each time the box runs again, and whatever hangs on it runs again, too; STATE is `runs` or `ended`, CODE its exit code,
// IN and OUT bytes, PATH the file with the output. A program that only shows a file says so with box_pours.
#ifndef CABLE_H
#define CABLE_H

#define CABLES "/tmp/cable"

typedef struct box box;

typedef struct {
  long run, in, out, took;  // The number of the run, its bytes, its milliseconds.
  int runs, code;  // The exit code, or 128 and the signal that ended it.
  int pid;  // The process: the command itself, or the shell where the line is more than one. 0: none runs.
} box_state;

box *box_make(int number);
// LINE is the shell's, empty for none; FROM the number of the box whose output it reads, 0 for none. It runs again if either is new.
void box_set(box *b, const char *line, int from);
// Runs it once more.
void box_again(box *b);
// Moves what can be moved, and starts it again where what it reads has begun anew. Whether something of it has changed.
int box_turn(box *b);
void box_look(const box *b, box_state *into);
// The file with the output, whole or as far as it has come; its own complaints are in FOLDER/said.
const char *box_out(const box *b);
void box_end(box *b);

// NUMBER puts out the file at PATH.
void box_pours(int number, const char *path);

#endif
