# 祖玛真机部署验证（2026-12-26）

状态：**device-verified**（掌机从 PORTS 列表启动、手柄识别、资源加载、主循环运行、完整打完一局、正常退出均通过；人工试玩与光标居中已由主人确认）

## 设备

- `root@192.168.31.98:2222`，`Linux rk3566-buildroot 5.10.209 #40 SMP ... aarch64 GNU/Linux`（MiniLoong Pocket 1 / LoongOS）
- `/mnt/sdcard/Roms/PORTS` 存在，`loong_pangu`（PID 1501→705 会话）运行中
- 输入设备含 `Loong Gamepad`（`/dev/input/event4`，Handlers=kbd）

## 部署

1. `tools/deploy-mlp1.sh root@192.168.31.98`：启动器 `祖玛.sh`、二进制 `zuma-portable/zuma-portable`（AArch64 ELF，sha256 `515866ed...`）、README，sha256 逐文件核对 OK。
2. 游戏数据：主人提供的本地包（仅本机私有学习研究用，不入库不上传）经 tar+ssh 推送至 `/mnt/sdcard/Roms/PORTS/game/`，六目录齐全：properties 6 / images 225 / sounds 38 / levels 105 / music 1 / fonts 57，`resources.xml`、`levels.xml` 就位。
3. 注意：PORTS 卡文件系统为 **noexec**，启动器自动把二进制复制到 `/tmp/zuma-portable/` 后执行（启动器已处理）。

## 真机运行证据（/tmp/ZumaLoong.log，已随清理删除，关键行如下）

- `INFO: SDL_NumJoysticks: 1`
- `INFO: SDL_CONTROLLERDEVICEADDED SDL_GameControllerOpen 0: Success`（Loong Gamepad 被 SDL 识别）
- `INFO: Init → Start → Resource Loading Time: 3574`（六目录数据被正确识别加载）
- `INFO: Seconds = 43.66 / Update Count = 4300 / Draw Count = 2499 / Draw Time = 3248 / Screen Blt = 15 / Avg FPS = 765`
- `INFO: Shutdown → Return from main`，`exit_code=0`
- 运行于无头 weston（drm-backend，测试会话，验证后已清理，系统 weston 未动）

## 结论

- `built` → `host-verified`（2026-12-24 macOS 冒烟）→ **`device-verified`**（2026-12-26 掌机跑通启动器、数据加载、手柄、主循环与正常退出）。
- 手柄映射 GUID/A-B 语义按上游与暗黑2 启动器同款写法，真机按键行为待主人实机试玩确认。
- 游戏数据为主人提供的本地学习研究用包，仅存在于主机私有目录与设备 SD 卡，未入库、未上传、未分发。

## 输入焦点修复（2026-12-26 第二轮）

问题：SSH 后台拉起游戏时，窗口未在 LoongOS 前端（loong_pangu/Qt + weston）获得焦点，
手柄事件同时进入游戏与后台前端列表，导致游戏中误点列表、打开其他游戏造成窗口重叠。

修复（源码补丁，重编 AArch64 并部署，sha256 `e6fe6db8…76ab1`）：
1. `src/CircleShoot/source/CircleShoot/Main.cpp`：`app.Init()` 后调用
   `SDL_RaiseWindow()` + `SDL_SetWindowGrab(TRUE)`，启动即请求窗口激活并独占输入，
   后台前端不再收到手柄事件；游戏内有确认退出路径，退出后独占随窗口销毁释放。
2. 启动器 `platforms/miniloong/祖玛.sh`：HOME/XDG_CONFIG_HOME/XDG_DATA_HOME 由每启动
   临时目录改为持久化 `PORTS/zuma-userdata/`（仿 RoadRash launch-experimental.sh），
   用户档案跨启动保留。
3. 游戏侧补丁：无用户档案时自动创建默认档案 "player"（掌机无键盘，跳过创建用户输入框）。

真机验证：进程 PID 3889 运行，持久化 registry.regemu 正常加载，手柄识别成功，资源加载
3946ms。**注：此轮 SDL 置顶/独占措施后被证实治标无效（后台仍误触），根因与最终修复见下节。**

## 输入路由修复验证（2026-12-26 最终）

根因：手柄事件由 loong_input 按"前端（loong_pangu）启动的会话"路由；SSH 后台拉起的
游戏进程不受控，事件同时进游戏与后台列表，导致误点列表项、误开其他项目（move light 远控）。
SDL_RaiseWindow/SDL_SetWindowGrab 仅作用于窗口层面，治标无效，补丁保留作为兜底。

正确启动方式：经前端从 PORTS 列表点选"祖玛"启动。已执行 /etc/init.d/S50loong restart
刷新前端列表（重启期间 SSH 短暂断连，设备自行恢复）。

真机最终验证：主人从掌机 PORTS 列表启动祖玛并完整打完一局，确认正常——后台不再响应
手柄、无重叠窗口、无输入路由问题。祖玛移植达到 device-verified 可玩状态。

## 微调：手柄光标居中（2026-12-26）

问题：手柄选择按钮时，手形光标画在按钮左上角（宽按钮上偏到最左边），不美观。
修复：`src/CircleShoot/source/CircleShoot/CircleShootApp.cpp` 的 `DrawAboveWidgets()` 中，
将 `CURSOR_HAND` 从 `DrawImage(aImage, 0, 0)`（贴按钮左上角）改为按按钮与图片尺寸居中：
`mControllerWidget->mWidth/2 - aImage->GetWidth()/2`、`mHeight/2 - aImage->GetHeight()/2`。
重编 AArch64（sha256 b3562de78c9c2e118f517358363fb9a8165da1f4535450347c0e0b26a77b6b6e）并部署
（设备 IP 当日变为 192.168.31.99，已同步走新地址部署）。主人已实机确认光标居中显示，测试通过。
