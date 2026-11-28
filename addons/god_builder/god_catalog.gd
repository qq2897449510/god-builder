extends RefCounted
## 上帝模式 · 中文模型目录（2026-11-25）
##
## 目录真源是 data/god_catalog.json（由 assets/ 下现成 GLB 生成并逐条核对存在性）。
## 这里只负责读、校验、兜底，不在运行时扫目录 —— 扫 res:// 在导出包里行为不一致，
## 而且没有中文名。
##
## 返回结构：
##   [ {id, label, items:[ {id, label, path, h, solid} ]} ]

const CATALOG_PATH := "res://addons/god_builder/god_catalog.json"


static func load_categories() -> Array:
	var out: Array = []
	if FileAccess.file_exists(CATALOG_PATH):
		var f := FileAccess.open(CATALOG_PATH, FileAccess.READ)
		if f != null:
			var text := f.get_as_text()
			f.close()
			var parsed = JSON.parse_string(text)
			if typeof(parsed) == TYPE_DICTIONARY:
				var cats = parsed.get("categories", [])
				if typeof(cats) == TYPE_ARRAY:
					for c in cats:
						var cat := _clean_category(c)
						if not cat.is_empty():
							out.append(cat)
	return out if not out.is_empty() else _fallback()


static func _clean_category(raw) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var rows = raw.get("items", [])
	if typeof(rows) != TYPE_ARRAY:
		return {}
	var items: Array = []
	for r in rows:
		if typeof(r) != TYPE_DICTIONARY:
			continue
		var path := String(r.get("path", ""))
		if path == "" or not path.begins_with("res://"):
			continue
		items.append({
			"id": String(r.get("id", path.get_file())),
			"label": String(r.get("label", path.get_file())),
			"path": path,
			"h": maxf(float(r.get("h", 4.0)), 0.1),
			"solid": bool(r.get("solid", true)),
			"fit": String(r.get("fit", "height")),
			"walk": bool(r.get("walk", false)),
		})
	if items.is_empty():
		return {}
	return {
		"id": String(raw.get("id", "misc")),
		"label": String(raw.get("label", "其他")),
		"items": items,
	}


## JSON 读不到时至少还能摆东西（不依赖外部文件的硬编码小目录）。
static func _it(id: String, label: String, path: String, h: float, solid: bool) -> Dictionary:
	return {"id": id, "label": label, "path": path, "h": h, "solid": solid}


static func _fallback() -> Array:
	var demo := "res://addons/god_builder/demo/"
	return [
		{
			"id": "demo", "label": "示例模型",
			"items": [
				_it("demo_box", "木箱 2m", demo + "box.tscn", 2.0, true),
				_it("demo_pillar", "石柱 3m", demo + "pillar.tscn", 3.0, true),
				_it("demo_tree", "示例树 5m", demo + "tree.tscn", 5.0, true),
			],
		},
	]
