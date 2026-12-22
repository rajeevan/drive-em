#!/usr/bin/env bash
# Builds and signs the Android APK from godot/. Used by .github/workflows/release-apk.yml.
#
# Needs: godot on PATH with its Android export templates, ANDROID_HOME, JAVA_HOME (17+).
# KEYSTORE_BASE64  the game's signing key, base64 encoded. Without it the APK is signed with a
#                  throwaway key, which only proves that the build works.
# REQUIRE_KEYSTORE set to "true" to stop instead of using a throwaway key.
# RELEASE_TAG      a tag such as v0.17.0: the APK gets this version instead of the one in godot/.
# Usage: build-apk.sh <output folder>
set -euo pipefail

# SHA-256 of the certificate every Little Drivers APK is signed with. Android refuses to
# install an update that is signed with a different one.
EXPECTED_CERT=dc72c77432765367daeeaa39503295711f48f4fb0f2613ebc645ef2a64b0c123

repo=$(cd "$(dirname "$0")/../.." && pwd)
mkdir -p "$1"
out=$(cd "$1" && pwd)

if [ -n "${RELEASE_TAG:-}" ]; then
  if [[ ! "$RELEASE_TAG" =~ ^v?([0-9]{1,3})\.([0-9]{1,2})\.([0-9]{1,2})$ ]]; then
    echo "::error::The release tag must look like v0.17.0, with at most two digits in the last two numbers. See docs/releasing.md."
    exit 1
  fi
  name="${RELEASE_TAG#v}"
  # Android only installs an update with the same or a higher code: v0.17.0 = 1700, v1.2.3 = 10203.
  code=$((10#${BASH_REMATCH[1]} * 10000 + 10#${BASH_REMATCH[2]} * 100 + 10#${BASH_REMATCH[3]}))
  sed -i "s|^version/name=.*|version/name=\"$name\"|; s|^version/code=.*|version/code=$code|" \
    "$repo/godot/export_presets.cfg"
  sed -i "s|^config/version=.*|config/version=\"$name\"|" "$repo/godot/project.godot"
fi

version=$(sed -n 's|^version/name="\(.*\)"$|\1|p' "$repo/godot/export_presets.cfg")
apk="$out/little-drivers-v$version.apk"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
keystore="$work/signing.keystore"

if [ -n "${KEYSTORE_BASE64:-}" ]; then
  # Check the key before the long build: Godot only reports a wrong username or password.
  problem=""
  if ! printf '%s' "$KEYSTORE_BASE64" | tr -d '[:space:]' | base64 --decode > "$keystore" 2> /dev/null; then
    problem="is not base64 text"
  elif ! keytool -exportcert -keystore "$keystore" -storepass android -alias androiddebugkey \
      > "$work/cert" 2> /dev/null; then
    problem="is not the game's keystore, or was only partly pasted"
  elif [ "$(sha256sum < "$work/cert" | cut -d' ' -f1)" != "$EXPECTED_CERT" ]; then
    problem="holds a different key than earlier versions were signed with"
  fi
  if [ -n "$problem" ]; then
    echo "::error::The ANDROID_KEYSTORE_BASE64 secret $problem. See docs/releasing.md."
    exit 1
  fi
elif [ "${REQUIRE_KEYSTORE:-}" = "true" ]; then
  echo "::error::The ANDROID_KEYSTORE_BASE64 secret is missing, so the APK can't be signed. See docs/releasing.md."
  exit 1
else
  echo "::warning::No signing key: using a throwaway key. This APK can't update an installed game."
  keytool -genkeypair -keystore "$keystore" -storepass android -keypass android \
    -alias androiddebugkey -keyalg RSA -validity 30 -dname "CN=Throwaway"
fi

# These override the keystore paths in export_presets.cfg.
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$keystore"
export GODOT_ANDROID_KEYSTORE_RELEASE_USER=androiddebugkey
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=android

# Godot reads the SDK and Java locations from its editor settings only.
config="${XDG_CONFIG_HOME:-$HOME/.config}/godot"
settings="$config/editor_settings-$(godot --version | cut -d. -f1,2).tres"
if [ ! -f "$settings" ]; then
  mkdir -p "$config"
  cat > "$settings" <<SETTINGS
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/android_sdk_path = "$ANDROID_HOME"
export/android/java_sdk_path = "$JAVA_HOME"
SETTINGS
fi

godot --headless --path "$repo/godot" --import
godot --headless --path "$repo/godot" --script tests/run_tests.gd
godot --headless --path "$repo/godot" --export-release Android "$apk"

cert=$("$ANDROID_HOME/build-tools/36.1.0/apksigner" verify --print-certs "$apk" \
  | sed -n 's/^.*certificate SHA-256 digest: //p' | head -1)
echo "Signed with certificate $cert"
ls -lh "$apk"
