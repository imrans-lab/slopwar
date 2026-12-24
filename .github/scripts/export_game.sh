#!/usr/bin/env bash
# Exports the game for the system it runs on, then starts the result without a screen.
# Godot can report errors and still exit with success, so the logs are read as well.
set -euo pipefail

check_log() {
	cat "$1"
	# Godot sometimes reports the music as still in use when it quits. That is harmless.
	if grep "ERROR:" "$1" | grep -v "resources still in use at exit"; then
		echo "Errors in $1" >&2
		exit 1
	fi
}

case "$RUNNER_OS" in
Linux) preset=Linux out=build/linux/slopwar.x86_64 game=$out library=build/linux/libsteam_input.so ;;
Windows) preset=Windows out=build/windows/slopwar.exe game=$out library=build/windows/steam_input.dll ;;
macOS)
	preset=macOS out=build/macos/slopwar.zip
	game=build/check/Slopwar.app/Contents/MacOS/Slopwar
	library=build/check/Slopwar.app/Contents/Frameworks/libsteam_input.dylib
	;;
esac

mkdir -p "$(dirname "$out")"
"$GODOT" --headless --path . --import > build/import.log 2>&1 || { cat build/import.log; exit 1; }
check_log build/import.log
"$GODOT" --headless --path . --export-release "$preset" "$out" > build/export.log 2>&1 || { cat build/export.log; exit 1; }
check_log build/export.log
if [[ "$RUNNER_OS" == macOS ]]; then
	unzip -q "$out" -d build/check
fi
test -s "$library" # Without it, Steam controllers are invisible.
"$game" --headless --log-file "$PWD/build/run.log" --quit-after 240
check_log build/run.log
if [[ "$RUNNER_OS" == Linux ]]; then
	tar -C build -czf build/slopwar-linux.tar.gz linux # Keeps the program executable.
fi
