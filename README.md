# neo-island

A minimal, clean macOS Dynamic Island built with SwiftUI and Swift Package Manager.

## Quickstart

```bash
swift run
```

## Architecture

The island shell (shapes, sizing, panel window, mouse handling and springs) is
ported from [open-island](https://github.com/Willleen/open-island).

- `Sources/NeoIsland/NeoIslandApp.swift` — App entry point, accessory activation policy, menu bar extra, boot animation.
- `Sources/NeoIsland/IslandState.swift` — `@Observable` state: notch status (closed / opened / popping), hover, press and rubber-band pull, open / close / pop transitions.
- `Sources/NeoIsland/IslandView.swift` — The island: closed pill ⇄ opened card morph with Dynamic Island-style springs, hover glow, press swell, rubber-band pull.
- `Sources/NeoIsland/ClosedPill.swift` — Closed pill: `44 + notch + 44` on a notched display, a small pill elsewhere.
- `Sources/NeoIsland/NSScreen+Island.swift` — Notch measurement, target-screen choice, opened island sizes.
- `Sources/NeoIsland/IslandPanelController.swift` — Fixed-size, click-through `NSPanel` pinned top-center; re-positions on display changes; hit-test geometry.
- `Sources/NeoIsland/Panel/` — Panel / hosting view subclasses, global mouse monitors and the press / hover / click-outside handling.
- `Sources/NeoIsland/Shapes/` — Notch and pill shapes, chrome metrics, the `UnifiedBars` glyph (copied verbatim).

## License

GPL-3.0 — see [LICENSE](LICENSE). Contains code from open-island
(GPL-3.0, itself based on open-vibe-island).
