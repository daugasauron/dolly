# build.sh FOLDER N: land.c with what fills the fields about it, as FOLDER/land.N. First so that its numbers can be drawn; if C doesn't take that, as it is.
cd "$1" || exit 1
./live < land.c > live-land.c
cc -std=gnu17 -O3 -msimd128 -ffp-contract=off -pthread -DDRAWN fields.c -o "land.$2" 2>/dev/null && exit
cc -std=gnu17 -O3 -msimd128 -ffp-contract=off -pthread fields.c -o "land.$2" 2>&1
