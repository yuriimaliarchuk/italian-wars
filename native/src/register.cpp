#include "men.h"
#include <gdextension_interface.h>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/godot.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/classes/resource.hpp>
#include <godot_cpp/classes/node.hpp>
using namespace godot;
// godot-cpp записує класи рушія статичними об'єктами, а у збірці для Windows компонувальник їх викидає:
// тоді на кожен загін консоль пише «Cannot find instance binding callbacks for class 'RefCounted'». Тому — явно.
template <class T> static void known() { internal::register_engine_class(T::get_class_static(), &T::_gde_binding_callbacks); }
static void init(ModuleInitializationLevel l) {
	if (l != MODULE_INITIALIZATION_LEVEL_SCENE) return;
	known<Object>(); known<RefCounted>(); known<Resource>(); known<Node>();
	GDREGISTER_CLASS(BattleNative);
}
static void fini(ModuleInitializationLevel) {}
extern "C" GDExtensionBool GDE_EXPORT battle_native_init(GDExtensionInterfaceGetProcAddress a, GDExtensionClassLibraryPtr l, GDExtensionInitialization *i) {
	GDExtensionBinding::InitObject o(a, l, i);
	o.register_initializer(init); o.register_terminator(fini);
	o.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
	return o.init();
}
