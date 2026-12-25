BOX3D := /usr/src/box3d
OBJECTS := $(patsubst $(BOX3D)/src/%.c,o/%.o,$(wildcard $(BOX3D)/src/*.c))
FLAGS := -O3 -msimd128 -pthread -I . -I $(BOX3D)/include
# Box3D takes its threads from pthreads and its vectors from SSE2 where it believes itself under Emscripten.
BOX3D_FLAGS := -std=gnu17 -DNDEBUG -D__EMSCRIPTEN__ $(FLAGS) -I $(BOX3D)/src
LIBRARIES := -ldolly-gpu -ldolly-touch -ldolly-input -ldolly-display -ldolly-audio -ldolly-download -ldolly-upload -lm

/usr/bin/dominoes: main.cpp $(wildcard *.h) o/struck.o o/speaker.o o/voice.o $(OBJECTS)
	c++ -std=c++20 $(FLAGS) main.cpp o/struck.o o/speaker.o o/voice.o $(OBJECTS) $(LIBRARIES) -o $@
o/struck.o o/speaker.o o/voice.o: o/%.o: %.c
	mkdir -p o
	cc -std=gnu23 -O3 -msimd128 -pthread -c $< -o $@
o/%.o: $(BOX3D)/src/%.c emmintrin.h
	mkdir -p o
	cc $(BOX3D_FLAGS) -c $< -o $@
o/solver.o: $(BOX3D)/src/solver.c emmintrin.h patience.h
	mkdir -p o
	sed 's/b3Pause();/b3Patience();/' $< > solver.c
	cc $(BOX3D_FLAGS) -include patience.h -c solver.c -o $@
