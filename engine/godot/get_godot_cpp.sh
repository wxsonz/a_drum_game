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

# 1. the source, branch master, shallow
if [ ! -d godot-cpp ]; then
	git clone --depth 1 --branch master \
		https://github.com/godotengine/godot-cpp godot-cpp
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
