#!/bin/bash
# 只读探测 MiniLoong Pocket 1（LoongOS）上 zuma-portable 的运行前提。
# 用法: tools/probe-device-zuma.sh [root@HOST]     （SSH 端口：MLP_SSH_PORT，默认 2222）
#
# 只读检查：
#   - /usr/lib、/lib 等目录是否存在 libpng16.so.16、libjpeg.so.8、libz.so.1、
#     libSDL2-2.0.so.0、libGLESv2.so.2、libEGL.so.1（另附 libstdc++.so.6 供参考）
#   - ldd --version（glibc 版本）
#   - ls /dev/input 与 /proc/bus/input/devices 摘要（手柄名称与事件节点）
# 输出写入本机 evidence/zuma-probe-<YYYY-MM-DD>.txt；脚本不修改设备任何文件。
set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TARGET="${1:-root@192.168.31.98}"
PORT="${MLP_SSH_PORT:-2222}"

if [ "$#" -gt 1 ]; then
    echo "用法: $0 [root@HOST]" >&2
    exit 2
fi

OUT_DIR="$ROOT/evidence"
OUT="$OUT_DIR/zuma-probe-$(date +%F).txt"
mkdir -p "$OUT_DIR"

SSH_OPTS=(-o ConnectTimeout=10 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o GlobalKnownHostsFile=/dev/null)

status=0
{
    echo "zuma-portable device probe (read-only)"
    echo "target: $TARGET  ssh-port: $PORT"
    echo "probe time (local): $(date '+%Y-%m-%d %H:%M:%S %z')"
    echo
    # 远端脚本用 POSIX sh（不依赖设备上有 bash），只读命令。
    ssh -p "$PORT" "${SSH_OPTS[@]}" "$TARGET" "sh -s" <<'REMOTE'
echo "== device =="
uname -a 2>&1 || true
if [ -r /etc/os-release ]; then cat /etc/os-release; fi
echo

echo "== ldd --version =="
if command -v ldd >/dev/null 2>&1; then
    ldd --version 2>&1 | head -n 3
else
    echo "ldd: not found"
fi
if [ -x /lib/ld-linux-aarch64.so.1 ]; then
    echo "interpreter: /lib/ld-linux-aarch64.so.1"
    /lib/ld-linux-aarch64.so.1 --version 2>&1 | head -n 2 || true
fi
echo

echo "== required shared libraries =="
printf '%-22s %-8s %s\n' "library" "status" "path(s)"
for lib in libpng16.so.16 libjpeg.so.8 libz.so.1 libSDL2-2.0.so.0 libGLESv2.so.2 libEGL.so.1 libstdc++.so.6; do
    found=""
    for d in /usr/lib /lib /usr/lib64 /lib64 /usr/lib/aarch64-linux-gnu /lib/aarch64-linux-gnu; do
        [ -d "$d" ] || continue
        for f in "$d/$lib"; do
            if [ -e "$f" ]; then
                found="$found $f"
            fi
        done
    done
    if [ -n "$found" ]; then
        printf '%-22s %-8s%s\n' "$lib" "FOUND" "$found"
        for f in $found; do
            ls -l "$f" 2>&1 | sed 's/^/    /'
        done
    else
        printf '%-22s %-8s\n' "$lib" "MISSING"
    fi
done
echo

echo "== /dev/input =="
ls -la /dev/input 2>&1 || true
echo

echo "== /proc/bus/input/devices (summary) =="
if [ -r /proc/bus/input/devices ]; then
    awk '
        /^N: Name=/ { name = $0; sub(/^N: Name="?/, "", name); sub(/"?[ \t]*$/, "", name); printf "device: %s\n", name }
        /^H: Handlers=/ { h = $0; sub(/^H: Handlers=/, "", h); printf "  handlers: %s\n", h }
        /^B: EV=/ { ev = $0; sub(/^B: EV=/, "", ev); printf "  EV=%s\n", ev }
    ' /proc/bus/input/devices
else
    echo "not readable"
fi
echo

echo "== sdcard / PORTS (context for deploy) =="
grep ' /mnt/sdcard ' /proc/mounts 2>/dev/null || echo "/mnt/sdcard: not mounted"
if [ -d /mnt/sdcard/Roms/PORTS ]; then echo "/mnt/sdcard/Roms/PORTS: present"; else echo "/mnt/sdcard/Roms/PORTS: missing"; fi
echo "loong_pangu pid: $(pidof loong_pangu 2>/dev/null || echo none)"
echo

echo "probe complete (read-only; no system files were changed)."
REMOTE
} >"$OUT" 2>&1 || status=$?

if [ "$status" -eq 0 ]; then
    echo "探测完成，结果已写入: $OUT"
else
    echo "探测失败（ssh/远端退出码 ${status}）；错误信息已写入: $OUT" >&2
fi
exit "$status"