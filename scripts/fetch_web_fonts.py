#!/usr/bin/env python3
"""Copies the fonts Flutter web would load from Google into our own build.

Run after `flutter build web`. The font list is read from the installed
Flutter SDK, so it always matches the engine version of the build. Only the
build machine contacts Google; visitors load the files from our host.

Usage: fetch_web_fonts.py <flutter-sdk-dir> [build/web]
"""
import concurrent.futures
import pathlib
import re
import sys
import time
import urllib.request

SOURCE = "https://fonts.gstatic.com/s/"


def font_paths(sdk: pathlib.Path) -> list[str]:
    engine = sdk / "bin/cache/flutter_web_sdk/lib/_engine/engine"
    paths = set()
    for file in engine.rglob("*.dart"):
        paths.update(re.findall(r"\b[a-z0-9]+/v\d+/[\w.-]+\.(?:woff2|ttf|otf)", file.read_text(encoding="utf-8")))
    if not any(p.startswith("roboto/") for p in paths) or len(paths) < 100:
        sys.exit("Font list not found - did the Flutter SDK layout change?")
    return sorted(paths)


def download(path: str, target: pathlib.Path) -> int:
    file = target / path
    if not file.exists():
        for attempt in range(4):
            try:
                with urllib.request.urlopen(SOURCE + path, timeout=30) as response:
                    data = response.read()
                break
            except OSError:
                if attempt == 3:
                    raise
                time.sleep(2**attempt)
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_bytes(data)
    return file.stat().st_size


def main() -> None:
    sdk = pathlib.Path(sys.argv[1])
    target = pathlib.Path(sys.argv[2] if len(sys.argv) > 2 else "build/web") / "fallback-fonts"
    paths = font_paths(sdk)
    with concurrent.futures.ThreadPoolExecutor(16) as pool:
        total = sum(pool.map(lambda p: download(p, target), paths))
    print(f"{len(paths)} fonts, {total / 1e6:.1f} MB in {target}")


if __name__ == "__main__":
    main()
