# Makefile: one core build (ENGINE-12), the tools, and the checks.
#   make              build/libcore.a, tools/run, tools/test_system, tools/pin_diff
#   make test-<x>     the system tests of one folder (tests/<x>/)
#   make check        everything that must pass before a commit (CHECK-7)
#   make bridge       the Godot GDExtension (engine/godot/Makefile)

CC      ?= cc
CFLAGS  := -Wall -Wextra -Werror -std=c17 -Wshadow -Wvla -ffp-contract=off \
           -fPIC -O2 -g -I core
LDLIBS  := -lm
BUILD   := build
GODOT   ?= godot

SYSTEMS := lib data chart input run route autoplay judge branch score view

# a folder with no .c file yet is stood in for by stubs/<x>_stub.c
have_code = $(wildcard core/$(1)/*.c)
CORE_SRC  := core/core.c core/tick.c \
             $(foreach s,$(SYSTEMS),$(if $(call have_code,$(s)), \
                 $(call have_code,$(s)),stubs/$(s)_stub.c))
CORE_OBJ  := $(CORE_SRC:%.c=$(BUILD)/%.o)

TOOL_MAINS  := tools/run.c tools/test_system.c tools/pin_diff.c
TOOL_SHARED := $(filter-out $(TOOL_MAINS),$(wildcard tools/*.c))
TOOL_OBJ    := $(TOOL_SHARED:%.c=$(BUILD)/%.o)

OLD_TESTS := diagnosis_test history_test search_test

.PHONY: all check structure game-tests old-tests bridge clean \
        $(addprefix test-,$(SYSTEMS))

all: $(BUILD)/libcore.a tools/run tools/test_system tools/pin_diff

$(BUILD)/libcore.a: $(CORE_OBJ)
	@mkdir -p $(dir $@)
	rm -f $@
	ar rcs $@ $^

$(BUILD)/%.o: %.c
	@mkdir -p $(dir $@)
	$(CC) $(CFLAGS) -MMD -MP -c $< -o $@

tools/run: $(BUILD)/tools/run.o $(TOOL_OBJ) $(BUILD)/libcore.a
	$(CC) $(CFLAGS) $^ -o $@ $(LDLIBS)

tools/test_system: $(BUILD)/tools/test_system.o $(TOOL_OBJ) $(BUILD)/libcore.a
	$(CC) $(CFLAGS) $^ -o $@ $(LDLIBS)

tools/pin_diff: $(BUILD)/tools/pin_diff.o
	$(CC) $(CFLAGS) $^ -o $@ $(LDLIBS)

# tests/<x>/*.c: small C programs linked with libcore.a, for what a system
# test can't reach (lib, init errors, read functions); each returns 0 on pass.
# tests/<x>/*.txt: system tests (CHECK-9). A folder may have both.
$(addprefix test-,$(SYSTEMS)): test-%: $(BUILD)/libcore.a
	@set -e; n=0; \
	for t in $(wildcard tests/$*/*.c); do \
		$(CC) $(CFLAGS) $$t $(BUILD)/libcore.a -o $(BUILD)/$*_$$(basename $$t .c) $(LDLIBS); \
		$(BUILD)/$*_$$(basename $$t .c); n=$$((n+1)); \
	done; \
	if [ -n "$(wildcard tests/$*/*.txt)" ]; then \
		$(MAKE) -s tools/test_system; \
		tools/test_system $(wildcard tests/$*/*.txt); \
		n=$$((n+$(words $(wildcard tests/$*/*.txt)))); \
	fi; \
	[ $$n -gt 0 ] || { echo "test-$*: no tests in tests/$*/"; exit 1; }; \
	echo "test-$*: $$n pass"

structure: all
	tools/check/all

game-tests: all
	tools/check/game_tests

# CONVERT-1: the old game's own tests keep passing
old-tests:
	@mkdir -p $(BUILD)
	@set -e; for t in $(OLD_TESTS); do \
		echo "== $$t"; \
		$(GODOT) --headless --path . --audio-driver Dummy \
			--script res://tests/$$t.gd > $(BUILD)/$$t.log 2>&1 \
			|| { cat $(BUILD)/$$t.log; exit 1; }; \
		tail -n 1 $(BUILD)/$$t.log; \
	done

check: all structure $(addprefix test-,$(SYSTEMS)) game-tests old-tests

bridge: $(BUILD)/libcore.a
	$(MAKE) -C engine/godot

clean:
	rm -rf $(BUILD) tools/run tools/test_system tools/pin_diff

-include $(CORE_OBJ:.o=.d) $(TOOL_OBJ:.o=.d)
