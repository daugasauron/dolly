#define LDSO_ARCH "dolly"

/* No dynamic linker runs on Dolly: dso@0 loads modules. */
#define CRTJMP(pc,sp) __builtin_trap()
