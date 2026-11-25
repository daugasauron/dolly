#!/usr/bin/env bash
# dh-gui for the host: the tree's source, the backtest's table read from the tree.
cd "$(dirname "$0")"
I=../../dh-evidence-0.1.8/imgui/imgui-1.92.9b; demo="$(cd ../../../demos/deep-hedger && pwd)"
sed "s|/usr/share/deep-hedger/backtest.tsv|$demo/backtest.tsv|" "$demo/dh-gui.cpp" > dh-gui.native.cpp
taskset -c 0-9 g++ -O1 -std=c++17 -Wall -I$I -I$I/backends -I/usr/include/SDL2 dh-gui.native.cpp *.o -o dh-gui -lSDL2 -lm
