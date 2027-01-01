#!/bin/bash
# Turns a Swiss German Whisper model from Hugging Face into files the app can load.
# Works in the build folder, and puts the q8_0 file where the app finds it.
#
#   scripts/convert-model.sh turbo     gcoli's model, 1.6 GB download, fast (default)
#   scripts/convert-model.sh gschribe  Gschribe's model, about 3 GB download, slower
set -euo pipefail
cd "$(dirname "$0")/.."

NAME="${1:-turbo}"
case "$NAME" in
    turbo) MODEL=gcoli/whisper-large-v3-turbo-swiss-german-mit ;;
    gschribe) MODEL=WenjaDebug/whisper-large-v3-schweizerdeutsch ;;
    *) echo "Unknown model: $NAME. Use turbo or gschribe." >&2; exit 1 ;;
esac
SOURCE=build/whisper.cpp
DOWNLOAD="build/model-$NAME"
WORK="build/work-$NAME"
VENV=build/convert-venv
PYTHON="${PYTHON:-python3}"

[ -x "$SOURCE/build/bin/whisper-quantize" ] || scripts/build-whisper.sh
[ -d build/openai-whisper ] || git clone -q --depth 1 https://github.com/openai/whisper build/openai-whisper
if [ ! -x "$VENV/bin/hf" ]; then
    "$PYTHON" -m venv "$VENV"
    "$VENV/bin/pip" install -q -r scripts/requirements-convert.txt
fi

if [ "${SKIP_DOWNLOAD:-}" != 1 ]; then
    "$VENV/bin/hf" download "$MODEL" --exclude 'ct2/*' --local-dir "$DOWNLOAD"
fi
"$VENV/bin/python" scripts/prepare_tokenizer.py "$DOWNLOAD"

mkdir -p build/converted "$WORK"
"$VENV/bin/python" "$SOURCE/models/convert-h5-to-ggml.py" "$DOWNLOAD" build/openai-whisper "$WORK" > "$WORK/log.txt"
for type in q5_0 q8_0; do
    "$SOURCE/build/bin/whisper-quantize" "$WORK/ggml-model.bin" "build/converted/swiss-german-$NAME-$type.bin" "$type" >> "$WORK/log.txt"
done
ls -lh build/converted

if [ "$(uname)" = Darwin ]; then
    FILE="swiss-german-$NAME-q8_0.bin"
    MODELS="$HOME/Library/Application Support/Mundart Diktat/models"
    mkdir -p "$MODELS"
    # -c shares the disk space with the original. The app must never see half a file.
    cp -c "build/converted/$FILE" "$MODELS/../$FILE.copy"
    mv "$MODELS/../$FILE.copy" "$MODELS/$FILE"
    echo "Ready in the app: open the menu and pick it under Speech model."
fi
