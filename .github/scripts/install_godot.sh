#!/usr/bin/env bash
# Puts Godot and the selected export template into ~/godot-ci, checked against the official
# checksums, and tells later steps where Godot is.
set -euo pipefail

version=4.6.2
base="https://github.com/godotengine/godot/releases/download/$version-stable"
home="$HOME/godot-ci"
templates_sum=ce6a91e8d86df3183452c5e40d75fa0faf94268257b1d3dc1e4538caa277ca7c0fd3d113f8104a5515c3af84d49c5cefc77d7d1e7847ba422413d5466feb49fd

case "$RUNNER_OS" in
Linux)
	archive="Godot_v$version-stable_linux.x86_64.zip"
	sum=b6e4d5a716085e9649905be2afe77f723f97853544fb33392ce3d32594c730a95d9eb4d1042ed51508904c9e1d996bd36b7c7a2bf4f93f5b1885e98d81b792e7
	program="$home/Godot_v$version-stable_linux.x86_64"
	template=linux_release.x86_64
	template_dir="$HOME/.local/share/godot/export_templates"
	;;
Windows)
	archive="Godot_v$version-stable_win64.exe.zip"
	sum=01c3bc0ede0f8771e810832fb92ce52a3a4352af7b7ac32a81a8edf05bb30760f56a6ab7e17cebc80b81c4f609a95c24c2fdbbe6929ac4e0285cb8f654b56d78
	program="$(cygpath -m "$home")/Godot_v$version-stable_win64_console.exe"
	template=windows_release_x86_64.exe
	template_dir="$(cygpath -u "$APPDATA")/Godot/export_templates"
	;;
macOS)
	archive="Godot_v$version-stable_macos.universal.zip"
	sum=a4ef421d7ff0d50a0cd8ff2cb935ae0757c769e3f5cc29af13d1c44317d4469b2c0b3bd922f43b8806688604b7fa4b68c8e7e0b559656b8db375917da55418b2
	program="$home/Godot.app/Contents/MacOS/Godot"
	template=macos.zip
	template_dir="$HOME/Library/Application Support/Godot/export_templates"
	;;
esac
template="${1:-$template}"

fetch() { # name, checksum
	curl --fail --silent --show-error --location --retry 3 --output "$1" "$base/$1"
	local checksum=(sha512sum)
	if ! command -v sha512sum >/dev/null; then
		checksum=(shasum -a 512)
	fi
	printf '%s  %s\n' "$2" "$1" | "${checksum[@]}" -c -
}

if [[ ! -e "$home/$template" ]]; then # Not restored from the cache.
	mkdir -p "$home"
	cd "$home"
	templates="Godot_v$version-stable_export_templates.tpz"
	fetch "$archive" "$sum"
	fetch "$templates" "$templates_sum"
	if [[ "$RUNNER_OS" == Windows ]]; then
		python - "$archive" "$templates" "$template" <<'PY'
from pathlib import Path
from sys import argv
from zipfile import ZipFile

editor, templates, name = argv[1:]
with ZipFile(editor) as package:
    package.extractall()
with ZipFile(templates) as package:
    Path(package.extract(f"templates/{name}")).replace(name)
PY
	else
		unzip -q "$archive"
		unzip -q -j "$templates" "templates/$template"
	fi
	rm "$archive" "$templates"
fi
mkdir -p "$template_dir/$version.stable"
cp "$home/$template" "$template_dir/$version.stable/"
echo "GODOT=$program" >> "$GITHUB_ENV"
