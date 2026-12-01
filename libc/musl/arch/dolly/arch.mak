# The port's own sources stop the build at a warning; musl's, its public headers
# included, compile as upstream wrote them.
DOLLY_OBJS = $(foreach object,$(ALL_OBJS),$(if $(findstring /dolly/,$(object)),$(object)))
$(DOLLY_OBJS): CFLAGS_ALL += -Wall -Werror -isystem $(srcdir)/include
