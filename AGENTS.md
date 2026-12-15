# AGENTS

Guardrails for vibe-coding `neo-island`:

- **Keep files small**: aim for `< 300` lines per file. Split early before a file turns into a god object.
- **One responsibility per file**: keep state, window/panel hosting, and SwiftUI views cleanly separated.
- **Native first, zero bloat**: prefer native macOS (AppKit/SwiftUI) APIs and avoid external dependencies unless strictly necessary.
- **Verify before committing**: always run `swift build` and keep it green before every commit.
