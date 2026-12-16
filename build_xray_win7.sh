#!/usr/bin/env bash
set -euo pipefail

SRC=/home/bob/Xray-core
OUT=/home/bob/xray-win7-build
GOZIP=/home/bob/go-for-win7-linux-amd64.zip
GOROOT_WIN7=/home/bob/go-win7

mkdir -p "$OUT"
cd "$SRC"

# Always download the current patched Go SDK.
echo "Downloading patched Go SDK..."
curl -fL --retry 3 \
  -o "${GOZIP}.tmp" \
  https://github.com/XTLS/go-win7/releases/latest/download/go-for-win7-linux-amd64.zip

mv -f "${GOZIP}.tmp" "$GOZIP"

# Extract the patched SDK.
rm -rf "$GOROOT_WIN7"
mkdir -p "$GOROOT_WIN7"
unzip -q "$GOZIP" -d "$GOROOT_WIN7"

export GOROOT="$GOROOT_WIN7"
export PATH="$GOROOT/bin:$PATH"
export GOTOOLCHAIN=local
export CGO_ENABLED=0
export GOOS=windows

# Explicitly invoke the patched Go binary.
GO="$GOROOT_WIN7/bin/go"

if [[ ! -x "$GO" ]]; then
    echo "ERROR: Patched Go executable not found: $GO" >&2
    exit 1
fi

echo
echo "Using Go:"
"$GO" version
"$GO" env GOROOT GOTOOLCHAIN GOOS GOARCH CGO_ENABLED

# Ensure Go hasn't switched to another toolchain.
ACTUAL_GOROOT="$("$GO" env GOROOT)"

if [[ "$ACTUAL_GOROOT" != "$GOROOT_WIN7" ]]; then
    echo "ERROR: Unexpected GOROOT: $ACTUAL_GOROOT" >&2
    exit 1
fi

echo
echo "Xray Go version requirements:"
grep -E '^(go|toolchain) ' go.mod || true

COMMID="$(git describe --always --dirty 2>/dev/null || echo custom)"

# Download dependencies using the patched compiler.
"$GO" mod download

build_xray() {
    local arch="$1"
    local bits="$2"
    local output="$OUT/xray-win7-${bits}.exe"

    echo
    echo "Building Win7 ${bits}-bit..."

    GOARCH="$arch" "$GO" build \
        -o "$output" \
        -trimpath \
        -buildvcs=false \
        -gcflags="all=-l=4" \
        -ldflags="-X github.com/xtls/xray-core/core.build=${COMMID} -s -w -buildid=" \
        -v ./main

    local info
    info="$(file -b "$output")"
    echo "$output: $info"

    if [[ "$info" != PE32* ]]; then
        echo "ERROR: Output is not a PE executable!" >&2
        exit 1
    fi

    if [[ "$info" == *"Windows 10."* ]]; then
        echo "ERROR: Executable still targets Windows 10!" >&2
        exit 1
    fi
}

build_xray 386 32
build_xray amd64 64

echo
echo "Outputs:"
file "$OUT"/xray-win7-*.exe

echo
echo "Installing 32-bit build..."
cp -vf "$OUT/xray-win7-32.exe" /home/bob/build/xray.exe

echo
echo "Build complete."
