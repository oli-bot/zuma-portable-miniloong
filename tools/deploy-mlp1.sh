#!/bin/bash
# 部署祖玛（zuma-portable）到 MiniLoong Pocket 1（出厂 LoongOS）的 PORTS 目录。
#
# 用法:
#   tools/deploy-mlp1.sh [--with-data] [--dry-run] [root@HOST]
#
# 环境变量:
#   MLP_SSH_PORT    SSH 端口（默认 2222）
#   MLP_PORTS_DIR   设备 PORTS 目录（默认 /mnt/sdcard/Roms/PORTS）
#   MLP_REFRESH     never（默认，不重启前端）| auto（调用 RoadRash 的 deploy-port.sh 刷新菜单）
#
# 部署内容（只写这些文件，不删除设备上任何其他文件）:
#   $PORTS/祖玛.sh                              启动器
#   $PORTS/zuma-portable/zuma-portable          AArch64 二进制
#   $PORTS/zuma-portable/README.txt             包说明
#   $PORTS/Imgs/祖玛.png                         PORTS 列表图标（与 祖玛.sh 同名，LoongOS 按 basename 匹配）
#   $PORTS/game/{六目录}/                       仅 --with-data：来自本地 work/game/（用户自备正版数据）
#
# 游戏数据绝不进入仓库、也绝不随 tar 包分发；--with-data 时直接从 work/game/ 流式推到设备。
set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
DEFAULT_PORTS="/mnt/sdcard/Roms/PORTS"
PORTS="${MLP_PORTS_DIR:-$DEFAULT_PORTS}"
PORT="${MLP_SSH_PORT:-2222}"
REFRESH="${MLP_REFRESH:-never}"

LAUNCHER="$ROOT/platforms/miniloong/祖玛.sh"
BIN_SRC="$ROOT/dist/zuma-portable-mlp1/zuma-portable"
README_SRC="$ROOT/dist/zuma-portable-mlp1/README.txt"
ICON_SRC="$ROOT/platforms/miniloong/icon.png"
DATA_SRC="$ROOT/work/game"
RR_DEPLOY="$ROOT/../RoadRash/platforms/miniloong/deploy-port.sh"
SIX_DIRS="properties images sounds levels music fonts"

DEST_LAUNCHER="$PORTS/祖玛.sh"
DEST_BIN_DIR="$PORTS/zuma-portable"
DEST_BIN="$DEST_BIN_DIR/zuma-portable"
DEST_README="$DEST_BIN_DIR/README.txt"
DEST_ICON_DIR="$PORTS/Imgs"
DEST_ICON="$DEST_ICON_DIR/祖玛.png"
DEST_DATA="$PORTS/game"
STAGE_REMOTE="$PORTS/.zuma-deploy.staging"

TARGET=""
WITH_DATA=0
DRY_RUN=0

usage() {
    cat <<'EOF'
用法: tools/deploy-mlp1.sh [--with-data] [--dry-run] [root@HOST]

  --with-data   把本地 work/game/ 下的正版六目录（properties images sounds levels
                music fonts）流式推送到设备 $PORTS/game/；不带此参数则不读取、不推送数据。
  --dry-run     只打印部署计划与本地 sha256，不连接设备、不改动任何文件。
  -h, --help    显示本帮助。

环境变量: MLP_SSH_PORT=2222  MLP_PORTS_DIR=/mnt/sdcard/Roms/PORTS  MLP_REFRESH=never|auto
EOF
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --with-data) WITH_DATA=1 ;;
        --dry-run) DRY_RUN=1 ;;
        -h|--help) usage; exit 0 ;;
        --)
            shift
            while [ "$#" -gt 0 ]; do
                if [ -n "$TARGET" ]; then echo "多余参数: $1" >&2; exit 2; fi
                TARGET="$1"
                shift
            done
            break
            ;;
        -*)
            echo "未知参数: $1" >&2
            usage >&2
            exit 2
            ;;
        *)
            if [ -n "$TARGET" ]; then
                echo "多余参数: $1" >&2
                exit 2
            fi
            TARGET="$1"
            ;;
    esac
    shift
done

TARGET="${TARGET:-root@192.168.31.98}"
case "$REFRESH" in
    never|auto) ;;
    *) echo "MLP_REFRESH 只支持 never 或 auto（当前: ${REFRESH}）" >&2; exit 2 ;;
esac
case "$PORTS" in
    /?*) ;;
    *) echo "MLP_PORTS_DIR 必须是绝对路径（当前: ${PORTS}）" >&2; exit 2 ;;
esac

SSH_OPTS=(-o ConnectTimeout=10 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o GlobalKnownHostsFile=/dev/null)
sshcmd() { ssh -p "$PORT" "${SSH_OPTS[@]}" "$TARGET" "$@"; }

quote() {
    printf "'"
    printf '%s' "$1" | sed "s/'/'\\\\''/g"
    printf "'"
}

if command -v sha256sum >/dev/null 2>&1; then
    LOCAL_SHA="sha256sum"
else
    LOCAL_SHA="shasum -a 256"
fi

file_sha() {
    # shellcheck disable=SC2086
    $LOCAL_SHA "$1" | awk '{print $1}'
}

# ---------------------------------------------------------------------------
# 本地前置检查
# ---------------------------------------------------------------------------
for f in "$LAUNCHER" "$BIN_SRC" "$README_SRC" "$ICON_SRC"; do
    if [ ! -f "$f" ]; then
        echo "错误：缺少本地文件 $f" >&2
        exit 1
    fi
done

DATA_FILES=0
DATA_KIB=0
if [ "$WITH_DATA" -eq 1 ]; then
    if [ ! -d "$DATA_SRC" ]; then
        echo "错误：--with-data 需要本地目录 ${DATA_SRC}（放入您自备的正版六目录）" >&2
        exit 1
    fi
    for d in $SIX_DIRS; do
        if [ ! -d "$DATA_SRC/$d" ]; then
            echo "错误：$DATA_SRC 缺少目录 ${d}；需要六个目录齐全：$SIX_DIRS" >&2
            exit 1
        fi
    done
    if [ ! -f "$DATA_SRC/properties/resources.xml" ]; then
        echo "错误：$DATA_SRC 缺少 properties/resources.xml，数据不完整" >&2
        exit 1
    fi
    # shellcheck disable=SC2086
    big="$(cd "$DATA_SRC" && find $SIX_DIRS -type f -size +4294967294c 2>/dev/null | head -n 1 || true)"
    if [ -n "$big" ]; then
        echo "错误：$big 超过 FAT32 单文件 4 GiB 上限，无法推送到 TF 卡" >&2
        exit 1
    fi
    # shellcheck disable=SC2086
    DATA_FILES="$(cd "$DATA_SRC" && find $SIX_DIRS -type f | wc -l | tr -d ' ')"
    # shellcheck disable=SC2086
    DATA_KIB="$(cd "$DATA_SRC" && du -sk $SIX_DIRS | awk '{s += $1} END {print s + 0}')"
fi

# 只有默认 PORTS 目录才交给 RoadRash deploy-port.sh（它把 /mnt/sdcard/Roms/PORTS 写死）。
USE_RR=0
if [ "$REFRESH" = "auto" ] && [ "$PORTS" = "$DEFAULT_PORTS" ] && [ -f "$RR_DEPLOY" ]; then
    USE_RR=1
fi

# ---------------------------------------------------------------------------
# --dry-run：只打印计划
# ---------------------------------------------------------------------------
if [ "$DRY_RUN" -eq 1 ]; then
    echo "== 部署计划（--dry-run：不连接设备，不写入任何文件） =="
    echo "target:   $TARGET (ssh port $PORT)"
    echo "PORTS:    $PORTS"
    echo "refresh:  $REFRESH"
    echo
    echo "将安装/覆盖的文件（逐文件 sha256 核对）:"
    printf '  %-8s %s -> %s\n' "launcher" "platforms/miniloong/祖玛.sh" "$DEST_LAUNCHER"
    printf '           sha256 %s\n' "$(file_sha "$LAUNCHER")"
    printf '  %-8s %s -> %s\n' "binary" "dist/zuma-portable-mlp1/zuma-portable" "$DEST_BIN"
    printf '           sha256 %s\n' "$(file_sha "$BIN_SRC")"
    printf '  %-8s %s -> %s\n' "readme" "dist/zuma-portable-mlp1/README.txt" "$DEST_README"
    printf '           sha256 %s\n' "$(file_sha "$README_SRC")"
    printf '  %-8s %s -> %s\n' "icon" "platforms/miniloong/icon.png" "$DEST_ICON"
    printf '           sha256 %s\n' "$(file_sha "$ICON_SRC")"
    if [ "$WITH_DATA" -eq 1 ]; then
        printf '  %-8s %s/{%s} -> %s/\n' "data" "work/game" "$SIX_DIRS" "$DEST_DATA"
        printf '           %s 个文件，约 %s MiB；逐文件 sha256 清单摘要核对（不写入仓库、不打包）\n' \
            "$DATA_FILES" "$(( (DATA_KIB + 1023) / 1024 ))"
    else
        echo "  [data]   未启用 --with-data：不读取、不推送 work/game/（游戏数据绝不入库、不打包）"
    fi
    echo
    echo "刷新方式:"
    if [ "$USE_RR" -eq 1 ]; then
        echo "  MLP_REFRESH=auto 且找到 RoadRash deploy-port.sh："
        echo "    $RR_DEPLOY $TARGET platforms/miniloong/祖玛.sh  (MLP_REFRESH=auto)"
        echo "  启动器由 deploy-port.sh 暂存安装并触发菜单刷新；失败时回退为直接上传并提示手动刷新。"
    elif [ "$REFRESH" = "auto" ]; then
        if [ "$PORTS" != "$DEFAULT_PORTS" ]; then
            echo "  MLP_REFRESH=auto，但 MLP_PORTS_DIR != ${DEFAULT_PORTS}；deploy-port.sh 写死默认目录，"
            echo "  无法代刷：启动器将直接上传，请手动重启/重新插卡刷新 PORTS 菜单。"
        else
            echo "  MLP_REFRESH=auto，但未找到 RoadRash deploy-port.sh（${RR_DEPLOY}）；"
            echo "  启动器将直接上传，请手动重启/重新插卡刷新 PORTS 菜单。"
        fi
    else
        echo "  MLP_REFRESH=never（默认）：不重启 LoongOS 前端；新条目由下次 PORTS 扫描出现"
        echo "  （重启设备或重新插卡），之后可对同名的 祖玛.sh 直接覆盖更新。"
    fi
    echo
    echo "不删除设备上的其他文件；远端暂存目录为 ${STAGE_REMOTE}（用完即删）。"
    echo "（dry-run 结束，未连接设备）"
    exit 0
fi

# ---------------------------------------------------------------------------
# 真实部署
# ---------------------------------------------------------------------------
echo "== 预检 ($TARGET, ssh port $PORT) =="
sshcmd "uname -a; if [ -d $(quote "$PORTS") ]; then echo ports-dir-ok; else echo ports-dir-missing; exit 1; fi"

STAGE="$(mktemp -d)"
cleanup_local() { rm -rf -- "$STAGE"; }
trap cleanup_local EXIT

mkdir -p "$STAGE/zuma-portable"
cp "$BIN_SRC" "$STAGE/zuma-portable/zuma-portable"
cp "$README_SRC" "$STAGE/zuma-portable/README.txt"
TAR_ITEMS=("zuma-portable")
if [ "$USE_RR" -eq 0 ] && [ "$REFRESH" != "auto" ]; then
    # MLP_REFRESH=never：启动器与二进制/说明一起用 tar 流式部署
    cp "$LAUNCHER" "$STAGE/祖玛.sh"
    TAR_ITEMS+=("祖玛.sh")
fi

echo "== 上传二进制与说明（tar 流式，经 ssh） =="
sshcmd "rm -rf $(quote "$STAGE_REMOTE") && mkdir -p $(quote "$STAGE_REMOTE") $(quote "$DEST_BIN_DIR")"
COPYFILE_DISABLE=1 tar --no-xattrs -C "$STAGE" -cf - "${TAR_ITEMS[@]}" \
    | sshcmd "umask 077; tar -xf - -C $(quote "$STAGE_REMOTE") 2>/dev/null || true"

sshcmd "set -e
test -f $(quote "$STAGE_REMOTE/zuma-portable/zuma-portable")
test -f $(quote "$STAGE_REMOTE/zuma-portable/README.txt")
chmod 755 $(quote "$STAGE_REMOTE/zuma-portable/zuma-portable") 2>/dev/null || true
mv -f $(quote "$STAGE_REMOTE/zuma-portable/zuma-portable") $(quote "$DEST_BIN")
mv -f $(quote "$STAGE_REMOTE/zuma-portable/README.txt") $(quote "$DEST_README")
if [ -f $(quote "$STAGE_REMOTE/祖玛.sh") ]; then
    rm -f $(quote "$DEST_LAUNCHER") 2>/dev/null || true
    mv -f $(quote "$STAGE_REMOTE/祖玛.sh") $(quote "$DEST_LAUNCHER")
fi
chmod 755 $(quote "$DEST_BIN") $(quote "$DEST_LAUNCHER") 2>/dev/null || true
rm -rf $(quote "$STAGE_REMOTE")
sync"
echo "binary/readme 已就位：$DEST_BIN"

upload_icon() {
    local tmp="$DEST_ICON_DIR/.zuma-icon.staging"
    echo "== 上传 PORTS 图标（${DEST_ICON}） =="
    sshcmd "mkdir -p $(quote "$DEST_ICON_DIR")"
    sshcmd "umask 077; cat > $(quote "$tmp")" <"$ICON_SRC"
    sshcmd "set -e
mv -f $(quote "$tmp") $(quote "$DEST_ICON")
chmod 644 $(quote "$DEST_ICON") 2>/dev/null || true
sync"
    echo "图标已就位：${DEST_ICON}"
}
upload_icon

upload_launcher_direct() {
    local tmp="$PORTS/.zuma-launcher.staging"
    echo "== 上传启动器（直接写入） =="
    sshcmd "umask 077; cat > $(quote "$tmp")" <"$LAUNCHER"
    sshcmd "set -e
chmod 755 $(quote "$tmp") 2>/dev/null || true
rm -f $(quote "$DEST_LAUNCHER") 2>/dev/null || true
mv -f $(quote "$tmp") $(quote "$DEST_LAUNCHER")
chmod 755 $(quote "$DEST_LAUNCHER") 2>/dev/null || true
sync"
    echo "启动器已就位：$DEST_LAUNCHER"
}

REFRESH_NOTE=""
if [ "$REFRESH" = "auto" ]; then
    echo "== 安装启动器并刷新菜单（MLP_REFRESH=auto） =="
    if [ "$USE_RR" -eq 1 ]; then
        SSH_BIN="$(command -v ssh)"
        SHIM="$(mktemp -d)"
        printf '#!/bin/sh\nexec %s -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o GlobalKnownHostsFile=/dev/null "$@"\n' "$SSH_BIN" >"$SHIM/ssh"
        chmod +x "$SHIM/ssh"
        rr_ok=1
        if ! PATH="$SHIM:$PATH" MLP_SSH_PORT="$PORT" MLP_REFRESH=auto \
            bash "$RR_DEPLOY" "$TARGET" "$LAUNCHER"; then
            rr_ok=0
        fi
        rm -rf -- "$SHIM"
        if [ "$rr_ok" -eq 1 ]; then
            echo "deploy-port.sh 已安装启动器并处理刷新。"
        else
            echo "警告：RoadRash deploy-port.sh 执行失败（可能前端未运行或刷新未验证），回退为直接上传启动器。" >&2
            upload_launcher_direct
            REFRESH_NOTE="deploy-port.sh 失败，已回退直接上传；请手动重启/重新插卡刷新 PORTS 菜单"
        fi
    else
        if [ "$PORTS" != "$DEFAULT_PORTS" ]; then
            echo "注意：MLP_PORTS_DIR 非默认目录，RoadRash deploy-port.sh 写死 /mnt/sdcard/Roms/PORTS，无法代刷。"
        else
            echo "注意：未找到 RoadRash deploy-port.sh（${RR_DEPLOY}）。"
        fi
        upload_launcher_direct
        REFRESH_NOTE="未调用 deploy-port.sh；请手动重启/重新插卡刷新 PORTS 菜单"
    fi
fi

if [ "$WITH_DATA" -eq 1 ]; then
    echo "== 推送游戏数据（work/game/ 六目录，用户自备；$DATA_FILES 个文件） =="
    sshcmd "mkdir -p $(quote "$DEST_DATA")"
    # shellcheck disable=SC2086
    COPYFILE_DISABLE=1 tar --no-xattrs -C "$DATA_SRC" -cf - $SIX_DIRS \
        | sshcmd "umask 077; tar -xf - -C $(quote "$DEST_DATA") 2>/dev/null || true"
    sshcmd "sync"
else
    echo "== 游戏数据：未指定 --with-data，跳过（不读取、不推送 work/game/） =="
fi

echo "== 逐文件 sha256 核对 =="
VERIFY_FAIL=0
verify_file() {
    local loc="$1" rem="$2" label="$3" l r
    l="$(file_sha "$loc")"
    r="$(sshcmd "sha256sum $(quote "$rem") 2>/dev/null | awk '{print \$1}'" | tr -d ' \r\n' || true)"
    if [ -n "$r" ] && [ "$l" = "$r" ]; then
        echo "OK        $label  sha256=$l"
    else
        echo "MISMATCH  $label  local=$l remote=${r:-<missing>}" >&2
        VERIFY_FAIL=1
    fi
}
verify_file "$LAUNCHER" "$DEST_LAUNCHER" "$DEST_LAUNCHER"
verify_file "$BIN_SRC" "$DEST_BIN" "$DEST_BIN"
verify_file "$README_SRC" "$DEST_README" "$DEST_README"
verify_file "$ICON_SRC" "$DEST_ICON" "$DEST_ICON"

if [ "$WITH_DATA" -eq 1 ]; then
    # 逐文件 sha256 清单：两侧都按 “hash<两空格>路径” 归一化、按字节序排序后取清单摘要，
    # 并核对文件数。清单摘要一致即每个文件的 sha256 与路径都一致。
    lcount="$(cd "$DATA_SRC" && find $SIX_DIRS -type f | wc -l | tr -d ' ')"
    rcount="$(sshcmd "sh -s -- $(quote "$DEST_DATA") $SIX_DIRS" <<'REMOTE' | tr -d ' \r\n'
cd "$1" || exit 1
shift
find "$@" -type f 2>/dev/null | wc -l
REMOTE
)"
    lhash="$(cd "$DATA_SRC" && find $SIX_DIRS -type f -exec $LOCAL_SHA {} + \
        | awk '{h=$1; sub(/^[0-9a-fA-F]+[ \t]+\*?/, ""); print h "  " $0}' \
        | LC_ALL=C sort | $LOCAL_SHA | awk '{print $1}')"
    rhash="$(sshcmd "sh -s -- $(quote "$DEST_DATA") $SIX_DIRS" <<'REMOTE' | tr -d ' \r\n'
cd "$1" || exit 1
shift
find "$@" -type f -exec sha256sum {} + \
    | awk '{h=$1; sub(/^[0-9a-fA-F]+[ \t]+\*?/, ""); print h "  " $0}' \
    | LC_ALL=C sort | sha256sum | awk '{print $1}'
REMOTE
)"
    if [ "$lcount" = "$rcount" ] && [ -n "$lhash" ] && [ "$lhash" = "$rhash" ]; then
        echo "OK        $DEST_DATA/  逐文件 sha256 清单一致：$lcount 个文件，清单摘要=$lhash"
    else
        echo "MISMATCH  $DEST_DATA/  本地 $lcount 文件 / 远端 $rcount 文件；本地清单=$lhash 远端清单=${rhash:-<missing>}" >&2
        VERIFY_FAIL=1
    fi
fi

if [ "$VERIFY_FAIL" -ne 0 ]; then
    echo "部署校验失败：存在 sha256 不一致或缺失的文件。" >&2
    exit 1
fi

echo "== 完成 =="
echo "PORTS=$PORTS  target=$TARGET"
if [ -n "$REFRESH_NOTE" ]; then
    echo "刷新提示：$REFRESH_NOTE"
fi
if [ "$WITH_DATA" -eq 0 ]; then
    echo "数据提示：未推送游戏数据；在设备 $DEST_DATA/ 放入正版六目录（${SIX_DIRS}）前，启动器会给出中文缺失提示并非 0 退出。"
fi
echo "未在设备上执行任何启动验证（本轮不部署）。"