#!/usr/bin/env bash
# Builds the Linux desktop game from godot/: a zip (binary + .pck) and an AppImage.
# Used by .github/workflows/release-apk.yml. Nothing here touches the Android build or signing.
#
# Needs: godot on PATH with its Linux export templates, and appimagetool (APPIMAGETOOL, default
# "appimagetool"; run with --appimage-extract-and-run, so FUSE is not needed).
# RELEASE_TAG   a tag such as v0.17.0: the game gets this version instead of the one in godot/.
# Usage: build-linux.sh <output folder>
set -euo pipefail

repo=$(cd "$(dirname "$0")/../.." && pwd)
mkdir -p "$1"
out=$(cd "$1" && pwd)

if [ -n "${RELEASE_TAG:-}" ]; then
  if [[ ! "$RELEASE_TAG" =~ ^v?([0-9]{1,3})\.([0-9]{1,2})\.([0-9]{1,2})$ ]]; then
    echo "::error::The release tag must look like v0.17.0. See docs/releasing.md."
    exit 1
  fi
  sed -i "s|^config/version=.*|config/version=\"${RELEASE_TAG#v}\"|" "$repo/godot/project.godot"
fi
version=$(sed -n 's|^config/version="\(.*\)"$|\1|p' "$repo/godot/project.godot")
name="little-drivers-v$version-linux-x86_64"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

mkdir -p "$work/game"
godot --headless --path "$repo/godot" --import
godot --headless --path "$repo/godot" --export-release Linux "$work/game/little-drivers.x86_64"
test -s "$work/game/little-drivers.x86_64" && test -s "$work/game/little-drivers.pck"

# ---- zip: binary + .pck + a short how-to-play
mkdir -p "$work/zip/$name"
cp "$work/game/little-drivers.x86_64" "$work/game/little-drivers.pck" "$work/zip/$name/"
cat > "$work/zip/$name/README.txt" <<README
Little Drivers $version for Linux (64-bit)

Run:  ./little-drivers.x86_64        (keep the .pck file next to it)
Needs a graphics driver with OpenGL 3.3 (almost every PC from the last 10 years).

Controls
  Drive, steer       Arrow keys or W A S D, or the gamepad's left stick / right trigger
  Brake or reverse   Down arrow, S or Space, or left trigger
  Horn               H, or gamepad X
  Boost (race)       B or Shift, or gamepad Y
  Siren, lights      E and L, or the gamepad's bumpers (police car)
  Pause menu         Esc or P, or gamepad Start
  (The mouse works like a finger on the touch screen.)

README
(cd "$work/zip" && zip -qr "$out/$name.zip" "$name")

# ---- AppImage
appdir="$work/AppDir"
mkdir -p "$appdir/usr/bin"
cp "$work/game/little-drivers.x86_64" "$work/game/little-drivers.pck" "$appdir/usr/bin/"
cp "$repo/godot/icon_192.png" "$appdir/little-drivers.png"
mkdir -p "$appdir/usr/share/applications"
cat > "$appdir/usr/share/applications/com.littledrivers.game.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Little Drivers
Comment=An open-world car game for kids
Exec=little-drivers
Icon=little-drivers
Categories=Game;
DESKTOP
ln -s usr/share/applications/com.littledrivers.game.desktop "$appdir/com.littledrivers.game.desktop"
# AppStream metadata (software centres, and silences appimagetool's warning)
mkdir -p "$appdir/usr/share/metainfo"
cat > "$appdir/usr/share/metainfo/com.littledrivers.game.appdata.xml" <<APPDATA
<?xml version="1.0" encoding="UTF-8"?>
<component type="desktop-application">
  <id>com.littledrivers.game</id>
  <name>Little Drivers</name>
  <summary>An open-world car game for kids</summary>
  <metadata_license>CC0-1.0</metadata_license>
  <project_license>GPL-3.0-only</project_license>
  <developer id="com.littledrivers">
    <name>Little Drivers</name>
  </developer>
  <description>
    <p>Drive around open towns, race tracks, safari and jungle runs, the sea and more. Collect stars, honk the horn, race animal go-karts and play maths games. Made for kids, with nothing to fail.</p>
    <p>Play with the keyboard, a gamepad or the mouse.</p>
  </description>
  <launchable type="desktop-id">com.littledrivers.game.desktop</launchable>
  <url type="homepage">https://github.com/rajeevan/little-drivers</url>
  <categories>
    <category>Game</category>
  </categories>
  <content_rating type="oars-1.1"/>
  <provides>
    <binary>little-drivers</binary>
  </provides>
  <releases>
    <release version="$version" date="$(date -u +%Y-%m-%d)"/>
  </releases>
</component>
APPDATA
cat > "$appdir/AppRun" <<'APPRUN'
#!/bin/sh
here=$(dirname "$(readlink -f "$0")")
exec "$here/usr/bin/little-drivers.x86_64" "$@"
APPRUN
chmod +x "$appdir/AppRun" "$appdir/usr/bin/little-drivers.x86_64"
ARCH=x86_64 "${APPIMAGETOOL:-appimagetool}" --appimage-extract-and-run "$appdir" "$out/Little_Drivers-v$version-x86_64.AppImage"

ls -lh "$out"
