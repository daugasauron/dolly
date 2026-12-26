.RECIPEPREFIX := >
# As upstream's Makefiles build zstd for one thread, without the gzip, xz and lz4 formats; frames since 0.5 are read.
LIBRARY := $(patsubst %.c,%.o,$(wildcard lib/common/*.c lib/compress/*.c lib/decompress/*.c lib/dictBuilder/*.c) $(addprefix lib/legacy/zstd_v0,5.c 6.c 7.c))
PROGRAM := $(patsubst %.c,%.o,$(wildcard programs/*.c))
zstd: $(PROGRAM) libzstd.a
>cc $^ -o $@
libzstd.a: $(LIBRARY)
>ar rcs $@ $^
%.o: %.c
>cc -O2 -DXXH_NAMESPACE=ZSTD_ -DDEBUGLEVEL=0 -DZSTD_LEGACY_SUPPORT=5 -DBACKTRACE_ENABLE=0 -I lib -I lib/common -I lib/dictBuilder -I lib/legacy -MMD -c $< -o $@
-include $(LIBRARY:.o=.d) $(PROGRAM:.o=.d)
