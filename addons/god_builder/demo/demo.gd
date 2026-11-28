extends Node3D
## God Builder 最小 demo：进入场景即打开建造模式。
## 宿主接入方式见 README：new 一个 GodBuilder，调用 setup(world, player, touch_ui)。

func _ready() -> void:
	var gm := get_node_or_null("GodBuilder")
	if gm == null:
		return
	var world := get_node_or_null("DemoWorld")
	var player := get_node_or_null("Player")
	gm.call("setup", world, player, null)
	await get_tree().process_frame
	gm.call("enter_mode")
