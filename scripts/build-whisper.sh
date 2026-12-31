#!/bin/bash
# Builds whisper.cpp as static libraries into Vendor/whisper. Needs git, a C++ compiler and cmake.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=v1.9.6
COMMIT=96ec4d9823e9d0211944172da35f9f29134af990
SOURCE=build/whisper.cpp
OUT=Vendor/whisper

# No cmake? Put one into the build folder instead of installing it on the whole system.
CMAKE=cmake
if ! command -v cmake >/dev/null; then
    [ -x build/cmake-venv/bin/cmake ] || { python3 -m venv build/cmake-venv && build/cmake-venv/bin/pip install -q cmake; }
    CMAKE="$PWD/build/cmake-venv/bin/cmake"
fi

if [ ! -d "$SOURCE" ]; then
    git -c advice.detachedHead=false clone -q --depth 1 -b "$VERSION" https://github.com/ggml-org/whisper.cpp "$SOURCE"
fi
if [ "$(git -C "$SOURCE" rev-parse HEAD)" != "$COMMIT" ]; then
    echo "whisper.cpp is not at the expected commit $COMMIT" >&2
    exit 1
fi

"$CMAKE" -S "$SOURCE" -B "$SOURCE/build" \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0 \
    -DBUILD_SHARED_LIBS=OFF -DGGML_OPENMP=OFF -DGGML_NATIVE=OFF -DGGML_METAL_EMBED_LIBRARY=ON \
    -DWHISPER_BUILD_TESTS=OFF -DWHISPER_BUILD_SERVER=OFF -DWHISPER_BUILD_EXAMPLES=ON
"$CMAKE" --build "$SOURCE/build" -j 4 --target whisper whisper-quantize

mkdir -p "$OUT/lib" "$OUT/include"
find "$SOURCE/build/src" "$SOURCE/build/ggml" -name 'lib*.a' -exec cp {} "$OUT/lib/" \;
cp "$SOURCE/include/whisper.h" "$SOURCE"/ggml/include/ggml*.h "$OUT/include/"
echo "whisper.cpp $VERSION is ready in $OUT"
