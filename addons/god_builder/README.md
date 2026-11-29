# God Builder — 手机友好的游戏内建造模式（Godot 4.7）

在游戏里直接俯视建造、自由摆放模型，不需要退出游戏、不需要打开编辑器。
为触屏设计：单指拖落点、点选、双指平移、捏合缩放，所有按钮 ≥48dp。

> 纯 GDScript，无第三方依赖。**仓库不包含任何美术资产**，模型目录由使用者自己填。

## 功能

- 俯视斜角建造相机：拖拽平移、双指捏合远近、视角上下调（18°–88°）
- 单指拖 = 移动落点（自动贴地形），点一下 = 定落点 / 选中已有物件
- 放置 / 选中 / 抬高 / 落下 / 贴回地面 / 旋转 / 缩放 / 删除 / 撤销 / 清空
- 底部模型库分类页签，触屏左右滑动翻页
- 自动保存到 `user://god_builder_layout.json`，支持导出布局 JSON
- 可选：三角面碰撞（能站上屋顶）、禁草/禁刷怪区、按 biome 染色、把某个角色换成玩家外观

## 安装

1. 把 `addons/god_builder/` 整个目录复制到你的工程 `addons/` 下。
2. 打开 `addons/god_builder/demo/demo.tscn`，按 F6 运行：能摆箱子/石柱/示例树就说明装好了。

## 接进自己的工程

```gdscript
# 1) 新建一个 Node3D，挂 addons/god_builder/god_mode.gd
# 2) 在 _ready 里调用 setup：

var gm := preload("res://addons/god_builder/god_mode.gd").new()
add_child(gm)
gm.setup(world_node, player_node, touch_ui_or_null)
gm.enter_mode()   # 也可以留一个按钮让玩家自己进
```

宿主 `world` 只需要实现一个方法：

```gdscript
func height_at(x: float, z: float) -> float:   # 必须：地面高度
	return 0.0
```

可选（有就调用，没有就跳过）：

| 方法 | 用途 |
|---|---|
| `add_build_zone(x, z, r)` / `remove_build_zone(x, z, r)` / `is_build_zone(x, z)` | 摆件周围禁止长草、禁止刷怪 |
| `_biome_of(x, z) -> int` | 按区域给模型染色（配合 `region_palette` 的用法自行实现） |
| `player.visual.set_custom_model(path)` / `clear_custom_model()` | 「设为玩家」按钮（没有就自动隐藏效果） |

## 模型目录 `god_catalog.json`

```json
{
  "categories": [
    {
      "id": "house",
      "label": "民居",
      "items": [
        {"id": "house_a", "label": "民居 A",
         "path": "res://assets/house_a.glb",
         "h": 8.0, "solid": true, "walk": false, "fit": "height"}
      ]
    }
  ]
}
```

| 字段 | 说明 |
|---|---|
| `path` | `res://` 资源；支持 GLB/GLTF/OBJ/Mesh/tscn |
| `h` | 目标高度（米）。`fit=height` 时按包围盒缩放到这个高度 |
| `solid` | 是否加碰撞盒 |
| `walk` | 用三角面碰撞（可站上屋顶/台阶），碎件太多会自动退回盒子 |
| `fit` | `height`（按高度）/ `foot`（按占地，适合道路）/ `none`（不缩放） |

## 存档

| 文件 | 内容 |
|---|---|
| `user://god_builder_layout.json` | 当前布局（自动保存） |
| `user://god_builder_export.json` | 「导出」按钮写出的布局，可随工程发布 |
| `user://god_builder_player.json` | 「设为玩家」的外观选择 |

三份存档与游戏本体隔离，不会互相覆盖。

## 已知限制

- 不支持地形编辑（只摆物件）
- 手机性能：建议同屏摆件 ≤240 件（`MAX_ITEMS`）
- 「设为玩家」依赖宿主玩家的 `visual` 接口；没有该接口时按钮只提示、不报错
- 撤销只记录放置/删除，不记录旋转/缩放

## License

ISC，见 `LICENSE`。**本仓库不附带任何模型资产**；`demo/` 里的箱子/石柱/树是代码生成的几何体。
如果你在目录里引用了第三方模型，请自行遵守其许可（CC0 / CC-BY 等）。
