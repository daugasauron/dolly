"""make.py GUI.cpp OUT.cpp: dh-gui's history estimation alone, with a main that reads closes (a line each) and prints
the state's numbers, for a check on the host."""
import sys
s = open(sys.argv[1]).read()
start = s.index("// The stock's own past: its daily closes")
end = s.index("static void load_history(const char *symbol) {")
head = """#include <algorithm>
#include <cmath>
#include <cstdio>
#include <random>
#include <string>
#include <vector>
"""
main = r"""
int main() {
  double close;
  while (scanf("%lf", &close) == 1) history.closes.push_back(close);
  estimate_state();
  printf("keep %.4f swing %.4f lean %+.4f level %.5f tails %.2f\n", history.keep, history.swing, history.lean, history.level, history.tails);
}
"""
open(sys.argv[2], 'w').write(head + s[start:end] + main)
