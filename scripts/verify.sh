#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

echo "==> 1/4 Checking repo invariants"
python3 scripts/check_repo_invariants.py

if command -v swiftlint >/dev/null 2>&1; then
    echo "==> 2/4 Running SwiftLint custom architectural rules"
    swiftlint lint --no-cache --strict --quiet
else
    echo "==> 2/4 SwiftLint not installed; skipping (invariants script covers structural checks)"
fi

echo "==> 3/4 Generating Xcode project via XcodeGen"
xcodegen generate

echo "==> 4/4 Running unit tests"
xcodebuild -project Maltex.xcodeproj -scheme Maltex -configuration Debug \
    -destination 'platform=macOS' \
    CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
    test
