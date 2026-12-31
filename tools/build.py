"""Builds everything the game needs that is not kept in git.

Usage: python3 tools/build.py [models] [sounds] [native]     (no names means all three)

models  needs Blender 5.2 (set BLENDER if it is not on the path)
sounds  needs tools/requirements.txt
native  needs a C compiler (set CC to choose one) and Godot (set GODOT if it is not on the path)
"""
import os
import platform
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GENERATED = ROOT / "assets/generated"
MODELS = ("ship_a", "ship_b", "ship_c", "slow_harvest", "escape_pod", "giraffe_pod", "plant_pod", "prize_garden")
# How each system names and links the library. The names match steam_input.gdextension.
NATIVE = {
    "Linux": ("libsteam_input.so", ["-shared", "-fPIC"]),
    "Darwin": ("libsteam_input.dylib", ["-dynamiclib", "-arch", "arm64", "-arch", "x86_64", "-mmacosx-version-min=11.0"]),
    "Windows": ("steam_input.dll", ["-shared", "-static-libgcc"]),
}


def run(command: list[str], cwd: Path = ROOT) -> None:
    done = subprocess.run(command, check=False, cwd=cwd, capture_output=True, text=True)
    if done.returncode != 0:
        sys.exit(f"{' '.join(command)}\n{done.stdout}{done.stderr}\nfailed with exit code {done.returncode}")


def build_model(name: str) -> None:
    run([os.environ.get("BLENDER", "blender"), "-b", "--factory-startup", "--python-exit-code", "1",
         "-P", str(ROOT / f"assets/models/build_{name}.py"), "--", str(GENERATED)])


def models() -> None:
    with ThreadPoolExecutor() as pool:
        list(pool.map(build_model, MODELS))


def sounds() -> None:
    run([sys.executable, str(ROOT / "assets/sounds/make_sounds.py"), str(GENERATED)])


def native() -> None:
    name, link = NATIVE[platform.system()]
    folder = ROOT / "src/steam_input/bin"
    folder.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory() as headers:
        run([os.environ.get("GODOT", "godot"), "--headless", "--dump-gdextension-interface", "--quit"], Path(headers))
        run([os.environ.get("CC", "gcc" if platform.system() == "Windows" else "cc"), "-std=c11", "-Wall", "-Wextra",
             "-Werror", "-O2", "-I", headers, *link, str(ROOT / "src/steam_input/steam_input.c"), "-o", str(folder / name)])


def main() -> None:
    parts = {"models": models, "sounds": sounds, "native": native}
    wanted = sys.argv[1:] or list(parts)
    if unknown := set(wanted) - set(parts):
        sys.exit(f"Unknown part: {', '.join(sorted(unknown))}\n{__doc__}")
    GENERATED.mkdir(exist_ok=True)
    for name in wanted:
        parts[name]()
        print(f"Built {name}.")


main()
