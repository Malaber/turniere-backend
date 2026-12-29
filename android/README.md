# turnie.re for Android

Kotlin, Jetpack Compose and Material 3. Android 8.0+ (API 26), compile and target API 36.
Version 0.3 (9). The release application ID is `re.turnie`. For a first upload from a Mac,
follow the [Google Play checklist](PLAY.md). Signing a CI bundle needs only JDK 17.

See the [user stories and navigation checks](USER_STORIES.md) for phone and tablet.

## Try it

In the [Android workflow](https://github.com/Malaber/turniere-backend/actions/workflows/android.yml)
choose a successful run for the commit you reviewed. Download `turniere-android` and extract it.

- `apk/debug/app-debug.apk` is the development app (`re.turnie.debug`). Open on a test
  device, or install with `adb -s SERIAL install -r apk/debug/app-debug.apk`. Each hosted
  runner can have a different debug signing key. If you see a signature mismatch, keep
  the existing install unless you are willing to lose its local favorites and sessions.
  Use Play internal testing for updates signed with a stable key.
- `bundle/release/app-release.aab` is the unsigned Play bundle. The release app uses
  `https://api.turnie.re` on **all** Play tracks. No fixture, server selector, player login or score proposals are available on Play.
- The debug app also starts on production. Under Settings, tap the version three times
  quickly and confirm to use `https://beta.api.turnie.re`. A banner stays visible.
  Repeat to switch back. Credentials and saved tournaments are separate per server.
  Use a dedicated test event on beta for writes. Never submit to a real tournament for testing.

## What to verify

1. Open a public event, paste a link like `https://turnie.re/t/123` or enter its code.
   Six-character codes resolve against the public index. Use a numeric link for private
   events. The app checks the returned ID and resolved code before saving a tournament.
2. Choose a favorite. The overview shows its current or next court and takes you to the
   relevant standings or all team matches. Check search, playoff paths, the third-place
   match and sharing. Standings come from Rails. Deciders use hidden points.
3. Reopen from My tournaments offline. The last saved public data has an offline warning.
   Reconnect and pull to refresh. Live screens refresh every 20 seconds while active.
   Delete entries with the trash icon. Test German and English, system/light/dark modes,
   large text, split screen, TalkBack and rotation on a phone and tablet.
4. On the separate debug app only, sign in under Settings or My tournaments with a confirmed account. The sign-in
   suggestion can be dismissed. A favorite alone grants no permission. A tournament needs
   `player_score_proposals_enabled` from the [player API](https://github.com/Malaber/turniere-backend/pull/3).
   On an accepting follower, an organizer must assign the account to a participating team
   and start a match. Open **Score proposals**, enter both teams’ points (0–1000) and confirm.
   Test disagreement and agreement with two test accounts, including a decider. Check that
   the agreement locks, the leader imports it, the official score updates and only an
   organizer ends the match. Sign out. Automated tests use fixtures for this path.

## Optional local development on macOS

Use the repository's Gradle wrapper. Android Studio is optional. [Homebrew tools](https://formulae.brew.sh/cask/android-commandlinetools)
and [SDK Manager](https://developer.android.com/tools/sdkmanager) work from a terminal.

```sh
brew install openjdk@17
brew install --cask android-commandlinetools
export JAVA_HOME="$(brew --prefix openjdk@17)/libexec/openjdk.jdk/Contents/Home"
export ANDROID_HOME="$HOME/Library/Android/sdk"
export PATH="$JAVA_HOME/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH"
mkdir -p "$ANDROID_HOME"
sdkmanager --sdk_root="$ANDROID_HOME" --licenses
sdkmanager --sdk_root="$ANDROID_HOME" "platform-tools" "platforms;android-36" "build-tools;35.0.0"
```

Review each license prompt yourself. Retain the three export lines in your shell profile.
If Android Studio already provides these packages, point `ANDROID_HOME` at that SDK.
Run from `turniere-backend/android`. With an existing backend Invoke environment use
`../.venv/bin/inv`, or set up an isolated environment here.

```sh
python3 -m venv .venv
source .venv/bin/activate
python -m pip install invoke Pillow==12.1.1
inv core
inv core --live
inv build
inv screenshots
```

- `inv core` exercises the JVM model and mock HTTP server. The optional `--live` also
  performs anonymous GET requests for the public index and one tournament on production.
  These tasks work without an Android SDK using `./gradlew --configure-on-demand :core:test`.
- `inv build` checks Android lint, tests core and produces the debug app, instrumentation APK
  and unsigned release bundle. You can also open this directory in Android Studio.
- `inv screenshots` builds first, downloads the API 35 AOSP image matching the
  host architecture and runs a temporary emulator on port 5584. Allow several GB of space.
  It adjusts only that emulator, runs the Compose tests on phone and tablet, then repeats
  the listing scenario in German. The same script runs in GitHub Actions. Debug-only
  injection uses isolated fixture preferences and a fake API. No real credentials required.
- `captures/turniere-play.zip` contains 16 genuine emulator screenshots, artwork, translated
  copy and a revision manifest. The packager rejects missing, duplicate, blank, incorrectly
  sized, dimmed and oversized captures. PixelCopy reads the app window directly to avoid
  including Android system dialogs or status icons in the screenshots. Logs are under `captures/`. Rebuild the artwork with
  `java -Djava.awt.headless=true scripts/PlayGraphics.java` and repackage with
  `python3 scripts/package.py` after a successful capture run.

`core/` contains tournament parsing, navigation rules, HTTP requests and tests. `app/`
contains the UI, Android Keystore session vault and local storage. English copy lives in
`app/src/main/res/values/strings.xml` and German in `values-de/strings.xml`. Add a translated
resource directory and update `res/xml/locales.xml` to support another language.
