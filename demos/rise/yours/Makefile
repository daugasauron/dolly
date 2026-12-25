# Every .cpp and .c here is compiled; add a file and it is in.
CXXFLAGS = -O2 -std=c++20 -fno-exceptions -MMD
CFLAGS = -O2 -MMD
OBJECTS = $(patsubst %.cpp,%.o,$(wildcard *.cpp)) $(patsubst %.c,%.o,$(wildcard *.c))
program: $(OBJECTS)
	c++ $^ -o $@
%.o: %.cpp
	c++ $(CXXFLAGS) -c $< -o $@
%.o: %.c
	cc $(CFLAGS) -c $< -o $@
-include $(OBJECTS:.o=.d)
