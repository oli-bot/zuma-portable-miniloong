#!/usr/bin/env bash
# Runs INSIDE ghcr.io/utility-muffin-research-kitchen/mlp1-toolchain:latest.
# Bind mount: host Zuma/ -> /src.
# Configures and builds zuma-portable for AArch64 Linux using the sysroot
# libraries plus the static audio deps staged in work/mlp1-deps.
set -euo pipefail

TRIPLE="${CROSS_TRIPLE:-aarch64-buildroot-linux-gnu}"
CROSS_ROOT="${CROSS_ROOT:-/opt/mlp1-toolchain}"
SYSROOT="${SYSROOT:-$CROSS_ROOT/$TRIPLE/sysroot}"
SRC=/src/work/pvz-portable-zuma
BUILD=/src/work/build-mlp1-zuma
DEPS=/src/work/mlp1-deps
LOG=/src/work/logs
DIST=/src/dist/zuma-portable-mlp1

JOBS="${JOBS:-4}"
case "$JOBS" in ''|*[!0-9]*) JOBS=4 ;; esac

export PATH="$CROSS_ROOT/bin:$PATH"
READELF="$CROSS_ROOT/bin/$TRIPLE-readelf"
STRIP="$CROSS_ROOT/bin/$TRIPLE-strip"
NM="$CROSS_ROOT/bin/$TRIPLE-nm"

mkdir -p "$BUILD" "$LOG" "$DIST"

log() { echo "[mlp1-game] $*"; }

# ---------------------------------------------------------------- toolchain / deps info
log "== toolchain =="
log "host uname: $(uname -srm)"
log "triple: $TRIPLE"
log "CC: ${CC:-}"
log "CXX: ${CXX:-}"
log "SYSROOT: $SYSROOT"
log "gcc: $($CROSS_ROOT/bin/$TRIPLE-gcc --version | head -1)"
log "g++: $($CROSS_ROOT/bin/$TRIPLE-g++ --version | head -1)"
log "ld:  $($CROSS_ROOT/bin/$TRIPLE-ld --version | head -1)"
log "cmake: $(cmake --version | head -1)"
log "make: $(make --version | head -1)"
log "sysroot glibc: $(ls "$SYSROOT/lib/libc.so.6" 2>/dev/null || true)"
log "sysroot SDL2: $(grep -m1 '^Version:' "$SYSROOT/usr/lib/pkgconfig/sdl2.pc" 2>/dev/null || echo unknown)"
log "deps prefix: $DEPS"
for pc in ogg vorbis vorbisfile libmpg123 libopenmpt; do
  v=$(grep -m1 '^Version:' "$DEPS/lib/pkgconfig/$pc.pc" 2>/dev/null | awk '{print $2}')
  log "deps $pc: ${v:-missing}"
done
ls -lh "$DEPS/lib/"*.a 2>/dev/null | awk '{print "[mlp1-game] dep lib: " $9 " " $5}'
log "jobs: $JOBS"

# ---------------------------------------------------------------- flat include tree
# Upstream expects src/SexyAppFrameworkFlat/SexyAppFramework/ to be a flat dir of
# header symlinks (scripts/create_flat_directory.sh, gitignored).  The copy left
# on the macOS host holds absolute /Users/... targets that dangle inside the
# container, so regenerate an equivalent tree inside the build dir instead of
# touching the source tree.  First basename wins, same as the upstream script.
FLAT_INC="$BUILD/flat-include"
if [ ! -d "$FLAT_INC/SexyAppFramework" ]; then
  mkdir -p "$FLAT_INC/SexyAppFramework"
  ( cd "$SRC/src/SexyAppFramework" && \
    find . -type f ! -path "./platform/*" | sort | while IFS= read -r f; do
      base=$(basename "$f")
      [ -e "$FLAT_INC/SexyAppFramework/$base" ] || ln -s "$SRC/src/SexyAppFramework/${f#./}" "$FLAT_INC/SexyAppFramework/$base"
    done )
fi
log "flat include entries: $(ls "$FLAT_INC/SexyAppFramework" | wc -l)"

# ---------------------------------------------------------------- configure
CONF_LOG="$LOG/mlp1-game-configure.log"
: > "$CONF_LOG"
log "== configure =="
if ! cmake -S "$SRC" -B "$BUILD" \
      -DCMAKE_TOOLCHAIN_FILE=/opt/mlp1-toolchain/Toolchain.cmake \
      -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_PREFIX_PATH="$DEPS" \
      -DPKG_CONFIG_PATH="$DEPS/lib/pkgconfig" \
      -DCMAKE_FIND_ROOT_PATH="$DEPS" \
      -DCMAKE_C_FLAGS_RELEASE="-O3 -DNDEBUG -std=gnu99" \
      -DCMAKE_CXX_FLAGS="-I$FLAT_INC" \
      >"$CONF_LOG" 2>&1; then
  log "CONFIGURE FAILED (log: $CONF_LOG). Tail:"
  tail -n 40 "$CONF_LOG"
  exit 1
fi
grep -aE "using |skipping |found in|Vorbis:|OpenMPT:|MPG123|SDL2|Configuring done|Generating done" "$CONF_LOG" | tail -n 30 || true

# ---------------------------------------------------------------- build
BUILD_LOG="$LOG/mlp1-game-build.log"
: > "$BUILD_LOG"
log "== build (-j$JOBS) =="
if ! cmake --build "$BUILD" -j"$JOBS" >"$BUILD_LOG" 2>&1; then
  log "BUILD FAILED (log: $BUILD_LOG). Errors:"
  grep -anE "error:|Error |undefined reference|FAILED" "$BUILD_LOG" | head -n 40 || true
  log "Tail:"
  tail -n 30 "$BUILD_LOG"
  exit 1
fi
log "build OK: warnings=$(grep -ac 'warning:' "$BUILD_LOG" || true) errors=$(grep -ac 'error:' "$BUILD_LOG" || true)"
tail -n 3 "$BUILD_LOG"

BIN="$BUILD/zuma-portable"
if [ ! -f "$BIN" ]; then
  log "ERROR: expected binary $BIN not found"
  exit 1
fi

# ---------------------------------------------------------------- strip copy + ELF checks
cp -f "$BIN" "$DIST/zuma-portable"
"$STRIP" --strip-all "$DIST/zuma-portable"

CHECK="$LOG/mlp1-game-elf-check.txt"
{
  echo "== file =="
  file "$DIST/zuma-portable"
  echo
  echo "== readelf -h =="
  "$READELF" -h "$DIST/zuma-portable"
  echo
  echo "== interpreter (readelf -l) =="
  "$READELF" -l "$DIST/zuma-portable" | grep -E "interpreter|INTERP" || true
  echo
  echo "== dynamic (readelf -d) =="
  "$READELF" -d "$DIST/zuma-portable" | grep -E "NEEDED|RPATH|RUNPATH|SONAME" || true
  echo
  echo "== GLIBC symbol versions (readelf --version-info) =="
  "$READELF" --version-info "$DIST/zuma-portable" | grep -oE "GLIBC_[0-9.]+" | sort -u -V | tail -n 5
  echo
  echo "== size / sha256 =="
  ls -lh "$DIST/zuma-portable" "$BIN"
  sha256sum "$DIST/zuma-portable" "$BIN"
} 2>&1 | tee "$CHECK"