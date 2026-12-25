# Bench

What the drawn demos in C++ share.

- [`bench.hpp`](bench.hpp), one header: a window (`tina`), shapes, text, work shared among the processors, fingers and mouse alike,
  a file watched for the agent's changes. The program is a `bench::App`.
- Compiled natively it plays a script of touches from standard input and writes PNG files, so a picture takes a second to see.
- The program and the agent share a text file in `/workspace`: both change it, the program draws it again when it has changed.
