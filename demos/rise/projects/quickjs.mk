.RECIPEPREFIX := >
# As upstream's CMakeLists.txt builds it for Unix. A script's os.Worker would need the link's --dolly-cast-emulation.
ENGINE := dtoa.o libregexp.o libunicode.o quickjs.o quickjs-libc.o
PROGRAMS := qjs qjsc run-test262
OBJECTS := $(ENGINE) $(PROGRAMS:=.o) gen/repl.o gen/standalone.o
all: $(PROGRAMS)
%.o: %.c
>cc -O2 -std=gnu11 -funsigned-char -D_GNU_SOURCE -DQUICKJS_NG_BUILD -DNDEBUG -pthread -MMD -c $< -o $@
libqjs.a: $(ENGINE)
>ar rcs $@ $^
qjs: gen/repl.o gen/standalone.o
$(PROGRAMS): %: %.o libqjs.a
>cc -pthread $(filter %.o,$^) libqjs.a -lm -o $@
-include $(OBJECTS:.o=.d)
