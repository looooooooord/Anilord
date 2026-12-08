# Anilord

تطبيق لمشاهدة الأنمي باللغة العربية.

A Flutter client (Android) with a source-agnostic catalogue engine, a full
offline downloader and a custom video player.

## Requirements

- Flutter 3.50.1 (stable) with Dart 3.14
- Android SDK 36, JDK 21
- A Firebase project for accounts and cloud sync (the app still runs offline)

## Setup

```bash
flutter pub get
flutter gen-l10n     # lib/core/l10n/*.arb -> generated localizations
flutter analyze
flutter run          # debug on a connected device
```

Localizations are generated, so run `gen-l10n` after editing any `.arb` file.
Never hand-edit `lib/core/l10n/generated/`.

## Build

```bash
flutter build apk --release                        # universal
flutter build apk --release --split-per-abi \
  --target-platform android-arm,android-arm64      # per-ABI
```

Release builds run R8 with resource shrinking; keep rules live in
`android/app/proguard-rules.pro`. Release signing reads `android/key.properties`
(falling back to debug signing when the file is absent).

## CI

`.github/workflows/build.yml` runs on every push to `main`, on `v*` tags and on
manual dispatch: it resolves dependencies, regenerates localizations, runs
`flutter analyze` and `flutter test`, builds the arm64-v8a, armeabi-v7a and
universal release APKs, and uploads each as a workflow artifact. It also checks
that the three APKs carry the same `versionCode` and are not debuggable.

Signing secrets (repository → Settings → Secrets and variables → Actions):

| Secret | Purpose |
| --- | --- |
| `KEYSTORE_BASE64` | base64 of the permanent upload keystore (`base64 -w0 upload-keystore.jks`) |
| `KEYSTORE_PASSWORD` | keystore password |
| `KEY_ALIAS` | key alias |
| `KEY_PASSWORD` | key password |

The same key must sign every release: Android refuses to update an app with a
different certificate. Keep the keystore out of the repository; it only ever
exists in the secret and on the runner.

## Private source, public releases

The source of this repository is private. Nothing in the app or in CI fetches
from it at runtime.

| Repository | Visibility | Holds |
| --- | --- | --- |
| `lo-oord/Anilord` | private | the source, the release notes and the README template |
| `lo-oord/Anilord-Releases` | public | `README.md`, `icon.png`, `screenshots/` and the release assets |

A release is published by the `release` job, which copies only the rendered
README, the app icon and the screenshots into the public repository, and uploads
the APKs, `update.json` and `sources.json` as release assets. It refuses to run
without `RELEASES_TOKEN`, a fine-grained token with **Contents: read and write**
on `lo-oord/Anilord-Releases` only. The token is never written to a file and
never reaches the app: the app only reads `releases/latest/download/...`, which
needs no authentication.

## Releasing

1. Bump `version: X.Y.Z+N` in `pubspec.yaml` (the build number `N` must grow).
2. Add `release/notes/X.Y.Z.json` with the Arabic and English additions and
   fixes (see `release/notes/0.1.0.json`).
3. Commit, push, then either push the tag `vX.Y.Z`, or run the workflow
   manually with **publish** checked. Publishing a tag first checks that the tag
   matches the pubspec version.

The job publishes `Anilord-X.Y.Z-arm64-v8a.apk`,
`Anilord-X.Y.Z-armeabi-v7a.apk` and `Anilord-X.Y.Z-universal.apk` — the same
build number in all three, so switching architecture is never treated as a
downgrade — together with `update.json` (version, build number, notes in both
languages, and each package's URL, size and SHA-256).

## In-app updates

The app reads
`https://github.com/lo-oord/Anilord-Releases/releases/latest/download/update.json`
once per launch (at most every 12 hours, after the first frame) and from the
**Check for updates** row in About. When the manifest is newer it floats a card
with the version, the size, **الإضافات** and **الإصلاحات**, and **تحديث** /
**لاحقاً**. The download:

- picks the APK for the device ABI (`arm64-v8a`, `armeabi-v7a`, else
  `universal`), sends `Range` requests so a paused download resumes, and can be
  cancelled or retried;
- shows a smooth progress bar with a percentage and downloaded/total MB, and
  names no-connection, low-storage and failed states in the user's language;
- verifies the published SHA-256 and deletes the file when it does not match;
- asks for the *Install unknown apps* permission again if it is still missing,
  opens the system installer, then removes old cached packages.

`REQUEST_INSTALL_PACKAGES` is declared in the manifest and offered as **Install
apps** in the same permission walk as the other permissions; it stays skippable
and is checked again at install time.

## Structure

```
lib/
  app.dart                 app shell, router host, theme wiring
  main.dart                startup, notifications, error guards
  core/
    l10n/                  ARB sources + generated localizations
    router/                go_router configuration
    sources/               catalogue engine (repository, extractors, models)
    theme/                 colours, typography, tokens, motion
    widgets/               shared UI (nav bar, cards, feedback states)
  features/
    splash/ auth/ latest/ explore/ details/ library/
    player/                custom player, gestures, progress, offline-first
    downloads/             downloader, HLS rewriter, storage, screens
    settings/              preferences, storage, about
    notifications/         channels, scheduler, worker
android/                   Gradle, manifest, R8 keep rules
```

Features are layered `domain/ → data/ → presentation/`. State is held in
Riverpod providers; persistence uses `shared_preferences` and `hive_ce` boxes.

## Remote source configuration

The catalogue domains and availability are read from a remote JSON document, so
a moved domain never needs a new APK. The URL lives in exactly one place:
`kSourceConfigUrl` in `lib/core/sources/config/source_config.dart`. It points at
`sources.json`, published as an asset of the public release channel:

```
https://github.com/lo-oord/Anilord-Releases/releases/latest/download/sources.json
```

The file in this repository (`config/sources.json`) is the source of that asset:
the release job copies it into the release. It never travels from the private
repository at runtime, and it carries no app version fields any more — releases
and their notes live in `update.json`.

Schema:

```json
{
  "version": 3,
  "sources": {
    "catalogue":   { "enabled": true, "headers": {} },
    "cartoon-sp":  { "enabled": true, "baseUrl": "https://cartoony.net",
                     "mirrors": ["https://carateen.tv"], "headers": {},
                     "userAgent": "" },
    "cartoon-tg":  { "enabled": true, "baseUrl": "https://cartoony.net",
                     "mirrors": ["https://carateen.tv"] }
  }
}
```

Rules the app enforces:

- Only `https://` URLs are accepted; unknown fields are ignored.
- `version` must increase for a document to replace the cached one.
- `enabled: false` removes that catalogue from every request.
- `baseUrl` replaces the host; `mirrors` are tried in order after it, and the
  host that answers is remembered for the following requests.
- The app loads the last accepted document from local storage at start-up, then
  refreshes in the background with a 4 s timeout and again on resume when the
  cached copy is older than 6 hours. Remote → cached → bundled, in that order;
  an invalid document is discarded and the previous one stays active.

Editing it: change the JSON, bump `version`, commit, then publish a release (or
run the workflow) so the new asset is uploaded. Nothing from the document is
ever surfaced in the interface or logged in release builds.

## Downloads

`DownloadService` (Riverpod) is the only entry point. It picks the preferred
quality, walks servers until one works, and downloads either a plain MP4
(resumable through the `Range` header) or an HLS stream: the master playlist is
resolved to one variant, segments and AES-128 keys are fetched in parallel with
a shared rate limiter, and a local playlist pointing at the local files is
written so playback never needs the network. Preferences (quality, fallback,
Wi-Fi only, speed cap, concurrency 1–3, delete after watching) are applied live.
Files are stored under the app's private storage with opaque names.

## Firestore security rules

The repository ships `firestore.rules` and `firestore.indexes.json`. The rules
are strict and default-deny: an account can only read and write its own profile,
a handle is claimed once, and cloud sync data requires a verified email address.

What they enforce:

- `users/{uid}` — owner-only read; create/update only by the owner, with a key
  whitelist, type checks, string length limits (display name ≤ 30, handle 3–20),
  an immutable `createdAt`, `createdAt`/`updatedAt` equal to `request.time`
  (server time only), `email` mirrored from the token, a birth date implying an
  age of at least 13, and one handle change per 14 days (`usernameChangedAt`).
- `users/{uid}/meta/avatar` — the compressed photo as a base64 string of at most
  55 000 characters, written only by the owner.
- `users/{uid}/{library,progress,settings,stats,…}` — owner-only **and** only
  from a verified account. The client calls `getIdToken(true)` after
  verification so the claim is fresh.
- `usernames/{handle}` — public `get` only (never `list`), created only when
  free, once, and together with `users/{uid}.username == handle` in the same
  transaction/batch; deleted only by its owner; never updated.
- `reports/{id}` — signed-in create only, with a strict field whitelist and
  sizes (`type` 1–40, `note` ≤ 500), no reads, updates or deletes.
- Everything else is denied.

### Rules tests

The emulator test project lives in `firestore-tests/` and asserts both the
allowed and the denied side of every rule above (owner vs. other user,
unauthenticated, unverified sync writes, handle claims, immutable fields,
oversized avatars, invalid ages, report validation, the 14-day cooldown).

```bash
cd firestore-tests
npm ci
npm test        # firebase emulators:exec --only firestore "node --test"
```

The first run downloads the Firestore emulator. It needs Java 21 (the GitHub
runner provides it). The `rules` job in `.github/workflows/build.yml` runs these
tests on every push, and fails the build when any rule test fails.

### Deploying the rules

Two ways, both manual:

1. **Workflow (recommended)** — Actions → *Deploy Firestore rules* → *Run
   workflow*. It deploys `firestore.rules` and `firestore.indexes.json` with
   `firebase-tools` using the `FIREBASE_SERVICE_ACCOUNT` repository secret. The
   project id is the default in `.firebaserc` (`anilord281474`, the project in
   `android/app/google-services.json`). The `rules` job fails if those two ever
   name different projects: rules deployed anywhere else never reach the app.
2. **Console paste** — copy `firestore.rules` into Firebase Console → Firestore
   Database → Rules and click **Publish**; paste `firestore.indexes.json` under
   the Indexes tab if it is non-empty.

One-time secret setup for the workflow:

1. Google Cloud Console → IAM & Admin → Service accounts → create (or pick) a
   service account **in the `anilord281474` project** with the *Firebase Rules
   Admin* role.
2. Keys → Add key → JSON, and download the file.
3. GitHub → Settings → Secrets and variables → Actions → New repository secret
   named `FIREBASE_SERVICE_ACCOUNT`, and paste the whole JSON file as its value.

Keep `google-services.json` at `android/app/google-services.json` (committed).

### Viewing problem reports

Problem reports are written to `reports` (one document per report) with `type`,
`note`, `uid`, context fields and a server `createdAt`. The rules allow only
`create`, so read them in the Firebase Console → Firestore Database → Data, or
with the Admin SDK on a server. Sort by `createdAt` descending for the newest.

## Swapping the auth layer for Firebase

`lib/features/auth/` exposes the current session through providers; the rest of
the app never talks to an auth SDK directly. To move to Firebase:

1. Add `firebase_core`, `firebase_auth` and the Google provider package.
2. Run `flutterfire configure` and add the generated options file.
3. Reimplement `AuthRepository` (sign-in, sign-out, current session stream) and
   register it in `lib/features/auth/data/auth_providers.dart`.
4. Keep `AuthSession`/`AuthUser` models intact so screens need no changes.
