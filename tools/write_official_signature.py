#!/usr/bin/env python3
"""Write the official signing digest into the app before a release build.

The app checks the certificate of the installed package against this value.
Only the SHA-256 of the fingerprint is stored, so the key fingerprint itself
never appears in the source or the binary.
"""

from __future__ import annotations

import argparse
import hashlib
import re
import sys
from pathlib import Path

TARGET = Path("lib/core/signing/official_signature.g.dart")

TEMPLATE = """/// The official signing certificate, written by the release build from the
/// keystore. The value is the SHA-256 of the certificate fingerprint, never
/// the fingerprint itself, so the key cannot be read out of the binary.
///
/// Do not edit by hand: tools/write_official_signature.py writes this file.
const List<int> kOfficialSignatureDigest = <int>[
{digest}
];
"""


def normalize(value: str) -> str:
    return re.sub(r"[^0-9a-f]", "", value.lower())


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--sha256",
        required=True,
        help="SHA-256 fingerprint of the release certificate, with or without colons",
    )
    parser.add_argument("--target", default=str(TARGET))
    args = parser.parse_args()

    fingerprint = normalize(args.sha256)
    if len(fingerprint) != 64:
        print(
            f"::error::A SHA-256 fingerprint has 64 hex characters, got {len(fingerprint)}.",
            file=sys.stderr,
        )
        return 1

    digest = hashlib.sha256(fingerprint.encode("ascii")).digest()
    body = "\n".join(
        "  " + ", ".join(f"0x{byte:02x}" for byte in digest[index : index + 8]) + ","
        for index in range(0, len(digest), 8)
    )
    target = Path(args.target)
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(TEMPLATE.format(digest=body), encoding="utf-8")
    print(f"Wrote the official signing digest to {target}.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
