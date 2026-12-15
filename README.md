# neo-island

A minimal, clean macOS Dynamic Island built with SwiftUI and Swift Package Manager.

## Quickstart

```bash
swift run
```

## Architecture

- `Sources/NeoIsland/NeoIslandApp.swift` — App entry point, accessory activation policy, and menu bar extra.
- `Sources/NeoIsland/IslandPanelController.swift` — Borderless, non-activating `NSPanel` anchored at the top center of the screen.
- `Sources/NeoIsland/IslandState.swift` — `@Observable` `@MainActor` state for expansion, hover, and displayed content.
- `Sources/NeoIsland/IslandView.swift` — SwiftUI island pill/card view with spring animations.
