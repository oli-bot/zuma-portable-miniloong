#!/bin/bash
# 祖玛（Zuma Deluxe 非官方原生移植 zuma-portable）MiniLoong Pocket 1 / LoongOS 启动器
#
# 布局（PORTS 目录 = GAMEDIR = 本脚本所在目录）：
#   祖玛.sh                          本脚本
#   zuma-portable/zuma-portable      AArch64 可执行文件（也兼容直接放 GAMEDIR/zuma-portable）
#   zuma-portable/README.txt         包说明
#   game/{properties,images,sounds,levels,music,fonts}/   用户自备的正版数据（兼容 zuma-game/）
#
# 游戏（CircleShootApp 上游）在 Linux 下 PlatformInit() 为空，按“当前工作目录”的相对路径
# 读取 properties/resources.xml，所以必须先 cd 到数据目录再启动。
# 游戏数据永远由用户从自己合法购买的拷贝提供，绝不随仓库或本脚本分发。
set -euo pipefail
umask 077

# 解析脚本所在目录（不依赖 bash 的 BASH_SOURCE，被 sh 调用时 $0 也能用）
SELF="$0"
case "$SELF" in
    /*) ;;
    *) SELF="$PWD/$SELF" ;;
esac
GAMEDIR="$(CDPATH= cd -- "$(dirname -- "$SELF")" && pwd)"

APP_NAME="zuma-portable"
SIX_DIRS="properties images sounds levels music fonts"
LOG="${ZUMA_LOG_PATH:-/tmp/ZumaLoong.log}"
TMP_RUNDIR="/tmp/zuma-portable"

# LoongOS 环境：Wayland 视频 + PulseAudio（与 Diablo2/platforms/miniloong/暗黑2.sh、
# RoadRash 启动器一致）。SDL2 的 PulseAudio 驱动名是 pulseaudio（不是 pulse）。
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run}"
export WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-wayland-0}"
export SDL_VIDEODRIVER=wayland
export SDL_AUDIODRIVER=pulseaudio
# 无窗口管理器时不使用 libdecor，直接走 xdg-shell 无边框窗口。
export SDL_VIDEO_WAYLAND_ALLOW_LIBDECOR=0
export PULSE_SERVER="${PULSE_SERVER:-unix:/tmp/pulse-socket}"

# 手柄：LoongOS 原厂 SDL2 把印字 A（右键，BTN_EAST）映射成 SDL B、印字 B（下键，
# BTN_SOUTH）映射成 SDL A。上游引擎用 SDL A 发射/确认、SDL B 换球，因此照抄
# Diablo2 启动器的可验证写法，只对调 A/B（a:b1, b:b0），X/Y、摇杆、十字键保持原样。
# 注意：该映射以 GUID 1900fe3c039900001399000002010000 为键，GUID 与 A/B 语义均
# 待祖玛在本机真机确认（详见 evidence/deploy-package-2026-12-24.md）。
export SDL_GAMECONTROLLERCONFIG="1900fe3c039900001399000002010000,Loong Gamepad,a:b1,b:b0,x:b2,y:b3,back:b8,guide:b10,start:b9,leftstick:b11,leftshoulder:b4,rightshoulder:b5,dpup:h0.1,dpdown:h0.4,dpleft:h0.8,dpright:h0.2,leftx:a0,lefty:a1,lefttrigger:b6,righttrigger:b7,crc:3cfe,"

runtime=""
child=""
cleanup() {
    if [ -n "$child" ]; then
        kill -TERM "$child" 2>/dev/null || true
        wait "$child" 2>/dev/null || true
    fi
    if [ -n "$runtime" ]; then
        rm -rf -- "$runtime"
    fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

find_binary() {
    local c
    for c in "$GAMEDIR/$APP_NAME/$APP_NAME" "$GAMEDIR/$APP_NAME"; do
        if [ -f "$c" ]; then
            printf '%s\n' "$c"
            return 0
        fi
    done
    return 1
}

find_data_dir() {
    local c
    for c in "$GAMEDIR/game" "$GAMEDIR/zuma-game"; do
        if [ -d "$c" ]; then
            printf '%s\n' "$c"
            return 0
        fi
    done
    return 1
}

# 返回值：0 = 所在文件系统是 noexec；1 = 可执行；2 = 无法判定（按 noexec 保守处理）
fs_is_noexec() {
    local path="$1" opts=""
    if command -v findmnt >/dev/null 2>&1; then
        opts="$(findmnt -n -o OPTIONS --target "$path" 2>/dev/null || true)"
    fi
    if [ -z "$opts" ] && [ -r /proc/mounts ]; then
        opts="$(awk -v p="$path" '
            {
                mp = $2
                gsub(/\\040/, " ", mp)
                if (p == mp || index(p, (mp == "/" ? "/" : mp "/")) == 1) {
                    if (length(mp) >= best) { best = length(mp); o = $4 }
                }
            }
            END { print o }
        ' /proc/mounts 2>/dev/null || true)"
    fi
    [ -n "$opts" ] || return 2
    case ",$opts," in
        *,noexec,*) return 0 ;;
        *) return 1 ;;
    esac
}

main() {
    echo "祖玛 Zuma Deluxe（zuma-portable）: MiniLoong Pocket 1 启动器"
    echo "date: $(date 2>/dev/null || echo 未知)"
    echo "device: $(uname -a 2>/dev/null || echo 未知)"
    echo "GAMEDIR=$GAMEDIR"
    echo "WAYLAND_DISPLAY=${WAYLAND_DISPLAY:-} XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-}"
    echo "SDL_VIDEODRIVER=$SDL_VIDEODRIVER SDL_AUDIODRIVER=$SDL_AUDIODRIVER SDL_VIDEO_WAYLAND_ALLOW_LIBDECOR=$SDL_VIDEO_WAYLAND_ALLOW_LIBDECOR"
    echo "SDL_GAMECONTROLLERCONFIG=$SDL_GAMECONTROLLERCONFIG"

    local bin data missing d
    if ! bin="$(find_binary)"; then
        echo "错误：未找到游戏可执行文件 ${APP_NAME}。"
        echo "应位于以下任一位置："
        echo "  $GAMEDIR/$APP_NAME/$APP_NAME"
        echo "  $GAMEDIR/$APP_NAME"
        echo "请用 tools/deploy-mlp1.sh 从 dist/zuma-portable-mlp1/ 部署，或手动放入该文件。"
        return 1
    fi
    echo "binary: $bin"

    if ! data="$(find_data_dir)"; then
        echo "错误：缺少游戏数据目录。"
        echo "请把您自备的正版 Zuma Deluxe 六个目录（${SIX_DIRS}）放到："
        echo "  $GAMEDIR/game/"
        echo "（也兼容 $GAMEDIR/zuma-game/）"
        echo "数据必须来自您自己合法购买的拷贝；本程序不附带、不下载任何游戏素材。"
        return 1
    fi

    missing=""
    for d in $SIX_DIRS; do
        if [ ! -d "$data/$d" ]; then
            missing="$missing $d"
        fi
    done
    if [ -n "$missing" ]; then
        echo "错误：数据目录 $data 不完整，缺少目录:$missing"
        echo "六个目录必须齐全：$SIX_DIRS"
        return 1
    fi
    if [ ! -f "$data/properties/resources.xml" ]; then
        echo "错误：缺少 $data/properties/resources.xml。"
        echo "游戏按当前工作目录的相对路径读取 properties/resources.xml，请确认数据是完整拷贝。"
        return 1
    fi
    echo "data: $data"

    # 持久化数据目录（仿 RoadRash launch-experimental.sh）：用户档案、注册表、存档
    # 保存在 PORTS 下 zuma-userdata，跨启动保留；掌机无键盘，档案由游戏侧自动创建。
    local datadir="$GAMEDIR/zuma-userdata"
    mkdir -p "$datadir/home" "$datadir/config" "$datadir/data"
    export HOME="$datadir/home"
    export XDG_CONFIG_HOME="$datadir/config"
    export XDG_DATA_HOME="$datadir/data"

    # TF 卡在出厂 LoongOS 上挂载为 noexec，此时把二进制复制到 /tmp 再执行。
    local run_bin="$bin" noexec_rc=0
    if fs_is_noexec "$bin"; then
        noexec_rc=0
    else
        noexec_rc=$?
    fi
    if [ "$noexec_rc" -eq 0 ]; then
        echo "binary 所在文件系统为 noexec，复制到 $TMP_RUNDIR/ 后执行"
        mkdir -p "$TMP_RUNDIR"
        cp -f -- "$bin" "$TMP_RUNDIR/$APP_NAME"
        chmod 700 "$TMP_RUNDIR/$APP_NAME"
        run_bin="$TMP_RUNDIR/$APP_NAME"
    elif [ "$noexec_rc" -eq 2 ]; then
        echo "无法判定 binary 所在文件系统是否 noexec，保守复制到 $TMP_RUNDIR/ 后执行"
        mkdir -p "$TMP_RUNDIR"
        cp -f -- "$bin" "$TMP_RUNDIR/$APP_NAME"
        chmod 700 "$TMP_RUNDIR/$APP_NAME"
        run_bin="$TMP_RUNDIR/$APP_NAME"
    else
        echo "binary 所在文件系统允许执行，直接从原位置运行"
    fi
    echo "run_bin: $run_bin"

    if [ -x /lib/ld-linux-aarch64.so.1 ]; then
        /lib/ld-linux-aarch64.so.1 --list "$run_bin" 2>&1 | head -n 30 || true
    fi

    if ! cd "$data"; then
        echo "错误：无法进入数据目录 $data"
        return 1
    fi
    echo "cwd=$(pwd)"

    local result=0
    "$run_bin" "$@" &
    child=$!
    wait "$child" || result=$?
    child=""
    echo "exit_code=$result"
    echo "祖玛 zuma-portable 已退出（exit_code=${result}）"
    return "$result"
}

result=0
main "$@" >"$LOG" 2>&1 || result=$?
cat "$LOG" 2>/dev/null || true
exit "$result"