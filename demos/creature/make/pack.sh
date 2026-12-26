#!/usr/bin/env bash
# pack.sh GODOT PROJECT: start.pck and church.pck in the folder it is run in, by Godot's editor for Linux without a screen (README.md).
set -euo pipefail
"$1" --headless --path "$2" --import
"$1" --headless --path "$2" --export-pack Start "$PWD/start.pck"
"$1" --headless --path "$2" --export-pack Room "$PWD/church.pck"
