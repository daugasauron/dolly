# Bench

What the desks of an assistant and one program share: the program in a window of [cher](../cher/README.md), beside the
agent of the [workspace](../workspace/README.md), on a phone in a tab before it.

## Images

- `bench`: opens a program beside the workspace's agent, for a desk of your own.

## Writing a program for one

- [`bench.hpp`](bench.hpp), one header: a window (`tina`), shapes, text, work shared among the processors, fingers and mouse alike,
  a file watched for the agent's changes. The program is a `bench::App`.
- Compiled natively it plays a script of touches from standard input and writes PNG files, so a picture takes a second to see.
- The program and the agent share a text file in `/workspace`: both change it, the program draws it again when it has changed.
