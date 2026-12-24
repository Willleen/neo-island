# neo-island

A minimal, clean macOS Dynamic Island built with SwiftUI and Swift Package Manager.

## Quickstart

```bash
swift run
```

## Packaging

```bash
scripts/package-app.sh
```

Builds in release mode and assembles an ad-hoc signed `build/NeoIsland.app`
(bundle id `dev.neoisland.NeoIsland`, `LSUIElement`, macOS 14+). Copy it to
`/Applications` and open it. Optional environment variables:

- `NEO_ISLAND_SIGN_IDENTITY` — codesign identity (default ad-hoc `-`). A
  real identity also enables the hardened runtime and a secure timestamp.
- `NEO_ISLAND_UNIVERSAL=true` — build a universal arm64 + x86_64 binary.
- `NEO_ISLAND_ZIP=true` — also write `build/NeoIsland.zip`. The script does
  not notarize; notarize the zip (e.g. `xcrun notarytool`) before sharing it,
  or Gatekeeper blocks it on other Macs.
- `NEO_ISLAND_VERSION` / `NEO_ISLAND_BUILD_NUMBER` — bundle versions.

"Launch at Login" in the menu bar extra registers the app via `SMAppService`;
it only works from the packaged `.app`, not from `swift run`.

## Architecture

The island shell (shapes, sizing, panel window, mouse handling and springs) is
ported from [open-island](https://github.com/Willleen/open-island).

- `Sources/NeoIsland/NeoIslandApp.swift` — App entry point, accessory activation policy, menu bar extra.
- `Sources/NeoIsland/IslandState.swift` — `@Observable` state: notch status (closed / opened / popping), hover, press and rubber-band pull, open / close / pop transitions.
- `Sources/NeoIsland/IslandView.swift` — The island: closed pill ⇄ opened card morph with Dynamic Island-style springs, hover glow, press swell, rubber-band pull.
- `Sources/NeoIsland/ClosedPill.swift` — Closed pill: `44 + notch + 44` on a notched display, a small pill elsewhere.
- `Sources/NeoIsland/NSScreen+Island.swift` — Notch measurement and target-screen choice.
- `Sources/NeoIsland/Pages/` — Opened island pages (widgets / activity), per-page sizes (`IslandPageLayout`), page slide on two-finger left / right swipes.
- `Sources/NeoIsland/Activities/` — Live activities: compact closed-pill activity, transient indicators (≤ 2 s), full-screen hiding, `NowPlaying/`, `Timer/`, `Calendar/`, `Shelf/` (files, screenshot staging, Quick Look), and `Clipboard/` (opt-in local history).
- `Sources/NeoIsland/IslandPanelController.swift` — Fixed-size, click-through `NSPanel` pinned top-center; re-positions on display changes; hit-test geometry.
- `Sources/NeoIsland/Panel/` — Panel / hosting view subclasses, global mouse monitors and the press / hover / click-outside handling.
- `Sources/NeoIsland/Services/` — `LaunchAtLoginService` (`SMAppService.mainApp`) and its menu toggle.
- `Sources/NeoIsland/Shapes/` — Notch and pill shapes, chrome metrics, the `UnifiedBars` glyph (copied verbatim).

## License

GPL-3.0 — see [LICENSE](LICENSE). Contains code from open-island
(GPL-3.0, itself based on open-vibe-island).
