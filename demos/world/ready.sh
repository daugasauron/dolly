# ready.sh FOLDER: the programs of land.c and of each land one can have at a press, so that none of these waits for the compiler.
cd "$1" || exit 1
cp land.c first.c
slop build.sh "$1" "$(./live name < land.c)" || exit 1
for n in 1 2 3 4 5; do
  ./live ready $n > land.c && slop build.sh "$1" "$(./live name < land.c)" || exit 1
done
cp first.c land.c && rm first.c
