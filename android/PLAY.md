# First Google Play release

## 1. Register and create a draft

1. Use the Google account that should own [Play Console](https://play.google.com/console/signup).
   Choose **Personal** if publishing as an individual, or **Organization** for a legal
   organization. An organization normally needs a D‑U‑N‑S number. Check what identity and
   contact details will be shown publicly before you proceed. [Developer details](https://support.google.com/googleplay/android-developer/answer/13628312?hl=en)
2. Review the distribution agreement, pay the **US$25 one-time fee** and complete Google's
   identity, payment profile, email and phone verification as requested. [Registration](https://support.google.com/googleplay/android-developer/answer/6112435?hl=en)
   New personal accounts also need the owner to verify a physical, non-rooted Android 10+
   device via the Play Console mobile app. [Device verification](https://support.google.com/googleplay/android-developer/answer/14316361?hl=en)
3. Declare the account’s trader status under Manage account → Account details → About you. Existing accounts must declare by 1 February 2027; new accounts do so at creation. [Google Play guidance](https://support.google.com/googleplay/android-developer/answer/17594752?hl=en)
4. Under **All apps → Create app**, use **turnie.re**, German (Germany) as default language,
   **App**, **Free** if that is the intended business model. Review the declarations.
   Add English (United States) to the listing. Suggested category **Sports** and public
   contact `turniere@schaedler.rocks`. Double-check free pricing before publishing.
   [Create and set up an app](https://support.google.com/googleplay/android-developer/answer/9859152?hl=en)
5. Use **one** app for all tracks. The first bundle sets the permanent package name
   `re.turnie`. Verify its availability in Play Console before distributing. Never upload
   the debug APK or use `re.turnie.debug` for this listing.

## 2. Create and safeguard an upload key once

Choose Google-managed **Play App Signing** when setting up the first release. Google
manages the distribution key. You keep a separate upload key and use it for subsequent
bundles. If you have already registered a key, reuse it. [App signing](https://developer.android.com/studio/publish/app-signing)

On macOS, the version built by GitHub needs only Java for local signing.

```sh
brew install openjdk@17
export JAVA_HOME="$(brew --prefix openjdk@17)/libexec/openjdk.jdk/Contents/Home"
export PATH="$JAVA_HOME/bin:$PATH"
export TURNIERE_UPLOAD_STORE="$HOME/.turniere-keys/turniere-upload.p12"
```

Run the exports again in a new terminal. Run the following key creation step only once.
Choose a unique password when prompted. Keep an encrypted backup of the file and save
the password separately. Keep both out of git, CI, tickets and chat.

```sh
(
  umask 077
  mkdir -p "$HOME/.turniere-keys"
  test ! -e "$TURNIERE_UPLOAD_STORE" || exit 1
  keytool -genkeypair -v -keystore "$TURNIERE_UPLOAD_STORE" -storetype PKCS12 \
    -alias turniere -keyalg RSA -keysize 3072 -validity 10000
)
```

## 3. Sign a reviewed bundle

From the repository root, run `python3 ci/mobile_version.py --bump android`
for an Android-only change. For a joint change use `--bump android ios` once.
The next build follows the highest number in either store, including processing
uploads. Check both stores and branches before allocating it. The shared marketing
version and both build numbers live in `mobile-version.xcconfig`. Only upload
changed apps. Use the successful [Android workflow](https://github.com/Malaber/turniere-backend/actions/workflows/android.yml)
for the exact reviewed commit.

The release optimizer must remove the unused AndroidX graphics-path JNI bridge
before the app can omit its stripped library. CI and signing also inspect the
bundle. If a feature starts using this library, restore its keep rules and native
packaging and obtain matching symbols before shipping it.

Confirm the
[required target API](https://support.google.com/googleplay/android-developer/answer/11926878?hl=en)
before each upload. This project targets API 36.

From `turniere-backend/android`, download the artifacts with GitHub CLI or extract
them via the Actions page. Verify the commit and the SHA-256 printed in the job summary.

```sh
read -r 'RUN_ID?GitHub Actions run ID: '
gh run download "$RUN_ID" -R Malaber/turniere-backend -n turniere-android -D "captures/$RUN_ID"
gh run download "$RUN_ID" -R Malaber/turniere-backend -n turniere-play-listing -D "captures/$RUN_ID"
(cd "captures/$RUN_ID/bundle/release" && shasum -a 256 -c SHA256SUMS)
bash scripts/release.sh "captures/$RUN_ID/bundle/release/app-release.aab"
```

The commands above use macOS zsh. The signing command prompts privately, verifies the
signature and prints the path and checksum for **app-release-signed.aab**. A self-signed
upload certificate is normal. Keep the matching mapping file and bundle for crash analysis.
Use `keytool -list -v -keystore "$TURNIERE_UPLOAD_STORE" -alias turniere` to compare
the upload certificate fingerprint with the one in Play Console.

Alternatively, with the [local SDK](README.md) set up, `bash scripts/release.sh --build`
runs core tests, release lint, builds and signs locally. Use the shared version file for later builds.
Move an existing signed file to your private release archive before signing another.

## 4. Internal testing and listing

- Choose **Testing → Internal testing**, add yourself and selected testers, create a
  release, configure Play App Signing and upload the **signed AAB**. Check the package,
  version, permissions and warnings, add the localized release notes and roll out only to
  the internal track. Send the opt-in link to testers. Install from Play on a physical
  phone. Verify the production host, offline behavior, guest navigation, accessibility and
  updates over an earlier build. [Testing tracks](https://support.google.com/googleplay/android-developer/answer/9845334?hl=en)
- Extract `turniere-play.zip`. Use `de-DE.md` and `en-US.md` for the text and notes.
  Upload `icon.png` (512 × 512), `feature.png` (1024 × 500), then each language’s
  four phone (1080 × 1920) and four tablet (1440 × 2560) PNGs in numerical order.
  Review every image. Recreate them in CI when UI or copy changes. [Play asset guidelines](https://support.google.com/googleplay/android-developer/answer/9866151?hl=en)
- Deploy viewer-only Android disclosures independently of the player rollout. Check that the published privacy policy describes this release, not the later player features.
  Check [privacy](https://turnie.re/app-privacy), [support](https://turnie.re/support)
  and [the app page](https://turnie.re/app) in a signed-out browser.
- The Play release is viewer-only: public tournament browsing and viewing using a link/code require no account. Provide practical review instructions and a stable public example tournament. Before enabling player functionality in a later release, deploy the [player API](https://github.com/Malaber/turniere-backend/pull/3), test it on a dedicated event, and provide appropriate non-personal review credentials. All Play tracks use production. [Review access](https://support.google.com/googleplay/android-developer/answer/9214102?hl=en)
- Complete the dashboard tasks including ads, target audience, content rating,
  distribution countries and any required declarations. The app has no ad or analytics
  SDK, account sign-in, or in-app account creation in the Play release.
  Review [Data safety](https://support.google.com/googleplay/android-developer/answer/10787469?hl=en)
  against the actual service. Favorites and cached events stay local. HTTPS requests
  convey request metadata. Review any retained server-side technical or event data. No authentication or score submission occurs in the viewer-only release.
  Check server logs, hosting, recipient roles, retention, deletion and optional-data
  disclosures before answering. Do not assume zero collection from guest browsing alone.

## 5. Closed testing and launch

For personal accounts created after 13 November 2023, recruit **at least 12 closed
testers** who remain opted in **continuously for at least 14 days**. Recruit a few extra
in case someone leaves. Internal testing does not satisfy this requirement. Collect actual
feedback and record fixes. Apply for production access in the dashboard and answer
Google’s questions about use, testing and readiness. Approval is separate from the test.
[Google’s requirements](https://support.google.com/googleplay/android-developer/answer/14151465?hl=en)

Promote the same tested release between tracks if the binary is unchanged. For fixes use
a higher version code and repeat testing. Check the pre-launch report and policy status.
Submit a production release only after approval and an explicit launch decision.
