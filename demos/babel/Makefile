BOX3D := /usr/src/box3d
OBJECTS := $(patsubst $(BOX3D)/src/%.c,o/%.o,$(wildcard $(BOX3D)/src/*.c))
FLAGS := -O2 -msimd128 -pthread -I . -I $(BOX3D)/include
# Box3D takes its threads from pthreads and its vectors from SSE2 where it believes itself under Emscripten.
BOX3D_FLAGS := -std=gnu17 -DNDEBUG -D__EMSCRIPTEN__ $(FLAGS) -I $(BOX3D)/src

all: /usr/bin/furor /usr/bin/flight /usr/bin/amber
/usr/bin/flight: flight.c
	cc -std=gnu23 -O3 flight.c -lm -o $@
/usr/bin/amber: amber.c
	cc -std=gnu23 -O3 amber.c -o $@
/usr/bin/furor: furor.c machines.h desk.h cable.c cable.h cells.h walls.h room.h flesh.h device.h view.h marks.h struck.c struck.h speaker.c speaker.h tools.h noises.h belongings.h choice.h fall.h frame.h stb_truetype.h $(wildcard *.wgsl) $(OBJECTS)
	cc -std=gnu23 -O3 -msimd128 -pthread -I . -I $(BOX3D)/include furor.c struck.c speaker.c cable.c $(OBJECTS) -ldolly-gpu -ldolly-input -ldolly-touch -ldolly-audio -lm -o $@
o/%.o: $(BOX3D)/src/%.c emmintrin.h
	mkdir -p o
	cc $(BOX3D_FLAGS) -c $< -o $@
o/solver.o: $(BOX3D)/src/solver.c emmintrin.h patience.h
	mkdir -p o
	sed 's/b3Pause();/b3Patience();/' $< > solver.c
	cc $(BOX3D_FLAGS) -include patience.h -c solver.c -o $@
