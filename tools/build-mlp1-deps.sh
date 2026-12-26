#!/usr/bin/env bash
# Host-side entry point: cross-build libogg / libvorbis / mpg123 / libopenmpt
# as static AArch64 libraries inside the mlp1-toolchain Podman image.
# All downloads, unpacking and compilation happen inside the container;
# results land in the bind mount: work/mlp1-deps (prefix) and work/mlp1-src (sources).
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT="$PWD"
IMAGE="${MLP1_IMAGE:-ghcr.io/utility-muffin-research-kitchen/mlp1-toolchain:latest}"

mkdir -p work/logs
LOG="work/logs/mlp1-deps-build.log"

echo "[build-mlp1-deps] host root: $ROOT"
echo "[build-mlp1-deps] image:     $IMAGE"
echo "[build-mlp1-deps] log:       $LOG"

set +e
podman run --rm --platform linux/arm64 \
  -v "$PWD:/src" -w /src \
  -e JOBS="${JOBS:-}" \
  "$IMAGE" \
  bash tools/container-build-mlp1-deps.sh 2>&1 | tee "$LOG"
rc=${PIPESTATUS[0]}
set -e

echo "[build-mlp1-deps] container exit code: $rc"
exit "$rc"