# What musl's configure would write for Dolly, which it does not know
# (configure refuses an unknown architecture). The triple is Emscripten's until
# the compiler has Dolly's (it selects the data layout v0.1.9's cc compiles
# programs with); no Emscripten macro is defined. Visibility is default, as cc
# compiles programs, so that a host of loadable modules can export the libc.
ARCH = dolly
SUBARCH =
ASMSUBARCH =
srcdir = .
prefix = /usr
includedir = $(prefix)/include
CC = /emsdk/upstream/bin/clang --target=wasm64-unknown-emscripten -U__EMSCRIPTEN__ -D__dolly__=1
AR = /emsdk/upstream/bin/llvm-ar
RANLIB = /emsdk/upstream/bin/llvm-ranlib
CFLAGS = -O2 -fvisibility=default -matomics -mbulk-memory -mmutable-globals -mmultivalue -mreference-types \
  -fwasm-exceptions -mllvm -wasm-use-legacy-eh=0 -mllvm -wasm-enable-sjlj
CFLAGS_AUTO = -pipe -fno-asynchronous-unwind-tables -ffunction-sections -fdata-sections \
  -Werror=implicit-function-declaration -Werror=implicit-int -Werror=pointer-sign -Werror=pointer-arith
CFLAGS_C99FSE = -std=c99 -nostdinc -ffreestanding -fexcess-precision=standard \
  -fno-strict-aliasing
CFLAGS_MEMOPS =
CFLAGS_NOSSP = -fno-stack-protector
CPPFLAGS = -I$(DOLLY_INCLUDE)
LDFLAGS =
LIBCC =
OPTIMIZE_GLOBS = internal/*.c malloc/*.c string/*.c
SHARED_LIBS =
TOOL_LIBS =
ALL_TOOLS =
MALLOC_DIR = dlmalloc
