# PORTS 列表图标（2026-12-26）

## 结论

按 RoadRash（暴力摩托）同一套 LoongOS 规则，为「祖玛」补上 PORTS 列表图标：

- 规则：入口脚本 basename 是列表标题，同名 `Roms/PORTS/Imgs/<basename>.png` 是该条目的图标。
- 条目：`PORTS/祖玛.sh` → 图标 `PORTS/Imgs/祖玛.png`。
- 仓库内源文件：`platforms/miniloong/icon.png`（512×512 RGBA PNG，透明底，圆形徽章居中）。

## 图标来源

- 源图：主人自备正版 Zuma Deluxe 拷贝中的 `images/SMALLFROGonPAD.gif`（108×108，原版石青蛙圆盘图标）。
- 处理：按像素最邻近放大 4 倍到 432×432，居中放到 512×512 透明画布（四周留 40px 透明边），
  圆盘外深色方底抠成透明，保留原始像素画风。与 RoadRash 的 512×512 透明 PNG 规格一致。
- 版权说明：这是主人明确要求的单一图标例外（同 RoadRash 的做法），仅此一枚图标文件入库；
  其余游戏数据/素材仍不入库、不分发，图标版权归原权利人所有。如不需要入库，可从
  `platforms/miniloong/icon.png` 移除，仅保留设备端 `PORTS/Imgs/祖玛.png`。

## 部署

`tools/deploy-mlp1.sh` 新增图标上传（`$PORTS/Imgs/祖玛.png`）并纳入逐文件 sha256 核对：

- 本地 `platforms/miniloong/icon.png` sha256：`56bf996ffb05dbcf86b827ee4b3a3719424204808875eb1bdc1d3170083cba8c`
- 设备路径：`/mnt/sdcard/Roms/PORTS/Imgs/祖玛.png`

新图标写入后如 PORTS 列表仍显示旧缓存/无图标，按既有流程在设备执行
`/etc/init.d/S50loong restart` 刷新前端列表（SSH 会短暂断连）。

## 真机部署与刷新（2026-12-26 18:08–18:10）

- `MLP_REFRESH=never tools/deploy-mlp1.sh root@192.168.31.99` 执行成功：`PORTS/Imgs/祖玛.png` 写入设备，
  逐文件 sha256 核对全部 OK（`祖玛.sh`、`zuma-portable`、`README.txt`、`Imgs/祖玛.png`）。
- 经主人同意后执行 `/etc/init.d/S50loong restart` 刷新列表；SSH 约 20 秒后恢复，`loong_pangu` 新 PID 16827。
- 刷新后的 `game_list_cache_c9912a4d02e4ded7ca2b2faf68639853` 含「祖玛」条目
  （`name=祖玛`、`file=祖玛.sh`，`image` 字段与暴力摩托/暗黑2 同为 `""`，由前端按同名规则加载 `Imgs/祖玛.png`）。
- 目视确认由主人查看掌机 PORTS 列表完成（远程只能核对文件、哈希与缓存条目，不能截图验证菜单渲染）。
