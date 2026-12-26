# PORTS 列表图标（2026-12-26）

## 结论

按 RoadRash（暴力摩托）同一套 LoongOS 规则，为「祖玛」补上 PORTS 列表图标：

- 规则：入口脚本 basename 是列表标题，同名 `Roms/PORTS/Imgs/<basename>.png` 是该条目的图标。
- 条目：`PORTS/祖玛.sh` → 图标 `PORTS/Imgs/祖玛.png`。
- 仓库内源文件：`platforms/miniloong/icon.png`（512×512 RGBA PNG，透明底）。

## 图标来源（最终版：官方石头「Z」）

- 源图：主人自备正版 Zuma Deluxe 拷贝中的 `祖玛传奇.ico`（256×256 RGBA，透明底，原版桌面/应用图标），
  与 Steam 商店 Zuma Deluxe 官方 `common.icon` 的橙红石头「Z」一致。
- 处理：256×256 最邻近放大 2 倍到 512×512，保留原始像素画风与透明底；与 RoadRash 的 512×512 透明 PNG 规格一致。
- 曾用方案：先试过游戏内 `images/SMALLFROGonPAD.gif` 石青蛙圆盘图标（108×108，与 SteamGridDB 社区图标同款）；
  主人确认后改为官方石头「Z」。
- 版权说明：这是主人明确要求的单一图标例外（同 RoadRash 的做法），仅此一枚图标文件入库；
  其余游戏数据/素材仍不入库、不分发，图标版权归原权利人所有。

## 部署

`tools/deploy-mlp1.sh` 新增图标上传（`$PORTS/Imgs/祖玛.png`）并纳入逐文件 sha256 核对：

- 最终版 `platforms/miniloong/icon.png` sha256：`aa7d27f9d5f16bc1c8d10cc1c91e912586c46b1ac792f44d24419d3d6b8b77b0`
- 设备路径：`/mnt/sdcard/Roms/PORTS/Imgs/祖玛.png`

新图标写入后如 PORTS 列表仍显示旧缓存/无图标，按既有流程在设备执行
`/etc/init.d/S50loong restart` 刷新前端列表（SSH 会短暂断连）；按主人规则须先询问主人是否刷新。

## 真机部署与刷新记录

### 2026-12-26 18:08–18:10（石青蛙初版）

- `MLP_REFRESH=never tools/deploy-mlp1.sh root@192.168.31.99` 执行成功：`PORTS/Imgs/祖玛.png` 写入设备，
  逐文件 sha256 核对全部 OK（`祖玛.sh`、`zuma-portable`、`README.txt`、`Imgs/祖玛.png`）。
- 经主人同意后执行 `/etc/init.d/S50loong restart` 刷新列表；SSH 约 20 秒后恢复，`loong_pangu` 新 PID 16827。
- 刷新后的 `game_list_cache_c9912a4d02e4ded7ca2b2faf68639853` 含「祖玛」条目
  （`name=祖玛`、`file=祖玛.sh`，`image` 字段与暴力摩托/暗黑2 同为 `""`，由前端按同名规则加载 `Imgs/祖玛.png`）。

### 2026-12-26 18:1x（改为官方石头「Z」）

- 已用 `tools/deploy-mlp1.sh` 覆盖设备 `PORTS/Imgs/祖玛.png` 并逐文件 sha256 核对通过
  （`Imgs/祖玛.png` = `aa7d27f9d5f16bc1c8d10cc1c91e912586c46b1ac792f44d24419d3d6b8b77b0`）。
- 列表刷新由另一会话在部署祖玛汉化时触发；**主人已在掌机 PORTS 列表目视看到新的石头「Z」图标**，
  图标项达到 device-verified。
