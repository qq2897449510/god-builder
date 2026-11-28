extends RefCounted
## 上帝模式 · 模型工具（2026-11-25）
##
## 只做"摆件"这一件事，不碰地形、不碰世界生成：
##   · make()             实例化一个 GLB/OBJ，按 fit 归一化，底面对齐 y=0、中心对齐原点
##   · add_collision()    给摆件补一个盒碰撞（layer 1 世界 + 8 上帝模式可拾取）
##   · set_transparency() 半透明预览（幽灵模型）
##   · autoplay_idle()    角色/怪物有骨骼动画时播一个 idle，别站着 T-pose
##   · aabb_of()          递归量真实包围盒（GLB 根节点常带缩放/旋转，不能只读 mesh.aabb）
##
## fit 三种：
##   "height"（默认）按高度归一化 —— 建筑、树、道具，界面语义是"这是 8.5m 的房子"
##   "foot"   按占地最长边归一化 —— 道路/地砖这类贴地片，高度只有几厘米
##   "none"   不缩放 —— 怪物 OBJ 本身尺寸就是米，放大反而失真

const LAYER_ITEM := 1 | 8   # 1=世界/玩家碰撞，8=上帝模式拾取


static func make(path: String, target: float, fit: String = "height") -> Node3D:
	var res = load(path)
	if res == null:
		return null
	var holder := Node3D.new()
	var model: Node3D = null
	if res is PackedScene:
		var inst = (res as PackedScene).instantiate()
		if not (inst is Node3D):
			if inst != null:
				inst.free()
			holder.free()
			return null
		model = inst as Node3D
		holder.add_child(model)
	elif res is Mesh:
		var mi := MeshInstance3D.new()
		mi.mesh = res as Mesh
		model = mi
		holder.add_child(model)
	else:
		holder.free()
		return null

	var a0 := aabb_of(holder)
	var s := 1.0
	match fit:
		"foot":
			var foot := maxf(a0.size.x, a0.size.z)
			if foot < 0.001:
				holder.free()
				return null
			s = maxf(target, 0.05) / foot
		"none":
			s = 1.0
		_:
			if a0.size.y < 0.001:
				holder.free()
				return null
			s = maxf(target, 0.05) / a0.size.y
	model.scale = model.scale * s

	# 缩放后重新量一次：GLB 根节点自带的位移/旋转会把包围盒带偏。
	var a1 := aabb_of(holder)
	model.position.x -= a1.get_center().x
	model.position.z -= a1.get_center().z
	model.position.y -= a1.position.y

	var a2 := aabb_of(holder)
	holder.set_meta("size", a2.size)
	holder.set_meta("height", a2.size.y)
	autoplay_idle(holder)
	return holder


static func add_collision(root: Node3D, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "GodCollision"
	body.collision_layer = LAYER_ITEM
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	# 细高物件（旗杆/树）不能用一个粗盒子堵路：横向夹在 0.6–6m。
	box.size = Vector3(
		clampf(size.x, 0.6, 6.0),
		maxf(size.y, 0.5),
		clampf(size.z, 0.6, 6.0)
	)
	col.shape = box
	col.position = Vector3(0.0, box.size.y * 0.5, 0.0)
	body.add_child(col)
	root.add_child(body)


## 可走碰撞（2026-11-26）：城堡/房屋不再用一个盒子把整栋楼封死，
## 改成逐 MeshInstance3D 的真实三角面，玩家能走上台阶、二层平台、城墙和屋顶。
## 返回生成的碰撞体数量；0 表示没有可用网格，调用方应退回 add_collision 的盒子。
static func add_walk_collision(root: Node3D) -> int:
	var meshes := collect_meshes(root)
	# 碎件太多的模型不做三角面（手机上静态体过多会掉帧），退回盒子更稳。
	if meshes.size() > 24:
		return 0
	var n := 0
	for mi in meshes:
		var m := mi as MeshInstance3D
		if m == null or m.mesh == null:
			continue
		if m.mesh.get_surface_count() <= 0:
			continue
		var shape := m.mesh.create_trimesh_shape()
		if shape == null:
			continue
		var body := StaticBody3D.new()
		body.name = "GodWalk"
		body.collision_layer = LAYER_ITEM
		body.collision_mask = 0
		var col := CollisionShape3D.new()
		col.shape = shape
		body.add_child(col)
		m.add_child(body)
		n += 1
	return n


static func set_transparency(root: Node, amount: float) -> void:
	for mi in collect_meshes(root):
		var m := mi as MeshInstance3D
		m.transparency = amount
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## 有 AnimationPlayer 的模型（KayKit 角色 / 骨骼村民）播一个 idle，避免 T-pose 站桩。
## 找不到 idle 就播第一个，总比不动强；没有动画就什么也不做。
static func autoplay_idle(root: Node) -> void:
	for n in root.find_children("*", "AnimationPlayer", true, false):
		var ap := n as AnimationPlayer
		var names := ap.get_animation_list()
		if names.is_empty():
			continue
		var pick := ""
		for a in names:
			if String(a).to_lower().contains("idle"):
				pick = String(a)
				break
		if pick == "":
			pick = String(names[0])
		if ap.has_animation(pick):
			ap.play(pick)
			ap.seek(0.0, true)
			return


static func collect_meshes(root: Node) -> Array:
	var out: Array = []
	var stack: Array = [root]
	while not stack.is_empty():
		var n = stack.pop_back()
		if n is MeshInstance3D:
			out.append(n)
		for c in n.get_children():
			stack.append(c)
	return out


static func aabb_of(root: Node) -> AABB:
	return _aabb_rec(root, Transform3D.IDENTITY)


static func _aabb_rec(node: Node, parent_xf: Transform3D) -> AABB:
	var xf := parent_xf
	if node is Node3D:
		xf = parent_xf * (node as Node3D).transform
	var out := AABB()
	var first := true
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			out = xf * mi.get_aabb()
			first = false
	for c in node.get_children():
		var ca := _aabb_rec(c, xf)
		if ca.size == Vector3.ZERO:
			continue
		if first:
			out = ca
			first = false
		else:
			out = out.merge(ca)
	return out
