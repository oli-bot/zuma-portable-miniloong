#!/usr/bin/env bash
# Host-side entry point: cross-build zuma-portable (PvZ-Portable@zuma + CircleShootApp)
# as an AArch64 Linux ELF inside the mlp1-toolchain Podman image.
# No game data is downloaded, copied or packaged here.
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT="$PWD"
IMAGE="${MLP1_IMAGE:-ghcr.io/utility-muffin-research-kitchen/mlp1-toolchain:latest}"

mkdir -p work/logs
LOG="work/logs/mlp1-game-run.log"

echo "[build-mlp1-game] host root: $ROOT"
echo "[build-mlp1-game] image:     $IMAGE"
echo "[build-mlp1-game] log:       $LOG"

set +e
podman run --rm --platform linux/arm64 \
  -v "$PWD:/src" -w /src \
  -e JOBS="${JOBS:-4}" \
  "$IMAGE" \
  bash tools/container-build-mlp1-game.sh 2>&1 | tee "$LOG"
rc=${PIPESTATUS[0]}
set -e

echo "[build-mlp1-game] container exit code: $rc"
exit "$rc"