#!/bin/bash
# Fetches and builds tinyasr (Apache 2.0) into vendor/, for hearing "Hey Unstuck". Needs Rust (brew install rust).
# Without it the app still builds, and hears the phrase with macOS alone.
set -euo pipefail
cd "$(dirname "$0")/.."

COMMIT=caecfc0
MODELS=https://huggingface.co/TelegramMessenger/TinyASR/resolve/main/models
OUT="$PWD/vendor/tinyasr"
SRC="$PWD/vendor/tinyasr-src"

[ -d "$SRC" ] || git clone -q --filter=blob:none --sparse https://github.com/dkaraush/tinyasr "$SRC"
git -C "$SRC" sparse-checkout set src include
git -C "$SRC" checkout -q "$COMMIT"
(cd "$SRC" && MACOSX_DEPLOYMENT_TARGET=15.0 cargo build --release --features c-api)

mkdir -p "$OUT/include" "$OUT/models"
cp "$SRC/target/release/libtinyasr.a" "$OUT/"
cp "$SRC/include/tinyasr.h" "$OUT/include/"
cp "$SRC/LICENSE" "$OUT/models/LICENSE"
printf 'module CTinyASR {\n  header "tinyasr.h"\n  export *\n}\n' > "$OUT/include/module.modulemap"
for f in en-ru-uk.tzf ta-te-kn-ml.tzf silero_vad.onnx; do
  [ -f "$OUT/models/$f" ] || { curl -fsSL -o "$OUT/models/$f.gz" "$MODELS/$f.gz" && gunzip -f "$OUT/models/$f.gz"; }
done
echo "tinyasr is ready. Run scripts/build.sh."
