OUT ?= ../../../out/gop-flip-sampler
CFLAGS += -std=c11 -Wall -Wextra -Werror

.PHONY: all test
all: $(OUT)/gop-flip-sampler

test: $(OUT)/gop-flip-sampler
	"$(OUT)/gop-flip-sampler" --selftest

$(OUT)/gop-flip-sampler: gop-flip-sampler.c
	mkdir -p "$(OUT)"
	$(CC) $(CFLAGS) -D_DARWIN_C_SOURCE -O2 -arch arm64 -mmacosx-version-min=13.0 gop-flip-sampler.c -o "$@"
