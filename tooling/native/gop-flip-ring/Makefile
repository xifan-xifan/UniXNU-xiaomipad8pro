OUT ?= ../../../out/gop-flip-ring
CFLAGS += -std=c11 -Wall -Wextra -Werror

.PHONY: all test
all: $(OUT)/gop-flip-ring

test: $(OUT)/gop-flip-ring
	"$(OUT)/gop-flip-ring" --selftest

$(OUT)/gop-flip-ring: gop-flip-ring.c
	mkdir -p "$(OUT)"
	$(CC) $(CFLAGS) -D_DARWIN_C_SOURCE -O2 -arch arm64 -mmacosx-version-min=13.0 gop-flip-ring.c -o "$@"
