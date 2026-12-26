#!/usr/bin/env python3
"""Fails when a removed diagnostic tool or developer control reappears.

The app has no diagnostics page, no hidden gesture, no probes, no timing or
startup recorder and no log file. The only logger left is the debug-console
helper in lib/core/utils/app_log.dart (kDebugMode guarded, no files, no UI).

Patterns are built from parts so this file never trips itself.
"""
from __future__ import annotations

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SCAN_DIRS = [ROOT / "lib", ROOT / "test", ROOT / "tools"]
SELF = pathlib.Path(__file__).resolve()
ALLOWED = {ROOT / "lib" / "core" / "utils" / "app_log.dart"}

PATTERNS = [
    "Diagnos" + "tics",
    "diagnos" + "tics",
    "logCollection" + "Sizes",
    "startup" + "Timeline",
    "Startup" + "Timeline",
    "logStartup" + "Timeline",
    "addTimings" + "Callback",
    "Frame" + "Timing",
    "jank" + "Logger",
    "anilord" + ".log",
    "writeLog" + "File",
    "exportLog" + "s",
    "export" + "Diagnostics",
    "open" + "Diagnostics",
    "source" + "_health",
    "Source" + "Health",
    "notification" + "_report",
    "download" + "_diagnostics",
    "hidden" + "Diagnostics",
    "test" + "Probe",
    "run" + "Probe",
    "probe" + "Source",
]

# Files that must stay free of any tap/long-press hook (hidden entry points).
NO_GESTURE_FILES = {
    "lib/features/settings/presentation/widgets/app_footer.dart",
}
GESTURE_PATTERN = re.compile(r"\b(onTap|onLongPress|GestureDetector|InkWell|onDoubleTap)\b")

# The single logger helper must stay a console-only debug print.
LOG_HELPER = "lib/core/utils/app_log.dart"
LOG_HELPER_FORBIDDEN = [
    "dart:io",
    "File(",
    "writeAs" + "String",
    "SharedPreferences",
    "Hive",
]

SKIP_DIRS = {".git", ".dart_tool", "build", "node_modules"}

failures: list[str] = []
for base in SCAN_DIRS:
    for path in sorted(base.rglob("*")):
        if not path.is_file() or path.suffix not in {".dart", ".py", ".kt", ".xml"}:
            continue
        if path.resolve() == SELF:
            continue
        if any(part in SKIP_DIRS for part in path.parts):
            continue
        if path.resolve() in ALLOWED:
            continue
        try:
            text = path.read_text(encoding="utf-8")
        except UnicodeDecodeError:
            continue
        rel = path.relative_to(ROOT).as_posix()
        for pat in PATTERNS:
            if pat in text:
                failures.append(f"{rel}: removed diagnostic identifier ({pat})")
        if rel in NO_GESTURE_FILES and GESTURE_PATTERN.search(text):
            failures.append(f"{rel}: hidden gesture entry returned")

helper = ROOT / LOG_HELPER
if not helper.exists():
    failures.append(f"{LOG_HELPER}: missing minimal debug logger")
else:
    helper_text = helper.read_text(encoding="utf-8")
    if "kDebugMode" not in helper_text:
        failures.append(f"{LOG_HELPER}: logger must be guarded by kDebugMode")
    for pat in LOG_HELPER_FORBIDDEN:
        if pat in helper_text:
            failures.append(f"{LOG_HELPER}: logger must not use {pat}")

# README and workflow instructions must not mention the old tools.
for rel in ("README.md", ".github/workflows/build.yml"):
    path = ROOT / rel
    if not path.exists():
        continue
    text = path.read_text(encoding="utf-8")
    for pat in ("فحص " + "المصادر", "سجل " + "التشخيص", "نافذة " + "التشخيص", "source " + "health"):
        if pat in text:
            failures.append(f"{rel}: old diagnostic instruction ({pat})")

if failures:
    print("Diagnostics-removed guard failed:")
    for failure in failures:
        print("  " + failure)
    sys.exit(1)
print("Diagnostics-removed guard passed: no diagnostic tool, hidden gesture, probe or log file.")
sys.exit(0)
