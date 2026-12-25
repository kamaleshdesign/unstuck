#!/bin/sh
# Starts the computer helper: Open Ultron's tools, thinking with Sarvam-105B. macOS and Linux.
set -e
cd "$(dirname "$0")/.."
DIR="${ULTRON_DIR:-$HOME/.unstuck/OpenUltron}"
PIN=9201dbdd844cdb5ae33fd744598eac9e1eb5fc00
command -v uv >/dev/null || { echo "Install uv first: https://docs.astral.sh/uv/getting-started/installation/"; exit 1; }
if [ ! -d "$DIR" ]; then
  echo "Downloading Open Ultron into $DIR (first time only)"
  git clone --quiet https://github.com/codeWithNitish01/OpenUltron.git "$DIR"
  git -C "$DIR" checkout --quiet "$PIN"
fi
exec uv run --quiet --project "$DIR" --extra server --python 3.11 python computer/helper.py
