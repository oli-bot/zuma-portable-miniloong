# Zuma Deluxe · MiniLoong Pocket 1 进度

更新时间：2026-12-26（Asia/Shanghai）。
状态词汇：implemented / built / host-verified / device-verified / blocked / not started；调研总项以 completed 表示文档完成，不代表移植完成。

## 当前状态

| 工作项 | 状态 | 证据 / 说明 |
| --- | --- | --- |
| 路线调研与候选实查 | completed | `RESEARCH.md`（2026-12-23）：最终采用 `kyle-sylvestre/PvZ-Portable@zuma` + `kyle-sylvestre/CircleShootApp`，不含任何游戏素材 |
| 上游源码固定与补丁导出 | implemented | PvZ-Portable `785d39089858b881ca1eb2ccb2c6794d87c89358`；CircleShootApp `7a6a24789ce5b622214d60019df0996c4c066973`；`patches/circleshootapp-miniloong.patch`（`tools/fetch-upstream.sh` 可一键拉取并应用） |
| 用户自备游戏数据 | 用户私有，不入库 | `properties/` `images/` `sounds/` `levels/` `music/` `fonts/` 六目录由用户从合法持有的 Zuma Deluxe 拷贝私有提供，只存在于本机与设备 SD 卡 |
| macOS host 构建 | built | `work/pvz-portable-zuma/build/zuma-portable.app`（Mach-O arm64），`evidence/build-probe-2026-12-24.md` |
| AArch64 静态音频依赖 | built | ogg 1.3.5 / vorbis 1.3.7 / mpg123 1.32.10 / libopenmpt 0.8.4 → `work/mlp1-deps`，`evidence/mlp1-deps-2026-12-24.md` |
| AArch64 交叉构建 | built | `dist/zuma-portable-mlp1/zuma-portable`（ELF aarch64，最高 GLIBC 2.38，音频依赖静态链接），`evidence/mlp1-build-2026-12-24.md` |
| LoongOS 启动器（`platforms/miniloong/祖玛.sh`） | device-verified | 六目录守卫、noexec 复制到 `/tmp/zuma-portable/` 执行、持久化 `PORTS/zuma-userdata/`（档案/存档跨启动保留）、Wayland+GLES2、PulseAudio、Loong Gamepad 映射（A/B 对调）、日志 `/tmp/ZumaLoong.log` |
| SSH 部署脚本（`tools/deploy-mlp1.sh`） | device-verified | `祖玛.sh` + 二进制 + README + `Imgs/祖玛.png` 逐文件 sha256 核对；`--with-data` 推六目录；`MLP_REFRESH=never` 默认 |
| PORTS 列表图标（`Imgs/祖玛.png`） | device-verified | 按 RoadRash 同名规则；源为自备正版原版应用图标 `祖玛传奇.ico`（256×256，与 Steam 官方 `common.icon` 石头「Z」一致）最邻近放大 2 倍到 512×512 透明 PNG（`platforms/miniloong/icon.png`，sha256 `aa7d27f9…`），部署脚本写入并 sha256 核对；2026-12-26 主人已在掌机 PORTS 列表目视确认新图标；详见 `evidence/ports-icon-2026-12-26.md` |
| 免键盘默认档案（`player`） | device-verified | 掌机无键盘，无用户档案时自动创建 `player` 跳过输入框；`users.dat`/`registry.regemu` 落盘并在重启动后加载 |
| 输入路由 | device-verified | 手柄输入由 `loong_input` 按“前端（`loong_pangu`）启动的会话”路由；**必须从掌机 PORTS 列表点“祖玛”启动**，SSH 后台拉起不受控（详见 `evidence/device-verified-2026-12-26.md`） |
| 手柄光标居中 | device-verified | `DrawAboveWidgets()` 手形光标从按钮左上角改为按钮中心绘制；主人确认测试通过 |
| 真机完整试玩 | device-verified | 2026-12-26 主人从 PORTS 列表启动并完整打完一局：手柄识别、资源加载 3.5–3.9s、主循环稳定、正常退出（exit_code=0）、输入不串扰 |

## 已知限制

- 游戏数据不由本项目分发，必须自备合法拷贝。
- 必须由前端 PORTS 列表启动；新条目未出现在列表时在设备上执行 `/etc/init.d/S50loong restart` 刷新前端。
- 音频输出未单独实测确认（启动器按 Diablo2/RoadRash 同款 PulseAudio 配置）。
- PORTS 图标已补齐并真机确认（`Imgs/祖玛.png`，官方石头「Z」原版应用图标放大版），见 `evidence/ports-icon-2026-12-26.md`。
- 设备 IP 为 DHCP 分配（验证时为 `192.168.31.99`），部署脚本按主机参数传入。

## 验证证据索引

- `evidence/build-probe-2026-12-24.md` — 候选调研、上游 commit、macOS host 构建
- `evidence/mlp1-deps-2026-12-24.md` — 静态音频依赖交叉编译
- `evidence/mlp1-build-2026-12-24.md` — AArch64 交叉构建与 ELF 检查
- `evidence/deploy-package-2026-12-24.md` — 启动器/部署/探测脚本与 dry-run
- `evidence/device-verified-2026-12-26.md` — 真机部署、完整试玩、输入路由修复、光标居中
- `evidence/ports-icon-2026-12-26.md` — PORTS 列表图标来源、规格与部署
