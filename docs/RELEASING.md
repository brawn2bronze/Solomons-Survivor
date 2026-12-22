# How to release a version

GitHub Releases holds every build. The itch.io page links to the newest one, so its download link never changes.
The browser version is the one exception: itch.io can only run a game that was uploaded to itch.io.

## File names (never change these)

| File | Where it goes |
| --- | --- |
| `SolomonsSurvivor.apk` | GitHub release |
| `SolomonsSurvivor-Web.zip` | itch.io, and the GitHub release as a backup |

The version goes in the release tag, not in the file name. This link always gives the newest APK, but only while the
file name stays exactly the same:

    https://github.com/brawn2bronze/Solomons-Survivor/releases/latest/download/SolomonsSurvivor.apk

## Every release

1. **Bump the version** (example: v0.3.0).
   - `Project > Project Settings > Application > Config > Version`: `0.3.0`
   - `Project > Export > Android`: Version Name `0.3.0`, and Version Code **up by one**. Android refuses an update with the
     same or a lower code.
2. **Write the changelog.** Add a section at the top of `CHANGELOG.md`.
3. **Export** from `Project > Export`.
   - Android: save as `builds/SolomonsSurvivor.apk`
   - Web: save as `builds/web/index.html` (create the `builds/web` folder the first time), then zip what is inside the folder:

         Compress-Archive -Path builds/web/* -DestinationPath builds/SolomonsSurvivor-Web.zip -Force

     `index.html` must sit at the top of the zip, not inside a folder.
   - Dev Mode turns itself off in all three presets (they carry the custom feature `public`). It stays on in the editor.
4. **Test both.** The main menu should have no Dev Mode button. Start a run on the phone and in the browser.
5. **Commit and push.** The `builds` folder is ignored, so builds never land in the repository.
6. **Publish on GitHub:** `Releases > Draft a new release`.
   - Choose a tag: type `v0.3.0`, then "Create new tag on publish". Target: `main`
   - Title: `v0.3.0 - short name`
   - Description: paste the new changelog section
   - Attach `SolomonsSurvivor.apk` and `SolomonsSurvivor-Web.zip`
   - Leave "Set as a pre-release" **off** and "Set as the latest release" **on**, or the download link will not move
7. **Update itch.io:** replace the web zip, then post the changelog section as a devlog. Nothing else on the page changes.

## Keep the Android signing key safe

Android only installs an update that was signed with the same key as the version already on the phone. Lose the key and
every player has to uninstall and lose their save. Find it under `Editor > Editor Settings > Export > Android` (debug
keystore) or in the Android preset (release keystore), and keep a copy somewhere outside this repository. The `.gitignore`
blocks keystore files, because this repository is public.

Do not change `package/unique_name` (`com.brawn2bronze.solomonssurvivor`) either. Android treats a new name as a new app.

## Test builds

Tag them `v0.3.0-test1` and tick "Set as a pre-release". The players' download link stays on the last full release.
