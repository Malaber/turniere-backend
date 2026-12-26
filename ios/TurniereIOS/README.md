# turnie.re for iPhone and iPad

Native tournament companion with optional player score proposals in the Rails repository. Browse public tournaments,
open a tournament code or `https://turnie.re/t/<id>` link, view results and group standings,
and select one favorite team per tournament. English/German UI, dark mode, iOS 17+, Swift 6, no third-party SDKs.

See the [user stories and navigation checks](USER_STORIES.md) for iPhone and iPad.

## Build and verification

Install Xcode and XcodeGen. From the backend repository root, using the existing Invoke environment:

```sh
.venv/bin/inv generate-ios-project
.venv/bin/inv check-ios-package
.venv/bin/inv build-ios-simulator
.venv/bin/inv check-ios-ui --destination='platform=iOS Simulator,name=iPhone 17 Pro'
# Optional: GET requests only to the public production API; no authentication or mutations.
.venv/bin/inv check-ios-package --live
```

Open `ios/TurniereIOS/TurniereApp.xcodeproj`, select **Turniere**, and run on a simulator or
signed device. Generated projects, Info.plist, build products, and result bundles are ignored.
`project.yml` is authoritative. The core Swift package runs on macOS without a simulator.
UI tests use `--demo` in DEBUG builds with deterministic synthetic fixtures and a separate local
library, never a production account. `--reset-demo` clears only that fixture library;
`--demo-offline` simulates an unavailable server to verify cached results after process restart.
The app does not expose fixture switches in Release builds.

## Behavior and API contract

- Default API: `https://api.turnie.re`. Viewer `APIClient` remains GET-only. `PlayerAPI` adds explicit sign-in/out and score proposal requests.
- The Rails detail route resolves **IDs**, not tournament codes. Public codes are resolved through
  `GET /tournaments`, then loaded through `GET /tournaments/:id`. Both ID and code are verified.
  This is essential: Rails can interpret a hexadecimal code's numeric prefix as another record's ID.
- Numeric tournament links are also supported. Private codes cannot be resolved through the public
  index; use the tournament's numeric link. Share links use numeric IDs, matching the web frontend.
- Standings use backend positions and stable server order for ties. No client-side ranking rules.
  Decider matches display `hidden_points`; ordinary matches display `points`. Unplayed matches
  show dashes instead of implying a 0–0 result. Byes and unresolved opponents have explicit labels.
- Detail refresh runs every 20 seconds while active, when returning to foreground, and on pull-to-refresh.
  Requests do not overlap for the same reference. No background refresh or push notifications.
- Opened tournament snapshots, their fetch times, and favorite team IDs are saved atomically in
  Application Support. Cached content remains visible after network failure, with an explicit notice.
  Favorite selection is per tournament and survives refresh/relaunch. Swipe a saved tournament to remove it.
  A corrupt cache is preserved and reported; failed writes are reported as session-only changes.
- System/light/dark appearance, standard SwiftUI navigation, Dynamic Type, semantic colors,
  and labeled controls follow the existing app conventions. iOS 26+ uses native Liquid Glass chrome.
- Optional sign-in allows eligible players to propose live scores, including deciding matches.

The default privacy manifest declares local UserDefaults use for appearance and no tracking SDKs.
Before distribution, complete App Store privacy answers for the actual deployed service's practices.

## Patterns reused

Planini (`Malaber/listerine/ios/PlaniniIOS`), HiInterval, Onionary
(`tobhuber/what-should-we-eat/ios/Onionary`), and Tracy supplied the conventions:
XcodeGen, a separately tested core package, a SwiftUI app shell, iPhone/iPad support,
semantic appearance settings, deterministic UI fixtures, and Invoke build/test tasks.
No account or write-path code from those apps is needed by this viewer.

## Apple identity

- App Store name: **turnie.re**
- Bundle ID and SKU: **re.turnie**
- Apple ID: **6825204672**
- Team: **VWKG94374J**
- Primary language: German
- Source version and build in [mobile-version.xcconfig](../../mobile-version.xcconfig)
- [App Store Connect](https://appstoreconnect.apple.com/apps/6825204672/distribution/info)

Before pushing iOS changes, check both stores and reconcile the version file across branches.
Run `python3 ci/mobile_version.py --bump ios` for iOS alone or `--bump android ios`
once for a joint build. The number advances from the larger of the two.
Android-only changes skip TestFlight, even when they advance the shared sequence.

After the exact commit passes CI, upload its new iOS build using the signed-in Xcode account.

```sh
.venv/bin/inv upload-ios-testflight --build-number="$(python3 ci/mobile_version.py --get IOS_BUILD)"
```

The task verifies the archived version and prints the archive path.
Apple's initial store version is 1.0; set it to the intended marketing version before submitting.
Signed physical-device validation, release metadata, privacy disclosures, and store screenshots
remain distribution work; simulator verification does not establish physical-device signing.

## Artwork

`Design/logo-original.png` preserves the supplied artwork in its own first commit.
`Design/logo-buckle-fixed.png` threads the ribbon through the buckle in a separate commit.
The 1024px app icon is derived from that corrected image. See `Design/README.md` for the edit prompt.

### Background API-key authentication

When no Apple account is registered in Xcode, configure an existing authorized App Store Connect
API key through `APP_STORE_CONNECT_KEY_PATH` (local `.p8` path), `APP_STORE_CONNECT_KEY_ID`, and
`APP_STORE_CONNECT_ISSUER_ID`, then run the same upload task. All three are required together.
The task passes these to Xcode's supported command-line authentication options. Do not commit the
private key. A successful archive does not imply a successful upload; check the export result.

### Translations and appearance

UI copy, accessibility labels, match states, stage names and errors use semantic
keys through `L10n`. Translations live in
`Sources/TurniereCore/Resources/{en,de}.lproj/Localizable.strings` and ship in the
Swift package resource bundle. Device language preferences select the language;
English is the fallback. Tournament/team names and organizer content remain as
supplied by the API.

To add a language, copy the English table into a new `<language>.lproj` folder,
translate values without changing keys or format placeholders, and add the
language code to `CFBundleLocalizations` in `project.yml`. Keep `%@` and `%ld`
argument types intact; use positional placeholders if a language needs a different
word order. Regenerate with `inv generate-ios-project` and run the UI checks.

Appearance uses semantic SwiftUI colors and a separate dark accent color.
Settings offers System, Light and Dark; the choice persists on the device.
The UI suite covers German flows and English light/dark rendering and records
screenshots for both appearances.


## Version 0.2: player proposals and favorite-team shortcuts

- Overview shows the favorite’s current or next court and links to its group.
  Groups supports team search and deciding matches. Playoffs shows the selected
  match, its feeders, and where the winner and loser go next.
- Score proposals appear only when the tournament advertises
  `player_score_proposals_enabled`. Existing confirmed account and trusted team
  membership are required; a favorite is not authorization.
- A single blue-icon build defaults to production. In TestFlight or Debug, tap
  the version three times in Settings and confirm the prefilled beta URL.
  Accounts and favorites stay separate. See [the beta runbook](../../docs/beta-local.md)
  for custom servers and returning to production.
- Session tokens are stored with `WhenUnlockedThisDeviceOnly` accessibility.
  Passwords are used only for sign-in and cleared from the form afterwards.
- Both teams must agree. Pending/locked scores remain separate from official
  scores; no finish/progression requests are sent. Deciders follow the same flow.
- Failed writes are never automatically retried; a read refresh checks whether
  the server already accepted the request. HTTP 401 clears the local session.
- Native UI tests use DEBUG fixtures. Package tests exercise HTTP methods,
  payloads, token rotation, validation and error responses with URLProtocol.
  These tests do not replace a real two-instance beta round trip.

Before App Store release, deploy the updated app privacy page and update App Store
Connect privacy labels for optional account email, user ID and score submissions,
linked to the account for app functionality, without tracking. The bundled manifest
reflects these categories. TestFlight upload is not App Store submission.
