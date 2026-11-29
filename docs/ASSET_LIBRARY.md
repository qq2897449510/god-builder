# 提交到 Godot Asset Library

## 前置

1. 把本仓库推到 GitHub（公开仓库），例如 `https://github.com/<你>/god-builder`。
2. 打 tag：`git tag v1.0.0 && git push origin v1.0.0`。
3. 确认仓库根目录能看到 `addons/god_builder/`、`LICENSE`、`README.md`。

## 表单字段（Godot Asset Library → Submit Asset）

| 字段 | 填什么 |
|---|---|
| Asset type | Tools |
| Category | Tools |
| Title | God Builder · 游戏上帝模式 |
| Version | Godot 4.x |
| License | ISC（该表单列表没有 MIT，ISC 与 MIT 等价） |
| Repository | `https://github.com/<你>/god-builder` |
| Issues | `https://github.com/<你>/god-builder/issues` |
| Icon URL | `https://raw.githubusercontent.com/<你>/god-builder/main/icon.png` |
| Download | GitHub tag `v1.0.0`（推荐）或 Release 里的 `god_builder-1.0.0.zip` |

## 描述（BBCode，可直接粘贴）

```
[b]God Builder · 游戏上帝模式[/b]

手机友好的游戏内建造模式，给 Godot 4.7 用的开源插件（ISC）。

在游戏里直接俯视摆放建筑、植被、道具：单指拖落点、点一下选中、双指平移、捏合缩放。

[b]功能[/b]
[ul]
[li]俯视斜角建造相机：拖拽平移、捏合远近、俯角 18°–88°[/li]
[li]放置 / 选中 / 抬高 / 落下 / 贴地 / 旋转 / 缩放 / 删除 / 撤销 / 清空[/li]
[li]分类模型库，触屏滑动翻页（每页 6 个）[/li]
[li]自动存档 + 布局导出；摆件周围可写禁草/禁刷怪区[/li]
[li]可选：三角面碰撞（能站上屋顶）、按 biome 染色、换玩家外观[/li]
[li]全中文 UI，按钮 ≥48dp[/li]
[/ul]

[b]安装[/b]
复制 addons/god_builder/ 到工程；打开 addons/god_builder/demo/demo.tscn 按 F6 即可试。

[b]接入[/b]
宿主 world 只需实现 height_at(x, z) -> float，其余接口可选。
模型目录 god_catalog.json 自己填，不附带任何第三方资产。

[b]许可[/b] ISC
```

## 审核注意

- Asset Library 要求下载来源是公开仓库的 commit / tag / release，不要用临时网盘。
- 仓库里不要带游戏本体的资产；本仓库只有 GDScript、tscn 和代码生成的 demo 几何体。
- 如果后续加第三方模型，必须逐件列许可（CC-BY 要署名）。
