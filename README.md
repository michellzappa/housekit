# HouseKit

The bits mz's Mac apps (Headroom, Sift, Tessellate, Cargo, Clip, Lift, Subs) share so
they read as one family. SPM package; each app pins a release tag by URL in its `project.yml`
(`url: https://github.com/michellzappa/housekit`, `exactVersion: 0.1.0`), so
CI, mz-mini and the laptop build the same HouseKit. To change HouseKit: merge
here, tag a new release, then move each app's pin on purpose.

## What is in it

**Look**
- `Glyph` / `HouseGlyphs` — each app's mark, in normalized field coordinates.
  One definition renders both the 18pt menu bar icon and the 1024px app icon.
- `MenuBarPlate` — the dark gradient plate with hairline rim. `MenuBarPlate.image(glyph:)`.
- `IconPlate` — the same plate at Apple's 824-of-1024 footprint; writes iconsets / `.icns`.
- `housekit-icon` — CLI the build scripts call: `housekit-icon clip AppIcon.icns`.

**Chrome**
- `StatusMenu` — `sectionHeader(_:)` and `appendStandardTail(...)`: Settings… ⌘, ·
  Check for Updates… (with `updates:`) · Launch at Login ✓ · Quit <App> ⌘Q,
  identical in every app.

**Settings (house style, SwiftUI)** — the Headroom shape.
- `HouseSettingsView(appName:panes:)` — `NavigationSplitView`: fixed 220 pt
  sidebar, grouped `Form` detail, 820 × 600, window title "<App> Settings",
  floats above other windows. Use it in a SwiftUI `Settings` scene.
- `HouseSettingsWindowController(appName:panes:)` — the same view in its own
  window for AppKit menu-bar apps. `show(pane:)` selects a pane by id.
- `SettingsPane(id:title:symbol:) { … }` — one sidebar row. Shortcuts:
  `.general { … }` (id `general`) and `.about { … }` (id `about`).
- `SettingsLeaf` + `SettingsLeafLink` — push a page on top of a pane. The shell
  draws its own Back button in the title bar and drops the leaf when the
  sidebar selection changes. `SettingsNavigation` holds selection and leaf.
- `GeneralSettingsPane` — Startup (launch at login with the Login Items
  approval case, optional menu bar icon), live Permissions rows
  (`PermissionRow`), optional Updates, then app `extras` sections.
- `UpdatesSection` + `UpdateChecking` — this version, latest, automatic
  switch, Check Now, Update to X. The checker must be `@Observable`.
- `SparkleUpdater` (product `HouseKitSparkle`) — Sparkle behind
  `UpdateChecking`. An app adds `SUFeedURL` and `SUPublicEDKey` to its
  Info.plist and creates one. Off outside /Applications. It compares the
  marketing version first, so a local build with an odd build number still
  gets the right offer.
  `StatusMenu.appendStandardTail(updates:)` adds "Check for Updates…".

**Rating prompt** — the factory rating standard (`michellzappa/factory` `standards/ratings.md`).
- `HouseKitCore` (Foundation only; iOS, macOS, watchOS) — `RatingPromptController`: pacing
  (3 days installed, 5 events, 2 active days, 60 days between asks, 24 hours quiet after an
  error), a 1.5 s settle delay that restarts on each new event, `cancelPending()` for undo.
  Device-local state in `UserDefaults`. It never asks in XCTest, and on macOS only when
  the app passes its own `isSuppressed`.
- `HouseKitUI` (iOS, macOS) — `RatingPromptController.native()`: the same controller with the
  StoreKit `AppStore.requestReview(in:)` call. Wire it with `noteLaunch()` at launch,
  `recordSatisfaction()` at the app's satisfaction moment and `recordError()` on a
  user-facing error. No sentiment gate, no "5 stars" copy.

**Releases** — `.github/workflows/release-mac.yml` is the one release
definition for the Mac apps (build, sign, notarize, GitHub Release, Sparkle
appcast). See [docs/releasing.md](docs/releasing.md). Keys:
`scripts/sparkle-key.sh`, Apple secrets: `scripts/setup-release-secrets.sh`.
- `AboutSettingsPane` — icon (`AboutAppIcon` asset, else the app icon), name,
  "Version 0.5.1 (120)", tagline, credit, Changelog sheet, Source on GitHub
  with live stars (`repository: "owner/name"`), more `AboutLink`s, optional
  executable path (`showsExecutable: true` for apps that need Accessibility).
- `Changelog.parse` / `Changelog.load()` — bundled `CHANGELOG.md`. Headings
  `## X.Y.Z — date`, `## X.Y.Z - date`, `## [X.Y.Z] - date`. Titles render
  "0.5.1 · 15 Nov 2026" (no em dash).
- `ChangelogView`, `ChangelogWindow.show(appName:)` — the notes as a sheet or
  as a window for a "What's New…" menu item.

**Settings (deprecated, AppKit)** — keep working until every app has moved.
Do not use them in new code.
- `SettingsWindowController`, `SettingsPage`, `SettingsForm`, `GeneralPage`,
  `AboutPage`.
- Migration: replace `SettingsWindowController(appName:pages:)` with
  `HouseSettingsWindowController(appName:panes:)`. Put General first and About
  last. Rebuild each `SettingsForm` page as a SwiftUI `Form` of `Section`s in a
  `SettingsPane`. `GeneralPage(launchAtLogin:showMenuBarIcon:permissions:extras:)`
  becomes `GeneralSettingsPane` with `Binding`s; `AboutPage(appName:tagline:links:)`
  becomes `AboutSettingsPane(appName:tagline:repository:links:)`. The frame
  autosave name stays `<App>.Settings`.

**Plumbing**
- `LaunchAtLogin` (`SMAppService`: `isEnabled`, `isRequested`, `needsApproval`,
  `openLoginItemsSettings()`), `BuildInfo.label` ("v1.2 (34)"),
  `BuildInfo.aboutLabel` ("Version 1.2 (34)").

## Conventions the apps follow

- xcodegen `project.yml`, Swift 6, macOS 14, strict concurrency, manual signing
  with the stable Apple Development identity (TCC and Keychain key their grants
  to the signature). Bundle id `app.<name>.<Name>`.
- `scripts/build-app.sh`: regenerate icon → xcodegen → xcodebuild (unsigned) →
  codesign → `/Applications/<App>.app`. Same file in every repo.
- `NSStatusItem`, menu rebuilt in `menuWillOpen`, `LSUIElement`.
- Settings opens from ⌘, in the status menu and on app reopen.
- Settings is the SwiftUI shell: General first, app panes, About last. Controls
  save on change; no Save buttons. Each pane is a grouped `Form` of `Section`s
  with footers for explanations.
- `CHANGELOG.md` at the repo root, bundled as a resource, headings
  `## X.Y.Z - YYYY-MM-DD`. About opens it.
- README shape: principle → how it works → requirements → install + signing
  note → configuration → architecture table → limitations.

## Adding an app

1. Add a `Glyph` to `HouseGlyphs.all`.
2. Copy Clip's `project.yml`, `scripts/build-app.sh`, `Resources/`, and
   `.github/workflows/release.yml`; rename.
3. Build the status menu with `StatusMenu`.
4. Build settings with `HouseSettingsWindowController` (AppKit app) or
   `Settings { HouseSettingsView(...) }` (SwiftUI app): `.general { GeneralSettingsPane(...) }`,
   your `SettingsPane`s, `.about { AboutSettingsPane(...) }`.
5. Add `CHANGELOG.md` and list it under the target's resources in `project.yml`.
   Add an `AboutAppIcon` image set if the app is `LSUIElement`.

```sh
swift build && swift test
```
