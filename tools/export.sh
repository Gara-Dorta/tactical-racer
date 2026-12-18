#!/usr/bin/env bash
# Exports the Linux and Windows builds, named after the game version (application/config/version
# in project.godot), and packs each for sharing:
#   build/linux/tactical-racer-<version>.x86_64      build/tactical-racer-<version>-linux.tar.gz
#   build/windows/tactical-racer-<version>.exe       build/tactical-racer-<version>-windows.zip
# and, for the Flatpak, the game's files alone, to run on Flathub's Godot runner:
#   build/tactical-racer-<version>.pck
# Run from the project root:
#     tools/export.sh            # linux and windows
#     tools/export.sh linux      # or just one: linux | windows | pck
set -euo pipefail

cd "$(dirname "$0")/.."
version=$(sed -n 's/^config\/version="\(.*\)"$/\1/p' project.godot)
if [[ -z "$version" ]]; then
	echo "export.sh: no config/version in project.godot" >&2
	exit 1
fi
name="tactical-racer-$version"
godot=(flatpak run org.godotengine.Godot --headless --path .)
targets=("$@")
(( ${#targets[@]} )) || targets=(linux windows)

for target in "${targets[@]}"; do
	case "$target" in
	linux)
		mkdir -p build/linux
		"${godot[@]}" --export-release "Linux" "build/linux/$name.x86_64"
		# tar keeps the executable bit.
		tar -czf "build/$name-linux.tar.gz" -C build/linux "$name.x86_64"
		echo "Built build/linux/$name.x86_64 and build/$name-linux.tar.gz"
		;;
	windows)
		mkdir -p build/windows
		"${godot[@]}" --export-release "Windows" "build/windows/$name.exe"
		rm -f "build/$name-windows.zip"
		(cd build/windows && zip -q "../$name-windows.zip" "$name.exe")
		echo "Built build/windows/$name.exe and build/$name-windows.zip"
		;;
	pck)
		mkdir -p build
		"${godot[@]}" --export-pack "Linux" "build/$name.pck"
		echo "Built build/$name.pck"
		;;
	*)
		echo "export.sh: unknown target '$target' (linux, windows or pck)" >&2
		exit 1
		;;
	esac
done
