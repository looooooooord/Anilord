#!/usr/bin/env python3
"""Fails when the deleted splash identifiers reappear."""
from __future__ import annotations

import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
LIB = ROOT / "lib"

# Built from parts so this file does not trip itself.
PATTERNS = [
    "Splash" + "Screen",
    "splash" + "_screen",
    "splash" + "_mark",
]

SKIP_DIRS = {".git", ".dart_tool", "build", "node_modules"}

failures = []
for path in sorted(LIB.rglob("*.dart")):
    if any(part in SKIP_DIRS for part in path.parts):
        continue
    text = path.read_text(encoding="utf-8")
    rel = path.relative_to(ROOT).as_posix()
    for pat in PATTERNS:
        if pat in text:
            failures.append(f"{rel}: removed splash identifier ({pat})")

if failures:
    print("Splash-removed guard failed:")
    for f in failures:
        print("  " + f)
    sys.exit(1)
print("Splash-removed guard passed.")
sys.exit(0)
PY