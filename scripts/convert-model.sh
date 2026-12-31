#!/bin/bash
# Turns the Swiss German model from Hugging Face into a file the app can load.
# Downloads about 1.6 GB. Everything stays in the build folder, except the finished model.
set -euo pipefail
cd "$(dirname "$0")/.."

MODEL=gcoli/whisper-large-v3-turbo-swiss-german-mit
SOURCE=build/whisper.cpp
DOWNLOAD=build/model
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

mkdir -p build/converted
"$VENV/bin/python" "$SOURCE/models/convert-h5-to-ggml.py" "$DOWNLOAD" build/openai-whisper build/converted > build/converted/log.txt
for type in q5_0 q8_0; do
    "$SOURCE/build/bin/whisper-quantize" build/converted/ggml-model.bin "build/converted/swiss-german-turbo-$type.bin" "$type" >> build/converted/log.txt
done
ls -lh build/converted
echo "Pick one of the .bin files in the app, or copy it to:"
echo "  ~/Library/Application Support/Mundart Diktat/models/"
