# AGENTS.md

Maltex is a native macOS 14+ SwiftUI download manager backed by `aria2` JSON-RPC.

- **Verify changes**: run `./scripts/verify.sh` (or `python3 scripts/check_repo_invariants.py` + `swiftlint lint --no-cache --strict` + `xcodegen generate` + `xcodebuild test`).
- **Xcode project**: `Maltex.xcodeproj` is gitignored; run `xcodegen generate` after adding or removing source files.
- **Branch tracks**: `main` = `1.2.x` Apple Silicon (`arm64`-only) stability track; `feature/aria2-rust` = `1.3.x` `arm64`-only experimental track.
