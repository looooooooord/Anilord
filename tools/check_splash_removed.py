#!/usr/bin/env python3
"""Fails when the deleted splash identifiers reappear."""
from __future__ import annotations

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
LIB = ROOT / "lib"

# Built from parts so this file does not trip itself.
PATTERNS = [
    "Splash" + "Screen",
    "splash" + "_screen",
    "splash" + "_mark",
    "Entry" + "Screen",
    "entry" + "_screen",
    "Auth" + "Stage",
    "auth" + "_stage",
    "splash" + "Light",
    "splash" + "Dark",
]

# The brand mark must never sit inside an opacity layer: it is faded by paint
# alpha inside EntryLogoPainter. Deleted files and the guard itself are skipped.
LOGO_FILES = {"lib/features/entry/presentation/widgets/entry_logo.dart"}
LAYER_PATTERNS = [
    "Fade" + "Transition",
    "Opacity" + "(",
    "Animated" + "Opacity",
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
    if rel in LOGO_FILES:
        code = re.sub(r"/\*.*?\*/", "", text, flags=re.S)
        code = re.sub(r"//[^\n]*", "", code)
        for pat in LAYER_PATTERNS:
            if pat in code:
                failures.append(f"{rel}: logo is wrapped in an opacity layer ({pat})")

# The entry shell draws the logo itself: splash and auth content must not.
for rel in (
    "lib/features/setup/presentation/setup_screen.dart",
    "lib/features/auth/presentation/sign_in_screen.dart",
):
    path = ROOT / rel
    if not path.exists():
        continue
    text = path.read_text(encoding="utf-8")
    for pat in ("Image.asset", "logo_cutout", "logo_mark", "splash_mark"):
        if pat in text:
            failures.append(f"{rel}: content draws its own logo ({pat})")

if failures:
    print("Splash-removed guard failed:")
    for f in failures:
        print("  " + f)
    sys.exit(1)
# Startup invariants: the first frame is deferred with a bounded release, the
# first MaterialApp never animates its theme, and the activity is a plain
# FlutterActivity whose context wraps the saved night bits.
main = ROOT / "lib" / "main.dart"
if main.exists():
    main_text = main.read_text(encoding="utf-8")
    for needed in ("deferFirstFrame()", "allowFirstFrame", "FirstFrameDeferral"):
        if needed not in main_text:
            failures.append(f"lib/main.dart: missing first-frame hold ({needed})")
app = ROOT / "lib" / "app.dart"
if app.exists():
    app_text = app.read_text(encoding="utf-8")
    if "themeAnimationDuration: Duration.zero" not in app_text:
        failures.append("lib/app.dart: theme animation is not disabled at startup")
activity = ROOT / "android/app/src/main/kotlin/com/anilord/app/MainActivity.kt"
if activity.exists():
    activity_text = activity.read_text(encoding="utf-8")
    if "class MainActivity : FlutterActivity()" not in activity_text:
        failures.append("MainActivity must extend FlutterActivity")
    if "override fun attachBaseContext" not in activity_text:
        failures.append("MainActivity.attachBaseContext must wrap the saved night mode")
night = ROOT / "android/app/src/main/kotlin/com/anilord/app/NightMode.kt"
if night.exists() and "AppCompatDelegate" in night.read_text(encoding="utf-8"):
    failures.append("NightMode must not rely on AppCompatDelegate for a FlutterActivity")

if failures:
    print("Splash-removed guard failed:")
    for f in failures:
        print("  " + f)
    sys.exit(1)
print("Splash-removed guard passed.")
sys.exit(0)
PY