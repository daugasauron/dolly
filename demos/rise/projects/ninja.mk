.RECIPEPREFIX := >
# What upstream's configure.py makes for a POSIX system, but `ninja -t browse`, which is a Python program.
SOURCES := $(filter-out src/browse.cc,$(wildcard src/*.cc))
OBJECTS := $(SOURCES:.cc=.o)
ninja: $(OBJECTS)
>c++ $^ -o $@
%.o: %.cc
>c++ -O2 -I src -DNDEBUG -std=c++14 -fno-rtti -fno-exceptions -Wno-deprecated '-DNINJA_PYTHON="python3"' -MMD -c $< -o $@
-include $(OBJECTS:.o=.d)
