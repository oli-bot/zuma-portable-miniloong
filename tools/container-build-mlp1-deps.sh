#!/usr/bin/env bash
# Runs INSIDE ghcr.io/utility-muffin-research-kitchen/mlp1-toolchain:latest.
# Bind mount: host Zuma/ -> /src.  No upstream sources are patched; only
# configure / make flags are chosen to get a minimal static AArch64 build.
set -euo pipefail

TRIPLE=aarch64-buildroot-linux-gnu
CROSS_ROOT="${CROSS_ROOT:-/opt/mlp1-toolchain}"
SYSROOT="${SYSROOT:-$CROSS_ROOT/$TRIPLE/sysroot}"
PREFIX=/src/work/mlp1-deps
SRC=/src/work/mlp1-src
LOG=/src/work/logs
REPORT=$SRC/build-report.txt
DOWNLOADS=$SRC/downloads.tsv

export PATH="$CROSS_ROOT/bin:$PATH"
export CC="$CROSS_ROOT/bin/$TRIPLE-gcc"
export CXX="$CROSS_ROOT/bin/$TRIPLE-g++"
export AR="$CROSS_ROOT/bin/$TRIPLE-ar"
export RANLIB="$CROSS_ROOT/bin/$TRIPLE-ranlib"
export STRIP="$CROSS_ROOT/bin/$TRIPLE-strip"
export NM="$CROSS_ROOT/bin/$TRIPLE-nm"
export READELF="$CROSS_ROOT/bin/$TRIPLE-readelf"
export OBJDUMP="$CROSS_ROOT/bin/$TRIPLE-objdump"
export HOSTCC=/usr/bin/cc
# Restrict pkg-config to the target sysroot; the staging prefix is passed explicitly.
export PKG_CONFIG_LIBDIR="$SYSROOT/usr/lib/pkgconfig:$SYSROOT/usr/share/pkgconfig"
export PKG_CONFIG_SYSROOT_DIR="$SYSROOT"
unset PKG_CONFIG_PATH || true

JOBS="${JOBS:-$(nproc)}"

mkdir -p "$PREFIX" "$SRC" "$LOG"
: > "$REPORT"

log() { echo "[mlp1-deps] $*" | tee -a "$REPORT"; }

run_logged() {
  local name=$1
  shift
  log "RUN [$name]: $*"
  if ! "$@" >"$LOG/mlp1-deps-$name.log" 2>&1; then
    log "ERROR [$name] failed. Last 40 log lines:"
    tail -n 40 "$LOG/mlp1-deps-$name.log" | tee -a "$REPORT"
    exit 1
  fi
  log "OK  [$name]"
}

# ---------------------------------------------------------------- toolchain info
log "== toolchain =="
log "host uname: $(uname -srm)"
log "triple: $TRIPLE"
log "CROSS_ROOT=$CROSS_ROOT"
log "SYSROOT=$SYSROOT"
log "prefix: $PREFIX"
log "gcc: $("$CC" --version | head -1)"
log "g++: $("$CXX" --version | head -1)"
log "ld:  $($CROSS_ROOT/bin/$TRIPLE-ld --version | head -1)"
log "cmake: $(cmake --version | head -1)"
log "make: $(make --version | head -1)"
log "sysroot glibc: $(ls "$SYSROOT/lib/libc.so.6" 2>/dev/null || true)"
log "jobs: $JOBS"
if [ -n "${JOBS:-}" ] && [ "$JOBS" -lt 1 ] 2>/dev/null; then JOBS=$(nproc); fi

# ---------------------------------------------------------------- downloads
record_download() {
  local name=$1 version=$2 url=$3 file=$4
  local bytes sha
  bytes=$(stat -c %s "$file")
  sha=$(sha256sum "$file" | awk '{print $1}')
  printf '%s\t%s\t%s\t%s\t%s\n' "$name" "$version" "$url" "$bytes" "$sha" >> "$DOWNLOADS"
  log "source: $name $version url=$url bytes=$bytes sha256=$sha"
}

download_one() {
  local name=$1 version=$2 out=$3
  shift 3
  local url used=""
  if [ -s "$out" ] && [ -s "$out.url" ]; then
    used=$(cat "$out.url")
    log "cached: $out (from $used)"
    record_download "$name" "$version" "$used" "$out"
    return 0
  fi
  for url in "$@"; do
    log "fetch: $url"
    if curl -fL --retry 1 --retry-delay 2 --connect-timeout 20 --max-time 600 \
         -o "$out.part" "$url" >>"$REPORT" 2>&1; then
      mv "$out.part" "$out"
      printf '%s\n' "$url" > "$out.url"
      used="$url"
      break
    fi
    log "fetch failed: $url"
    rm -f "$out.part"
  done
  if [ -z "$used" ]; then
    log "ERROR: all URLs failed for $name $version"
    exit 1
  fi
  record_download "$name" "$version" "$used" "$out"
}

extract_tarball() {
  local archive=$1 dest=$2
  case "$archive" in
    *.tar.gz|*.tgz)
      tar -xzf "$archive" -C "$dest"
      ;;
    *.tar.bz2)
      if command -v bzip2 >/dev/null 2>&1; then
        tar -xjf "$archive" -C "$dest"
      else
        # bzip2 CLI is absent from the image; system python3.12 has bz2 support.
        /usr/bin/python3 - "$archive" "$dest" <<'PY'
import sys, tarfile
with tarfile.open(sys.argv[1], "r:bz2") as tf:
    tf.extractall(sys.argv[2], filter="data")
PY
      fi
      ;;
    *)
      log "ERROR: unknown archive type: $archive"
      exit 1
      ;;
  esac
}

log "== sources =="
: > "$DOWNLOADS"

OGG_TGZ="$SRC/libogg-1.3.5.tar.gz"
VORBIS_TGZ="$SRC/libvorbis-1.3.7.tar.gz"
MPG_TBZ="$SRC/mpg123-1.32.10.tar.bz2"
OMPT_TGZ="$SRC/libopenmpt-0.8.4.tar.gz"

download_one libogg 1.3.5 "$OGG_TGZ" \
  "https://downloads.xiph.org/releases/ogg/libogg-1.3.5.tar.gz"
download_one libvorbis 1.3.7 "$VORBIS_TGZ" \
  "https://downloads.xiph.org/releases/vorbis/libvorbis-1.3.7.tar.gz"
download_one mpg123 1.32.10 "$MPG_TBZ" \
  "https://www.mpg123.de/download/mpg123-1.32.10.tar.bz2" \
  "https://downloads.sourceforge.net/project/mpg123/mpg123/1.32.10/mpg123-1.32.10.tar.bz2"
download_one libopenmpt 0.8.4 "$OMPT_TGZ" \
  "https://github.com/OpenMPT/openmpt/archive/refs/tags/libopenmpt-0.8.4.tar.gz"

for d in libogg-1.3.5 libvorbis-1.3.7 mpg123-1.32.10 openmpt-libopenmpt-0.8.4; do
  [ -d "$SRC/$d" ] || { log "extract: $d"; }
done
[ -d "$SRC/libogg-1.3.5" ]                || extract_tarball "$OGG_TGZ" "$SRC"
[ -d "$SRC/libvorbis-1.3.7" ]             || extract_tarball "$VORBIS_TGZ" "$SRC"
[ -d "$SRC/mpg123-1.32.10" ]              || extract_tarball "$MPG_TBZ" "$SRC"
[ -d "$SRC/openmpt-libopenmpt-0.8.4" ]    || extract_tarball "$OMPT_TGZ" "$SRC"

OGG_DIR="$SRC/libogg-1.3.5"
VORBIS_DIR="$SRC/libvorbis-1.3.7"
MPG_DIR="$SRC/mpg123-1.32.10"
OMPT_DIR="$SRC/openmpt-libopenmpt-0.8.4"
for d in "$OGG_DIR" "$VORBIS_DIR" "$MPG_DIR" "$OMPT_DIR"; do
  [ -d "$d" ] || { log "ERROR: expected source dir missing: $d"; exit 1; }
done

# ---------------------------------------------------------------- libogg 1.3.5
log "== libogg 1.3.5 =="
(
  cd "$OGG_DIR"
  run_logged ogg-configure ./configure \
    --host="$TRIPLE" --prefix="$PREFIX" \
    --disable-shared --enable-static \
    --disable-dependency-tracking
  run_logged ogg-build make -j"$JOBS"
  run_logged ogg-install make install
)

# ---------------------------------------------------------------- libvorbis 1.3.7
log "== libvorbis 1.3.7 =="
(
  cd "$VORBIS_DIR"
  run_logged vorbis-configure ./configure \
    --host="$TRIPLE" --prefix="$PREFIX" \
    --disable-shared --enable-static \
    --disable-dependency-tracking \
    --with-ogg="$PREFIX"
  run_logged vorbis-build make -j"$JOBS"
  run_logged vorbis-install make install
)

# ---------------------------------------------------------------- mpg123 1.32.10
log "== mpg123 1.32.10 =="
(
  cd "$MPG_DIR"
  # No audio backend is needed for decoding; module (dlopen) support is off and
  # the dummy output keeps configure from probing ALSA/Pulse/OSS/SDL.
  run_logged mpg123-configure ./configure \
    --host="$TRIPLE" --prefix="$PREFIX" \
    --disable-shared --enable-static \
    --disable-modules --with-audio=dummy \
    --disable-dependency-tracking
  run_logged mpg123-build make -j"$JOBS"
  run_logged mpg123-install make install
)

# ---------------------------------------------------------------- libopenmpt 0.8.4
log "== libopenmpt 0.8.4 =="
# NOTE: openmpt's Makefile hard-assigns SHARED_LIB=1 / STATIC_LIB=1 / NO_*=0,
# which overrides environment variables; these MUST be make command-line
# arguments to take effect.
OMPT_VARS=(
  CONFIG=gcc
  CC="$CC" CXX="$CXX" AR="$AR" RANLIB="$RANLIB" STRIP="$STRIP"
  LD="$CROSS_ROOT/bin/$TRIPLE-ld"
  STATIC_LIB=1 SHARED_LIB=0 EXAMPLES=0 OPENMPT123=0 TEST=0
  NO_ZLIB=1 NO_MPG123=1 NO_OGG=1 NO_VORBIS=1 NO_VORBISFILE=1
  NO_PORTAUDIO=1 NO_PORTAUDIOCPP=1 NO_PULSEAUDIO=1
  NO_SDL2=1 NO_FLAC=1 NO_SNDFILE=1
)
(
  cd "$OMPT_DIR"
  run_logged openmpt-build make -j"$JOBS" "${OMPT_VARS[@]}"
  # Drop any shared-library artifacts a previous run may have installed here.
  rm -f "$PREFIX"/lib/libopenmpt.so "$PREFIX"/lib/libopenmpt.so.*
  run_logged openmpt-install make install "${OMPT_VARS[@]}" PREFIX="$PREFIX"
)

# ---------------------------------------------------------------- verification
log "== verification =="
VERIFY=$SRC/verify.txt
{
  echo "### file on static libs (archive header + first ELF member)"
  find "$PREFIX/lib" -maxdepth 1 -name '*.a' -print0 | sort -z | while IFS= read -r -d '' a; do
    first=$("$AR" t "$a" | sed -n '1p')
    member_type=$("$AR" p "$a" "$first" | file - | sed 's|^/dev/stdin: *||')
    printf '%s: %s | member[%s]: %s\n' "${a#$PREFIX/}" "$(file "$a" | sed "s|^$a: *||")" "$first" "$member_type"
  done
  echo
  echo "### nm -g symbol spot-checks (defined symbols)"
  check_sym() {
    local lib=$1 sym=$2
    "$NM" -g --defined-only "$PREFIX/lib/$lib" > "$SRC/.nm.tmp" 2>/dev/null || true
    if grep -qE "[[:space:]]${sym}$" "$SRC/.nm.tmp"; then
      echo "OK   $lib  $sym"
    else
      echo "MISS $lib  $sym"
    fi
    rm -f "$SRC/.nm.tmp"
  }
  check_sym libogg.a ogg_stream_init
  check_sym libogg.a ogg_stream_pagein
  check_sym libvorbis.a vorbis_info_init
  check_sym libvorbis.a vorbis_synthesis_init
  check_sym libvorbisenc.a vorbis_encode_init_vbr
  check_sym libvorbisfile.a ov_open_callbacks
  check_sym libmpg123.a mpg123_init
  check_sym libmpg123.a mpg123_read
  check_sym libmpg123.a mpg123_new
  check_sym libopenmpt.a openmpt_module_create_from_memory2
  check_sym libopenmpt.a openmpt_module_read_float_stereo
  check_sym libopenmpt.a openmpt_module_get_duration_seconds
  echo
  echo "### ELF machine of a sample member (readelf -h)"
  "$READELF" -h "$PREFIX/lib/libogg.a" 2>/dev/null | grep -E "Machine|Class" | head -2
  echo
  echo "### prefix tree"
  echo "--- $PREFIX/include ---"
  (cd "$PREFIX" && find include -type f | sort)
  echo "--- $PREFIX/lib ---"
  (cd "$PREFIX" && ls -1 lib | sort)
  echo "--- $PREFIX/lib/pkgconfig ---"
  (cd "$PREFIX" && ls -1 lib/pkgconfig 2>/dev/null | sort)
} 2>&1 | tee "$VERIFY" >> "$REPORT"

# Fails the build script if a spot-check symbol is missing.
if grep -q '^MISS ' "$VERIFY"; then
  log "ERROR: symbol spot-check failed"
  exit 1
fi
if grep -q 'member\[' "$VERIFY" && grep 'member\[' "$VERIFY" | grep -v 'ARM aarch64' | grep -q .; then
  log "ERROR: non-AArch64 static library found"
  exit 1
fi
# The prefix is meant to be static-only: no shared objects should remain.
if find "$PREFIX/lib" -maxdepth 1 \( -name '*.so' -o -name '*.so.*' \) | grep -q .; then
  log "ERROR: shared object found in static prefix:"
  find "$PREFIX/lib" -maxdepth 1 \( -name '*.so' -o -name '*.so.*' \) | tee -a "$REPORT"
  exit 1
fi

log "ALL DONE"
du -sh "$PREFIX" "$SRC" | tee -a "$REPORT"