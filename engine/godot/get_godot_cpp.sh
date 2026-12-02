#!/bin/sh
# get_godot_cpp.sh: fetch godot-cpp and bind it to this machine's Godot.
#
# godot-cpp is not in git (engine/godot/godot-cpp/). Its bindings come from
# the API dump of the Godot that will load the bridge, so the two are always
# the same version. Then cmake is configured once into bin/godot-cpp-build/;
# engine/godot/Makefile builds it.
set -eu

cd "$(dirname "$0")"

GODOT=${GODOT:-godot}

# 1. the source, one pinned commit of master, shallow. master moves with
# Godot's next release, so a new commit can stop building; move the pin on
# purpose, after `make bridge && make check` pass with it.
GODOT_CPP_REV=327ba4aadfd28837d46d7524e8e69283b9af0c62	# 2026-12-01
if [ ! -d godot-cpp ]; then
	git init -q godot-cpp
	git -C godot-cpp fetch -q --depth 1 \
		https://github.com/godotengine/godot-cpp "$GODOT_CPP_REV"
	git -C godot-cpp checkout -q FETCH_HEAD
fi

# 2. the API of the Godot on this machine (4.7), as godot-cpp's custom API
mkdir -p bin
if [ ! -f bin/extension_api.json ]; then
	( cd bin && "$GODOT" --headless --dump-extension-api )
fi
test -s bin/extension_api.json

# 3. configure the one godot-cpp build: cmake + g++, no scons
cmake -S godot-cpp -B bin/godot-cpp-build \
	-DGODOTCPP_CUSTOM_API_FILE="$PWD/bin/extension_api.json" \
	-DGODOTCPP_TARGET=template_debug \
	-DCMAKE_BUILD_TYPE=Debug
