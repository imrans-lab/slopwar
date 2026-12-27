#!/usr/bin/env bash
# Exports and packages the game for the selected platform in a build checkout.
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

target="${1:-$RUNNER_OS}"
library=""
export_flag=--export-release
case "$target" in
Linux) preset=Linux out=build/linux/slopwar.x86_64 library=build/linux/libsteam_input.so ;;
Windows) preset=Windows out=build/windows/slopwar.exe library=build/windows/steam_input.dll ;;
macOS)
	preset=macOS out=build/slopwar-macos.zip
	library=build/check/Slopwar.app/Contents/Frameworks/libsteam_input.dylib
	;;
Web) preset=Web out=build/web/index.html ;;
Android)
	preset=Android out=build/slopwar-android.apk export_flag=--export-debug
	export JAVA_HOME="${JAVA_HOME_17_X64:-${JAVA_HOME:?Set JAVA_HOME for the Android export}}"
	: "${ANDROID_HOME:?Set ANDROID_HOME to the Android SDK path}"
	XDG_CONFIG_HOME="$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/slopwar-android.XXXXXXXX")"
	export XDG_CONFIG_HOME
	export GODOT_ANDROID_KEYSTORE_DEBUG_PATH="$XDG_CONFIG_HOME/slopwar.keystore"
	export GODOT_ANDROID_KEYSTORE_DEBUG_USER=slopwar-debug
	GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD="$(openssl rand -hex 24)"
	export GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD
	"$JAVA_HOME/bin/keytool" -genkeypair -keystore "$GODOT_ANDROID_KEYSTORE_DEBUG_PATH" \
		-storepass:env GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD -keypass:env GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD \
		-alias "$GODOT_ANDROID_KEYSTORE_DEBUG_USER" -dname "CN=Slopwar Android Debug" \
		-keyalg RSA -keysize 2048 -validity 365
	;;
iOS) preset=iOS out=build/ios/Slopwar.ipa ;;
*) echo "Unknown export target $target" >&2; exit 1 ;;
esac

if [[ -z "$library" ]]; then
	# Skip importing the desktop extension when its library is absent.
	touch src/steam_input/.gdignore
fi
mkdir -p "$(dirname "$out")"
notices=build/NOTICES.txt
"$GODOT" --headless --audio-driver Dummy --path . --script tools/write_notices.gd -- "$notices"
test -s "$notices"
"$GODOT" --headless --path . --import > build/import.log 2>&1 || { cat build/import.log; exit 1; }
check_log build/import.log
"$GODOT" --headless --path . "$export_flag" "$preset" "$out" > build/export.log 2>&1 || { cat build/export.log; exit 1; }
check_log build/export.log
if [[ "$target" == macOS ]]; then
	unzip -q "$out" -d build/check
fi
if [[ -n "$library" ]]; then
	test -s "$library" # The desktop package includes support for Steam controllers.
fi
case "$target" in
Linux)
	cp LICENSE "$notices" build/linux/
	tar -C build -czf build/slopwar-linux.tar.gz linux # Keeps the program executable.
	;;
Windows|Web)
	folder="$(dirname "$out")"
	cp LICENSE "$notices" "$folder/"
	python -m zipfile -c "build/slopwar-${folder##*/}.zip" "$folder"
	;;
macOS) zip -q -j "$out" LICENSE "$notices" ;;
Android)
	# The export preset includes both files before Godot signs the APK.
	unzip -p "$out" assets/LICENSE | cmp LICENSE -
	unzip -p "$out" "assets/$notices" | cmp "$notices" -
	;;
esac
if [[ "$target" == iOS ]]; then
	if [[ "$RUNNER_OS" == macOS ]]; then
		derived="$(mktemp -d)"
		xcodebuild -project build/ios/Slopwar.xcodeproj -scheme Slopwar -configuration Release \
			-sdk iphoneos -derivedDataPath "$derived" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO DEVELOPMENT_TEAM= build
		cp -R "$derived/Build/Products/Release-iphoneos/Slopwar.app" build/ios/
	fi
	cp LICENSE "$notices" build/ios/
	tar -C build -czf build/slopwar-ios.tar.gz ios
fi
