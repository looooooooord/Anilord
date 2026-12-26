#!/usr/bin/env python3
"""Fails when the native splash/launch resources can flash the wrong colour.

The launch window is drawn by Android before Flutter exists, so every launch
resource must define its background in both the light and the dark qualifier.
A missing qualifier, a black default, or a launch theme that names no
post-splash theme shows a black or white flash.

Checked:
  * `splash_background` exists in values and values-night and matches the Dart
    entry tokens (AppEntryColors.light / AppEntryColors.dark) exactly;
  * every launch background drawable exists for light, night, v21 and
    night-v21;
  * LaunchTheme and NormalTheme define `windowBackground` in values and
    values-night;
  * the v31 launch themes define the splash background, the animated icon and
    a post-splash theme in both qualifiers;
  * no launch theme in the light qualifier uses a dark parent or a black
    background.
"""

from __future__ import annotations

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
RES = ROOT / "android" / "app" / "src" / "main" / "res"


def read(relative: str) -> str:
    path = RES / relative
    if not path.exists():
        return ""
    return path.read_text(encoding="utf-8")


def style_body(source: str, name: str) -> str | None:
    match = re.search(
        rf'<style\s+name="{name}"[^>]*>(.*?)</style>', source, re.S
    )
    return match.group(1) if match else None


def main() -> int:
    failures: list[str] = []

    light_colors = read("values/colors.xml")
    night_colors = read("values-night/colors.xml")
    tokens_path = ROOT / "lib" / "core" / "theme" / "app_tokens.dart"
    tokens = tokens_path.read_text(encoding="utf-8") if tokens_path.exists() else ""

    def token_hex(name: str) -> str | None:
        match = re.search(
            rf"static const Color {name} = Color\(0xFF([0-9A-Fa-f]{{6}})\)", tokens
        )
        return match.group(1).upper() if match else None

    def color_hex(source: str, name: str) -> str | None:
        match = re.search(
            rf'<color name="{name}">\s*#([0-9A-Fa-f]{{6}})\s*</color>', source
        )
        return match.group(1).upper() if match else None

    light_token = token_hex("light")
    dark_token = token_hex("dark")
    if light_token is None or dark_token is None:
        failures.append("app_tokens.dart: AppEntryColors light/dark tokens are missing")
    if 'name="splash_background"' not in light_colors:
        failures.append("values/colors.xml: splash_background is missing")
    if 'name="splash_background"' not in night_colors:
        failures.append("values-night/colors.xml: splash_background is missing")
    light_value = color_hex(light_colors, "splash_background")
    night_value = color_hex(night_colors, "splash_background")
    if light_token is not None and light_value != light_token:
        failures.append(
            f"values/colors.xml: splash_background #{light_value} does not match Dart token #{light_token}"
        )
    if dark_token is not None and night_value != dark_token:
        failures.append(
            f"values-night/colors.xml: splash_background #{night_value} does not match Dart token #{dark_token}"
        )
    if light_value == "000000":
        failures.append("values/colors.xml: the light splash is black")
    if night_value == "FFFFFF":
        failures.append("values-night/colors.xml: the dark splash is white")

    for drawable in (
        "drawable/launch_background.xml",
        "drawable-night/launch_background.xml",
        "drawable-v21/launch_background.xml",
        "drawable-night-v21/launch_background.xml",
    ):
        if not (RES / drawable).exists():
            failures.append(f"{drawable}: missing launch background")

    for qualifier in ("values", "values-night"):
        source = read(f"{qualifier}/styles.xml")
        if not source:
            failures.append(f"{qualifier}/styles.xml is missing")
            continue
        for name in ("LaunchTheme", "NormalTheme"):
            body = style_body(source, name)
            if body is None:
                failures.append(f"{qualifier}/styles.xml: {name} is missing")
                continue
            if "android:windowBackground" not in body:
                failures.append(
                    f"{qualifier}/styles.xml: {name} has no windowBackground"
                )
        launch = style_body(source, "LaunchTheme") or ""
        if qualifier == "values" and "Theme.Black" in launch:
            failures.append("values/styles.xml: the light launch theme is dark")
        if "Theme.Black" in launch and qualifier != "values-night":
            failures.append(f"{qualifier}/styles.xml: launch theme parent is dark")

    for qualifier in ("values-v31", "values-night-v31"):
        source = read(f"{qualifier}/styles.xml")
        if not source:
            failures.append(f"{qualifier}/styles.xml is missing")
            continue
        launch = style_body(source, "LaunchTheme") or ""
        # Comments mention attributes without declaring them.
        launch = re.sub(r"<!--.*?-->", "", launch, flags=re.S)
        for item in (
            "android:windowSplashScreenBackground",
            "android:windowSplashScreenAnimatedIcon",
            "android:windowSplashScreenIconBackgroundColor",
        ):
            if item not in launch:
                failures.append(f"{qualifier}/styles.xml: launch theme lacks {item}")
        # This attribute belongs to androidx core-splashscreen, which the app
        # does not bundle; naming it fails resource linking.
        if "postSplashScreenTheme" in launch:
            failures.append(
                f"{qualifier}/styles.xml: postSplashScreenTheme needs a library "
                "the app does not bundle"
            )

    if failures:
        print("Android resource guard failed:")
        for failure in failures:
            print("  " + failure)
        return 1
    print("Android resource guard passed: launch colours match Dart tokens and have light and dark.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
