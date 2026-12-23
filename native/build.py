"""Збірка модуля battle_native для Mac, Windows і Linux з будь-якої машини.
Потрібно: pip install ziglang; git clone -b godot-4.4-stable https://github.com/godotengine/godot-cpp
Запуск: python3 native/build.py <тека godot-cpp> [mac|win|linux ...]"""
import os, sys, json, subprocess, glob, hashlib
from concurrent.futures import ThreadPoolExecutor
CPP = os.path.abspath(sys.argv[1]); WANT = sys.argv[2:] or ["mac", "win", "linux"]
HERE = os.path.dirname(os.path.abspath(__file__)); OBJ = os.environ.get("NATIVE_OBJ", os.path.join(HERE, "build")); OUT = os.path.join(HERE, "..", "bin")
TARGETS = {"mac": ["aarch64-macos.11.0", "x86_64-macos.11.0"], "win": ["x86_64-windows-gnu"], "linux": ["x86_64-linux-gnu.2.28"]}
NAME = {"aarch64-macos.11.0": "battle_native.macos.arm64.dylib", "x86_64-macos.11.0": "battle_native.macos.x86_64.dylib",
	"x86_64-windows-gnu": "battle_native.windows.x86_64.dll", "x86_64-linux-gnu.2.28": "battle_native.linux.x86_64.so"}
gen = os.path.join(OBJ, "api"); os.makedirs(gen, exist_ok=True); os.makedirs(OUT, exist_ok=True)
sys.path.insert(0, CPP); os.chdir(CPP)
import binding_generator as bg, build_profile as bp
prof = os.path.join(OBJ, "profile.json"); json.dump({"enabled_classes": ["RefCounted", "OS", "Engine", "MainLoop", "SceneTree", "Script", "ScriptLanguage", "ResourceLoader", "EditorPlugin", "Node", "Resource"]}, open(prof, "w"))
if not os.path.exists(os.path.join(gen, "gen", "src")):
	bg._generate_bindings(bp.generate_trimmed_api("gdextension/extension_api.json", prof), True, "64", "single", gen)
SRC = glob.glob(CPP + "/src/**/*.cpp", recursive=True) + glob.glob(gen + "/gen/src/**/*.cpp", recursive=True)
OWN = glob.glob(HERE + "/src/*.cpp")
FL = ["-std=c++17", "-O3", "-ffast-math", "-fno-exceptions", "-fvisibility=hidden", "-fno-c++-static-destructors", "-DNDEBUG", "-DHOT_RELOAD_ENABLED=0", "-DTHREADS_ENABLED", "-w", "-g0",
	f"-I{CPP}/gdextension", f"-I{CPP}/include", f"-I{gen}/gen/include"]
ZIG = [sys.executable, "-m", "ziglang"]
def cc(t, f):
	o = os.path.join(OBJ, t, hashlib.md5(f.encode()).hexdigest()[:10] + "_" + os.path.basename(f) + ".o"); os.makedirs(os.path.dirname(o), exist_ok=True)
	if not os.path.exists(o) or os.path.getmtime(o) < max(os.path.getmtime(f), os.path.getmtime(HERE + "/src/men.h") if f in OWN else 0):
		ex = {"mac": ["-DMACOS_ENABLED", "-DUNIX_ENABLED"], "win": ["-DWINDOWS_ENABLED"], "lin": ["-DLINUX_ENABLED", "-DUNIX_ENABLED", "-fPIC"]}["mac" if "mac" in t else "win" if "win" in t else "lin"]
		r = subprocess.run(ZIG + ["c++", "-target", t, *FL, *ex, "-c", f, "-o", o], capture_output=True, text=True)
		if r.returncode: print(r.stderr[:3000]); raise SystemExit("помилка: " + f)
	return o
for w in WANT:
	for t in TARGETS[w]:
		with ThreadPoolExecutor(os.cpu_count()) as ex: objs = list(ex.map(lambda f: cc(t, f), SRC + OWN))
		rsp = os.path.join(OBJ, t, "objs.rsp"); open(rsp, "w").write("\n".join(objs))
		subprocess.run(ZIG + ["c++", "-target", t, "-shared", "-s", "-o", os.path.join(OUT, NAME[t]), "@" + rsp], check=True)
		for junk in glob.glob(OUT + "/*.pdb") + glob.glob(OUT + "/*.lib"): os.unlink(junk)
		print("готово", NAME[t], os.path.getsize(os.path.join(OUT, NAME[t])) // 1024, "КБ")
