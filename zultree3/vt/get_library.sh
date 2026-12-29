#!/usr/bin/env bash
# Gets libghostty-vt, the terminal emulator zultree3/vt is written over, for the system this runs on,
# into zultree3/vt/library/SYSTEM/ (git-ignored). In Git Bash on Windows, any shell on Linux and macOS:
#
#   zultree3/vt/get_library.sh
#
# Run again it does nothing. It fetches only from the project's release server, and on Linux Zig from
# ziglang.org, and unpacks a file only if its SHA-256 is the one written below. Those of the library are
# the release's own SHA256SUMS, whose minisign signature was checked with the project's key when they were
# written here; Zig's are ziglang.org/download/index.json's.
#
#   Windows x86_64   the project's build: the static library
#   macOS            the project's build, for arm64 and x86_64: the static library
#   Linux            built from its source and its dependencies' with Zig 0.17, which is fetched into the
#                    temporary folder and removed after, unless ZIG names one or `zig` on PATH is a 0.17
#
# For another version change VERSION and every sum, then run zultree3/vt/tests: they compare what the
# binding says of C's structs and enums with the library's own description of them.
set -euo pipefail

VERSION=1.1.0
FROM="https://release.files.ghostty.org/libghostty-vt/$VERSION"
SOURCE_SUM=e6bc7f1299b57c74c61fbf8d8a05cc102974d0a848731dae568bb7a362eee570
DEPS_SUM=a4165a3ad16193a0740eb77d1b1379d43cfd90f42d42a89bf74ce21794eb5ac8
MACOS_SUM=b5f38b438b152a9814ecb17b97b8303e61a56533613034f4486af4395def236a
WINDOWS_SUM=60682358c929102311e06f73581359bbf2f14deeb6aa146ceb56d013755a2d7c

ZIG_VERSION=0.17.1
ZIG_X86_64_SUM=3581863e3cbcfd0fce0efc682ce7e9e93da96668a977791d356a26d2a7e9b17a
ZIG_AARCH64_SUM=a1546d5646eb184437918d6635ca6b762a0e889eac09cef720ee7a1ed3fe7795

fail() { echo "get_library.sh: $*" >&2; exit 1; }

machine="$(uname -m)"
case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*) system=windows ;;
  Darwin) system=macos ;;
  Linux) system=linux ;;
  *) fail "no libghostty-vt for $(uname -s): only Windows, macOS and Linux" ;;
esac
if [ "$system" = windows ] && [ "$machine" != x86_64 ]; then fail "only x86_64 on Windows, not $machine"; fi

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
out="$here/library/$system"
if [ -f "$out/libghostty-vt.a" ] && [ "$(cat "$out/VERSION" 2>/dev/null)" = "$VERSION $machine" ]; then
  echo "get_library.sh: libghostty-vt $VERSION is there: $out"
  exit 0
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# fetch URL SHA256: the file's path, once its sum is right.
fetch() {
  local file="$work/${1##*/}" sum
  echo "get_library.sh: fetching $1" >&2
  curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' -o "$file" "$1" || fail "could not fetch $1"
  if command -v sha256sum >/dev/null; then sum="$(sha256sum < "$file")"; else sum="$(shasum -a 256 < "$file")"; fi
  sum="${sum%% *}"
  [ "$sum" = "$2" ] || fail "$1 has the SHA-256 $sum, not $2: nothing was unpacked"
  echo "$file"
}

is_zig_017() { case "$("$1" version 2>/dev/null)" in 0.17.*) return 0 ;; *) return 1 ;; esac; }

got="$work/got"
mkdir "$got"
case "$system" in
  windows)
    name="ghostty-vt-$VERSION-x86_64-windows-gnu"
    zip="$(fetch "$FROM/$name.zip" $WINDOWS_SUM)"
    unzip -q "$zip" "$name/lib/ghostty-vt-static.lib" "$name/LICENSE" -d "$work"
    mv "$work/$name/lib/ghostty-vt-static.lib" "$got/libghostty-vt.a"
    mv "$work/$name/LICENSE" "$got/LICENSE"
    ;;
  macos)
    zip="$(fetch "$FROM/ghostty-vt-$VERSION.xcframework.zip" $MACOS_SUM)"
    unzip -q "$zip" 'ghostty-vt.xcframework/macos-arm64_x86_64/libghostty-vt.a' -d "$work"
    mv "$work/ghostty-vt.xcframework/macos-arm64_x86_64/libghostty-vt.a" "$got/libghostty-vt.a"
    ;;
  linux)
    zig="${ZIG:-zig}"
    if ! is_zig_017 "$zig"; then
      [ -z "${ZIG:-}" ] || fail "ZIG is $ZIG, which isn't a Zig 0.17"
      case "$machine" in
        x86_64) zig_sum=$ZIG_X86_64_SUM ;;
        aarch64) zig_sum=$ZIG_AARCH64_SUM ;;
        *) fail "building it needs Zig 0.17: put it on PATH, or its path in ZIG" ;;
      esac
      zig_name="zig-$machine-linux-$ZIG_VERSION"
      tarball="$(fetch "https://ziglang.org/download/$ZIG_VERSION/$zig_name.tar.xz" $zig_sum)"
      tar -xJf "$tarball" -C "$work"
      zig="$work/$zig_name/zig"
    fi
    source="$(fetch "$FROM/libghostty-vt-$VERSION.tar.gz" $SOURCE_SUM)"
    deps="$(fetch "$FROM/libghostty-vt-$VERSION-deps.tar.gz" $DEPS_SUM)"
    tar -xzf "$source" -C "$work"
    tar -xzf "$deps" -C "$work"
    echo "get_library.sh: building it (a few minutes)" >&2
    # As its PACKAGING-LIBGHOSTTY.md says: no network, an empty cache, and no CPU feature this machine
    # alone may have. Stripped: the debug information is most of the library.
    (
      cd "$work/libghostty-vt-$VERSION"
      ZIG_GLOBAL_CACHE_DIR="$work/zig-cache" "$zig" build --prefix "$work/built" \
        --system "$work/libghostty-vt-$VERSION-deps" -Doptimize=ReleaseFast -Dcpu=baseline -Dstrip=true
    ) || fail "libghostty-vt did not build"
    mv "$work/built/lib/libghostty-vt.a" "$got/libghostty-vt.a"
    mv "$work/libghostty-vt-$VERSION/LICENSE" "$got/LICENSE"
    ;;
esac

echo "$VERSION $machine" > "$got/VERSION"
mkdir -p "$out"
cp "$got"/* "$out/"
echo "get_library.sh: libghostty-vt $VERSION is in $out"
