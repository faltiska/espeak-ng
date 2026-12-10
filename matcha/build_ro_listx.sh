#!/usr/bin/env bash
# Regenerate dictsource/extra/ro_listx from RoLEX and rebuild the eSpeak data.
#
# Run this after editing ro_rules or ro_list (so ro_listx only keeps words the rules still
# get wrong), after updating to a newer upstream eSpeak, or after bumping the RoLEX commit.
# For a one-word fix just edit dictsource/ro_extra and rebuild the data; no RoLEX needed.
#
# Needs: this repo built (see BUILD_AND_USE_CUSTOMIZATIONS.md), Python with phonemizer, curl.
# RoLEX is downloaded once to .cache/rolex (gitignored) and checked against a pinned hash.
#
# Environment:
#   BUILD_DIR  CMake build dir of this repo (default: build-matcha)
#   PYTHON     Python with phonemizer installed (default: python3, or the active venv)
#
# Usage: matcha/build_ro_listx.sh

set -euo pipefail

ROLEX_COMMIT="bcdce3ce7b06a525a82040cf91afa6e9674af769"
ROLEX_SHA256="c07b13f0bd08b44242f7d6cc7d4f44abd7175b54cd1c2c2dc82c7b79a099372d"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(dirname "$SCRIPT_DIR")"
BUILD_DIR="${BUILD_DIR:-$REPO_DIR/build-matcha}"
CACHE_DIR="$REPO_DIR/.cache/rolex"
ROLEX_FILE="$CACHE_DIR/rolex.v1.$ROLEX_COMMIT.txt"

if [[ -n "${VIRTUAL_ENV:-}" ]]; then
    PYTHON="${PYTHON:-python}"
else
    PYTHON="${PYTHON:-python3}"
fi
"$PYTHON" -c "import phonemizer" 2>/dev/null \
    || { echo "phonemizer not found for $PYTHON; set PYTHON to a Python that has it" >&2; exit 1; }

if [[ ! -f "$ROLEX_FILE" ]]; then
    mkdir -p "$CACHE_DIR"
    echo "Downloading RoLEX $ROLEX_COMMIT ..."
    curl -sSLf -o "$ROLEX_FILE.part" \
        "https://raw.githubusercontent.com/adrianastan/rolex/$ROLEX_COMMIT/rolex.v1.txt"
    mv "$ROLEX_FILE.part" "$ROLEX_FILE"
fi
echo "$ROLEX_SHA256  $ROLEX_FILE" | sha256sum --check --quiet

# The generator compiles the Romanian dictionary with the eSpeak of this build, so make sure
# the binary, library and the other dictionaries are up to date first.
cmake --build "$BUILD_DIR" -j"$(nproc)"
cmake --build "$BUILD_DIR" --target data -j"$(nproc)"

"$PYTHON" "$SCRIPT_DIR/build_ro_listx.py" --rolex "$ROLEX_FILE" --rolex-commit "$ROLEX_COMMIT" \
    --build-dir "$BUILD_DIR"

# Rebuild ro_dict with the new ro_listx.
cmake --build "$BUILD_DIR" --target data -j"$(nproc)"
