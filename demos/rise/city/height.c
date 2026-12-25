#include "city.h"

/* How high a house is: as its function is long. */
float height(float lines) {
  return 7 + 13 * powf(lines, 0.62f);
}
