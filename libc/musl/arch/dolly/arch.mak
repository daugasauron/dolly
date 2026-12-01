# The port's own sources stop the build at a warning; musl's, its public headers
# included, compile as upstream wrote them.
DOLLY_OBJS = $(foreach object,$(ALL_OBJS),$(if $(findstring /dolly/,$(object)),$(object)))
$(DOLLY_OBJS): CFLAGS_ALL += -Wall -Werror -isystem $(srcdir)/include

# What Dolly's libc leaves out (libc/omit.txt, beside this tree's Makefile):
# those headers are not installed and those sources not built.
OMITTED = $(addprefix $(srcdir)/,$(shell sed 's/\#.*//' $(srcdir)/omit.txt))
BASE_SRCS = $(filter-out $(OMITTED),$(sort $(wildcard $(BASE_GLOBS))))
INCLUDES = $(filter-out $(OMITTED),$(wildcard $(srcdir)/include/*.h $(srcdir)/include/*/*.h))
