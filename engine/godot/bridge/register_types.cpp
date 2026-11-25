/* engine/godot/bridge/register_types.cpp: the GDExtension entry point.
   Registers TaikoCore with the scene level of the engine. */
# include <godot_cpp/core/class_db.hpp>
# include <godot_cpp/core/defs.hpp>
# include <godot_cpp/godot.hpp>

# include "taiko_core.h"
# include "taiko_audio.h"
# include "taiko_keys.h"
# include "taiko_drum.h"

using namespace godot;

static void taiko_scene_init(ModuleInitializationLevel level)
{
	if (level != MODULE_INITIALIZATION_LEVEL_SCENE)
		return;
	ClassDB::register_class<TaikoCore>();
	ClassDB::register_class<TaikoAudio>();
	ClassDB::register_class<TaikoKeys>();
	ClassDB::register_class<TaikoDrum>();
}

static void taiko_scene_terminate(ModuleInitializationLevel level)
{
	if (level != MODULE_INITIALIZATION_LEVEL_SCENE)
		return;
}

extern "C"
{
GDExtensionBool GDE_EXPORT taiko_core_library_init(
	const GDExtensionInterfaceGetProcAddress get_proc_address,
	const GDExtensionClassLibraryPtr library,
	GDExtensionInitialization *initialization)
{
	GDExtensionBinding::InitObject init_object(get_proc_address, library,
		initialization);

	init_object.register_initializer(taiko_scene_init);
	init_object.register_terminator(taiko_scene_terminate);
	init_object.set_minimum_library_initialization_level(
		MODULE_INITIALIZATION_LEVEL_SCENE);
	return (init_object.init());
}
}
