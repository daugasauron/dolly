# Box3D with its SIMD paths and threads, and city.c over it. Each function of theirs says that it ran (functions.c): the city's lit lines.
SOURCE := /usr/src/gravity
NAMES := $(patsubst $(SOURCE)/src/%.c,%,$(wildcard $(SOURCE)/src/*.c))
OBJECTS := $(NAMES:%=objects/%.o) objects/city.o objects/ran.o
FLAGS := -std=gnu17 -O2 -pthread -D__SSE__ -D__SSE2__ -I /usr/include/wasm-sse -I $(SOURCE)/include -I $(SOURCE)/src -I $(SOURCE) -I $(SOURCE)/shared -I .
TESTS := $(patsubst $(SOURCE)/%.c,objects/%.o,$(wildcard $(SOURCE)/test/*.c $(SOURCE)/shared/*.c))

engine: $(OBJECTS)
	@echo ld engine
	cc -pthread $(OBJECTS) -o engine.new
	mv engine.new engine
functions: functions.c
	cc -O2 $< -o $@
objects/%.o: $(SOURCE)/src/%.c | functions
	@echo cc $<
	./functions $< $*.c > objects/$*.c
	cc $(FLAGS) -MMD -MF objects/$*.d '-DDOLLY_BOX3D_TRANSLATION_UNIT="objects/$*.c"' -c box3d-simd.c -o $@
objects/city.o: $(SOURCE)/city.c $(SOURCE)/city.h | functions
	@echo cc $<
	./functions $< city.c > objects/city.c
	cc $(FLAGS) -c objects/city.c -o $@
objects/ran.o: ran.c ran.h $(SOURCE)/city.h
	cc $(FLAGS) -c $< -o $@
tests: $(filter-out objects/city.o,$(OBJECTS)) $(TESTS)
	@echo ld tests
	cc -pthread $^ -o tests.new
	mv tests.new tests
objects/test/%.o: $(SOURCE)/test/%.c
	@mkdir -p objects/test
	@echo cc $<
	cc $(FLAGS) -MMD -MF objects/test-$*.d '-DDOLLY_BOX3D_TRANSLATION_UNIT="$<"' -c box3d-simd.c -o $@
objects/shared/%.o: $(SOURCE)/shared/%.c
	@mkdir -p objects/shared
	@echo cc $<
	cc $(FLAGS) -MMD -MF objects/shared-$*.d '-DDOLLY_BOX3D_TRANSLATION_UNIT="$<"' -c box3d-simd.c -o $@
# The browser compiles the compiler as it first runs: solver.c takes 3.0 s then and 0.6 s after. So it runs once before anybody waits.
warm:
	cc $(FLAGS) '-DDOLLY_BOX3D_TRANSLATION_UNIT="objects/solver.c"' -c box3d-simd.c -o warm.o
# The same engine that can say where it is (ran.h), six times slower: only one that fell is asked.
witness: $(filter-out aloud/ran.o,$(OBJECTS:objects/%=aloud/%)) objects/ran.o
	cc -pthread $^ -o witness.new
	mv witness.new witness
aloud/%.o: objects/%.o
	@mkdir -p aloud
	cc $(FLAGS) -DRAN_ALOUD '-DDOLLY_BOX3D_TRANSLATION_UNIT="objects/$*.c"' -c box3d-simd.c -o $@
aloud/city.o: objects/city.o
	@mkdir -p aloud
	cc $(FLAGS) -DRAN_ALOUD -c objects/city.c -o $@
-include $(wildcard objects/*.d)
