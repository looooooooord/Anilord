#!/usr/bin/env python3
"""Fails when design-system rules are broken in feature code.

Checked:
  * no raw colour literals outside the token layer;
  * no inline TextStyle() outside the token layer;
  * no direct icon-package import or Material Icons outside AppIcons.

The player and data layers are excluded: the player draws fixed media colours
over video (Phase 4), and data files may build Android notification icons.
"""

from __future__ import annotations

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SCANNED = [ROOT / "lib" / "features", ROOT / "lib" / "core" / "widgets"]

ALLOWED_FILES = {
    # The one icon map owns the icon package.
    ROOT / "lib" / "core" / "theme" / "app_icons.dart",
}

RULES = [
    ("colour literal", re.compile(r"\bColor\(0x|\bColors\.")),
    ("inline TextStyle", re.compile(r"\bTextStyle\(")),
    ("direct icon package", re.compile(r"package:phosphor_icons/phosphor_icons\.dart")),
    ("Material icon", re.compile(r"(?<![A-Za-z])Icons\.[A-Za-z_]")),
    # One bundled family is chosen in AppTypography; a feature never names one.
    ("hardcoded font family", re.compile(r"\bfontFamily\s*:")),
]


def excluded(path: pathlib.Path) -> bool:
    if path in ALLOWED_FILES:
        return True
    parts = set(path.relative_to(ROOT).parts)
    # Video surface colours are fixed over the picture and belong to Phase 4.
    if "player" in parts:
        return True
    # Data files can create notification icons and are not UI.
    if "data" in parts:
        return True
    return False


def main() -> int:
    failures: list[str] = []
    for base in SCANNED:
        for path in sorted(base.rglob("*.dart")):
            if excluded(path):
                continue
            for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
                stripped = line.strip()
                if stripped.startswith("//"):
                    continue
                for label, pattern in RULES:
                    if pattern.search(line):
                        rel = path.relative_to(ROOT).as_posix()
                        failures.append(f"{rel}:{number}: {label}: {stripped}")
    if failures:
        print("Design-token guard failed:")
        for failure in failures:
            print("  " + failure)
        print(
            f"\n{len(failures)} issue(s). Use AppColors/ColorScheme, theme text "
            "styles, and AppIcons instead of raw values."
        )
        return 1
    print("Design-token guard passed: no raw colours, inline text styles or direct icons.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
