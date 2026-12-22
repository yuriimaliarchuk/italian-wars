#include "men.h"
#include <gdextension_interface.h>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/godot.hpp>
using namespace godot;
static void init(ModuleInitializationLevel l) { if (l == MODULE_INITIALIZATION_LEVEL_SCENE) GDREGISTER_CLASS(BattleNative); }
static void fini(ModuleInitializationLevel) {}
extern "C" GDExtensionBool GDE_EXPORT battle_native_init(GDExtensionInterfaceGetProcAddress a, GDExtensionClassLibraryPtr l, GDExtensionInitialization *i) {
	GDExtensionBinding::InitObject o(a, l, i);
	o.register_initializer(init); o.register_terminator(fini);
	o.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
	return o.init();
}
