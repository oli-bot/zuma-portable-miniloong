# 可部署包记录 · 2026-12-24

本轮只产出「可部署包」（LoongOS 启动器、SSH 部署脚本、设备只读探测脚本与文档）。**设备离线，未连接设备、未部署、未在设备上执行任何脚本、未下载游戏数据、未 git commit**；所有改动仅限 `Zuma/` 内。

| 交付物 | 路径 | 状态 |
| --- | --- | --- |
| LoongOS 启动器 | `platforms/miniloong/祖玛.sh` | implemented；`bash -n` 通过；本机临时目录冒烟通过；未在设备执行 |
| SSH 部署脚本 | `tools/deploy-mlp1.sh` | implemented；`bash -n` 通过；`--dry-run` 通过；未连接设备 |
| 设备只读探测脚本 | `tools/probe-device-zuma.sh` | implemented；`bash -n` 通过；未在设备执行 |
| 本记录 | `evidence/deploy-package-2026-12-24.md` | — |

## 1. 包结构

本地仓库（只有脚本与说明，无任何游戏数据；`dist/`、`work/` 已被 `.gitignore` 忽略）：

```
Zuma/
├── platforms/miniloong/
│   └── 祖玛.sh                        LoongOS 启动器（755）
├── tools/
│   ├── deploy-mlp1.sh                 SSH 流式部署（755）
│   └── probe-device-zuma.sh           设备只读探测（755）
├── dist/zuma-portable-mlp1/
│   ├── zuma-portable                  AArch64 二进制（未重新构建；sha256 515866ed…f4995）
│   └── README.txt                     包说明
├── evidence/deploy-package-2026-12-24.md
├── PROGRESS.md / README.md
└── work/game/                         仅用户本地自备六目录时使用；不入库、不打包、不随脚本分发
```

设备 `PORTS` 目录（默认 `/mnt/sdcard/Roms/PORTS`，`MLP_PORTS_DIR` 可覆盖）：

```
/mnt/sdcard/Roms/PORTS/
├── 祖玛.sh                            启动器（basename 即菜单标题）
├── zuma-portable/
│   ├── zuma-portable                  二进制
│   └── README.txt
└── game/                              仅 --with-data 时推送（用户自备正版数据）
    ├── properties/resources.xml
    ├── images/  sounds/  levels/  music/  fonts/
```

- 不生成图标，也不写 `PORTS/Imgs/`：不使用 PopCap 美术生成图标，图标暂缺（后续可由用户自备）。
- 启动器也兼容 `PORTS/zuma-game/` 作为数据目录；二进制也兼容直接放在 `PORTS/zuma-portable`（文件）。

## 2. 启动器逻辑（`platforms/miniloong/祖玛.sh`）

- **GAMEDIR**：由 `$0` 解析脚本所在目录（`CDPATH= cd -- "$(dirname -- "$SELF")" && pwd`），不依赖 `BASH_SOURCE`，含中文/空格的路径均可。
- **二进制查找**：`$GAMEDIR/zuma-portable/zuma-portable` → `$GAMEDIR/zuma-portable`；都没有时打印中文提示并以 1 退出。
- **数据目录**：`$GAMEDIR/game`，不存在时兼容 `$GAMEDIR/zuma-game`；均不存在、六目录（`properties images sounds levels music fonts`）任一缺失、或缺少 `properties/resources.xml` 时，逐项打印中文缺失说明并以 1 退出，不会静默崩溃。
- **环境**（与 `Diablo2/platforms/miniloong/暗黑2.sh`、RoadRash 启动器一致）：
  - `SDL_VIDEODRIVER=wayland`、`SDL_VIDEO_WAYLAND_ALLOW_LIBDECOR=0`、`WAYLAND_DISPLAY=${WAYLAND_DISPLAY:-wayland-0}`、`XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/run}`。
  - `SDL_AUDIODRIVER=pulseaudio`、`PULSE_SERVER=${PULSE_SERVER:-unix:/tmp/pulse-socket}`。SDL2 的 PulseAudio 驱动名是 `pulseaudio`（`pulse` 不是 SDL2 的驱动名），按参考脚本设定并在此注明。
  - `HOME` / `XDG_CONFIG_HOME` / `XDG_DATA_HOME` 指向每次启动的 `/tmp` 临时目录，退出清理，避免向 TF 卡或 root 家目录写入未知文件（若真机确认游戏需要持久配置再调整）。
- **noexec 处理**：优先 `findmnt -n -o OPTIONS --target`，不可用时用 `awk` 解析 `/proc/mounts` 的最长匹配挂载点。选项含 `noexec` 时复制到 `/tmp/zuma-portable/zuma-portable` 并 `chmod 700` 再执行；无法判定时同样保守复制（出厂 LoongOS 的 TF 卡为 noexec）。文件系统允许执行时直接从原位置运行。
- **启动**：先 `cd "$data"`，保证相对路径 `properties/resources.xml` 可用；`"$run_bin" "$@" &` 后 `wait`，退出码原样返回；stdout/stderr 全部写入 `/tmp/ZumaLoong.log`（可用 `ZUMA_LOG_PATH` 覆盖），末尾记录 `exit_code=` 与退出说明，最后 `cat` 日志到终端。
- **信号**：`INT`/`TERM` 触发 `exit 130/143`，`EXIT` trap 终止子进程并清理临时目录。
- **手柄**：照抄 Diablo2 的可验证写法：
  `SDL_GAMECONTROLLERCONFIG="1900fe3c039900001399000002010000,Loong Gamepad,a:b1,b:b0,x:b2,y:b3,back:b8,guide:b10,start:b9,leftstick:b11,leftshoulder:b4,rightshoulder:b5,dpup:h0.1,dpdown:h0.4,dpleft:h0.8,dpright:h0.2,leftx:a0,lefty:a1,lefttrigger:b6,righttrigger:b7,crc:3cfe,"`
  即把印字 A（右，BTN_EAST）→ SDL `b1`、印字 B（下，BTN_SOUTH）→ SDL `b0`。上游引擎用 SDL A 发射/确认、SDL B 换球（`CircleShootApp.cpp` 的 `SDL_CONTROLLER_BUTTON_A` 分支 `StartFire()`，`B` 分支 `SwapBullets()`）。**GUID 是否匹配本机手柄、A/B 语义均待真机确认。**
- **解释器**：任务要求 `set -euo pipefail`，故 shebang 为 `#!/bin/bash`；需设备 LoongOS 提供 bash（若 PORTS 前端以 `sh 祖玛.sh` 调用而非执行 shebang，bash 语法会失败，属待真机确认项）。

## 3. 部署命令（`tools/deploy-mlp1.sh`）

```bash
# 只打印计划与本地 sha256，不连接设备、不写任何文件
tools/deploy-mlp1.sh --dry-run root@192.168.31.98

# 默认：安装 祖玛.sh、zuma-portable、README.txt；MLP_REFRESH=never，不重启前端
tools/deploy-mlp1.sh root@192.168.31.98

# 额外推送本地 work/game/ 的正版六目录（先做六目录 + resources.xml 守卫；不入库）
tools/deploy-mlp1.sh --with-data root@192.168.31.98

# 允许调用 RoadRash deploy-port.sh 触发菜单刷新（仅默认 PORTS 目录）
MLP_REFRESH=auto tools/deploy-mlp1.sh root@192.168.31.98
```

- 环境变量：`MLP_SSH_PORT`（默认 `2222`）、`MLP_PORTS_DIR`（默认 `/mnt/sdcard/Roms/PORTS`）、`MLP_REFRESH`（`never` 默认 / `auto`）。
- 流程：`ssh` 预检 PORTS 存在 → 本地临时目录整理 `zuma-portable/{zuma-portable,README.txt}`（`never` 时连同 `祖玛.sh`）→ `COPYFILE_DISABLE=1 tar --no-xattrs -cf - | ssh … tar -xf -` 流式解到 `$PORTS/.zuma-deploy.staging` → 设备端 `mv` 覆盖到目标路径并 `chmod 755`、清理暂存目录、`sync`。
- `--with-data`：校验 `work/game/` 六目录与 `properties/resources.xml`、FAT32 单文件 4 GiB 上限；直接 `tar | ssh tar -xf - -C "$PORTS/game"` 流式推送，不在仓库内打包或保留任何归档。
- 校验：`祖玛.sh`、`zuma-portable`、`README.txt` 逐文件本地/远端 `sha256sum` 比对；数据为「逐文件 sha256 清单」——两侧归一并按字节序排序后对比清单摘要及文件数（清单摘要一致即每个文件的 sha256 与路径一致）。任一不一致即非 0 退出。
- 刷新：`MLP_REFRESH=never` 不重启前端（新条目由下次 PORTS 扫描/重启/重新插卡出现）；`auto` 且 `PORTS` 为默认目录且存在 `../RoadRash/platforms/miniloong/deploy-port.sh` 时，用 ssh 安全选项 shim 调用它以暂存安装启动器并按 `auto` 规则刷新；脚本不存在、目录被 `MLP_PORTS_DIR` 覆盖或调用失败时回退为直接上传启动器并提示手动刷新。
- 不删除设备其他文件：只写上述目标文件与自有暂存路径（`.zuma-deploy.staging`、`.zuma-launcher.staging`，用完即删）。

### `--dry-run` 实际输出（2026-12-24 本机）

```
== 部署计划（--dry-run：不连接设备，不写入任何文件） ==
target:   root@192.168.31.98 (ssh port 2222)
PORTS:    /mnt/sdcard/Roms/PORTS
refresh:  never

将安装/覆盖的文件（逐文件 sha256 核对）:
  launcher platforms/miniloong/祖玛.sh -> /mnt/sdcard/Roms/PORTS/祖玛.sh
           sha256 087a0ff14243efd73f13e8e43dd189b093245c7c160dd19d9f2e8bf52e240fbd
  binary   dist/zuma-portable-mlp1/zuma-portable -> /mnt/sdcard/Roms/PORTS/zuma-portable/zuma-portable
           sha256 515866ed853697c9ccecd932fce51900da0f317a7c037acf7309b6ddd70f4995
  readme   dist/zuma-portable-mlp1/README.txt -> /mnt/sdcard/Roms/PORTS/zuma-portable/README.txt
           sha256 6b0176f02c7d0568b4ff25a40adb0188079ff5f8cb5f39299e615c2cde51e3f9
  [data]   未启用 --with-data：不读取、不推送 work/game/（游戏数据绝不入库、不打包）

刷新方式:
  MLP_REFRESH=never（默认）：不重启 LoongOS 前端；新条目由下次 PORTS 扫描出现
  （重启设备或重新插卡），之后可对同名的 祖玛.sh 直接覆盖更新。

不删除设备上的其他文件；远端暂存目录为 /mnt/sdcard/Roms/PORTS/.zuma-deploy.staging（用完即删）。
（dry-run 结束，未连接设备）
```

## 4. 探测命令（`tools/probe-device-zuma.sh`）

```bash
tools/probe-device-zuma.sh root@192.168.31.98
# 或指定 SSH 端口：MLP_SSH_PORT=2222 tools/probe-device-zuma.sh root@192.168.31.98
```

- 只读（远端以 `sh -s` 执行 POSIX 脚本，不写设备文件），输出写到本机 `evidence/zuma-probe-<YYYY-MM-DD>.txt`（脚本内 `date +%F` 生成）。
- 内容：`uname -a` / `/etc/os-release`；`ldd --version` 与 `/lib/ld-linux-aarch64.so.1 --version`；在 `/usr/lib`、`/lib`（另含 `/usr/lib64`、`/lib64`、`*/aarch64-linux-gnu`）检查 `libpng16.so.16`、`libjpeg.so.8`、`libz.so.1`、`libSDL2-2.0.so.0`、`libGLESv2.so.2`、`libEGL.so.1`（附 `libstdc++.so.6` 参考）并列出 `ls -l`；`ls -la /dev/input`；`/proc/bus/input/devices` 摘要（`N: Name`、`H: Handlers`、`B: EV`）；另附 `/mnt/sdcard` 挂载选项、`/mnt/sdcard/Roms/PORTS` 是否存在、`pidof loong_pangu` 供部署时参考。
- 探测失败（ssh 不可达等）时仍把错误写入该输出文件，并以非 0 退出。

## 5. 本机验证记录（未在设备执行）

- `bash -n platforms/miniloong/祖玛.sh`、`bash -n tools/deploy-mlp1.sh`、`bash -n tools/probe-device-zuma.sh`：全部退出码 0。
- `tools/deploy-mlp1.sh --dry-run`：退出码 0，输出见上。`MLP_REFRESH=auto … --dry-run` 正确识别 RoadRash `deploy-port.sh` 并说明调用方式。
- `tools/deploy-mlp1.sh --dry-run --with-data`：因本机无 `work/game/`，按预期报中文错误并退出 1（未创建/未读取任何数据）。
- 启动器临时目录冒烟（把脚本复制到 `/tmp/zuma-launcher-test.*`，仅放占位文件，**未运行真实二进制、未使用任何游戏数据**）：
  - 无二进制 → 中文提示，退出 1；
  - 有二进制无数据 → 中文提示，退出 1；
  - 数据不完整（缺目录/resources.xml）→ 中文提示，退出 1；
  - 六目录齐全 + 占位脚本退出 3 → 启动器进入数据目录（日志 `cwd=…/game`）、参数透传、退出码 3 原样返回，日志末尾有 `exit_code=3`；
  - 仅 `zuma-game/` 存在 → 正确选用 `…/zuma-game`。
  - macOS 无 `findmnt`/`/proc/mounts`，冒烟中走了「无法判定 → 保守复制到 `/tmp/zuma-portable/`」分支，符合预期；测试后已删除 `/tmp/zuma-portable`。
- 部署脚本本机模拟（`PATH` 前置一个把远端命令交给本机 `sh -c` 执行的假 `ssh`，`MLP_PORTS_DIR` 指向 `/tmp` 临时目录，**未连接任何设备**）：
  - `MLP_REFRESH=never` 首次部署与重复部署两次均退出 0：`tar` 流式上传 → `.zuma-deploy.staging` → `mv` 到 `PORTS/祖玛.sh`、`PORTS/zuma-portable/{zuma-portable,README.txt}` → 三文件 sha256 全部 `OK`；`祖玛.sh` 在 "设备端" `bash -n` 通过。
  - 模拟中发现并修复：目标子目录 `PORTS/zuma-portable/` 未预先 `mkdir -p` 导致 `mv` 报 No such file or directory；现已在上传前创建。
  - `--with-data` 分支（含数据 tar 流式推送与逐文件清单核对）**未做端到端执行**（缺正版数据）；仅完成本地守卫与参数检查（`--dry-run --with-data` 无 `work/game/` 时报错退出 1）。临时目录与模拟文件均已清理。
- **未在设备执行**：设备 `192.168.31.98:2222` 离线；未运行 `deploy-mlp1.sh`（非 dry-run）与 `probe-device-zuma.sh`，无任何 device-verified 结论。

## 6. 待真机确认项

| 项 | 现状 / 风险 | 确认方法 |
| --- | --- | --- |
| 动态库 | `libpng16.so.16`、`libjpeg.so.8`、`libz.so.1` 链接自交叉 sysroot，设备是否存在未知；`libSDL2-2.0.so.0` 设备为官方 2.28.5 Wayland 版，而构建 sysroot 是 KMSDRM-only，ABI 兼容性未验证；Wayland/GLES2 运行期还需 `libGLESv2.so.2`、`libEGL.so.1`；`libstdc++.so.6` 需 ≥ GLIBCXX_3.4.29；glibc 需 ≥ 2.38 | `tools/probe-device-zuma.sh` 输出中 FOUND/MISSING 与 `ldd --version`；启动器日志里的 `ld-linux --list` 结果 |
| Wayland | `SDL_VIDEODRIVER=wayland` + `SDL_VIDEO_WAYLAND_ALLOW_LIBDECOR=0` 在 960×720 上的窗口尺寸、无边框交互、是否需改为窗口化参数 | 启动日志 + 抓屏/肉眼确认 |
| 音频 | `SDL_AUDIODRIVER=pulseaudio`、`PULSE_SERVER=unix:/tmp/pulse-socket` 是否与 Diablo2/RoadRash 一样可用 | 启动日志与实机声音 |
| 手柄 | GUID `1900fe3c039900001399000002010000` 是否为本机手柄；A/B 对调后物理 A=发射/确认、B=换球是否符合预期；左摇杆瞄准（引擎 `leftx/lefty a0/a1`）、Start 打开选项菜单、十字键菜单焦点均未实测 | 实机试玩，必要时用 `SDL_GAMECONTROLLERCONFIG` 调整并记录 |
| 数据目录 | 游戏按 CWD 相对路径读取 `properties/resources.xml`；设备上 `$PORTS/game/` 与 `$PORTS/zuma-game/` 的识别、六目录大小写与完整性 | 放入正版数据后看启动日志 `data: …` / `cwd=…` 与首屏 |
| noexec / `/tmp` | TF 卡实际挂载选项；`/tmp` 是否有足够空间（二进制 4.6 MB）且允许执行 | 探测输出里的 `/mnt/sdcard` 挂载行；启动日志 `run_bin:` |
| 菜单刷新 | `MLP_REFRESH=never` 时新条目何时出现；`auto` 时 RoadRash `deploy-port.sh` 要求 `loong_pangu` 运行且 `/mnt/sdcard` 已挂载，失败会回退直接上传并提示手动刷新 | 设备上线后先 `--dry-run`，再 `never`，需要时 `auto` 并观察前端 PID/缓存 |
| 解释器与 HOME | 启动器需 bash；`HOME` 指向临时目录，退出即清，若游戏需要持久配置/存档需改为 PORTS 下持久目录 | 启动日志与实机退出后检查 |
| 图标 | 暂缺（不使用 PopCap 美术生成图标） | 用户可自备放入 `PORTS/Imgs/` |

## 7. 约束核对

- 未修改 `dist/zuma-portable-mlp1/zuma-portable`（sha256 仍为 `515866ed853697c9ccecd932fce51900da0f317a7c037acf7309b6ddd70f4995`），未重新构建。
- 未复制/下载任何商业素材或游戏数据；`work/game/` 不存在，仓库内无六目录内容。
- 未生成任何图标。
- 未 `git commit`；仅写 `Zuma/` 内文件（`platforms/miniloong/祖玛.sh`、`tools/deploy-mlp1.sh`、`tools/probe-device-zuma.sh`、`evidence/deploy-package-2026-12-24.md`、`PROGRESS.md`、`README.md`）。
- 未在设备上部署或执行。

## 8. 脚本 sha256（2026-12-24 本机）

```
087a0ff14243efd73f13e8e43dd189b093245c7c160dd19d9f2e8bf52e240fbd  platforms/miniloong/祖玛.sh
a49e889b5e5ef15f3d4d68b5b23ea60c1742d86f57f82a8a37cba851667149c0  tools/deploy-mlp1.sh
84c708e095a36fd731119bb61cea04e271a865a29756381897b3b10b8683166c  tools/probe-device-zuma.sh
```