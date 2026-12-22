# Anilord

تطبيق لمشاهدة الأنمي باللغة العربية.

A Flutter client (Android) with a source-agnostic catalogue engine, a full
offline downloader and a custom video player.

## Requirements

- Flutter 3.50.1 (stable) with Dart 3.14
- Android SDK 37, JDK 17 or newer
- Firebase (Auth, Firestore, Crashlytics) configured through `android/app/google-services.json`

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
flutter build apk --release --split-per-abi \
  --target-platform android-arm,android-arm64      # arm64-v8a + armeabi-v7a
```

The release ships two APKs only: 64-bit (`arm64-v8a`) and 32-bit (`armeabi-v7a`).

Release builds run R8 with resource shrinking; keep rules live in
`android/app/proguard-rules.pro`. Release signing reads `android/key.properties`
(falling back to debug signing when the file is absent).

## CI

`.github/workflows/build.yml` runs on every push to `main`, on `v*` tags and on
manual dispatch: it resolves dependencies, regenerates localizations, runs
`flutter analyze` and `flutter test`, builds the arm64-v8a and armeabi-v7a
release APKs, and uploads each as a workflow artifact kept for 3 days.

Signing secrets (repository → Settings → Secrets and variables → Actions):

| Secret | Purpose |
| --- | --- |
| `KEYSTORE_BASE64` | base64 of the upload keystore (`base64 -w0 upload-keystore.jks`) |
| `KEYSTORE_PASSWORD` | keystore password |
| `KEY_ALIAS` | key alias |
| `KEY_PASSWORD` | key password |

Without `KEYSTORE_BASE64` the workflow still builds, signed with the debug key.

## Releasing

The version lives in `pubspec.yaml` (`version: 1.4.1+9`). After bumping it,
commit, then:

```bash
git tag v1.4.1
git push origin main --tags
```

A `v*` tag build also creates (or replaces) a GitHub release named after the
tag with the APKs attached.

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
    splash/ setup/ auth/ profile/ latest/ explore/ details/ library/
    player/                custom player, gestures, progress, offline-first
    downloads/             downloader, HLS rewriter, storage, screens
    settings/              preferences, storage, about, legal, diagnostics
    notifications/         channels, scheduler, worker, notification centre
    watch_stats/           daily and total watch statistics
    sync/                  cloud sync of library, progress, stats, settings
android/                   Gradle, manifest, R8 keep rules
```

Features are layered `domain/ → data/ → presentation/`, with shared widgets
and helpers in `lib/core/`. State is held in Riverpod providers; persistence
uses `shared_preferences` and `hive_ce` boxes; the account layer is Firebase.

## Libraries (one per job)

| Job | Library |
| --- | --- |
| State management | `flutter_riverpod` |
| Routing | `go_router` |
| Networking | `dio` (plus `html` for parsing catalogue pages) |
| Local storage | `shared_preferences` for small preferences, `hive_ce` for records |
| Cloud data and auth | `cloud_firestore`, `firebase_auth`, `google_sign_in` |
| Crash reporting | `firebase_crashlytics` |
| Image loading and caching | `cached_network_image` |
| Video playback | `media_kit`, `media_kit_video`, `media_kit_libs_video` |
| Downloading | custom `DownloadService` on `dio` |
| Notifications | `flutter_local_notifications` |
| Background work | `workmanager` |
| Animation | `flutter_animate` (route transitions from `animations`) |
| Popups and sheets | `smooth_sheets` for draggable sheets, Material dialogs elsewhere |
| Toasts | `toastification` |
| Skeletons | `skeletonizer` |
| Icons | `phosphor_icons` |
| Charts | `fl_chart` |
| Fonts | bundled IBM Plex Sans Arabic and the numeric cut (`AnilordNumeric`) |
| Connectivity | `connectivity_plus` |
| Appearance and theme | `flex_color_scheme` |

## Remote source configuration

The catalogue domains and availability are read from a remote JSON document, so
a moved domain never needs a new APK. The URL lives in exactly one place:
`kSourceConfigUrl` in `lib/core/sources/config/source_config.dart`.

A ready example sits in [`config/sources.json`](config/sources.json). Publish it
on any public HTTPS host, for instance:

- **GitHub raw** — commit the file and use
  `https://raw.githubusercontent.com/<owner>/<repo>/main/config/sources.json`
  (the app's current constant). Raw URLs are cached by GitHub for a few
  minutes, which is fine for a configuration that changes rarely.
- **GitHub Pages** — enable Pages for the repository and use
  `https://<owner>.github.io/<repo>/sources.json`.

Schema:

```json
{
  "version": 2,
  "minAppVersion": "0.1.0",
  "latestAppVersion": "0.1.0",
  "releaseUrl": "https://github.com/looooooooord/Anilord/releases/latest",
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
- `minAppVersion` above the installed version opens a non-dismissible update
  sheet; `latestAppVersion` above it opens a dismissible one once per version.
- The app loads the last accepted document from local storage at start-up, then
  refreshes in the background with a 4 s timeout and again on resume when the
  cached copy is older than 6 hours. Remote → cached → bundled, in that order;
  an invalid document is discarded and the previous one stays active.

Editing it: change the JSON, bump `version`, commit, and update the constant if
you host it somewhere else. Nothing from the document is ever surfaced in the
interface or logged in release builds.

### Internal source inventory (never shown in the UI)

| Source id | Hidden role | Latest | Featured / Explore | Search | Details | Episodes | Servers | Relations | Main fields | What it lacks |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `catalogue` | Arabic subbed anime index and document store | Yes (`recent` index, paged) | Yes (`best_mal_ranked` index, paged) | Yes (Algolia indexes, typo tolerance, facets) | Yes (series index + related ids) | Yes (Firestore summary, then `episodes` query) | Yes (Firestore `servers2`, then `servers`; extracts direct/HLS links) | `related_anime_ids` resolved to summaries | Title, English/alt title, poster/banner, tags/genres, nested rating, status, type, year, episode count, story, studio, season, duration | Some old records have a leading slash in `doc_ref` (fixed by canonical path); some lack artwork or dates |
| `cartoon-sp` | Dubbed / Spacetoon Go catalogue | Yes (`/api/sp/recentEpisodes`, first page) | Yes (full `/api/sp/tvshows` listing cached 24h, local paging and sorting) | Local normalized matching over the cached listing | Yes (from listing) | Yes (`/api/sp/episodes`, list/unwrapped envelope, with fallback query shape) | Yes (`/api/sp/episode/link`, playlist ladder) | No native relation list; franchise key built from normalized title | Title, alt title, cover/banner paths, planet/tags genres, 5-point rating, movie flag, year, status, episode count | No server-side search or filters, recent feed only first page, no episode story/status, relative asset paths need base URL |
| `cartoon-tg` | Cartoons and classic childhood catalogue | Yes (`/api/recentEpisodes`, first page; formerly empty) | Yes (full `/api/tvshows` listing cached 24h, local paging) | Local normalized matching over the cached listing | Yes (from listing, story/description fallback) | Yes (`/api/episodes` with query-shape fallbacks and envelope unwrapping) | Yes (`/api/episode`, playlist ladder) | No native relation list; franchise key built from normalized title | Title, alt title, poster/banner/thumbnail paths, category genres, rating, movie/category flags, year, episode count | No server-side search or filters, recent feed only first page, relative asset paths need base URL |

Content-type mapping: «أنمي» → `catalogue`; «أنمي مدبلج» → `cartoon-sp`; «كرتون وكرتون الطفولة» → `cartoon-tg`; «الكل» → all three. A source outside the choice is disabled in the effective remote config and never constructed, including in the background notification check.

## Network and cache rules

- One shared request gate (`lib/core/sources/support/source_network.dart`): per-source timeouts (10 s default, 6 s search, 5 s related), bounded retries (3 attempts, exponential backoff with jitter) only for transient GET errors (timeouts, connection errors, 5xx, 429), no retry for 4xx/not-found/parse errors; in-flight de-duplication by source + operation + key; global limit 8 and per-source limit 2 with a priority queue (visible before prefetch); per-source token bucket (burst 3, minimum interval 120 ms); per-source circuit breaker (opens after 3 failures, exponential cooldown 30 s → 5 min, one half-open probe, closes on success).
- Two-level content cache (`lib/core/sources/support/content_cache.dart`): memory LRU (120 entries) plus disk LRU (40 MiB, index included), namespaced per source/feed and keyed by enabled sources + +18 gate state, schema version 2 (incompatible cache is cleared), corrupt entries are dropped, serialized writes with a short flush timer, size measured off the main isolate. TTLs: latest 3 min (usable 24 h), featured 10 min (48 h), details/recommendations 12 h, episodes 6 h, search 2 min (15 min), catalogue 24 h. Stale entries render immediately and refresh quietly; Latest/featured emit the cached page before any request.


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
are least-privilege and default-deny: there is no catch-all match, every
collection is matched explicitly, and every write checks keys, types, sizes and
server timestamps (`updatedAt`/`createdAt`/`createdAt` stamps must equal
`request.time`; client clocks are refused).

What they enforce:

- `users/{uid}` — owner-only read and list denied. **Create only writes the
  minimal incomplete profile** (`displayName`, empty `username`, token email,
  allowed providers, `syncEnabled: true`, `profileComplete: false`). A handle
  cannot be claimed on create.
- **Profile completion** — `profileComplete` can go from `false` to `true` only
  in one update that also writes a non-empty display name, a valid 3–20 handle
  reserved in `usernames/{handle}` by the same transaction, a birth date
  implying age ≥ 13, `age` 13–120 and a two-letter uppercase `country`. Skipping
  any field is denied, and `profileComplete` can never go back to `false`.
- **Immutable fields** — `createdAt`, `email` (must equal the token email and
  cannot change), `birthDate` and `country` after first set. They cannot be
  removed to be set again.
- **Cooldowns** — handle changes require `usernameChangedAt == request.time`
  and at least 7 days since the previous change; display-name changes require
  at least 24 hours. First completion costs no cooldown. Stamps cannot be forged
  or added when the value did not change. A rename must release the old handle
  in the same batch.
- `users/{uid}/meta/avatar` — owner-only compressed photo (≤ 55 000 chars,
  allowed keys only). `users/{uid}/meta/clock` — server-time clock probe only.
- **Sync collections** (`library`, `progress`, `stats`, `settings`) — matched
  one by one, never by wildcard. Owner-only **and** verified-email-only. Each
  has an exact top-level key list, type/range/length limits, string and map
  size caps, `schemaVersion == 1`, and `updatedAt == request.time`. `library`
  and `progress` accept only active records or `deleted: true` tombstones with
  the matching reference. `stats` requires a `YYYY-MM-DD` document id and 24
  hourly buckets. `settings/app` allows a `values` map of at most 150 entries.
  Deletions are allowed only for the owner (used by account deletion).
- `usernames/{handle}` — signed-in `get` only (`list` denied). Create requires
  a valid free handle, `uid == request.auth.uid`, server time, and a profile
  that already points at that handle as complete (same batch). Update is
  denied. Delete is owner-only and refused while the profile still uses that
  handle; account deletion removes the profile and handle in one batch.
- `reports/{id}` — signed-in create only, strict field whitelist
  (`type`, optional `note`, optional own `uid`, server `createdAt`), `type`
  1–40, `note` ≤ 500; reads, updates and deletes are denied.
- Everything else is denied by default.

**App Check compatibility:** Firestore rules cannot inspect the App Check
token. Turn on App Check enforcement for Cloud Firestore in the Firebase
Console (after shipping a provider in the app); these rules are compatible with
it because they only rely on `request.auth`, `request.time` and document data.

**Known limits of rules language:** Firestore rules cannot loop over map values
or list elements. Nested maps inside `stats` (`animeSeconds`, `genreSeconds`)
and the `values` map in `settings` are bounded by key count, and nested settings
values are validated by the client; top-level keys, types, sizes and server
timestamps are enforced on the server.

### Rules tests

The emulator test project lives in `firestore-tests/` and asserts both the
allowed and the denied side of every rule above: owner vs. other user and
anonymous access, minimal-profile creation, atomic completion and skipped
fields, immutable email/birth date/country/createdAt, 7-day handle and 24-hour
display-name cooldowns, handle release rules, cross-user sync denial, unverified
sync denial, valid/invalid payloads for every sync collection and tombstone,
oversized avatars, and report validation (28 tests).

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
   project id is the constant in `.firebaserc` (`anilord-app`; edit it if your
   project differs).
2. **Console paste** — copy `firestore.rules` into Firebase Console → Firestore
   Database → Rules and click **Publish**; paste `firestore.indexes.json` under
   the Indexes tab if it is non-empty.

One-time secret setup for the workflow:

1. Google Cloud Console → IAM & Admin → Service accounts → create (or pick) a
   service account with the *Firebase Rules Admin* role.
2. Keys → Add key → JSON, and download the file.
3. GitHub → Settings → Secrets and variables → Actions → New repository secret
   named `FIREBASE_SERVICE_ACCOUNT`, and paste the whole JSON file as its value.

Keep `google-services.json` at `android/app/google-services.json` (committed).

### Viewing problem reports

Problem reports are written to `reports` (one document per report) with `type`,
`note`, `uid`, context fields and a server `createdAt`. The rules allow only
`create`, so read them in the Firebase Console → Firestore Database → Data, or
with the Admin SDK on a server. Sort by `createdAt` descending for the newest.

## Authentication

`lib/features/auth/` exposes the session through `authRepositoryProvider`
(`FirebaseAuthRepository`). Screens never talk to an auth SDK directly; the
`AuthRepository` interface is the only seam.
