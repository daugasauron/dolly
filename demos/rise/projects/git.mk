.RECIPEPREFIX := >
SOURCES := $(file <dolly-sources.txt) common-main.c git.c
OBJECTS := $(addprefix objects/,$(SOURCES:.c=.o))
CPPFLAGS := \
  -O1 \
  -std=gnu99 \
  -Wno-ignored-attributes \
  -D_DEFAULT_SOURCE \
  -DNO_GETTEXT \
  -DNO_ICONV \
  -DNO_EXPAT \
  -DNO_CURL \
  -pthread \
  -DNO_UNIX_SOCKETS \
  -DNO_OPENSSL \
  -DNO_PERL \
  -DNO_PYTHON \
  -DNO_IPV6 \
  -DNO_MMAP \
  -DNO_REGEX \
  -DGAWK \
  -DNO_MBSUPPORT \
  -DNO_STRLCPY \
  -DSHA1_BLK \
  -DSHA256_BLK \
  -DHAVE_ALLOCA_H \
  -DHAVE_STRINGS_H \
  -DHAVE_CLOCK_GETTIME \
  -DHAVE_GETRANDOM \
  '-DGIT_VERSION_H="version-def.h"' \
  '-DBINDIR="/usr/bin"' \
  '-DGIT_EXEC_PATH="/usr/libexec/dolly"' \
  '-DDEFAULT_GIT_TEMPLATE_DIR="/usr/share/git-core/templates"' \
  '-DFALLBACK_RUNTIME_PREFIX="/usr"' \
  '-DGIT_HOST_CPU="wasm64"' \
  '-DGIT_LOCALE_PATH="/usr/share/locale"' \
  '-DSHELL_PATH="/bin/slop"' \
  '-DDEFAULT_PAGER="$$(command -v less || command -v cat)"' \
  '-DPAGER_ENV="LESS=FRX LV=-c"' \
  '-DETC_GITCONFIG="/etc/gitconfig"' \
  '-DETC_GITATTRIBUTES="/etc/gitattributes"' \
  '-DGIT_HTML_PATH="/usr/share/doc/git/html"' \
  '-DGIT_MAN_PATH="/usr/share/man"' \
  '-DGIT_INFO_PATH="/usr/share/info"' \
  -I compat/regex \
  -I . \
  -MMD \
  -include dolly/runtime.h
all: git
objects/%.o: %.c
>@mkdir -p $(dir $@)
>cc $(CPPFLAGS) -c $< -o $@
git: objects/common-main.o objects/git.o libgit.a
>cc -pthread $^ -lz -o $@
libgit.a: $(filter-out objects/common-main.o objects/git.o,$(OBJECTS))
>ar rcs $@ $^
-include $(OBJECTS:.o=.d)
