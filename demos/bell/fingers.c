/* touch-fingers: what points at the screen, a line each time, for a program that knows a mouse alone or
 * no input at all. Fingers (touch@0): "ID D|M|U X Y PRESSURE" as one goes down, moves or comes up. The
 * mouse, the wheel and the keys (input@0, taken from the program that holds it while this runs):
 * "mouse D|M|U X Y BUTTON", "wheel LINES" and "key NAME MODIFIERS". X and Y are the screen's
 * pixels from its top left. It ends with who reads it. */
#include <dolly/input.h>
#include <dolly/touch.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>

static void said(int written) {
  if (written < 0 || fflush(stdout) != 0) exit(0);
}

static void *mouse(void *unused) {
  uint64_t lease;
  dolly_input_event event;
  (void)unused;
  if (dolly_input_acquire(&lease) != 0) {
    fprintf(stderr, "touch-fingers: another program holds the mouse\n");
    return NULL;
  }
  while (dolly_input_next_event(lease, &event, -1) >= 0) {
    if (event.type == DOLLY_INPUT_EVENT_SURFACE) {
      /* The canvas has another size, which who holds the input under this has to hear: it gets it back for a
       * moment, in which the page moves the canvas by a point (public/main.mjs). */
      const struct timespec moment = {0, 700000000};
      dolly_input_release(lease);
      nanosleep(&moment, NULL);
      if (dolly_input_acquire(&lease) != 0) return NULL;
    } else if (event.type == DOLLY_INPUT_EVENT_POINTER)
      said(printf("mouse %c %d %d %u\n", event.action == DOLLY_POINTER_ACTION_PRESS ? 'D' : event.action == DOLLY_POINTER_ACTION_RELEASE ? 'U' : 'M',
                  event.x, event.y, event.flags >> 8 & 7));
    else if (event.type == DOLLY_INPUT_EVENT_SCROLL)
      said(printf("wheel %.2f\n", event.y / 1000.0 / (event.action == DOLLY_SCROLL_UNIT_PIXEL ? 26 : 1)));
    else if (event.type == DOLLY_INPUT_EVENT_KEY && event.action == DOLLY_KEY_ACTION_PRESS)
      said(printf("key %.*s %u\n", event.key_length, (char *)event.data, event.modifiers));
  }
  return NULL;
}

int main(void) {
  uint64_t lease;
  dolly_touch_record records[64];
  pthread_t thread;
  int count, touch = dolly_touch_acquire(&lease) == 0;
  if (pthread_create(&thread, NULL, mouse, NULL) != 0) {
    fprintf(stderr, "touch-fingers: no thread for the mouse\n");
    return 1;
  }
  while (touch && (count = dolly_touch_read(lease, records, 64, -1)) >= 0) {
    for (int i = 0; i < count; i++) {
      const dolly_touch_record *r = &records[i];
      said(printf("%u %c %d %d %u\n", r->id, r->phase == DOLLY_TOUCH_DOWN ? 'D' : r->phase == DOLLY_TOUCH_MOVE ? 'M' : 'U', r->x, r->y, r->pressure));
    }
  }
  pthread_join(thread, NULL);
  return 0;
}
