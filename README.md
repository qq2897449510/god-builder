# God Builder · 游戏上帝模式

手机友好的游戏内建造模式，给 Godot 4.7 用的开源插件（ISC）。

在游戏里直接俯视摆放建筑、植被、道具：单指拖落点、点一下选中、双指平移、捏合缩放。
不用退出游戏，也不用打开编辑器。

![icon](icon.png)

## 功能

- 俯视斜角建造相机：拖拽平移、捏合远近、俯角 18°–88°
- 放置 / 选中 / 抬高 / 落下 / 贴地 / 旋转 / 缩放 / 删除 / 撤销 / 清空
- 底部模型库分类页签，触屏滑动翻页（每页 6 个）
- 自动存档 + 布局导出；摆件周围可写禁草/禁刷怪区
- 可选三角面碰撞（能站上屋顶）、按 biome 染色、把某个角色换成玩家外观
- 全中文 UI，按钮 ≥48dp，适配 1280×720 / 1600×720 / 1152×864

## 安装

**方式一：Godot Asset Library**（推荐）
在 Godot 4.7 编辑器里打开 AssetLib，搜索 “God Builder”，下载后只勾选 `addons/god_builder` 安装。

**方式二：手动**
把 `addons/god_builder/` 复制到你工程的 `addons/` 目录。

**试玩 demo**：打开 `addons/god_builder/demo/demo.tscn`，按 F6。能摆箱子/石柱/示例树就说明装好了。

## 接进自己的工程

```gdscript
var gm := preload("res://addons/god_builder/god_mode.gd").new()
add_child(gm)
gm.setup(world_node, player_node, touch_ui_or_null)
gm.enter_mode()
```

`world` 至少实现：

```gdscript
func height_at(x: float, z: float) -> float:
	return 0.0
```

可选接口（有就调用，没有就跳过）：`add_build_zone/remove_build_zone/is_build_zone`、`_biome_of`、
`player.visual.set_custom_model(path)` / `clear_custom_model()`。

模型目录 `god_catalog.json` 的字段（`h / solid / walk / fit`）、存档位置、控制说明见
[`addons/god_builder/README.md`](addons/god_builder/README.md)。

## 兼容性

- Godot 4.7（4.4+ 应该也能用，未逐个版本验证）
- 桌面 / Android 均可；触屏操作只在手机上完整测试过
- 无第三方依赖，不含任何美术资产

## 已知限制

- 只摆物件，不改地形
- 撤销只记录放置/删除，不记录旋转/缩放
- 手机建议同屏 ≤240 件（`MAX_ITEMS`）

## License

ISC。demo 里的模型是 Godot 内置几何体；目录里引用的第三方资产请自行遵守其许可（CC0/CC-BY）。

---

## English

God Builder is a mobile-friendly in-game placement/god-mode addon for Godot 4.7 (ISC).
Tap to place or select, drag to move the cursor, two-finger pan, pinch to zoom; catalog pages at the
bottom, adjust panel on the right. It saves to `user://god_builder_layout.json` and ships no third-party assets.

Install: copy `addons/god_builder/` into your project, or use the Godot Asset Library.
Try `addons/god_builder/demo/demo.tscn`. Integration only needs `world.height_at(x, z)`.
