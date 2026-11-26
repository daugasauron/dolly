# Ladybird's dependencies Dolly has no package of, from their pinned sources in $(D), built into
# $(P). ICU 78.2 as demos/zero-ad builds 68.2: every source of common, i18n and stubdata (its
# build is autotools), the data a file in /usr/share/icu/78.2. libtommath, simdutf (its
# fallback implementation: WebAssembly has none of its own) and simdjson as upstream's sources list
# them.
D := /tmp/ladybird/deps
# Where they go: make P=/opt/ladybird for the browser's stage.
P := /tmp/ladybird/prefix
ICU := $(D)/icu/source
ICUFLAGS := -O2 -std=c++17 -DU_USING_ICU_NAMESPACE=0 -DU_STATIC_IMPLEMENTATION -DU_CHARSET_IS_UTF8=1 \
  '-DICU_DATA_DIR="/usr/share/icu/78.2"' -I$(ICU)/common
objects = $(patsubst %.cpp,%.o,$(wildcard $(ICU)/$(1)/*.cpp))

all: $(P)/lib/libicuuc.a $(P)/lib/libicui18n.a $(P)/lib/libicudata.a $(P)/lib/libtommath.a \
  $(P)/lib/libsimdutf.a $(P)/lib/libsimdjson.a $(P)/lib/libedit.a /usr/share/icu/78.2/icudt78l.dat
	mkdir -p $(P)/include/unicode $(P)/include/simdutf
	cp $(ICU)/common/unicode/* $(ICU)/i18n/unicode/* $(P)/include/unicode/
	cp -R $(D)/fast_float/include/fast_float $(P)/include/
	cp $(D)/simdutf/include/simdutf.h $(P)/include/ && cp -R $(D)/simdutf/include/simdutf/. $(P)/include/simdutf/
	cp $(D)/simdjson/singleheader/simdjson.h $(D)/mimalloc/include/mimalloc.h $(D)/ltm/tommath.h $(P)/include/
	cp -R $(D)/openssl/include/openssl $(P)/include/

$(P)/lib/libicuuc.a: $(call objects,common)
$(P)/lib/libicui18n.a: $(call objects,i18n)
$(P)/lib/libicudata.a: $(call objects,stubdata)
$(ICU)/common/%.o: CXXFLAGS = $(ICUFLAGS) -DU_COMMON_IMPLEMENTATION=1
$(ICU)/i18n/%.o: CXXFLAGS = $(ICUFLAGS) -I$(ICU)/i18n -DU_I18N_IMPLEMENTATION=1
$(ICU)/stubdata/%.o: CXXFLAGS = $(ICUFLAGS)
/usr/share/icu/78.2/icudt78l.dat: $(ICU)/data/in/icudt78l.dat
	mkdir -p $(@D) && cp $< $@

$(P)/lib/libtommath.a: $(patsubst %.c,%.o,$(wildcard $(D)/ltm/bn_*.c))
# WebAssembly's double is IEC 60559, which Clang says only where the C library predefines it (glibc).
$(D)/ltm/%.o: CFLAGS = -O2 -D__STDC_IEC_559__=1 -I$(D)/ltm

$(P)/lib/libsimdutf.a: $(D)/simdutf/src/simdutf.o
$(D)/simdutf/src/simdutf.o: CXXFLAGS = -O2 -std=c++17 -I$(D)/simdutf/include -I$(D)/simdutf/src

$(P)/lib/libsimdjson.a: $(D)/simdjson/singleheader/simdjson.o
$(D)/simdjson/singleheader/simdjson.o: CXXFLAGS = -O2 -std=c++17 -I$(D)/simdjson/singleheader

# libedit as its src/Makefile.am lists it, config.h Dolly's; its six function tables come staged,
# written by its makelist, a shell script (prepare-sources.sh).
E := $(D)/libedit/src
EDIT := chared common el eln emacs hist keymacro map chartype parse prompt read refresh search sig \
  terminal tty vi reallocarr wcsdup tokenizer tokenizern history historyn filecomplete readline literal vis unvis
# musl's wchar_t is ISO 10646, which Clang says only where the C library predefines it (glibc).
$(E)/%.o: CFLAGS = -O2 -D_GNU_SOURCE -D__STDC_ISO_10646__=201706L -I$(D)/libedit -I$(E)
$(P)/lib/libedit.a: $(patsubst %,$(E)/%.o,$(EDIT))
	mkdir -p $(P)/include/editline && cp $(E)/histedit.h $(P)/include/ && cp $(E)/editline/readline.h $(P)/include/editline/
	ar rcs $@ $^

$(P)/lib/%.a:
	mkdir -p $(@D) && ar rcs $@ $^
