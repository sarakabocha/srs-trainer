# make          builds stall.nds
# make test     checks the review rules and save files on the Mac
# make preview  plays a day on the Mac and saves pictures of the screens in build/preview

export WONDERFUL_TOOLCHAIN ?= /opt/wonderful
export BLOCKSDS            ?= $(WONDERFUL_TOOLCHAIN)/thirdparty/blocksds/core
export BLOCKSDSEXT         ?= $(WONDERFUL_TOOLCHAIN)/thirdparty/blocksds/external

NAME          := stall
GAME_TITLE    := Tteokbokki stall
GAME_SUBTITLE := Korean words
GAME_AUTHOR   := srs-trainer
SOURCEDIRS    := source
NITROFSDIR    := nitrofs

HOST = clang -std=gnu11 -Wall -Wextra -fsanitize=address,undefined -g

include $(BLOCKSDS)/sys/default_makefiles/rom_arm9/Makefile

# Pictures and fonts are inside the game file
$(ROM): $(shell find nitrofs -type f)

.PHONY: test preview
test:
	@rm -rf build/host && mkdir -p build/host/card
	@$(HOST) -Wno-unused-parameter host/test_rules.c source/srs.c source/store.c source/cook.c source/story.c -o build/host/rules
	@build/host/rules build/host/card
	@python3 host/test_words.py

preview:
	@rm -rf build/preview && mkdir -p build/preview build/host
	@$(HOST) host/preview.c source/srs.c source/store.c source/draw.c source/cook.c source/story.c source/game.c -o build/host/preview
	@build/host/preview nitrofs - 2026-12-29 build/preview
	@rm -rf build/host/practice && mkdir -p build/host/practice && cp host/practice/*.tsv build/host/practice
	@$(HOST) host/preview_practice.c source/srs.c source/store.c source/draw.c source/cook.c source/story.c source/game.c -o build/host/preview_practice
	@build/host/preview_practice nitrofs build/host/practice 2026-12-29 build/preview
