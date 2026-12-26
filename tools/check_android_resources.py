#!/usr/bin/env python3
"""Fails when the native splash/window resources can keep a logo or wrong colour.

Rules checked here:

* `splash_background` and `page_background` exist in values and values-night
  and match the Dart entry tokens (AppEntryColors.light / .dark) exactly;
* every window background is a plain solid colour, never a drawable with a
  logo, for LaunchTheme and NormalTheme in values, values-night, values-v31
  and values-night-v31;
* the launch background XML exists in the four qualifiers and holds no bitmap;
* the Android 12+ launch themes define the splash background, the animated
  icon and a transparent icon background in both qualifiers;
* the splash icon exists for light and night at every density;
* no core-splashscreen keep-on-screen condition or exit listener is present;
  if installSplashScreen() is ever added it must run before super.onCreate and
  a post-splash theme must be declared;
* MainActivity has a native timeout that releases the launch theme without
  Dart, cancelled by Flutter's first frame.
"""

from __future__ import annotations

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
RES = ROOT / "android" / "app" / "src" / "main" / "res"
KOTLIN = ROOT / "android" / "app" / "src" / "main" / "kotlin"
GRADLE = ROOT / "android" / "app" / "build.gradle.kts"


def read(relative: str) -> str:
    path = RES / relative
    if not path.exists():
        return ""
    return path.read_text(encoding="utf-8")


def style_body(source: str, name: str) -> str | None:
    match = re.search(
        rf'<style\s+name="{name}"[^>]*>(.*?)</style>', source, re.S
    )
    if not match:
        return None
    return re.sub(r"<!--.*?-->", "", match.group(1), flags=re.S)


def item_value(body: str, tag: str) -> str | None:
    match = re.search(rf'<item\s+name="{tag}">\s*([^<]+?)\s*</item>', body)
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
    if light_token is not None and light_token != "F6F6F7":
        failures.append(f"app_tokens.dart: light entry token changed to #{light_token}")
    if dark_token is not None and dark_token != "121011":
        failures.append(f"app_tokens.dart: dark entry token changed to #{dark_token}")

    for name in ("splash_background", "page_background"):
        if f'name="{name}"' not in light_colors:
            failures.append(f"values/colors.xml: {name} is missing")
        if f'name="{name}"' not in night_colors:
            failures.append(f"values-night/colors.xml: {name} is missing")

    light_value = color_hex(light_colors, "splash_background")
    night_value = color_hex(night_colors, "splash_background")
    light_page = color_hex(light_colors, "page_background")
    night_page = color_hex(night_colors, "page_background")
    if light_token is not None and light_value != light_token:
        failures.append(
            f"values/colors.xml: splash_background #{light_value} does not match Dart token #{light_token}"
        )
    if dark_token is not None and night_value != dark_token:
        failures.append(
            f"values-night/colors.xml: splash_background #{night_value} does not match Dart token #{dark_token}"
        )
    if light_token is not None and light_page != light_token:
        failures.append(
            f"values/colors.xml: page_background #{light_page} does not match Dart token #{light_token}"
        )
    if dark_token is not None and night_page != dark_token:
        failures.append(
            f"values-night/colors.xml: page_background #{night_page} does not match Dart token #{dark_token}"
        )
    if light_value == "000000" or light_page == "000000":
        failures.append("values/colors.xml: the light background is black")
    if night_value == "FFFFFF" or night_page == "FFFFFF":
        failures.append("values-night/colors.xml: the dark background is white")

    def resolve_background(value: str | None, night: bool) -> str | None:
        if value is None:
            return None
        color = re.fullmatch(r"@color/([A-Za-z0-9_]+)", value)
        if color:
            source = night_colors if night else light_colors
            return color_hex(source, color.group(1))
        direct = re.fullmatch(r"#([0-9A-Fa-f]{6})", value)
        if direct:
            return direct.group(1).upper()
        return None

    for qualifier in (
        "drawable/launch_background.xml",
        "drawable-night/launch_background.xml",
        "drawable-v21/launch_background.xml",
        "drawable-night-v21/launch_background.xml",
    ):
        path = RES / qualifier
        if not path.exists():
            failures.append(f"{qualifier}: missing launch background")
            continue
        source = path.read_text(encoding="utf-8")
        if "<bitmap" in source or "@drawable" in source:
            failures.append(
                f"{qualifier}: launch background must be a solid colour, not a bitmap/logo"
            )
        if "@color/splash_background" not in source:
            failures.append(f"{qualifier}: launch background must use @color/splash_background")

    for density in ("mdpi", "hdpi", "xhdpi", "xxhdpi", "xxxhdpi"):
        for folder in (f"drawable-{density}", f"drawable-night-{density}"):
            icon = RES / folder / "android12splash.png"
            if not icon.exists():
                failures.append(f"{folder}/android12splash.png: missing splash icon")

    for qualifier, night, expected_page in (
        ("values", False, light_token),
        ("values-night", True, dark_token),
        ("values-v31", False, light_token),
        ("values-night-v31", True, dark_token),
    ):
        source = read(f"{qualifier}/styles.xml")
        if not source:
            failures.append(f"{qualifier}/styles.xml is missing")
            continue
        for name in ("LaunchTheme", "NormalTheme"):
            body = style_body(source, name)
            if body is None:
                failures.append(f"{qualifier}/styles.xml: {name} is missing")
                continue
            background = item_value(body, "android:windowBackground")
            if background is None:
                failures.append(f"{qualifier}/styles.xml: {name} has no windowBackground")
                continue
            if "@drawable" in background or "@mipmap" in background or "launch_background" in background:
                failures.append(
                    f"{qualifier}/styles.xml: {name} windowBackground uses a drawable ({background})"
                )
                continue
            resolved = resolve_background(background, night)
            if resolved is None:
                failures.append(
                    f"{qualifier}/styles.xml: {name} windowBackground is not a solid colour ({background})"
                )
                continue
            if name == "NormalTheme" and expected_page is not None and resolved != expected_page:
                failures.append(
                    f"{qualifier}/styles.xml: NormalTheme windowBackground #{resolved} does not match page token #{expected_page}"
                )
            if name == "LaunchTheme" and resolved not in (light_token, dark_token):
                expected = dark_token if night else light_token
                if resolved != expected:
                    failures.append(
                        f"{qualifier}/styles.xml: LaunchTheme windowBackground #{resolved} does not match #{expected}"
                    )
        launch = style_body(source, "LaunchTheme") or ""
        normal = style_body(source, "NormalTheme") or ""
        launch_tag = re.search(r'<style\s+name="LaunchTheme"[^>]*>', source)
        launch_parent = launch_tag.group(0) if launch_tag else ""
        if qualifier == "values" and "Theme.Black" in launch_parent:
            failures.append("values/styles.xml: the light launch theme is dark")
        if qualifier == "values-night" and "Theme.Black" not in launch_parent:
            failures.append("values-night/styles.xml: the dark launch theme is not dark")
        if qualifier in ("values-v31", "values-night-v31"):
            for item in (
                "android:windowSplashScreenBackground",
                "android:windowSplashScreenAnimatedIcon",
                "android:windowSplashScreenIconBackgroundColor",
            ):
                if item not in launch:
                    failures.append(f"{qualifier}/styles.xml: launch theme lacks {item}")
            if "postSplashScreenTheme" in launch or "postSplashScreenTheme" in normal:
                failures.append(
                    f"{qualifier}/styles.xml: postSplashScreenTheme needs a library the app does not bundle"
                )
            if "@android:color/transparent" not in launch:
                failures.append(
                    f"{qualifier}/styles.xml: splash icon background must be transparent"
                )

    # The splash library is not bundled; if that ever changes, enforce its
    # safety rules. Any custom exit animation must always call remove().
    gradle = GRADLE.read_text(encoding="utf-8") if GRADLE.exists() else ""
    kotlin_sources = ""
    for path in sorted(KOTLIN.rglob("*.kt")):
        kotlin_sources += f"\n// {path.name}\n" + path.read_text(encoding="utf-8")
    uses_compat = "core-splashscreen" in gradle or "installSplashScreen" in kotlin_sources
    if "setKeepOnScreenCondition" in kotlin_sources:
        failures.append("a keep-on-screen splash condition was added; remove it")
    if "setOnExitAnimationListener" in kotlin_sources and "remove()" not in kotlin_sources:
        failures.append("a custom splash exit listener must call remove()")
    if "installSplashScreen" in kotlin_sources:
        activity_path = KOTLIN / "com" / "anilord" / "app" / "MainActivity.kt"
        activity = activity_path.read_text(encoding="utf-8") if activity_path.exists() else ""
        install_at = activity.find("installSplashScreen")
        super_at = activity.find("super.onCreate")
        if super_at != -1 and install_at > super_at:
            failures.append("installSplashScreen() must run before super.onCreate")
        for qualifier in ("values-v31", "values-night-v31"):
            source = read(f"{qualifier}/styles.xml")
            launch = style_body(source, "LaunchTheme") or ""
            if "postSplashScreenTheme" not in launch:
                failures.append(
                    f"{qualifier}/styles.xml: core-splashscreen needs postSplashScreenTheme"
                )
    elif uses_compat:
        pass

    activity_path = KOTLIN / "com" / "anilord" / "app" / "MainActivity.kt"
    activity = activity_path.read_text(encoding="utf-8") if activity_path.exists() else ""
    if not activity:
        failures.append("MainActivity.kt is missing")
    else:
        for needed in ("postDelayed", "onFlutterUiDisplayed", "removeCallbacks"):
            if needed not in activity:
                failures.append(
                    f"MainActivity.kt: native splash timeout is missing ({needed})"
                )
        if "setKeepOnScreenCondition" in activity:
            failures.append("MainActivity.kt: keep-on-screen condition must not be used")

    if failures:
        print("Android resource guard failed:")
        for failure in failures:
            print("  " + failure)
        return 1
    print(
        "Android resource guard passed: window backgrounds are solid and match Dart tokens; "
        "the logo is only in the splash icon and Flutter; native timeout present."
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
