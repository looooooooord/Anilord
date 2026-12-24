#!/usr/bin/env python3
"""Fails when a bottom message bypasses the one toast facade.

Checked in `lib/`:
  * no raw `SnackBar`, `ScaffoldMessenger`, Fluttertoast-like call or another
    toast package outside `lib/core/widgets/app_toast.dart`;
  * no toast call that passes a raw string literal as its message: a toast
    takes the localized text from `AppLocalizations`.

The facade itself owns the only overlay, so the rule stays true.
"""

from __future__ import annotations

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
LIB = ROOT / "lib"
FACADE = ROOT / "lib" / "core" / "widgets" / "app_toast.dart"

FORBIDDEN = [
    ("raw SnackBar", re.compile(r"\bSnackBar\s*\(")),
    ("ScaffoldMessenger", re.compile(r"\bScaffoldMessenger\b")),
    ("showSnackBar", re.compile(r"\bshowSnackBar\b")),
    ("another toast package", re.compile(r"package:toastification/|Fluttertoast|fluttertoast")),
]

# AppToast.show(context, '...') or AppToast.success(context, "...")
RAW_STRING = re.compile(
    r"AppToast\s*\.\s*(show|success|error|info|warning|undo)\s*\(\s*"
    r"[A-Za-z_][A-Za-z0-9_]*\s*,\s*['\"]",
    re.S,
)
RAW_AFTER = re.compile(r"AppToast\s*\.\s*afterDismiss\s*\(\s*['\"]", re.S)


def main() -> int:
    failures: list[str] = []
    for path in sorted(LIB.rglob("*.dart")):
        text = path.read_text(encoding="utf-8")
        rel = path.relative_to(ROOT).as_posix()
        if path != FACADE:
            for number, line in enumerate(text.splitlines(), 1):
                stripped = line.strip()
                if stripped.startswith("//"):
                    continue
                for label, pattern in FORBIDDEN:
                    if pattern.search(line):
                        failures.append(f"{rel}:{number}: {label}: {stripped}")
        if "AppToast." not in text:
            continue
        for pattern in (RAW_STRING, RAW_AFTER):
            for match in pattern.finditer(text):
                line = text.count("\n", 0, match.start()) + 1
                failures.append(
                    f"{rel}:{line}: raw toast string: pass an AppLocalizations value"
                )
    if failures:
        print("Toast guard failed:")
        for failure in failures:
            print("  " + failure)
        print(
            "\nEvery bottom message goes through AppToast with a localized "
            "message. See the toast style guide in README.md."
        )
        return 1
    print("Toast guard passed: one facade, localized messages, no raw SnackBars.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
