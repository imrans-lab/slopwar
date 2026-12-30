#!/usr/bin/env bash
# Publish whichever player packages the build produced for the pushed tag.
set -euo pipefail

tag="${GITHUB_REF_NAME:?Expected a release tag}"
version="$(sed -n 's/^config\/version="\([^"]*\)"$/\1/p' project.godot)"
if [[ -z "$version" || ( "$tag" != "v$version" && "$tag" != "v$version-"* ) ]]; then
	echo "Tag $tag must match project.godot version $version, with an optional prerelease suffix." >&2
	exit 1
fi

mkdir -p build/release
packages=()
missing=()
notices=build/release/NOTICES.txt
release_exists=false
if release_assets="$(gh release view "$tag" --json assets --jq '.assets[].name' 2>/dev/null)"; then
	release_exists=true
fi
for entry in Linux:linux.tar.gz Windows:windows.zip macOS:macos.zip Web:web.zip Android:android.apk; do
	platform="${entry%%:*}"
	suffix="${entry#*:}"
	folder="build/artifacts/slopwar-$platform"
	asset="slopwar-$tag-$suffix"
	if [[ ! -s "$folder/slopwar-$suffix" || ! -s "$folder/NOTICES.txt" ]]; then
		if ! grep -Fxq -- "$asset" <<< "$release_assets"; then
			missing+=("$platform")
		fi
		continue
	fi
	package="build/release/$asset"
	cp "$folder/slopwar-$suffix" "$package"
	packages+=("$package")
	# Use the Android notices when available because the APK is distributed separately.
	if [[ ! -s "$notices" || "$platform" == Android ]]; then
		cp "$folder/NOTICES.txt" "$notices"
	fi
done
if (( ${#packages[@]} == 0 )); then
	echo "No player packages were built for $tag. Nothing can be released." >&2
	exit 1
fi

cat > build/release/notes.md <<'NOTES'
## Open the game

- **Linux:** Extract the archive and run `linux/slopwar.x86_64`.
- **Windows:** Extract the ZIP and run `windows/slopwar.exe`.
- **macOS:** Extract the ZIP and open `Slopwar.app`. The app is unnotarized. If macOS blocks it, check Privacy & Security.
- **Web:** Extract the ZIP, serve the `web` folder over HTTP, and open its `index.html` in a browser.
- **Android:** Install the arm64 debug APK. Replacing a debug build signed with a different key requires uninstalling it first, which removes its saved settings and logs.

The game is played on Linux during development. The first alpha also ran on macOS, without checking sound or controllers. Windows, Web and Android play are unverified. Successful iOS builds are available only as CI artifacts and require Apple signing for installation.
NOTES
if (( ${#missing[@]} > 0 )); then
	printf '\n## Missing packages\n\n' >> build/release/notes.md
	printf -- '- %s\n' "${missing[@]}" >> build/release/notes.md
fi

if [[ "$release_exists" == true ]]; then
	gh release upload "$tag" "${packages[@]}" LICENSE "$notices" --clobber
	gh release edit "$tag" --notes-file build/release/notes.md
else
	gh release create "$tag" "${packages[@]}" LICENSE "$notices" --verify-tag --prerelease \
		--title "Slopwar $tag" --notes-file build/release/notes.md
fi
