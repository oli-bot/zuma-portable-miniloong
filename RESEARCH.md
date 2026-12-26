# Zuma Deluxe 移植调研（MiniLoong Pocket 1 / RK3566）

> 注：本文件是 2026-12-23 调研阶段的历史记录，其中“blocked”等结论已被后续实现取代；最终路线、补丁与真机结果见 `README.md`、`PROGRESS.md` 与 `evidence/device-verified-2026-12-26.md`。文中如出现 `../Diablo2/…` 等相对路径为原工作区引用，独立仓库中不存在。

核查日期：2026-12-23（Asia/Shanghai）。本轮只做 host 侧只读调研；HTTP 状态、`git ls-remote` 和公开文件正文均为当日实查。没有实机、编译或运行证据的项目明确标为「未核实」，不把 README 声明当成本机验证结果。

## 结论（先说）

**严格的 Zuma Deluxe 原生移植当前 blocked，不应直接拉取任何候选开始构建。** 推荐采用“两闸门”路线：先取得可访问、授权清楚且不夹带商业素材的源码底座，再由用户从合法购买拷贝私有自备数据；二者都通过后才做 host 构建。

具体优先级：

1. **先请用户提供 `abduznik/ZumaPortable` 的新地址、归档或作者授权线索。** 原 URL 当前 404，背景中关于 LGPL-3.0、PvZ-Portable/SexyAppFramework、ARM64 和手柄支持的描述全部未核实，不能作为立项依据。
2. 若首选无法恢复，**条件性评估 `GalaxyShad/Zuma-Deluxe-HD` 的 MIT 源码层**：只获取源码与必要开源依赖，明确排除上游 `content/`；先验证用户原版数据与资源清单的兼容性，再决定是否投入。它不是“下载即可合规构建”的现成路线。
3. `CircleShootApp-linux` 仅保留为输入、资源和 Linux 适配的技术参考；在整个游戏逻辑授权澄清前不作为可再分发底座。若用户接受“相似玩法而非 Zuma Deluxe 移植”，`zaz` 才是授权较清楚的独立备选。

## 1. 固定目标约束

以下来自本次任务给定，不是本轮设备实测：

- 目标机：MiniLoong Pocket 1，RK3566 / AArch64 Cortex-A55。
- 系统：LoongOS 1.4.0.52（Buildroot），glibc 2.38，官方 SDL2 2.28.5。
- 显示：Wayland，960×720；GLES2 / Mali-G52；1 GB 内存。
- 输入：无触屏、无鼠标，只有方向键/左摇杆、ABXY、Start/Select 等实体手柄输入。依赖鼠标指针、移动或点击的实现必须承担输入层与菜单状态机改造成本。
- 设备 `192.168.31.98:2222` 当前离线；本轮没有设备验证。
- 文档组织参照 [`../Diablo2/RESEARCH.md`](../Diablo2/RESEARCH.md)、[`../Diablo2/PROGRESS.md`](../Diablo2/PROGRESS.md)、[`../Diablo2/README.md`](../Diablo2/README.md)；状态词使用 implemented / built / host-verified / device-verified / blocked / not started。参考文件只读，未修改 RoadRash 或 Diablo2。
- 法律红线：引擎与商业数据分离；不下载、复制、提交任何商业游戏数据或素材。用户只能用自己合法购买的拷贝在本机私有位置提供数据，数据不随源码或构建产物分发。

## 2. 候选实查矩阵

| 候选 | 2026-12-23 访问与版本 | LICENSE 实际内容 | 数据/素材实际情况 | 结论 |
| --- | --- | --- | --- | --- |
| [`abduznik/ZumaPortable`](https://github.com/abduznik/ZumaPortable) | 项目页 HTTP 404；`git ls-remote` 返回 Repository not found；默认分支和 commit 无法取得。[`LICENSE`](https://github.com/abduznik/ZumaPortable/blob/master/LICENSE) 也 HTTP 404 | 无法读取，LGPL-3.0 **未核实** | 六个目录自备、无内置下载等均**未核实** | 原首选不可用；不能假定它仍存在或公开 |
| [`GalaxyShad/Zuma-Deluxe-HD`](https://github.com/GalaxyShad/Zuma-Deluxe-HD) | `master`，HEAD `b05dc190daa4bada7b27d1d7cff31bb2eeff8070`（`b05dc190`），`git ls-remote` 成功 | [`LICENSE`](https://github.com/GalaxyShad/Zuma-Deluxe-HD/blob/master/LICENSE) HTTP 200，正文是 MIT，Copyright 2023 GalaxyShad | [`README`](https://github.com/GalaxyShad/Zuma-Deluxe-HD/blob/master/README.md) 明写 `content` 中全部 assets 属 PopCap/EA；仓库树实有 `content/` | 代码可作条件性参考；上游整树含商业素材，禁止原样引入 |
| [`hcsubser/CircleShootApp-linux`](https://github.com/hcsubser/CircleShootApp-linux) | `main`，HEAD `9a0bc173f947b6f9d1d5f25d320da2baade678e8`（`9a0bc173`），`git ls-remote` 成功 | 顶层没有统一项目 LICENSE；[`README`](https://github.com/hcsubser/CircleShootApp-linux/blob/main/Readme.md) 写 `/CircleShootApp/` 游戏源码 as-is、仅“修改”为 MIT；[`LICENSE-fcaseopen.txt`](https://github.com/hcsubser/CircleShootApp-linux/blob/main/LICENSE-fcaseopen.txt) 是 Keith Bauer 的 MIT，只覆盖该组件；[`PopCap Framework License.txt`](https://github.com/hcsubser/CircleShootApp-linux/blob/main/PopCap%20Framework%20License.txt) 是框架 1.1 许可证 | README 要求从自己的原版拷贝复制 `fonts/images/levels/music/properties/sounds` 六目录；声明反编译项目不含 assets | 数据分离较好，但整个游戏逻辑授权不清，暂不作主路线 |
| [`alula/CircleShootApp`](https://github.com/alula/CircleShootApp/) | `master`，HEAD `165d0fd30d977da7ad5ee6efe128d8af2178713b`（`165d0fd`）；页面 HTTP 200 | 本轮未找到可据以覆盖全部游戏逻辑的明确授权，故为**未核实** | 是 CircleShootApp-linux 所述反编译来源 | 只用于追溯来源，不降低授权风险 |
| [`zaz`（SourceForge）](https://sourceforge.net/projects/zaz/) | 项目页和[`代码页`](https://sourceforge.net/p/zaz/code/) HTTP 200；代码工具是 SVN，网页标题显示 r154，不是 Git commit | [`COPYING`](https://sourceforge.net/p/zaz/code/HEAD/tree/COPYING?format=raw) HTTP 200，为 GNU GPL v3；[`README`](https://sourceforge.net/p/zaz/code/HEAD/tree/README?format=raw) 写 GPL-3.0-or-later | [`data/copyright.txt`](https://sourceforge.net/p/zaz/code/HEAD/tree/data/copyright.txt?format=raw) 分别列音乐 CC-BY-SA 3.0、字体现行许可和作者 GPLv3 素材；不要求 Zuma 原版数据 | 合法独立的相似玩法游戏，不是 Zuma Deluxe 引擎或数据兼容层 |

补充核查：`https://api.github.com/users/abduznik/repos?per_page=100` 当日 HTTP 200 且返回空数组。这只能说明当前没有公开仓库，不能据此判断项目是删除、改名还是转为私有。

## 3. 首选 ZumaPortable：哪些要求仍待核实

任务背景称该项目基于 PvZ-Portable 的 SexyAppFramework 重实现、LGPL-3.0、需要六个原版数据目录、支持手柄及 Linux/Android ARM64。由于仓库与 LICENSE 均 404，本轮无法核实以下任何一项：

- 默认分支、最新 commit、真实许可证正文和授权覆盖范围；
- CMakeLists 中 SDL2、libopenmpt、libpng、libjpeg 等依赖及版本；
- 是否已有 AArch64/ARM Linux 工具链或 CI；
- 手柄/键盘输入实现、命令行参数；
- 是否内置联网、更新器或数据下载；
- 六个目录的具体版本、文件名和大小写兼容性。

因此本文件不会把这些背景描述写成“已支持”。恢复原仓库或可验证归档后，应逐项重查并固定 commit。

## 4. 可访问候选的技术证据

### 4.1 GalaxyShad/Zuma-Deluxe-HD（条件性源码候选）

当日读取的 [`CMakeLists.txt`](https://github.com/GalaxyShad/Zuma-Deluxe-HD/blob/master/CMakeLists.txt) 与 README 显示：

- CMake 最低 4.0；目标是 `ZumaHD`，源码为 C/C++。
- SDL2、Expat、libogg、libvorbis 作为子模块构建；stb_image、miniaudio 和 libopenmpt 源码位于 `thirdparty`。
- 链接目标包括 `SDL2::SDL2`、`expat`、`vorbisfile`、`libopenmpt`；Linux 另链接 Threads、`m` 和 `${CMAKE_DL_LIBS}`。
- 构建后自动把上游 `content/` 复制到输出目录。本项目若继续，必须先移除这条素材复制逻辑及所有商业素材路径，不能执行上游默认构建流程。
- README 声明 Windows x86_64、macOS M1 ARM 和 Linux x86_64 已有人测试；**Linux AArch64、Wayland 和 GLES2 未核实**。
- `src/Application.c` 实查只处理 `SDL_QUIT` 和左右 `SDL_MOUSEBUTTONDOWN`；未看到 SDL GameController 输入。`src/main.c` 接收 `argc/argv` 但不解析，**无已实现的命令行选项**。
- `src/global/Engine.c` 使用 `SDL_CreateRenderer(... SDL_RENDERER_ACCELERATED | SDL_RENDERER_PRESENTVSYNC)` 和逻辑尺寸；窗口同时带 `SDL_WINDOW_OPENGL`。stock SDL2/Wayland 下实际渲染驱动未运行验证。

输入适配代价：**中等且是必需项**。至少要加入 SDL GameController 初始化/GUID 映射、摇杆角度与死区、A 发射、B 换球、Start 暂停，以及菜单焦点导航、确认/返回和退出；仅把摇杆模拟成鼠标会保留指针操作的弱手感，不作为最终方案。

### 4.2 CircleShootApp-linux（技术参考，不作为已授权底座）

- [`CMakeLists.txt`](https://github.com/hcsubser/CircleShootApp-linux/blob/main/CMakeLists.txt) 实查要求 ZLIB、JPEG、PNG、SDL2、GLEW，并构建 SDL-Mixer-X；最终还链接 openmpt、mpg123、桌面 `GL`、vorbis/ogg 等。README 另列 libjpeg、libpng、SDL2、GLEW、ogg/vorbis。
- 使用 OpenGL 而非 DirectX，但它是桌面 GL + GLEW，不等于 Mali-G52 的 GLES2；渲染移植成本未核实。
- `CircleShoot/Board.cpp` 实查以 `MouseMove` 计算炮台角度，以 `MouseDown` 发射/换球，菜单也使用按钮 widget；**没有现成的实体手柄完整操作证据**。
- `CircleShoot/Main.cpp` 实查支持 `--help` 和 `--configdir DIR`，其他参数报 Unknown arguments。
- 本轮未做全仓网络审计；是否联网/下载数据标为**未核实**。这不影响当前因授权问题暂停采用的结论。
- README 记录 Linux 下有大小写、部分 OGG 和字体阴影问题；用户数据转换或改名只能在私有副本进行，不能形成再分发素材包。

### 4.3 zaz（仅独立替代）

[`configure.ac`](https://sourceforge.net/p/zaz/code/HEAD/tree/configure.ac?format=raw) 实查依赖 SDL（旧式 `sdl` pkg-config 模块）、SDL_image、vorbis、theora、FTGL 和桌面 OpenGL/GL 头文件。它与 LoongOS 的 SDL2/GLES2 有直接代差，仍需图形和输入移植；并且玩法、关卡和素材不是 Zuma Deluxe，不能用“Zuma 已移植”描述它。

## 5. 与 LoongOS 的差距清单

| 领域 | 差距与必须完成的工作 | 当前证据状态 |
| --- | --- | --- |
| 源码与授权 | 首选不可访问；GalaxyShad 必须剥离 `content`；CircleShoot 整个游戏逻辑授权待澄清 | 已实查，尚未解除阻塞 |
| 数据 | 用户私有提供正版六目录；建立版本/路径/大小写清单和缺失即失败守卫；严禁入库 | 数据 blocked；兼容未核实 |
| 交叉编译 | 固定上游 commit，准备外部 AArch64 Buildroot sysroot/toolchain 参数；本轮不安装任何工具链 | not started；工具链可用性未核实 |
| SDL2 | 优先复用官方 SDL2 2.28.5，避免无必要地静态捆绑另一版本；检查 GameController 数据库 | API 静态实查；运行未核实 |
| 图形 | Wayland 960×720 下验证 SDL renderer/GLES2；桌面 GL/GLEW/FTGL 路线不能直接当作 GLES2 | 未编译、未运行 |
| 分辨率 | Zuma 经典 4:3 可尝试 640×480 逻辑画面等比至 960×720；HD 16:9 布局不能假定无黑边/裁切 | 仅方案，未核实 |
| 手柄 | 原生角度控制、发射/换球、暂停、菜单焦点、确认/返回、安全退出；记录实际 GUID | 未实现；输入适配为必需 |
| 音频 | 按选定底座交叉构建 libopenmpt/vorbis 等；验证混音线程和延迟 | 未核实 |
| 内存/存储 | 1 GB 下记录峰值 RSS、资源加载时间；私有数据不进入仓库 | 未核实 |
| 设备 | 离线，不能部署或验证 | blocked |

## 6. 风险

1. **授权风险最高**：MIT/PopCap Framework/MIT-for-component 不能自动覆盖反编译游戏逻辑或商业素材；GitHub 的许可证识别也不能替代正文。
2. **首选消失风险**：404 使所有任务背景中的技术优点不可复核；不要根据项目名推断功能。
3. **素材污染风险**：GalaxyShad 默认构建会复制 `content`。未来必须采用源码稀疏获取/清单排除和 Git 检查，防止商业素材进入工作区或提交。
4. **输入风险**：两个 Zuma 重实现候选都呈鼠标中心设计；只模拟指针会在瞄准、菜单与退出上留下明显体验问题。
5. **图形风险**：CircleShoot/zaz 的桌面 OpenGL 与目标 GLES2 不等价；GalaxyShad 虽用 SDL2 renderer，也没有目标机证据。
6. **数据版本风险**：不同 Zuma Deluxe 版本的文件名、大小写、音频编码和 HD 重制资源可能不兼容。
7. **性能风险**：1 GB 内存和 Mali-G52 是否足够只能由真实构建与真机数据验证，本轮不估帧率。

## 7. 下一步可执行但带闸门的构建计划

本轮不执行编译，以下是后续顺序；任何闸门失败即停止，不切换为偷偷带素材的方案：

1. **来源闸门**：取得 ZumaPortable 可验证地址并重新核查全部首选项；否则由用户确认是否接受 GalaxyShad 的“MIT 源码 + 私有数据兼容验证”条件路线。
2. **清洁源码闸门**：固定 commit，只取代码、构建文件和必要开源依赖；建立允许路径清单，排除 `content/`、安装包、截图、原版音频/字体/关卡。许可证与第三方 notices 随源码保存。
3. **数据闸门**：用户在自己合法拷贝的私有目录提供六目录；只输出路径、大小和哈希清单到不入库的位置，先验证读取，不修改原文件。
4. **host 原生冒烟**：仅使用届时已有工具链配置 SDL2 与依赖；先验证缺数据时明确退出，再验证私有数据加载。编译成功只能记 built，运行检查通过才记 host-verified。
5. **手柄纵向切片**：先完成一个菜单和一关：摇杆瞄准、A 发射、B 换球、Start 暂停、Select/组合键退出；不先做全量美化。
6. **AArch64 交叉构建**：使用外部 sysroot，检查 ELF AArch64、解释器、GLIBC 符号上限和 DT_NEEDED；处理 Wayland/GLES2 与音频依赖。
7. **设备验证**：仅在设备恢复在线且用户准备就绪后部署；验证 960×720、按键、音频、存档、内存和持续运行，通过后才记 device-verified。

若用户不愿提供数据，或找不到授权清楚的源码，严格 Zuma Deluxe 路线维持 blocked；可另行立项 zaz，但那应是不同项目目标。

## 8. 2026-12-24 补充核查

本节为续单补充，**只追加新证据，不改动上文第 1–7 节的原有结论**。

### 8.1 `abduznik/ZumaPortable` 复核（仍 404）

- 仓库页 `https://github.com/abduznik/ZumaPortable`：HTTP **404**；`https://github.com/abduznik/ZumaPortable/blob/master/LICENSE`：HTTP **404**。
- `git ls-remote https://github.com/abduznik/ZumaPortable`：`remote: Repository not found.`。
- `https://api.github.com/repos/abduznik/ZumaPortable` 返回 HTTP 403——原因是匿名 API 每小时 60 次额度已用尽（`/rate_limit` 显示 `remaining: 0`），**不能**作为存在性证据；存在性结论以 404 与 `git ls-remote` 为准。与 2026-12-23 结论一致：原首选不可访问，LGPL-3.0、六目录、ARM64、手柄等描述仍未核实。

### 8.2 `portsnative.dev/en/ports/opg-zuma-deluxe-portable`（页面已下线）

- `https://portsnative.dev/en/ports/opg-zuma-deluxe-portable`：HTTP **402**，响应体仅 78 字节，为 `Payment required` / `DEPLOYMENT_DISABLED`（托管侧停用部署）。`http://` 形式、`www.` 前缀、站点根路径 `/` 与 `/en/ports/` 同样均 HTTP 402，全站不可用。
- Wayback Machine：`archive.org/wayback/available` 与 CDX 查询时 `archive.org` 返回「Internet Archive: Temporarily Offline」，CDX 结果为 `[]`，**本轮无法取得存档**。
- 因此**无法从该页面核实它原先指向的真实上游仓库或下载链接**。旁证（仅搜索缓存，未采信为实证）：搜索片段显示其对应条目名「Zuma Deluxe (Portable)」（Android/Windows/Linux、LGPL-3.0），并写有「The original project repository or site is no longer available.」；镜像站 `openportsgames.com` 的 `/en/ports/zuma-deluxe-portable/`、`/en/ports/zuma-deluxe-portable`、`/es/…` 本轮实查均为 HTTP **404**。结论：该入口这条线索**仍 blocked（页面不可达，指向物未核实）**。

### 8.3 `github.com/9933fa/Zuma-Deluxe-TAS`（可访问，但不是原生底座）

- 仓库页 HTTP **200**；`git ls-remote` 成功：`main` = `c0865fff5f4279403bba2b68e04d5fdba98883bb`（另有 `refs/pull/1/head`、`refs/pull/3/head`）。
- 顶层文件：`.gitignore`、`LICENSE`（HTTP 200）、`NOTICE`（HTTP 200）、`README.md`（HTTP 200）、`docs/`、`index.html`、`js/`、`tas/`、`tools/`。
- **许可证**：`LICENSE` 为 **MIT**（Copyright (c) 2026 9933fa）；`NOTICE` 声明：Zuma Deluxe 的图片/声音/音乐/字体/关卡数据受版权保护且**不在仓库中**，需用户用 `tools/build_assets.py` 从自己合法拷贝本地生成 `assets/` 与 `js/gamedata.js`（README 给出的示例路径为 Steam 版 `Zuma Deluxe` 安装目录）；`js/` 的游戏逻辑是依据反编译项目 `alula/CircleShootApp` 的逐行 JavaScript 重实现；并包含 PopCap Games Framework 的移植片段（MTRand、ImageFont 等，按 PopCap Games Framework License v1.1 致谢）。
- **技术形态**：HTML5 Canvas、原版 640×480 的**浏览器/Node.js（Node 18+）程序**，附带全冒险模式（76 关）的 TAS 搜索与回放工具。README 明确说「同一随机种子 + 同样输入在 Node.js 与浏览器得到完全相同结果」，定位是「忠实复刻 + TAS」。
- **判断**：它是**可访问、许可证清楚的逻辑精确参考实现**，可用于校验移植的行为一致性（作 oracle），但它不是 SDL2/GLES2/AArch64 原生可执行程序，**不能替代 ZumaPortable 作为 Linux 原生底座**。

### 8.4 新发现的可访问源码线索（`kyle-sylvestre`）

沿 `www.macsourceports.com/game/zuma/`（HTTP 200，指向其下载页与 `github.com/kyle-sylvestre/CircleShootApp`）与 `ksylvestre.itch.io/zuma-portable`（HTTP 200，自述为「CircleShootApp（反编译）+ PvZ-Portable（现代 PopCap 框架）」的组合；提供 Windows / macOS / Linux x86_64（glibc 2.35）/ Android APK 二进制，Linux 包 9.9 MB；写明 `GAME DATA NOT INCLUDED, PURCHASE IT ON STEAM`，并称「Full controller support」）查到：

1. **`https://github.com/kyle-sylvestre/CircleShootApp`** — 仓库页 HTTP **200**；`git ls-remote`：`master` = `7a6a24789ce5b622214d60019df0996c4c066973`，标签 `0.5`–`0.9`（无 release 资产）。描述「Zuma Deluxe (1.0.0) decompilation ported to newer platforms」。README 实读：基于 PopCap.com 发行的 Mac 与 Windows 可执行文件反工程；**不含任何 assets**，需用户自有拷贝（推荐 Steam 版）；构建脚本 `build.sh` 只是转调 PowerShell `build-vs2002.ps1`（下载 MSVC 7.0 工具链），CMake 面向 MSVC/MinGW，32 位依赖用户自备 BASS 1.8 DLL，64 位需用户自取 BASS 2.4。许可证：`source/CircleShootApp/` 游戏源码 as-is、修改部分 MIT，另附 `PopCap Framework License.txt` 与 `Other Licenses.txt`（BASS/FMOD 需自行取得授权）；**无顶层统一 LICENSE**——与上轮 4.1/4.2 记录的授权边界一致。
2. **`https://github.com/kyle-sylvestre/PvZ-Portable` 的 `zuma` 分支** — 分支页 HTTP **200**；`git ls-remote`：`refs/heads/zuma` = `785d39089858b881ca1eb2ccb2c6794d87c89358`（另有 `main` `04d84bb2…`、`develop`、`insaniquarium`）；上游 `https://github.com/wszqkzqk/PvZ-Portable` HTTP 200。分支根目录有 `BUILD-ZUMA.md`、`CMakeLists.txt`、`LICENSE`、`COPYING`、`zuma/`、`.github/workflows/ci.yml`。实读证据：
   - `BUILD-ZUMA.md`（HTTP 200，252 字节）：`git clone … --branch zuma` → `bash scripts/create_flat_directory.sh` → `git clone https://github.com/kyle-sylvestre/CircleShootApp.git src/CircleShoot` → `cmake -S . -B build && cmake --build build`。
   - `LICENSE` 为 **LGPL-3.0** 正文，`COPYING` 为 GPL-3.0 正文；分支 `README.md` 第 335 行起写明项目代码按 **LGPL-3.0-or-later** 授权，仅覆盖代码实现，原游戏 IP 属 PopCap/EA；`src/SexyAppFramework/LICENSE` 为 PopCap Games Framework License。
   - `CMakeLists.txt` 实读：目标名 `pvz-portable`，`OUTPUT_NAME` 为 `zuma-portable`；源文件含 `${CMAKE_CURRENT_SOURCE_DIR}/src/CircleShoot/source/CircleShoot/*.cpp` 与 `Main.cpp`；`find_package(SDL2 REQUIRED)`、链接 `SDL2_mixer_ext`（SDL2_Mixer_X，含 libopenmpt）；Switch 分支链接 `GLESv2 EGL`，Android 分支链接 `GLESv2 EGL android log`，iOS 分支含 `-framework GameController`。
   - `.github/workflows/ci.yml` 实读：有 `build-linux-static` 任务，矩阵含 **`aarch64`**（容器 `quay.io/pypa/manylinux_2_34_aarch64`，静态链接 SDL2 与依赖）与 x86_64；另有 Android `arm64-v8a`/`armeabi-v7a`、Switch（devkitA64）任务。
   - `src/SexyAppFramework/SexyAppBase.cpp` 实读：第 123–127 行 `SDL_Init(SDL_INIT_GAMECONTROLLER)` 与 `SDL_NumJoysticks()` 日志 → 存在手柄子系统初始化；具体键位映射、摇杆死区与菜单导航未逐项核实（itch 页自称「Full controller support」，未运行验证）。
   - 数据约定：`CircleShootApp` 的 `Main.cpp` 第 9 行以 `<资源目录>/properties/resources.xml` 为资源根，与上轮「六目录（`properties/images/sounds/levels/music/fonts`）由用户自有 Zuma Deluxe 拷贝提供」的约定一致；仍为**数据自备**。
   - 运行态：本轮未克隆该分支、未编译、未在目标机运行；`manylinux_2_34` 对应 glibc 2.34，目标机 glibc 2.38 在版本上相容，但 Wayland/960×720/Mali-G52 的实际表现**未核实**。

### 8.5 本节结论

- `abduznik/ZumaPortable` 仍为 404；`portsnative.dev` 对应页面 HTTP 402 下线且无存档，其指向物未核实——这两条**仍 blocked**。
- `9933fa/Zuma-Deluxe-TAS` 可访问（MIT，素材不入库、需自备数据），但只是浏览器/Node 的 JS 逐行复刻 + TAS，**不是原生移植底座**，可作为行为对照的参考实现。
- 新增一条**可访问、许可证清楚（LGPL-3.0-or-later）、面向 SDL2 + GLES2/EGL 且 CI 含 Linux aarch64 静态构建**的源码线索：`kyle-sylvestre/PvZ-Portable@zuma`（`785d3908…`）+ `kyle-sylvestre/CircleShootApp`（`7a6a2478…`，0.9 为最新标签）。这使「找不到可访问源码」这一阻塞理由发生改变，但**数据自备、AArch64 交叉/原生构建、手柄映射、设备验证均尚未开始**，实际移植结论仍为 blocked/not started；是否据此调整主路线由用户决定，本节不改写前文任何既有结论。
