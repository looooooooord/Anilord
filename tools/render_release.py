#!/usr/bin/env python3
"""Build the public release assets from a finished build.

Writes `update.json` (the manifest the app reads) and the rendered README for
the public releases repository. It never copies source: only the README, the
app icon, the screenshots and the three APKs leave the source repository.
"""

from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
import pathlib
import re
import shutil
import sys
import tempfile

ARCHITECTURES = (
    ("arm64-v8a", "arm"),
    ("armeabi-v7a", "armv7"),
    ("universal", "universal"),
)

SCREENSHOT_SUFFIXES = (".png", ".jpg", ".jpeg", ".webp")


def fail(message: str):
    print(f"error: {message}", file=sys.stderr)
    raise SystemExit(1)


def digest(path: pathlib.Path) -> str:
    sha = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            sha.update(chunk)
    return sha.hexdigest()


def human_size(size: int) -> str:
    megabytes = size / (1024 * 1024)
    return f"{megabytes:.1f} MB"


def bullet_block(title: str, lines: list[str]) -> str:
    if not lines:
        return ""
    return f"**{title}**\n\n" + "\n".join(f"- {line}" for line in lines)


def screenshots_block(directory: pathlib.Path | None) -> str:
    if directory is None or not directory.is_dir():
        return ""
    files = sorted(
        path
        for path in directory.iterdir()
        if path.is_file() and path.suffix.lower() in SCREENSHOT_SUFFIXES
    )
    if not files:
        return ""
    cells = "\n".join(
        f'    <img src="screenshots/{path.name}" width="210" alt="Anilord screenshot" />'
        for path in files
    )
    return (
        "## لقطات من التطبيق · Screenshots\n\n"
        '<p align="center">\n'
        f"{cells}\n"
        "</p>"
    )


def render(template: str, values: dict[str, str]) -> str:
    out = template
    for key, value in values.items():
        out = out.replace("{{" + key + "}}", value)
    leftover = sorted(set(re.findall(r"\{\{([A-Z0-9_]+)\}\}", out)))
    if leftover:
        fail("README placeholders were not filled: " + ", ".join(leftover))
    return out


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--version", required=True)
    parser.add_argument("--version-code", required=True, type=int)
    parser.add_argument("--notes", required=True)
    parser.add_argument("--apk-dir", required=True)
    parser.add_argument("--template", required=True)
    parser.add_argument("--icon", required=True)
    parser.add_argument("--screenshots", default=None)
    parser.add_argument("--owner", default="lo-oord")
    parser.add_argument("--repo", default="Anilord-Releases")
    parser.add_argument("--out", required=True)
    parser.add_argument("--published-at", default=None)
    args = parser.parse_args()

    version = args.version.strip().lstrip("v")
    if not version:
        fail("empty version")
    if args.version_code < 1:
        fail("versionCode must be positive")

    apk_dir = pathlib.Path(args.apk_dir)
    if not apk_dir.is_dir():
        fail(f"no APK directory at {apk_dir}")

    notes_path = pathlib.Path(args.notes)
    if not notes_path.is_file():
        fail(f"no release notes at {notes_path}")
    notes = json.loads(notes_path.read_text(encoding="utf-8"))
    for language in ("ar", "en"):
        if language not in notes:
            fail(f"release notes are missing the '{language}' section")

    base_url = f"https://github.com/{args.owner}/{args.repo}"
    assets: dict[str, dict[str, object]] = {}
    sizes: dict[str, str] = {}
    for key, suffix in ARCHITECTURES:
        name = f"Anilord-{version}-{key}.apk"
        path = apk_dir / name
        if not path.is_file():
            fail(f"missing {name} in {apk_dir}")
        size = path.stat().st_size
        if size <= 0:
            fail(f"{name} is empty")
        assets[key] = {
            "name": name,
            "url": f"{base_url}/releases/download/v{version}/{name}",
            "size": size,
            "sha256": digest(path),
        }
        sizes[suffix] = human_size(size)

    published = args.published_at or dt.datetime.now(dt.timezone.utc).replace(
        microsecond=0
    ).isoformat().replace("+00:00", "Z")

    manifest = {
        "version": version,
        "versionCode": args.version_code,
        "publishedAt": published,
        "notes": {
            "ar": {
                "additions": notes["ar"].get("additions", []),
                "fixes": notes["ar"].get("fixes", []),
            },
            "en": {
                "additions": notes["en"].get("additions", []),
                "fixes": notes["en"].get("fixes", []),
            },
        },
        "apks": assets,
    }

    template = pathlib.Path(args.template).read_text(encoding="utf-8")
    changelog_ar = "\n\n".join(
        block
        for block in (
            bullet_block("الإضافات", notes["ar"].get("additions", [])),
            bullet_block("الإصلاحات", notes["ar"].get("fixes", [])),
        )
        if block
    )
    changelog_en = "\n\n".join(
        block
        for block in (
            bullet_block("What's new", notes["en"].get("additions", [])),
            bullet_block("Fixes", notes["en"].get("fixes", [])),
        )
        if block
    )

    values = {
        "VERSION": version,
        "DATE": published[:10],
        "CHANGELOG_AR": changelog_ar,
        "CHANGELOG_EN": changelog_en,
        "SCREENSHOTS": screenshots_block(
            pathlib.Path(args.screenshots) if args.screenshots else None
        ),
        "SIZE_ARM64": sizes["arm"],
        "SIZE_ARMV7": sizes["armv7"],
        "SIZE_UNIVERSAL": sizes["universal"],
        "FILE_ARM64": assets["arm64-v8a"]["name"],
        "FILE_ARMV7": assets["armeabi-v7a"]["name"],
        "FILE_UNIVERSAL": assets["universal"]["name"],
        "URL_ARM64": assets["arm64-v8a"]["url"],
        "URL_ARMV7": assets["armeabi-v7a"]["url"],
        "URL_UNIVERSAL": assets["universal"]["url"],
    }
    readme = render(template, values)

    out = pathlib.Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    (out / "update.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    (out / "README.md").write_text(readme, encoding="utf-8")
    (out / "release-body.md").write_text(
        f"## أنيلورد {version}\n\n{changelog_ar}\n\n---\n\n"
        f"## Anilord {version}\n\n{changelog_en}\n\n"
        "### التحميل · Download\n\n"
        + "\n".join(
            f"- `{assets[key]['name']}` — {human_size(int(assets[key]['size']))}"
            for key, _ in ARCHITECTURES
        )
        + "\n",
        encoding="utf-8",
    )

    icon = pathlib.Path(args.icon)
    if not icon.is_file():
        fail(f"no icon at {icon}")
    shutil.copyfile(icon, out / "icon.png")

    shots = out / "screenshots"
    if shots.exists():
        shutil.rmtree(shots)
    shots.mkdir()
    if args.screenshots:
        source = pathlib.Path(args.screenshots)
        if source.is_dir():
            for path in sorted(source.iterdir()):
                if path.is_file() and path.suffix.lower() in SCREENSHOT_SUFFIXES:
                    shutil.copyfile(path, shots / path.name)
    if not any(shots.iterdir()):
        shots.rmdir()

    print(f"Wrote {out / 'update.json'} and {out / 'README.md'}")
    for key, asset in assets.items():
        print(f"  {key}: {asset['size']} bytes {asset['sha256']}")


if __name__ == "__main__":
    main()
