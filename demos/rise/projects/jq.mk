.RECIPEPREFIX := >
# The makefile of demos/tools/Dollyfile-jq, for the folder it is in.
# The lexer and parser ship generated: no rule remakes them with lex and yacc.
MAKEFLAGS += -r
# Not claimed: gamma and arc4random, which libc lacks, and __thread
# storage, in whose place jq keeps a thread's data under pthread keys.
MATH := ACOS ACOSH ASIN ASINH ATAN2 ATAN ATANH CBRT CEIL COPYSIGN COS COSH DREM ERF ERFC EXP10 \
  EXP2 EXP EXPM1 FABS FDIM FLOOR FMA FMAX FMIN FMOD FREXP HYPOT J0 J1 JN LDEXP LGAMMA LOG10 \
  LOG1P LOG2 LOG LOGB MODF LGAMMA_R NEARBYINT NEXTAFTER NEXTTOWARD POW REMAINDER RINT ROUND \
  SCALB SCALBLN SIGNIFICAND SCALBN ILOGB SIN SINH SQRT TAN TANH TGAMMA TRUNC Y0 Y1 YN
HAVE := $(MATH) ALLOCA_H ATEXIT GETENTROPY GETTIMEOFDAY GMTIME GMTIME_R ISATTY LIBONIG \
  LOCALTIME LOCALTIME_R MEMMEM PTHREAD_KEY_CREATE PTHREAD_ONCE SETENV SETLOCALE STRFTIME \
  STRPTIME TIMEGM TM_TM_GMT_OFF
# _GNU_SOURCE as AC_USE_SYSTEM_EXTENSIONS defines it.
CPPFLAGS := $(addprefix -DHAVE_,$(HAVE)) -D_GNU_SOURCE=1 -DIEEE_8087=1 -DUSE_DECNUM=1 \
  -I . -I src -I vendor -I vendor/oniguruma/src
# The sources of upstream's Makefile.am: libjq, its lexer and parser, jq.
NAMES := builtin bytecode compile execute jq_test jv jv_alloc jv_aux jv_dtoa jv_file jv_parse \
  jv_print jv_unicode linker locfile util jv_dtoa_tsd lexer parser main
# Oniguruma's, without its POSIX API.
ONIG := regparse regcomp regexec regenc regerror regext regsyntax regtrav regversion st reggnu \
  unicode unicode_unfold_key unicode_fold1_key unicode_fold2_key unicode_fold3_key ascii utf8 \
  utf16_be utf16_le utf32_be utf32_le euc_jp euc_jp_prop sjis sjis_prop iso8859_1 iso8859_2 \
  iso8859_3 iso8859_4 iso8859_5 iso8859_6 iso8859_7 iso8859_8 iso8859_9 iso8859_10 iso8859_11 \
  iso8859_13 iso8859_14 iso8859_15 iso8859_16 euc_tw euc_kr big5 gb18030 koi8_r cp1251 onig_init
OBJECTS := $(addprefix src/,$(addsuffix .o,$(NAMES))) \
  $(addprefix vendor/decNumber/,decContext.o decNumber.o) \
  $(addprefix vendor/oniguruma/src/,$(addsuffix .o,$(ONIG)))
jq: $(OBJECTS)
>cc $^ -lm -o $@
bytes: bytes.c
>cc $< -o $@
src/builtin.inc: src/builtin.jq bytes
>./bytes < $< > $@
src/builtin.o: src/builtin.inc
%.o: %.c
>cc -O2 $(CPPFLAGS) -MMD -c $< -o $@
-include $(OBJECTS:.o=.d)
