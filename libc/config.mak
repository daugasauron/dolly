# What musl's configure would write for Dolly, which it does not know
# (configure refuses an unknown architecture). CC is the host's compiler, the
# pinned container's clang (libc/build-host.sh): Dolly's triple, whose macros
# an unpatched clang does not define, and the target features Dolly's cc
# sets itself. The flags are those Dolly's cc takes too: libc/prepare.sh
# writes this build's commands for both (build.list). Visibility is default, as
# cc compiles programs, so that a host of loadable modules can export the libc;
# the code is static, as musl builds libc.a (cc compiles position-independent).
ARCH = dolly
SUBARCH =
ASMSUBARCH =
srcdir = .
prefix = /usr
includedir = $(prefix)/include
CC = /emsdk/upstream/bin/clang --target=wasm64-unknown-dolly -D__dolly__=1 -D__unix__=1 -matomics -mbulk-memory \
  -mmutable-globals -mmultivalue -mreference-types -fwasm-exceptions -mllvm -wasm-use-legacy-eh=0 -mllvm -wasm-enable-sjlj
AR = /emsdk/upstream/bin/llvm-ar
RANLIB = /emsdk/upstream/bin/llvm-ranlib
CFLAGS = -O2 -fno-pic -fvisibility=default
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
