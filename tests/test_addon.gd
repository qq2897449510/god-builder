extends SceneTree
## God Builder 插件独立自检：demo 场景能起、能摆、能撤销、能存盘。
var fails := 0
func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FAIL ") + msg)
	if not ok:
		fails += 1
func _initialize() -> void:
	_run()
func _run() -> void:
	if FileAccess.file_exists("user://god_builder_layout.json"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://god_builder_layout.json"))
	var ps: PackedScene = load("res://addons/god_builder/demo/demo.tscn")
	_check(ps != null, "demo.tscn 可加载")
	var sc: Node = ps.instantiate()
	get_root().add_child(sc)
	for i in range(20):
		await process_frame
	var gm: Node = sc.get_node_or_null("GodBuilder")
	_check(gm != null, "GodBuilder 节点存在")
	var cats: Array = gm.call("get_categories")
	_check(cats.size() >= 1, "目录分类 %d" % cats.size())
	_check(gm.get("active") == true, "进入场景即进入建造模式")
	gm.call("set_category", 0)
	gm.call("set_item", 0)
	gm.set("_cursor", Vector3(2.0, 0.0, 2.0))
	gm.set("_cursor_valid", true)
	gm.call("place_current")
	_check((gm.get("placed") as Array).size() == 1, "放下 1 件")
	gm.call("undo_last")
	_check((gm.get("placed") as Array).size() == 0, "撤销后 0 件")
	gm.set("_cursor", Vector3(4.0, 0.0, 4.0))
	gm.set("_cursor_valid", true)
	gm.call("place_current")
	gm.call("save_now", false)
	_check(FileAccess.file_exists("user://god_builder_layout.json"), "存档写入 user://god_builder_layout.json")
	print("[ADDON TEST] fails=", fails)
	quit(1 if fails > 0 else 0)
