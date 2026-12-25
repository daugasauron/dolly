# What changed compiled, the engine linked, then Box3D's own tests run over it: gravity starts this and reads what it says.
cd /usr/src/gravity/build
make --no-print-directory -s -j4 -f engine.mk engine || exit 1
echo built
make --no-print-directory -s -j4 -f engine.mk tests || exit 1
for one in Allocator Bit Body BodyQuery Collision Compound Container Determinism Distance HeightField Hull Id Joint LargeWorld Math Mover Recording Shape Table World; do
  echo "test ${one}Test runs"
  if ./tests ${one}Test > /dev/null 2>&1; then echo "test ${one}Test passed"; else echo "test ${one}Test failed"; fi
done
