#!/usr/bin/env python3
"""Executable architectural & localization invariant checker for Maltex.

Replaces unstructured prose rules with fast, deterministic checks:
1. Single-window scene + default/min size + external event handling in MaltexApp.swift
2. Native main window surfaces (no .hudWindow, .scrollContentBackground(.hidden), titlebarAppearsTransparent)
3. Explicit on-demand Inspector (@State isInspectorPresented, never auto-opened on selection change)
4. WhatsNew menu entry lives in CommandGroup(replacing: .help), never CommandGroup(after: .appInfo)
5. Swift 6 strict concurrency & @MainActor annotations on UI-bound managers
6. Localization completeness: every UI string literal & String(localized:) key exists in Localizable.xcstrings with English translation
"""

from __future__ import annotations

import glob
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

MAIN_UI_VIEWS = [
    "Maltex/Views/MainView.swift",
    "Maltex/Views/TaskSidebarView.swift",
    "Maltex/Views/TaskListView.swift",
    "Maltex/Views/TaskRowView.swift",
    "Maltex/Views/TaskInspectorView.swift",
    "Maltex/Views/MainStatusBarView.swift",
]

MAIN_ACTOR_TYPES = [
    ("Maltex/Store/TaskStore.swift", "TaskStore"),
    ("Maltex/Store/HistoryStore.swift", "HistoryStore"),
    ("Maltex/Core/EngineManager.swift", "EngineManager"),
    ("Maltex/Core/DockSpeedController.swift", "DockSpeedController"),
    ("Maltex/Core/TrackerService.swift", "TrackerService"),
]

# Format-only tokens or brand names that do not require an English override in xcstrings.
EN_ALLOWLIST = {"", "%@", "%@/s", "/", "CDN", "Maltex"}


def read_text(rel_path: str) -> str:
    return (ROOT / rel_path).read_text(encoding="utf-8")


def normalize_swift_interpolation(raw: str) -> str:
    out: list[str] = []
    i = 0
    while i < len(raw):
        if raw[i : i + 2] == "\\(":
            depth = 1
            i += 2
            while i < len(raw) and depth > 0:
                if raw[i] == "(":
                    depth += 1
                elif raw[i] == ")":
                    depth -= 1
                i += 1
            out.append("%@")
        elif raw[i : i + 2] == "\\n":
            out.append("\n")
            i += 2
        elif raw[i : i + 2] == '\\"':
            out.append('"')
            i += 2
        else:
            out.append(raw[i])
            i += 1
    return "".join(out)


def check_maltex_app(errors: list[str]) -> None:
    src = read_text("Maltex/MaltexApp.swift")
    if re.search(r"\bWindowGroup\s*\(", src):
        errors.append("Maltex/MaltexApp.swift: must use single-instance Window(\"Maltex\", id: \"main\"), not WindowGroup.")
    if 'Window("Maltex", id: "main")' not in src:
        errors.append('Maltex/MaltexApp.swift: missing single-instance Window("Maltex", id: "main").')
    if ".handlesExternalEvents(matching:" not in src:
        errors.append("Maltex/MaltexApp.swift: missing .handlesExternalEvents(matching:) on main Window scene.")
    if ".defaultSize(width: 1020, height: 640)" not in src:
        errors.append("Maltex/MaltexApp.swift: expected .defaultSize(width: 1020, height: 640).")
    if "NSSize(width: 850, height: 520)" not in src:
        errors.append("Maltex/MaltexApp.swift: expected minimum window size NSSize(width: 850, height: 520).")
    if "titlebarAppearsTransparent = true" in src:
        errors.append("Maltex/MaltexApp.swift: forbidden titlebarAppearsTransparent = true.")

    # WhatsNew menu placement: strictly inside CommandGroup(replacing: .help), never after: .appInfo
    help_match = re.search(r"CommandGroup\(replacing:\s*\.help\)\s*\{([^}]*(?:\{[^}]*\}[^}]*)*)\}", src)
    if not help_match or ".maltexShowWhatsNew" not in help_match.group(1):
        errors.append("Maltex/MaltexApp.swift: WhatsNew entry must be inside CommandGroup(replacing: .help).")
    app_info_match = re.search(r"CommandGroup\(after:\s*\.appInfo\)\s*\{([^}]*(?:\{[^}]*\}[^}]*)*)\}", src)
    if app_info_match and ".maltexShowWhatsNew" in app_info_match.group(1):
        errors.append("Maltex/MaltexApp.swift: WhatsNew entry is forbidden inside CommandGroup(after: .appInfo).")


def check_native_surfaces_and_inspector(errors: list[str]) -> None:
    for rel in MAIN_UI_VIEWS:
        src = read_text(rel)
        if ".hudWindow" in src:
            errors.append(f"{rel}: forbidden .hudWindow material in main window view.")
        if ".scrollContentBackground(.hidden)" in src:
            errors.append(f"{rel}: forbidden .scrollContentBackground(.hidden) in main window view.")

    main_view = read_text("Maltex/Views/MainView.swift")
    if not re.search(r"@State\s+private\s+var\s+isInspectorPresented\s*:\s*Bool", main_view):
        errors.append("Maltex/Views/MainView.swift: isInspectorPresented must be declared as `@State private var isInspectorPresented: Bool`.")
    if ".inspector(isPresented: $isInspectorPresented)" not in main_view:
        errors.append("Maltex/Views/MainView.swift: .inspector(isPresented:) must bind directly to $isInspectorPresented.")

    for m in re.finditer(r"\.onChange\(of:\s*selectedTaskGids\)[^{]*\{([^}]*)\}", main_view, re.S):
        if "isInspectorPresented" in m.group(1):
            errors.append("Maltex/Views/MainView.swift: must never mutate isInspectorPresented inside onChange(of: selectedTaskGids).")


def check_concurrency_and_project_yml(errors: list[str]) -> None:
    project_yml = read_text("project.yml")
    if project_yml.count("SWIFT_VERSION: 6.0") < 3:
        errors.append("project.yml: all 3 targets must specify SWIFT_VERSION: 6.0.")
    if project_yml.count("SWIFT_STRICT_CONCURRENCY: complete") < 3:
        errors.append("project.yml: all 3 targets must specify SWIFT_STRICT_CONCURRENCY: complete.")
    if project_yml.count('deploymentTarget: "14.0"') < 3:
        errors.append('project.yml: all 3 targets must specify deploymentTarget: "14.0".')

    for rel, type_name in MAIN_ACTOR_TYPES:
        src = read_text(rel)
        pattern = rf"@MainActor\s+(?:@\w+\s+)*(?:final\s+)?class\s+{re.escape(type_name)}\b"
        if not re.search(pattern, src):
            errors.append(f"{rel}: {type_name} must be annotated with @MainActor.")


def check_localization(errors: list[str]) -> None:
    xc_path = ROOT / "Maltex/Localizable.xcstrings"
    raw_xc = xc_path.read_text(encoding="utf-8")
    if not raw_xc.endswith("\n"):
        errors.append("Maltex/Localizable.xcstrings: missing trailing newline at EOF.")
    data = json.loads(raw_xc)
    strings = data.get("strings", {})

    swift_files = sorted(glob.glob(str(ROOT / "Maltex/**/*.swift"), recursive=True))
    explicit_patterns = [
        ("String(localized:)", re.compile(r'String\(localized:\s*"((?:[^"\\]|\\.)*)"\)')),
        ("LocalizedStringKey", re.compile(r'LocalizedStringKey\("((?:[^"\\]|\\.)*)"\)')),
    ]
    swiftui_literal_patterns = [
        ("Text", re.compile(r'\bText\("([^"\\]+)"\)')),
        ("Button", re.compile(r'\bButton\("([^"\\]+)"')),
        ("Label", re.compile(r'\bLabel\("([^"\\]+)",\s*systemImage:')),
        ("Section", re.compile(r'\bSection\("([^"\\]+)"')),
        ("ContentUnavailableView", re.compile(r'\bContentUnavailableView\("([^"\\]+)"')),
        ("alert", re.compile(r'\.alert\("([^"\\]+)"')),
        ("failureFormat", re.compile(r'failureFormat:\s*"([^"\\]+)"')),
    ]

    for abs_path in swift_files:
        rel = str(Path(abs_path).relative_to(ROOT))
        src = Path(abs_path).read_text(encoding="utf-8")

        for label, pat in explicit_patterns:
            for m in pat.finditer(src):
                key = normalize_swift_interpolation(m.group(1))
                if key not in strings:
                    errors.append(f"{rel}: {label} key missing from Localizable.xcstrings: {key!r}")

        for label, pat in swiftui_literal_patterns:
            for m in pat.finditer(src):
                key = m.group(1)
                if not key.strip() or key in {"/", "-", "•", "Maltex"}:
                    continue
                if key not in strings:
                    errors.append(f"{rel}: {label} literal missing from Localizable.xcstrings: {key!r}")

    fmt_re = re.compile(r"%(?:\d+\$)?(?:lld|ld|d|@|f|\.\df|u|llu)")
    for key, entry in sorted(strings.items()):
        if key in EN_ALLOWLIST:
            continue
        en_val = entry.get("localizations", {}).get("en", {}).get("stringUnit", {}).get("value")
        if not en_val:
            errors.append(f"Maltex/Localizable.xcstrings: missing English translation for key {key!r}")
            continue
        key_specs = sorted(fmt_re.findall(key))
        en_specs = sorted(fmt_re.findall(en_val))
        if key_specs != en_specs:
            errors.append(
                f"Maltex/Localizable.xcstrings: format specifier mismatch for {key!r}: key={key_specs} vs en={en_specs}"
            )


def main() -> int:
    errors: list[str] = []
    check_maltex_app(errors)
    check_native_surfaces_and_inspector(errors)
    check_concurrency_and_project_yml(errors)
    check_localization(errors)

    if errors:
        print(f"FAILED: {len(errors)} repo invariant violation(s):", file=sys.stderr)
        for err in errors:
            print(f"  - {err}", file=sys.stderr)
        return 1

    print("OK: all Maltex architectural, concurrency, and localization invariants passed.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
