#!/usr/bin/env bash
# Gets the C libraries that ui/ draws and opens windows with, as static libraries, for the system this
# runs on, into ui/native/library/SYSTEM/ (git-ignored). A program that links them (ui_native_build::
# link_static, build/libraries.ctx) needs none of them installed, nor beside it. In Git Bash on
# Windows, any shell on Linux and macOS:
#
#   ui/native/get_libraries.sh
#
# Run again it does nothing. It fetches only from each project's own release page, and unpacks a file
# only if its SHA-256 is the one written below. How each sum was checked when it was written here:
#
#   SDL        GitHub's own digests of the files of the release
#   FreeType   MSYS2's package of the same version, which checked its signature with the project's key
#   HarfBuzz   GitHub gives no digest of this release: its src/ is the same, file by file, as that of
#              the tag's archive, whose SHA-256 is the one of Homebrew's formula
#
# What it makes:
#
#   FreeType, HarfBuzz   built from their sources with the C and C++ compilers (cc and c++, or CC and
#              CXX; on Windows MSYS2's), with only what ui/fonts uses: outline fonts (TrueType and
#              OpenType, collections and variable fonts too), their hinting, grey and distance-field
#              rendering. ui/fonts loads no bitmap glyph (LOAD_NO_BITMAP) and no colour one, so there
#              is no PNG, SVG or bzip2 in it; a compressed web font (WOFF) can't be shaped either, so no
#              zlib or Brotli. FreeType's automatic hinter does without HarfBuzz, and HarfBuzz without
#              Graphite, GLib and ICU: it has the tables of Unicode itself.
#   SDL2       Windows: the project's own build for MinGW. macOS: built from its source. Linux: not
#              here: SDL is built for X11, Wayland, PipeWire, PulseAudio and the rest only where the
#              headers of each are installed, so a program there uses the system's libSDL2-2.0.so.0.
#
# The versions are those MSYS2 has, so that text is the same with either. For another version change it
# and its sum, and LICENSES in the programs that ship them; for another way of building, RECIPE.
set -euo pipefail

RECIPE=1
SDL_VERSION=2.32.8
SDL_WINDOWS_SUM=f590b3707689562483ded05bf15eaf0f5d33eb97f49d0fd3b894225fe17cc52b
SDL_SOURCE_SUM=0ca83e9c9b31e18288c7ec811108e58bac1f1bb5ec6577ad386830eac51c787e
FREETYPE_VERSION=2.13.3
FREETYPE_SUM=0550350666d427c74daeb85d5ac7bb353acba5f76956395995311a9c6f063289
HARFBUZZ_VERSION=11.2.1
HARFBUZZ_SUM=093714c8548a285094685f0bdc999e202d666b59eeb3df2ff921ab68b8336a49

SDL_FROM="https://github.com/libsdl-org/SDL/releases/download/release-$SDL_VERSION"
FREETYPE_FROM="https://download.savannah.gnu.org/releases/freetype"
HARFBUZZ_FROM="https://github.com/harfbuzz/harfbuzz/releases/download/$HARFBUZZ_VERSION"

say() { echo "get_libraries.sh: $*" >&2; }
fail() { say "$*"; exit 1; }

machine="$(uname -m)"
position=-fPIC
case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*)
    system=windows position=
    CC="${CC:-gcc}" CXX="${CXX:-g++}"
    # As kotor/tools/ctxc does: Git Bash's own /mingw64/bin shadows gcc's DLLs.
    export PATH="/g/Dev/msys64/mingw64/bin:$PATH"
    ;;
  Darwin) system=macos ;;
  Linux) system=linux ;;
  *) fail "no way to build them for $(uname -s): only Windows, macOS and Linux" ;;
esac
if [ "$system" = windows ] && [ "$machine" != x86_64 ]; then fail "only x86_64 on Windows, not $machine"; fi
CC="${CC:-cc}" CXX="${CXX:-c++}" AR="${AR:-ar}"
command -v "$CC" >/dev/null || fail "no C compiler $CC (set CC)"
command -v "$CXX" >/dev/null || fail "no C++ compiler $CXX, which HarfBuzz needs (set CXX; on Ubuntu, apt install g++)"

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
out="$here/library/$system"
what="recipe $RECIPE, SDL $SDL_VERSION, FreeType $FREETYPE_VERSION, HarfBuzz $HARFBUZZ_VERSION, $machine"
if [ "$(cat "$out/VERSION" 2>/dev/null)" = "$what" ]; then
  say "they are there: $out"
  exit 0
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
got="$work/got"
mkdir "$got"

# fetch URL SHA256: the file's path, once its sum is right.
fetch() {
  local file="$work/${1##*/}" sum
  say "fetching $1"
  curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' -o "$file" "$1" || fail "could not fetch $1"
  if command -v sha256sum >/dev/null; then sum="$(sha256sum < "$file")"; else sum="$(shasum -a 256 < "$file")"; fi
  sum="${sum%% *}"
  [ "$sum" = "$2" ] || fail "$1 has the SHA-256 $sum, not $2: nothing was unpacked"
  echo "$file"
}

# ---- FreeType

file="$(fetch "$FREETYPE_FROM/freetype-$FREETYPE_VERSION.tar.xz" $FREETYPE_SUM)"
tar -xJf "$file" -C "$work"
say "building FreeType"
source="$work/freetype-$FREETYPE_VERSION"
config="$source/include/freetype/config"
cat > "$config/ftmodule.h" <<'MODULES'
FT_USE_MODULE( FT_Module_Class, autofit_module_class )
FT_USE_MODULE( FT_Driver_ClassRec, tt_driver_class )
FT_USE_MODULE( FT_Driver_ClassRec, cff_driver_class )
FT_USE_MODULE( FT_Module_Class, psaux_module_class )
FT_USE_MODULE( FT_Module_Class, psnames_module_class )
FT_USE_MODULE( FT_Module_Class, pshinter_module_class )
FT_USE_MODULE( FT_Module_Class, sfnt_module_class )
FT_USE_MODULE( FT_Renderer_Class, ft_smooth_renderer_class )
FT_USE_MODULE( FT_Renderer_Class, ft_sdf_renderer_class )
FT_USE_MODULE( FT_Renderer_Class, ft_bitmap_sdf_renderer_class )
MODULES
sed -e '/^#define FT_CONFIG_OPTION_USE_LZW/d' -e '/^#define FT_CONFIG_OPTION_USE_ZLIB/d' \
    -e '/^#define FT_CONFIG_OPTION_SVG/d' "$config/ftoption.h" > "$work/ftoption.h"
mv "$work/ftoption.h" "$config/ftoption.h"
mkdir "$work/freetype"
for unit in base/ftsystem base/ftinit base/ftdebug base/ftbase base/ftbitmap base/ftmm autofit/autofit truetype/truetype cff/cff \
            psaux/psaux psnames/psnames pshinter/pshinter sfnt/sfnt smooth/smooth sdf/sdf; do
  "$CC" -O2 -DNDEBUG -w $position -DFT2_BUILD_LIBRARY -I"$source/include" -c "$source/src/$unit.c" -o "$work/freetype/${unit##*/}.o" \
    || fail "FreeType did not build"
done
"$AR" rcs "$got/libfreetype.a" "$work/freetype/"*.o

# ---- HarfBuzz

file="$(fetch "$HARFBUZZ_FROM/harfbuzz-$HARFBUZZ_VERSION.tar.xz" $HARFBUZZ_SUM)"
tar -xJf "$file" -C "$work" "harfbuzz-$HARFBUZZ_VERSION/src" "harfbuzz-$HARFBUZZ_VERSION/COPYING"
say "building HarfBuzz (about a minute)"
source="$work/harfbuzz-$HARFBUZZ_VERSION"
# What its own build finds out: that a file can be mapped, and threads. Windows' ways it knows itself.
has=
if [ "$system" != windows ]; then
  has="-DHAVE_UNISTD_H -DHAVE_SYS_MMAN_H -DHAVE_MMAP -DHAVE_MPROTECT -DHAVE_SYSCONF -DHAVE_GETPAGESIZE -DHAVE_PTHREAD"
fi
"$CXX" -std=c++11 -O2 -DNDEBUG -w $position -fno-exceptions -fno-rtti -fno-threadsafe-statics $has \
  -c "$source/src/harfbuzz.cc" -o "$work/harfbuzz.o" || fail "HarfBuzz did not build"
"$AR" rcs "$got/libharfbuzz.a" "$work/harfbuzz.o"

# ---- SDL2

case "$system" in
  windows)
    file="$(fetch "$SDL_FROM/SDL2-devel-$SDL_VERSION-mingw.tar.gz" $SDL_WINDOWS_SUM)"
    inside="SDL2-$SDL_VERSION/x86_64-w64-mingw32/lib/libSDL2.a"
    tar -xzf "$file" -C "$work" "$inside"
    # Without its debugging information, which every program would have.
    "${STRIP:-strip}" --strip-debug -o "$got/libSDL2.a" "$work/$inside"
    ;;
  macos)
    file="$(fetch "$SDL_FROM/SDL2-$SDL_VERSION.tar.gz" $SDL_SOURCE_SUM)"
    tar -xzf "$file" -C "$work"
    say "building SDL (a few minutes)"
    (
      cd "$work/SDL2-$SDL_VERSION"
      ./configure --disable-shared --enable-static --prefix="$work/sdl" CC="$CC" CXX="$CXX"
      make -j"$(sysctl -n hw.ncpu)"
      make install
    ) > "$work/sdl.log" 2>&1 || { tail -40 "$work/sdl.log" >&2; fail "SDL did not build"; }
    mv "$work/sdl/lib/libSDL2.a" "$got/libSDL2.a"
    ;;
  linux) ;;
esac

# VERSION last: it says that the rest is there.
mkdir -p "$out"
rm -f "$out/VERSION"
cp "$got"/* "$out/"
echo "$what" > "$out/VERSION"
say "they are in $out"
