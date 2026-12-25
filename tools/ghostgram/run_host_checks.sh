#!/usr/bin/env bash
# Portable regression checks; no device SDK, signing credentials or dependency downloads.
set -euo pipefail
cd "$(dirname "$0")/../.."
python3 Ghostgram/Strings/check.py --strict
python3 -m unittest discover -s Ghostgram/Strings/tests -v
python3 -m unittest discover -s build-system/Make/tests -v
PYTHONPATH=build-system/Make python3 -c 'import PostboxImportCheck; raise SystemExit(PostboxImportCheck.run("."))'
if [ -f tools/ghostgram/tests/CombinedMediaWindowTests.swift ]; then
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    swiftc -warnings-as-errors submodules/GalleryUI/Sources/GGCombinedMediaWindow.swift tools/ghostgram/tests/CombinedMediaWindowTests.swift -o "$tmp/gallery-tests"
    "$tmp/gallery-tests"
fi
tmp_footer=$(mktemp -d)
( trap 'rm -rf "$tmp_footer"' EXIT; swiftc -warnings-as-errors submodules/GalleryUI/Sources/GGFooterPlaybackLayout.swift tools/ghostgram/tests/FooterPlaybackLayoutTests.swift -o "$tmp_footer/footer-tests"; "$tmp_footer/footer-tests" )
