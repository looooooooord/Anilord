#!/usr/bin/env python3
"""Fails when the deleted splash identifiers or unsafe startup invariants return."""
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

# Startup invariants: the first frame is deferred with a bounded release inside
# a finally block AFTER runApp (so the warm-up frame already has the widget
# tree), the first MaterialApp never animates its theme, the entry stage has a
# local fallback decision, and the activity is a plain FlutterActivity whose
# context wraps the saved night bits.
main = ROOT / "lib" / "main.dart"
if main.exists():
    main_text = main.read_text(encoding="utf-8")
    for needed in ("deferFirstFrame()", "allowFirstFrame", "FirstFrameDeferral", "finally"):
        if needed not in main_text:
            failures.append(f"lib/main.dart: missing first-frame invariant ({needed})")
    run_at = main_text.find("runApp(")
    ready_at = main_text.rfind("deferral.ready()")
    if run_at == -1 or ready_at == -1:
        failures.append("lib/main.dart: runApp or deferral.ready() is missing")
    elif ready_at < run_at:
        failures.append(
            "lib/main.dart: the first frame must be released after runApp is called"
        )
    if "deferral.hold(" not in main_text:
        failures.append("lib/main.dart: the first-frame timeout is missing")
app = ROOT / "lib" / "app.dart"
if app.exists():
    app_text = app.read_text(encoding="utf-8")
    if "themeAnimationDuration: Duration.zero" not in app_text:
        failures.append("lib/app.dart: theme animation is not disabled at startup")
entry_shell = ROOT / "lib" / "features" / "entry" / "presentation" / "entry_shell.dart"
if entry_shell.exists():
    shell_text = entry_shell.read_text(encoding="utf-8")
    for needed in ("EntryStartupMachine", "_safeDecision", "_exitWatchdog", "context.go"):
        if needed not in shell_text:
            failures.append(
                f"entry_shell.dart: missing fail-safe handoff invariant ({needed})"
            )
activity = ROOT / "android/app/src/main/kotlin/com/anilord/app/MainActivity.kt"
if activity.exists():
    activity_text = activity.read_text(encoding="utf-8")
    if "class MainActivity : FlutterActivity()" not in activity_text:
        failures.append("MainActivity must extend FlutterActivity")
    if "override fun attachBaseContext" not in activity_text:
        failures.append("MainActivity.attachBaseContext must wrap the saved night mode")
    for needed in ("postDelayed", "onFlutterUiDisplayed", "removeCallbacks"):
        if needed not in activity_text:
            failures.append(
                f"MainActivity must have a native splash timeout cancelled on first frame ({needed})"
            )
night = ROOT / "android/app/src/main/kotlin/com/anilord/app/NightMode.kt"
if night.exists() and "AppCompatDelegate" in night.read_text(encoding="utf-8"):
    failures.append("NightMode must not rely on AppCompatDelegate for a FlutterActivity")

# The logo bitmap drawables that were kept only for the old launch_background
# must not return.
for density in ("mdpi", "hdpi", "xhdpi", "xxhdpi", "xxxhdpi"):
    stale = (
        ROOT
        / "android"
        / "app"
        / "src"
        / "main"
        / "res"
        / f"drawable-{density}"
        / "splash.png"
    )
    if stale.exists():
        failures.append(f"{stale.relative_to(ROOT)}: old launch logo must stay deleted")

if failures:
    print("Splash-removed guard failed:")
    for f in failures:
        print("  " + f)
    sys.exit(1)
print("Splash-removed guard passed.")
sys.exit(0)
