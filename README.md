# Zuma Deluxe · MiniLoong Pocket 1 移植

把 PopCap《Zuma Deluxe》带到 **MiniLoong Pocket 1（LoongOS，RK3566 / AArch64）** 的非官方开源移植项目。

基于两个开源上游：

| 上游 | 固定 commit | 许可 |
| --- | --- | --- |
| [kyle-sylvestre/PvZ-Portable](https://github.com/kyle-sylvestre/PvZ-Portable)（`zuma` 分支，SexyAppFramework / SDL2 / GLES2 底座） | `785d39089858b881ca1eb2ccb2c6794d87c89358` | LGPL-3.0-or-later（`COPYING` 为 GPL-3.0，框架部分另有 PopCap Games Framework License） |
| [kyle-sylvestre/CircleShootApp](https://github.com/kyle-sylvestre/CircleShootApp)（游戏逻辑，放入 `src/CircleShoot`） | `7a6a24789ce5b622214d60019df0996c4c066973` | 反编译源码 as-is + 修改部分 MIT，另附 PopCap Framework License |

> **本项目不是 PopCap Games、Electronic Arts 或任何原权利人的官方产品，也未获其背书。**
> 仓库**不包含任何游戏数据或素材**（图片、音频、字体、关卡、程序文件等；唯一例外是应主人要求加入的 PORTS 图标 `platforms/miniloong/icon.png`，见下），
> 玩家必须自备从**合法购买**的 Zuma Deluxe 拷贝中取得的六个目录：
> `properties/`、`images/`、`sounds/`、`levels/`、`music/`、`fonts/`。
> 游戏数据不入库、不打包、不随构建产物分发。

## 状态：device-verified

2026-12-26 在 MiniLoong Pocket 1（LoongOS 1.4.0.52，RK3566 / AArch64，Wayland 960×720，原厂 SDL2 2.28.5）真机验证通过：

- 从掌机 PORTS 列表点“祖玛”启动、手柄识别、资源加载（约 3.5–3.9s）、主循环稳定运行；
- 主人使用手柄完整打完一局，确认无输入串扰、按钮光标居中；
- 正常退出（exit_code=0），用户档案/存档持久化保留；
- PORTS 列表显示官方石头「Z」图标（`Imgs/祖玛.png`，主人目视确认）。

完整证据见 [`evidence/device-verified-2026-12-26.md`](evidence/device-verified-2026-12-26.md)，逐项状态见 [`PROGRESS.md`](PROGRESS.md)。

## MiniLoong 适配内容

补丁 [`patches/circleshootapp-miniloong.patch`](patches/circleshootapp-miniloong.patch)（在 `src/CircleShoot` 内 `git apply`）：

1. **免键盘默认档案**：掌机没有键盘，无用户档案时自动创建默认档案 `player`，跳过创建用户的文本输入框。
2. **手柄光标居中**：手柄选择按钮时的手形光标原先绘制在按钮左上角（宽按钮上偏到最左边），改为按按钮中心居中绘制。
3. **窗口激活＋输入独占（兜底）**：启动后调用 `SDL_RaiseWindow` + `SDL_SetWindowGrab`。
4. **PORTS 列表图标**：`platforms/miniloong/icon.png`（512×512 透明底，官方石头「Z」）部署为
   `PORTS/Imgs/祖玛.png`，与入口脚本 `祖玛.sh` 同名：

   <img src="platforms/miniloong/icon.png" width="160" alt="祖玛 PORTS 图标">

启动器 [`platforms/miniloong/祖玛.sh`](platforms/miniloong/祖玛.sh)：

- 数据目录 `PORTS/game/`（六目录；兼容 `PORTS/zuma-game/`），缺失时中文提示并退出 1；
- 用户数据持久化到 `PORTS/zuma-userdata/`（`HOME`/`XDG_*` 指向），档案与存档跨启动保留；
- PORTS 分区是 `noexec`：自动把二进制复制到 `/tmp/zuma-portable/` 再执行；
- Wayland + GLES2、PulseAudio、原厂 Loong Gamepad 映射（按 GUID 对调 A/B）；
- 日志 `/tmp/ZumaLoong.log`。

> **重要：请从掌机屏幕的 PORTS 列表点“祖玛”启动。**
> LoongOS 的手柄输入由 `loong_input` 按“前端（`loong_pangu`）启动的会话”路由；
> 通过 SSH 后台拉起的进程不受控，手柄事件会同时进入游戏和后台列表，导致误触其他项目。
> 新部署后如果列表里没有“祖玛”，在设备上执行 `/etc/init.d/S50loong restart` 刷新前端
> （SSH 会短暂断连，稍候恢复）。

## 目录结构

```
README.md            本文件
PROGRESS.md          逐项进度与状态
RESEARCH.md          2026-12-23 路线调研记录（历史材料）
patches/             对上游 CircleShootApp 的移植补丁（git apply，路径 source/CircleShoot/…）
platforms/miniloong/ LoongOS 启动器 祖玛.sh、PORTS 图标 icon.png（512×512，见下）
tools/               上游拉取、AArch64 交叉构建、SSH 部署、设备探测脚本
evidence/            调研、构建、部署、真机验证证据
```

## 构建

### 1. 拉取上游源码并应用补丁

```bash
tools/fetch-upstream.sh
# 等价于：
#   git clone --branch zuma https://github.com/kyle-sylvestre/PvZ-Portable.git work/pvz-portable-zuma
#   git -C work/pvz-portable-zuma checkout 785d39089858b881ca1eb2ccb2c6794d87c89358
#   git clone https://github.com/kyle-sylvestre/CircleShootApp.git work/pvz-portable-zuma/src/CircleShoot
#   git -C work/pvz-portable-zuma/src/CircleShoot checkout 7a6a24789ce5b622214d60019df0996c4c066973
#   git -C work/pvz-portable-zuma/src/CircleShoot apply patches/circleshootapp-miniloong.patch
```

### 2. 主机（macOS / Linux）编译

按上游 `BUILD-ZUMA.md`：`bash scripts/create_flat_directory.sh` 后
`cmake -S . -B build -DCMAKE_BUILD_TYPE=Release && cmake --build build -j4`。
macOS 需要 SDL2、libvorbis、libopenmpt 等依赖（本机实测见 `evidence/build-probe-2026-12-24.md`）。

### 3. AArch64 交叉构建（MiniLoong Pocket 1）

依赖 Podman 及镜像 `ghcr.io/utility-muffin-research-kitchen/mlp1-toolchain:latest`：

```bash
tools/build-mlp1-deps.sh   # 交叉编译静态音频依赖 ogg/vorbis/mpg123/openmpt 到 work/mlp1-deps
tools/build-mlp1-game.sh   # 交叉编译本体 → dist/zuma-portable-mlp1/zuma-portable（ELF aarch64）
```

记录见 `evidence/mlp1-deps-2026-12-24.md`、`evidence/mlp1-build-2026-12-24.md`。

## 部署到掌机

设备目录布局：`PORTS/祖玛.sh`、`PORTS/zuma-portable/zuma-portable`、`PORTS/zuma-portable/README.txt`、
`PORTS/Imgs/祖玛.png`（PORTS 列表图标，与启动器同名）；游戏数据放在 `PORTS/game/`（六目录）。
**数据只放在本机与设备私有位置，不入库、不上传。**

> **关于图标**：LoongOS PORTS 列表按入口脚本 basename 匹配同名 `Roms/PORTS/Imgs/<basename>.png`。
> 本仓库的 `platforms/miniloong/icon.png` 是主人自备正版拷贝里的原版应用图标（`祖玛传奇.ico`，256×256，
> 与 Steam 官方 `common.icon` 的橙红石头「Z」一致）最邻近放大到 512×512 透明 PNG；这是应主人要求、
> 参照 RoadRash（暴力摩托）做法加入的**唯一一枚图标例外**（版权归原权利人），其余游戏素材仍不入库。
> 详见 `evidence/ports-icon-2026-12-26.md`。

```bash
# 只读探测设备前提（动态库、glibc、/dev/input、sdcard 挂载）
tools/probe-device-zuma.sh root@<device>

# 部署启动器、二进制与 README（默认 MLP_REFRESH=never，不重启前端）
tools/deploy-mlp1.sh root@<device>

# （可选）把本地 work/game/ 下的自备六目录推到设备 PORTS/game/ 并逐文件核对
tools/deploy-mlp1.sh --with-data root@<device>
```

- 环境变量：`MLP_SSH_PORT`（默认 2222）、`MLP_PORTS_DIR`（默认 `/mnt/sdcard/Roms/PORTS`）。
- 部署后回到掌机屏幕的 PORTS 列表点“祖玛”启动；列表未刷新时 SSH 执行 `/etc/init.d/S50loong restart`。
- 部署脚本逐文件 sha256 核对，不删除设备上其他文件。

## 许可与致谢

- 底座与上游游戏逻辑遵循各自原许可证（见上表及上游仓库内的 `LICENSE` / `COPYING`
  / `PopCap Framework License.txt` / `Other Licenses.txt`）。
- 本仓库新增的补丁、启动器、工具脚本与文档以 **LGPL-3.0-or-later** 提供（`LICENSE`），
  并遵循上游各组件的原有许可；补丁分发前请连同上游许可证一并遵守。
- 感谢 `kyle-sylvestre`（PvZ-Portable `zuma` 分支、CircleShootApp）以及
  `wszqkzqk/PvZ-Portable`、`alula/CircleShootApp` 等上游作者的开源工作。
- 本项目仅供学习与跨平台移植技术研究，非商业用途；请支持正版游戏。
