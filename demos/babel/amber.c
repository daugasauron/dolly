/* amber: pictures (PPM) from its standard input to its standard output in six shades of amber. */
#include <stdint.h>
#include <stdio.h>
#include <string.h>
int main(void) {
  static const uint8_t order[4][4] = {{0, 8, 2, 10}, {12, 4, 14, 6}, {3, 11, 1, 9}, {15, 7, 13, 5}};
  static uint8_t line[3 * 8192]; static char in[1 << 15], out[1 << 15]; int wide, high;
  setvbuf(stdin, in, _IOFBF, sizeof in), setvbuf(stdout, out, _IOFBF, sizeof out);
  for (int c, met = 0; (c = getchar()) != EOF;) { /* A picture may begin in the middle: the next one's head is looked for. */
    if (met == 0 || c != '6') { met = c == 'P'; continue; }
    met = 0;
    if (scanf("%d %d 255", &wide, &high) != 2 || wide < 1 || wide > 8192 || high < 1 || getchar() != '\n') continue;
    printf("P6\n%d %d\n255\n", wide, high);
    for (int y = 0; y < high; y++) {
      if (fread(line, 3, wide, stdin) != (size_t)wide) return 0;
      for (int x = 0; x < wide; x++) {
        uint8_t *p = line + 3 * x; const int light = (p[0] * 3 + p[1] * 5 + p[2] * 2) / 10, lit = light * (460 - light) / 230 * 5 + order[y & 3][x & 3] * 16, step = lit / 256 < 5 ? lit / 256 : 5;
        p[0] = 16 + 45 * step, p[1] = 7 + 26 * step, p[2] = 2 + 2 * step;
      }
      if (fwrite(line, 3, wide, stdout) != (size_t)wide) return 1;
    }
    if (fflush(stdout)) return 1;
  }
  return 0;
}
