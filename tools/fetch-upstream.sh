#!/usr/bin/env bash
# 拉取固定 commit 的上游源码到 work/pvz-portable-zuma，并应用 patches/ 下的 MiniLoong 补丁。
# 不下载任何游戏数据或素材。
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT="$PWD"
SRC="$ROOT/work/pvz-portable-zuma"
PVZ_REPO="https://github.com/kyle-sylvestre/PvZ-Portable.git"
PVZ_COMMIT="785d39089858b881ca1eb2ccb2c6794d87c89358"
CS_REPO="https://github.com/kyle-sylvestre/CircleShootApp.git"
CS_COMMIT="7a6a24789ce5b622214d60019df0996c4c066973"
PATCH="$ROOT/patches/circleshootapp-miniloong.patch"

mkdir -p "$ROOT/work"
if [ ! -d "$SRC/.git" ]; then
    git clone --branch zuma "$PVZ_REPO" "$SRC"
fi
git -C "$SRC" fetch origin --tags >/dev/null 2>&1 || true
git -C "$SRC" checkout -q "$PVZ_COMMIT"

if [ ! -d "$SRC/src/CircleShoot/.git" ]; then
    git clone "$CS_REPO" "$SRC/src/CircleShoot"
fi
git -C "$SRC/src/CircleShoot" fetch origin --tags >/dev/null 2>&1 || true
git -C "$SRC/src/CircleShoot" checkout -q "$CS_COMMIT"

# 上游扁平 include 目录（符号链接；交叉构建容器内会另建一套）
bash "$SRC/scripts/create_flat_directory.sh"

# 应用 MiniLoong 补丁（已打过则跳过）
if git -C "$SRC/src/CircleShoot" apply --check --reverse "$PATCH" >/dev/null 2>&1; then
    echo "[fetch-upstream] patch already applied"
elif git -C "$SRC/src/CircleShoot" apply --check "$PATCH" >/dev/null 2>&1; then
    git -C "$SRC/src/CircleShoot" apply "$PATCH"
    echo "[fetch-upstream] patch applied"
else
    echo "[fetch-upstream] ERROR: patch does not apply cleanly" >&2
    exit 1
fi
echo "[fetch-upstream] sources ready at $SRC"
