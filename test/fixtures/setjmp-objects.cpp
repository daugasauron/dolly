// Objects alive across setjmp and longjmp in C++: each is destroyed once (task
// setjmp-cxx-destructor). A jump back into the frame that called setjmp destroys nothing
// there, a jump through a frame destroys its objects, a C++ exception through a frame that
// calls setjmp reaches its caller, and that frame's catch (...) takes exceptions, not jumps.
#include <csetjmp>

static int destroyed;
struct Counted {
  ~Counted() { ++destroyed; }
};
static jmp_buf here, there;
__attribute__((noinline)) static void jump(jmp_buf to) { longjmp(to, 1); }
__attribute__((noinline)) static void raise(int value) { throw value; }

__attribute__((noinline)) static int back(int jumping) {
  Counted guard;
  if (setjmp(here) == 0 && jumping) jump(here);
  return 1;
}
__attribute__((noinline)) static void passing() {
  Counted a, b;
  jump(there);
}
__attribute__((noinline)) static void through() {
  Counted c, d;
  if (setjmp(here) == 0) jump(there);
}
__attribute__((noinline)) static void throws() {
  Counted e;
  if (setjmp(here) == 0) raise(7);
}
__attribute__((noinline)) static int catches(int jumping) {
  Counted f;
  int caught = 0;
  if (setjmp(here) == 0) {
    try {
      if (jumping) jump(here);
      raise(3);
    } catch (...) {
      caught = 1;
    }
  }
  return caught;
}

static int count(void (*run)()) {
  destroyed = 0;
  if (setjmp(there) == 0) run();
  return destroyed;
}

int main() {
  destroyed = 0;
  back(0);
  if (destroyed != 1) return 1;
  destroyed = 0;
  back(1);
  if (destroyed != 1) return 2;
  if (count(passing) != 2) return 3;
  if (count(through) != 2) return 4;
  destroyed = 0;
  try {
    throws();
    return 5;
  } catch (int value) {
    if (value != 7 || destroyed != 1) return 6;
  }
  destroyed = 0;
  if (catches(0) != 1 || destroyed != 1) return 7;
  destroyed = 0;
  if (catches(1) != 0 || destroyed != 1) return 8;
  return 0;
}
