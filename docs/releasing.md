# Making a release

Publishing a release on GitHub builds the Android APK and the Linux desktop game, and attaches them to that release. The work is
done by `.github/workflows/release-apk.yml`, which runs `.github/scripts/build-apk.sh` (Android) and
`.github/scripts/build-linux.sh` (Linux). The Linux build needs no secrets.

## One-time setup: the signing key
Android only installs an update over an existing game if both are signed with the same key. The key
is not in this repository, because anyone who has it could make an APK that passes as an update.

1. Turn the keystore into text: `base64 -w0 debug.keystore` (on a Mac: `base64 -i debug.keystore`).
2. In the repository, open Settings > Secrets and variables > Actions > New repository secret.
3. Name it `ANDROID_KEYSTORE_BASE64` and paste the text as the value.

Paste the whole text, not the keystore file itself. The release build checks the secret first, and
stops with an error that says what is wrong if it is missing, incomplete or a different key than
earlier versions were signed with. After correcting it, open the failed run under Actions and choose
Re-run jobs > Re-run failed jobs. There is no need to make the release again.

## Each release
1. On GitHub, open Releases > Draft a new release, create a tag such as `v0.17.0` on `main`, and
   press Publish release.
2. The build runs the game's tests first. When it is done, `little-drivers-v0.17.0.apk` appears
   under the release's assets, next to `little-drivers-v0.17.0-linux-x86_64.zip` (binary + .pck)
   and `Little_Drivers-v0.17.0-x86_64.AppImage`.

The game's version comes from the tag, so there is no version number to change first. The tag must be
three numbers, such as `v0.17.0`, and higher than the last release: Android refuses to install an
older version over a newer one. The build sets the version only inside the APK and commits nothing,
so the version in `godot/export_presets.cfg` can lag behind. It is used only for builds without a
release.

Saving a draft builds nothing; publishing does. Tags on commits from before this workflow was added
don't build an APK.

## Building without a release
Actions > Release APK > Run workflow. The APK is kept with that run for 14 days. If the secret is
missing, it is signed with a throwaway key and can't update an installed game.
