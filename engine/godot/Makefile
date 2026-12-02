# engine/godot/Makefile: the TaikoCore GDExtension (ENGINE-10, ENGINE-12).
#   make          godot-cpp once (pinned in get_godot_cpp.sh), then the bridge into bin/
#   make clean    remove bin/ (keeps the godot-cpp checkout)
#
# There is no scons: cmake builds godot-cpp, g++ builds the bridge, and both
# are linked against the one core library.

GODOT    ?= godot
CXX      ?= g++
JOBS     ?= $(shell nproc)

CXXFLAGS := -std=c++17 -O2 -g -fPIC -ffp-contract=off \
            -Wall -Wextra -Werror -Wshadow -Wvla \
            -fno-exceptions
# RTTI stays on: godot-cpp's Wrapped::_postinitialize dynamic_casts inside
# the class's own vtable, and -fno-rtti makes that read a missing typeinfo.

CORE_DIR := ../../core
CORE_LIB := ../../build/libcore.a

GODOT_CPP  := godot-cpp
GCB_BUILD  := bin/godot-cpp-build
GCB_LIB    := $(GCB_BUILD)/bin/libgodot-cpp.linux.template_debug.x86_64.a
GEN_INC    := $(GCB_BUILD)/gen/include
API_JSON   := bin/extension_api.json

BIN      := bin
LIB      := $(BIN)/libtaiko_core.so
SRC      := $(wildcard bridge/*.cpp)
OBJ      := $(SRC:bridge/%.cpp=$(BIN)/obj/%.o)

# the vendored decoders (bridge/third_party/README.md): one C object,
# warnings off - that TU is almost entirely library code, not ours to fix
THIRD_DIR := bridge/third_party
THIRD_SRC := $(THIRD_DIR)/decoders.c
THIRD_HDR := $(THIRD_DIR)/decoders.h $(THIRD_DIR)/stb_vorbis.c \
             $(THIRD_DIR)/dr_mp3.h $(THIRD_DIR)/dr_wav.h
THIRD_OBJ := $(BIN)/obj/decoders.o

# the drum's sound output: plain C on PipeWire
PW_CFLAGS := $(patsubst -I%,-isystem %,$(shell pkg-config --cflags libpipewire-0.3))
PW_LIBS   := $(shell pkg-config --libs libpipewire-0.3)
DRUM_OBJ  := $(BIN)/obj/drum_out.o

CPPFLAGS := -I $(CORE_DIR) -I $(BIN) \
            -isystem $(GODOT_CPP)/include -isystem $(GEN_INC)
LDLIBS   := -lm -ldl -pthread -lwayland-client $(PW_LIBS)

.PHONY: all bridge clean FORCE

all: $(LIB)
bridge: $(LIB)

# 1. the build id, from the commit being built
$(BIN)/build_id.h: FORCE
	@mkdir -p $(BIN)
	@printf '#ifndef TAIKO_BUILD_ID\n# define TAIKO_BUILD_ID "%s"\n#endif\n' \
		"$$(git rev-parse --short HEAD)" > $@.tmp
	@if cmp -s $@.tmp $@; then rm -f $@.tmp; else mv $@.tmp $@; fi

# 2. godot-cpp: fetched and bound to this Godot by the script, built here
$(API_JSON):
	@mkdir -p $(BIN)
	cd $(BIN) && $(GODOT) --headless --dump-extension-api

$(GCB_BUILD)/CMakeCache.txt: $(API_JSON)
	./get_godot_cpp.sh

$(GCB_LIB): $(GCB_BUILD)/CMakeCache.txt
	cmake --build $(GCB_BUILD) --parallel $(JOBS)

# 3. the core, built by the repo's one core build
$(CORE_LIB):
	$(MAKE) -C ../.. build/libcore.a

# 4. the bridge (after godot-cpp: its generated headers come with it)
$(BIN)/obj/%.o: bridge/%.cpp $(BIN)/build_id.h $(GCB_LIB)
	@mkdir -p $(dir $@)
	$(CXX) $(CXXFLAGS) $(CPPFLAGS) -MMD -MP -c $< -o $@

$(THIRD_OBJ): $(THIRD_SRC) $(THIRD_HDR)
	@mkdir -p $(dir $@)
	$(CC) -std=c11 -O2 -g -fPIC -w -c $(THIRD_SRC) -o $@

$(DRUM_OBJ): bridge/drum_out.c bridge/drum_out.h
	@mkdir -p $(dir $@)
	$(CC) -std=gnu17 -O2 -g -fPIC -Wall -Wextra -Werror -Wshadow \
		$(PW_CFLAGS) -c $< -o $@

$(LIB): $(OBJ) $(THIRD_OBJ) $(DRUM_OBJ) $(GCB_LIB) $(CORE_LIB)
	$(CXX) $(CXXFLAGS) -shared -o $@ $(OBJ) $(THIRD_OBJ) $(DRUM_OBJ) $(GCB_LIB) \
		$(CORE_LIB) $(LDLIBS)

clean:
	rm -rf $(BIN)

-include $(OBJ:.o=.d)
