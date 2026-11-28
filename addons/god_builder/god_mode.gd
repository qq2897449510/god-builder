extends Node3D
## 上帝模式（2026-11-25）· 游戏内建造/摆放
##
## 设计目标（用户原话）：手机屏幕小、操作难 —— 所以不卷第三人称：
##   · 进入后切**俯视斜角建造相机**，手指拖就是看全图，不用再走位
##   · 单指拖 = 移动落点（贴地形），点一下 = 定落点 / 选中已有物件
##   · 双指拖 = 平移镜头，捏合 = 远近
##   · 大按钮「放下」「抬高」「落下」「贴地」「左转」「右转」「放大」「缩小」「删除」「撤销」
##   · 全中文：分类（建筑/绿植/岩石/道具）+ 每个模型中文名
##   · 自动存 user://god_layout.json；「导出」写 res://data/god_layout.json 供正式构建复现
##
## 边界（设计宪法：一次只改一类）：只摆物件，不改地形高度图、不改水系、不改数值。

const CATALOG := preload("res://addons/god_builder/god_catalog.gd")
const PREP := preload("res://addons/god_builder/model_prep.gd")
const UI_SCRIPT := preload("res://addons/god_builder/god_ui.gd")

const SAVE_USER := "user://god_builder_layout.json"
const SAVE_RES := "user://god_builder_export.json"
const LAYOUT_VERSION := 3
const SAVE_PLAYER := "user://god_builder_player.json"
const DEFAULT_PLAYER_PATH := ""   ## 本插件不带角色资产；需要默认玩家外观时在这里填 res:// 路径
const MAX_ITEMS := 240
const STEP_HEIGHT := 0.5      # 抬高/落下一步（米）
const STEP_YAW := 15.0        # 旋转一步（度）
const STEP_SCALE := 1.10      # 缩放一步（倍率）

var world: Node = null
var player: Node3D = null
var touch_ui: Control = null
var ui: Control = null
var cam: Camera3D = null
var items_root: Node3D = null
var ghost: Node3D = null
var ring: MeshInstance3D = null
var sel_ring: MeshInstance3D = null

var categories: Array = []
var cat_index := 0
var item_index := 0

var active := false
var placed: Array = []          # Node3D（摆件根节点，god_data 挂在 meta 上）
var undo_stack: Array = []
var selected: Node3D = null

var _cam_target := Vector3.ZERO
var _cam_yaw_deg := 35.0
var _cam_elev_deg := 56.0
var _cam_dist := 28.0
var _prev_cam: Camera3D = null

var _cursor := Vector3.ZERO
var _cursor_valid := false
var _yaw := 0.0                 # 下一个摆件的朝向（弧度）
var _status := ""
var _status_timer := 0.0

var _touches: Dictionary = {}
var _two_center := Vector2.ZERO
var _pinch_start := 0.0
var _tap_start := Vector2.ZERO
var _drag_moved := false
var _multi_touch := false
var _last_touch_ms := 0

var _booted := false
var _custom_player_path := ""


# ---------------------------------------------------------------- 生命周期 ----

func setup(world_node: Node, player_node: Node3D, touch_ui_node: Control) -> void:
	world = world_node
	player = player_node
	touch_ui = touch_ui_node

	items_root = Node3D.new()
	items_root.name = "PlacedItems"
	add_child(items_root)

	_make_rings()
	categories = CATALOG.load_categories()
	_build_ui()
	_load_layout()
	_load_player_visual()
	_booted = true
	set_process(true)
	print("[GOD] 上帝模式就绪：", _cat_summary(), "；已载入 ", placed.size(), " 件")
	if ui != null:
		ui.call("refresh_state")


func _cat_summary() -> String:
	var parts: Array = []
	for c in categories:
		parts.append("%s %d" % [String(c.get("label", "?")), (c.get("items", []) as Array).size()])
	return " / ".join(parts)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "GodUILayer"
	layer.layer = 40
	add_child(layer)
	ui = UI_SCRIPT.new()
	ui.name = "GodUI"
	layer.add_child(ui)
	ui.call("setup", self)


func _process(delta: float) -> void:
	if _status_timer > 0.0:
		_status_timer -= delta
		if _status_timer <= 0.0:
			_status = ""
			_status_timer = 0.0
			_refresh_ui()


func _is_active() -> bool:
	return active


func enter_mode() -> void:
	if active:
		return
	active = true
	_ensure_cam()
	_prev_cam = null
	var vp := get_viewport()
	if vp != null:
		_prev_cam = vp.get_camera_3d()
	if cam != null:
		cam.current = true
	if touch_ui != null:
		touch_ui.visible = false
		touch_ui.set_process_input(false)
	if player != null and is_instance_valid(player):
		player.set_physics_process(false)
		player.set_process(false)
		if player.has_method("set_ui_open"):
			player.call("set_ui_open", true)
		_cam_target = player.global_position
	_cam_target.y = _ground_y(_cam_target.x, _cam_target.z)
	_update_cam()
	if vp != null:
		_set_cursor_from_screen(vp.get_visible_rect().size * 0.5)
	_refresh_ghost()
	if ui != null:
		ui.call("set_active", true)
	_flash("拖手指选落点 · 点「放下」放置")


func exit_mode() -> void:
	if not active:
		return
	active = false
	_clear_ghost()
	_touches.clear()
	if ui != null:
		ui.call("set_active", false)
	if cam != null:
		cam.current = false
	if _prev_cam != null and is_instance_valid(_prev_cam):
		_prev_cam.current = true
	if player != null and is_instance_valid(player):
		player.set_physics_process(true)
		player.set_process(true)
		if player.has_method("set_ui_open"):
			player.call("set_ui_open", false)
	if touch_ui != null:
		touch_ui.visible = true
		touch_ui.set_process_input(true)
	if world != null and is_instance_valid(world):
		var rs = world.get("region_scenery")
		if rs != null and rs.has_method("restore_camera_hidden"):
			rs.call("restore_camera_hidden")
	save_now(false)


# ---------------------------------------------------------------- 相机 ----

func _ensure_cam() -> void:
	if cam != null:
		return
	cam = Camera3D.new()
	cam.name = "GodBuildCam"
	cam.fov = 55.0
	cam.near = 0.25
	cam.far = 6000.0
	cam.current = false
	add_child(cam)


func _update_cam() -> void:
	if cam == null:
		return
	var el := deg_to_rad(clampf(_cam_elev_deg, 20.0, 88.0))
	var ya := deg_to_rad(_cam_yaw_deg)
	var dir := Vector3(sin(ya) * cos(el), sin(el), cos(ya) * cos(el))
	# 相机不要钻进山体：从目标往外找最远的、仍在“地面之上”的距离。
	var dist := _cam_dist
	var best := _cam_target + dir * 6.0
	while dist >= 6.0:
		var p := _cam_target + dir * dist
		var gh := _ground_y(p.x, p.z)
		if p.y >= gh + 1.6:
			best = p
			break
		dist -= 2.0
	cam.global_position = best
	var cgh := _ground_y(best.x, best.z)
	if cam.global_position.y < cgh + 1.6:
		cam.global_position.y = cgh + 1.6
	cam.look_at(_cam_target, Vector3.UP)
	if active and world != null and is_instance_valid(world):
		var rs = world.get("region_scenery")
		if rs != null and rs.has_method("hide_near_camera"):
			rs.call("hide_near_camera", cam.global_position, 5.0)


func orbit(deg: float) -> void:
	_cam_yaw_deg = fposmod(_cam_yaw_deg + deg, 360.0)
	_update_cam()


## 2026-11-26：建造相机原来只有固定 56° 俯角和左右转，看不了“更平/更俯”。
## 视角上 = 相机抬得更高（更俯视），视角下 = 压平（更接近平视）。
func pitch_step(deg: float) -> void:
	_cam_elev_deg = clampf(_cam_elev_deg + deg, 18.0, 88.0)
	_update_cam()


func zoom_step(mul: float) -> void:
	_cam_dist = clampf(_cam_dist * mul, 6.0, 150.0)
	_update_cam()


## 聚焦选中：相机中心飞到物件，距离按它的高度自动定，城堡这种大体量也能一眼看全。
func focus_selected() -> void:
	if not has_selection():
		_flash("先点一个物件，再点聚焦")
		return
	var d: Dictionary = selected.get_meta("god_data", {})
	var size: Vector3 = d.get("size", Vector3.ONE)
	var sc := float(d.get("scale", 1.0))
	var gx := float(d.get("x", 0.0))
	var gz := float(d.get("z", 0.0))
	var base := _foot_base(gx, gz, size, sc, float(d.get("yaw", 0.0)), String(d.get("fit", "height"))) + float(d.get("off", 0.0))
	_cam_target = Vector3(gx, base + size.y * sc * 0.45, gz)
	_cam_dist = clampf(size.y * sc * 2.6, 8.0, 80.0)
	_update_cam()
	_flash("已聚焦：" + String(d.get("label", "物件")))


## 站上去（试走）：把玩家放到物件顶上并退出建造模式，直接在城堡/屋顶上走。
func stand_on_selected() -> void:
	if not has_selection():
		_flash("先点一个物件，再点站上去")
		return
	if player == null or not is_instance_valid(player):
		return
	var d: Dictionary = selected.get_meta("god_data", {})
	var size: Vector3 = d.get("size", Vector3.ONE)
	var sc := float(d.get("scale", 1.0))
	var gx := float(d.get("x", 0.0))
	var gz := float(d.get("z", 0.0))
	var base := _foot_base(gx, gz, size, sc, float(d.get("yaw", 0.0)), String(d.get("fit", "height"))) + float(d.get("off", 0.0))
	var top := base + size.y * sc + 0.5
	var body := player as Node3D
	body.global_position = Vector3(gx, top, gz)
	if player is CharacterBody3D:
		(player as CharacterBody3D).velocity = Vector3.ZERO
	exit_mode()
	_flash("已站到「%s」顶上，往前走两步试试" % String(d.get("label", "物件")))


# ---------------------------------------------------------------- 输入 ----

func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	# 安卓返回键 / Esc：退出建造模式（不然只能点右上角）
	if event.is_action_pressed("ui_cancel"):
		exit_mode()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		_last_touch_ms = Time.get_ticks_msec()
		if t.pressed:
			_touches[t.index] = t.position
			if _touches.size() == 1:
				_tap_start = t.position
				_drag_moved = false
				_multi_touch = false
				_set_cursor_from_screen(t.position)
			else:
				_drag_moved = true
				_multi_touch = true
				_two_center = _touch_center()
				_pinch_start = _touch_spread()
		else:
			_touches.erase(t.index)
			if _touches.is_empty():
				# 手指抖一下就超过 14px 会被判成拖动 → 点选永远不触发。
				# 松手时只要没双指、位移 <= 26px，仍按“点了一下”处理。
				if not _multi_touch and _tap_start.distance_to(t.position) <= 26.0:
					_handle_tap(t.position)
			else:
				_two_center = _touch_center()
				_pinch_start = _touch_spread()
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		_last_touch_ms = Time.get_ticks_msec()
		_touches[d.index] = d.position
		if _touches.size() >= 2:
			_apply_pinch_pan()
		else:
			if _tap_start.distance_to(d.position) > 26.0:
				_drag_moved = true
			_set_cursor_from_screen(d.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		if Time.get_ticks_msec() - _last_touch_ms < 400:
			return
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom_step(0.88)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom_step(1.14)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_tap_start = mb.position
				_drag_moved = false
				_set_cursor_from_screen(mb.position)
			elif not _drag_moved:
				_handle_tap(mb.position)
	elif event is InputEventMouseMotion:
		if Time.get_ticks_msec() - _last_touch_ms < 400:
			return
		var mm := event as InputEventMouseMotion
		if (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			if _tap_start.distance_to(mm.position) > 10.0:
				_drag_moved = true
			_set_cursor_from_screen(mm.position)


func _touch_center() -> Vector2:
	var sum := Vector2.ZERO
	var n := 0
	for k in _touches.keys():
		sum += _touches[k]
		n += 1
	return sum / maxf(float(n), 1.0)


func _touch_spread() -> float:
	var pts: Array = []
	for k in _touches.keys():
		pts.append(_touches[k])
	if pts.size() < 2:
		return 0.0
	return (pts[0] as Vector2).distance_to(pts[1] as Vector2)


func _apply_pinch_pan() -> void:
	_drag_moved = true
	var c := _touch_center()
	var spread := _touch_spread()
	if _pinch_start > 1.0 and spread > 1.0:
		_cam_dist = clampf(_cam_dist / (spread / _pinch_start), 6.0, 150.0)
	var delta := c - _two_center
	if delta.length() > 0.0:
		var ya := deg_to_rad(_cam_yaw_deg)
		var right := Vector3(cos(ya), 0.0, -sin(ya))
		var fwd := Vector3(sin(ya), 0.0, cos(ya))
		var k := _cam_dist / 760.0
		_cam_target -= right * (delta.x * k)
		_cam_target -= fwd * (delta.y * k)
		_cam_target.y = _ground_y(_cam_target.x, _cam_target.z)
		_update_cam()
	_two_center = c
	_pinch_start = spread


func _handle_tap(screen_pos: Vector2) -> void:
	_set_cursor_from_screen(screen_pos)
	var pick := _pick_item(screen_pos)
	if not pick.is_empty():
		_select_item(pick.get("node") as Node3D)
	else:
		_select_item(null)


func _set_cursor_from_screen(screen_pos: Vector2) -> void:
	if cam == null:
		return
	var hit := _pick_ground(screen_pos)
	if not bool(hit.get("ok", false)):
		return
	_cursor = hit.get("pos", Vector3.ZERO)
	_cursor_valid = true
	_update_ghost()


## 射线打地形：不依赖碰撞体（地形是分块生成的，碰撞不一定每处都有），
## 沿射线按步长比较 height_at，命中后二分 16 次。
func _pick_ground(screen_pos: Vector2) -> Dictionary:
	if cam == null or world == null:
		return {"ok": false}
	var from := cam.project_ray_origin(screen_pos)
	var dir := cam.project_ray_normal(screen_pos)
	if dir.y > -0.005:
		return {"ok": false}
	var step := clampf(_cam_dist * 0.05, 0.5, 6.0)
	var limit := minf(6000.0, _cam_dist * 8.0 + 400.0)
	var t := 0.0
	var prev := from
	while t < limit:
		t += step
		var p := from + dir * t
		if p.y <= _ground_y(p.x, p.z):
			var a := prev
			var b := p
			for i in range(16):
				var mid := (a + b) * 0.5
				if mid.y <= _ground_y(mid.x, mid.z):
					b = mid
				else:
					a = mid
			return {"ok": true, "pos": b}
		prev = p
	return {"ok": false}


func _ground_y(x: float, z: float) -> float:
	if world == null or not world.has_method("height_at"):
		return 0.0
	return float(world.call("height_at", x, z))


## 2026-11-26：坡地落地。原来只按“落点中心”的地面高度放，13m 宽的民居在 15% 的坡上
## 上坡侧会埋进地里 0.9m（用户反馈的“遁地”）。现在按占地 3×3 采样取最高点当基面：
## 宁可下坡侧悬空（可再点「落下 0.5m」），也不让建筑半截埋进土里。
## 道路/地砖（fit=foot）是贴地薄片，仍按中心点，否则整块路会翘起来。
func _foot_base(gx: float, gz: float, size: Vector3, sc: float, yaw: float, fit: String) -> float:
	var y := _ground_y(gx, gz)
	if fit == "foot":
		return y
	var hw := maxf(size.x, 0.4) * 0.5 * sc
	var hd := maxf(size.z, 0.4) * 0.5 * sc
	if hw < 0.35 and hd < 0.35:
		return y
	var c := cos(yaw)
	var s := sin(yaw)
	var best := y
	var steps := [-1.0, 0.0, 1.0]
	for i in 3:
		for j in 3:
			var lx: float = steps[i] * hw
			var lz: float = steps[j] * hd
			best = maxf(best, _ground_y(gx + lx * c + lz * s, gz - lx * s + lz * c))
	return best


func _pick_item(screen_pos: Vector2) -> Dictionary:
	if cam == null:
		return {}
	var from := cam.project_ray_origin(screen_pos)
	var dir := cam.project_ray_normal(screen_pos)
	var st := get_world_3d().direct_space_state
	if st != null:
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * 6000.0, 8)
		q.collide_with_areas = false
		q.collide_with_bodies = true
		# 2026-11-26：放大到 6 倍的巨大角色会把建造相机包进碰撞盒里，
		# 默认 hit_from_inside=false 时射线打不中 → 点不到、删不掉。这里必须开。
		q.hit_from_inside = true
		var hit := st.intersect_ray(q)
		if not hit.is_empty():
			var owner_node := _god_owner(hit.get("collider") as Node)
			if owner_node != null:
				return {"node": owner_node}
	# 物理盒比模型窄（我们按 0.6–6m 夹过）或模型没有碰撞时，用屏幕投影兜底。
	return _pick_item_screen(screen_pos)


func _god_owner(node: Node) -> Node3D:
	var cur := node
	while cur != null:
		if cur is Node3D and cur.has_meta("god_data"):
			return cur as Node3D
		cur = cur.get_parent()
	return null


## 屏幕兜底：把每个摆件的 AABB 八个角投到屏幕取包围矩形，点中矩形就算选中。
## 2026-11-26：原来用"中心 + 半径"的圆，放大 6 倍的角色中心常常射出屏幕外，
## 手指点在可见的身体（腰带/腿）上反而落在圆外 → 点不中。改成矩形后，
## 只要手指落在模型可见范围内就能选中。
func _pick_item_screen(screen_pos: Vector2) -> Dictionary:
	var best: Node3D = null
	var best_dist := 1.0e20
	for n in placed:
		if not is_instance_valid(n):
			continue
		var d: Dictionary = n.get_meta("god_data", {})
		if d.is_empty():
			continue
		var size: Vector3 = d.get("size", Vector3.ONE)
		var sc := float(d.get("scale", 1.0))
		var gx := float(d.get("x", 0.0))
		var gz := float(d.get("z", 0.0))
		var base := Vector3(gx, _foot_base(gx, gz, size, sc, float(d.get("yaw", 0.0)), String(d.get("fit", "height"))) + float(d.get("off", 0.0)), gz)
		var half := size * 0.5 * sc
		var center := base + Vector3(0.0, half.y, 0.0)
		if cam.is_position_behind(center):
			continue
		var rect := Rect2()
		var first := true
		var behind := 0
		for i in range(8):
			var corner := base + Vector3(
				half.x if (i & 1) != 0 else -half.x,
				half.y * 2.0 if (i & 2) != 0 else 0.0,
				half.z if (i & 4) != 0 else -half.z)
			if cam.is_position_behind(corner):
				behind += 1
				continue
			var sp := cam.unproject_position(corner)
			if first:
				rect = Rect2(sp, Vector2.ZERO)
				first = false
			else:
				rect = rect.expand(sp)
		if first or behind > 4:
			continue
		rect = rect.grow(16.0)
		if rect.has_point(screen_pos):
			var dist := cam.global_position.distance_to(center)
			if dist < best_dist:
				best_dist = dist
				best = n
	return {"node": best} if best != null else {}


# ---------------------------------------------------------------- 模型 / 落点 ----

func _make_rings() -> void:
	ring = _make_ring(Color(1.0, 0.84, 0.42, 0.95))
	sel_ring = _make_ring(Color(0.55, 0.95, 0.75, 0.95))
	sel_ring.visible = false


func _make_ring(col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.55
	tm.outer_radius = 1.85
	tm.rings = 28
	tm.ring_segments = 8
	mi.mesh = tm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	add_child(mi)
	return mi


func _refresh_ghost() -> void:
	_clear_ghost()
	if not active:
		return
	var item := _current_item()
	if item.is_empty():
		return
	var holder := PREP.make(
		String(item.get("path", "")), float(item.get("h", 4.0)), String(item.get("fit", "height")))
	if holder == null:
		_flash("模型加载失败：" + String(item.get("label", "")))
		return
	PREP.set_transparency(holder, 0.5)
	holder.name = "Ghost"
	ghost = holder
	add_child(ghost)
	_update_ghost()


func _clear_ghost() -> void:
	if ghost != null and is_instance_valid(ghost):
		ghost.queue_free()
	ghost = null
	if ring != null:
		ring.visible = false


func _update_ghost() -> void:
	var show := active and _cursor_valid
	if ghost != null and is_instance_valid(ghost):
		ghost.visible = show
		var item := _current_item()
		var gsize: Vector3 = ghost.get_meta("size", Vector3.ONE)
		var gy := _foot_base(_cursor.x, _cursor.z, gsize, 1.0, _yaw, String(item.get("fit", "height")))
		ghost.global_position = Vector3(_cursor.x, gy, _cursor.z)
		ghost.rotation.y = _yaw
	if ring != null:
		ring.visible = show
		ring.global_position = _cursor + Vector3(0.0, 0.08, 0.0)
	_refresh_ui()


func _refresh_ui() -> void:
	if ui != null:
		ui.call("refresh_state")


# ---------------------------------------------------------------- 目录操作 ----

func get_categories() -> Array:
	return categories


func get_cat_index() -> int:
	return cat_index


func get_item_index() -> int:
	return item_index


func _current_item() -> Dictionary:
	if categories.is_empty():
		return {}
	var cat: Dictionary = categories[clampi(cat_index, 0, categories.size() - 1)]
	var items: Array = cat.get("items", [])
	if items.is_empty():
		return {}
	return items[clampi(item_index, 0, items.size() - 1)]


func set_category(i: int) -> void:
	if i == cat_index:
		return
	cat_index = clampi(i, 0, maxi(categories.size() - 1, 0))
	item_index = 0
	_refresh_ghost()
	_refresh_ui()


func set_item(i: int) -> void:
	item_index = maxi(i, 0)
	_refresh_ghost()
	_refresh_ui()


# ---------------------------------------------------------------- 放置 / 调整 ----

func place_current() -> void:
	if not active:
		return
	if not _cursor_valid:
		_flash("先在地面上点一下，确定落点")
		return
	var item := _current_item()
	if item.is_empty():
		return
	if placed.size() >= MAX_ITEMS:
		_flash("已达上限 %d 件" % MAX_ITEMS)
		return
	var data := {
		"path": String(item.get("path", "")),
		"label": String(item.get("label", "")),
		"x": snappedf(_cursor.x, 0.05),
		"z": snappedf(_cursor.z, 0.05),
		"off": 0.0,
		"yaw": _yaw,
		"scale": 1.0,
		"h": float(item.get("h", 4.0)),
		"solid": bool(item.get("solid", true)),
		"fit": String(item.get("fit", "height")),
		"walk": bool(item.get("walk", false)),
	}
	var node := _spawn_item(data)
	if node == null:
		_flash("放下失败：模型无法实例化")
		return
	undo_stack.push_back({"kind": "place", "node": node})
	var lift := node.global_position.y - _ground_y(float(data["x"]), float(data["z"]))
	if lift > 0.35:
		_flash("已放下：%s（坡地，按最高点落地，低侧悬空 %.1fm，可点「落下」）" % [String(data.get("label", "")), lift])
	else:
		_flash("已放下：" + String(data.get("label", "")))
	save_now(false)
	_refresh_ui()


func _spawn_item(data: Dictionary) -> Node3D:
	var path := String(data.get("path", ""))
	if path == "":
		return null
	var holder := PREP.make(path, float(data.get("h", 4.0)), String(data.get("fit", "height")))
	if holder == null:
		return null
	var gx := float(data.get("x", 0.0))
	var gz := float(data.get("z", 0.0))
	var size: Vector3 = holder.get_meta("size", Vector3.ONE)
	holder.name = "God_" + String(data.get("label", "item"))
	var sc := clampf(float(data.get("scale", 1.0)), 0.2, 6.0)
	var yaw := float(data.get("yaw", 0.0))
	holder.scale = Vector3.ONE * sc
	holder.position = Vector3(gx, _foot_base(gx, gz, size, sc, yaw, String(data.get("fit", "height"))) + float(data.get("off", 0.0)), gz)
	holder.rotation.y = yaw
	data["size"] = size
	# 旧存档没有 walk 字段：按目录里的 path 回填，老房子也能上去走。
	if not data.has("walk"):
		data["walk"] = _catalog_walk(path)
	holder.set_meta("god_data", data)
	# 可走件：三角面碰撞（能上台阶/屋顶）；网格不可用或碎件过多时退回盒子。
	if bool(data.get("walk", false)):
		if PREP.add_walk_collision(holder) == 0 and bool(data.get("solid", true)):
			PREP.add_collision(holder, size)
	elif bool(data.get("solid", true)):
		PREP.add_collision(holder, size)
	items_root.add_child(holder)
	# 可选的分区染色：宿主提供 region_palette.gd（apply_tint/apply_veg_tint）时才生效。
	_apply_optional_tint(holder, data, path, gx, gz)
	placed.append(holder)
	_register_build_zone(holder, data, size, sc)
	return holder


## —— 可选染色（不依赖任何内置配色表）——
## 宿主可以放一份 res://addons/god_builder/region_palette.gd 或 res://scripts/world/region_palette.gd，
## 只要提供 apply_tint(root, biome) / apply_veg_tint(root, biome) 就会被调用；没有就静默跳过。
var _palette_script: Script = null
var _palette_checked := false


func _palette() -> Script:
	if _palette_checked:
		return _palette_script
	_palette_checked = true
	for p in ["res://addons/god_builder/region_palette.gd", "res://scripts/world/region_palette.gd"]:
		if ResourceLoader.exists(p):
			_palette_script = load(p)
			break
	return _palette_script


func _apply_optional_tint(holder: Node3D, data: Dictionary, path: String, gx: float, gz: float) -> void:
	var pal := _palette()
	if pal == null:
		return
	var biome := _biome_at(gx, gz)
	if biome <= 0:
		return
	if _is_creature_path(path):
		if int(pal.call("apply_tint", holder, biome)) > 0:
			data["biome"] = biome
	elif _is_veg_path(path):
		if int(pal.call("apply_veg_tint", holder, biome)) > 0:
			data["veg_biome"] = biome


## 落点所在分区（-1 = 未知，按通用处理）。
func _biome_at(gx: float, gz: float) -> int:
	if world != null and is_instance_valid(world) and world.has_method("_biome_of"):
		return int(world.call("_biome_of", gx, gz))
	return -1


## 只有怪物/动物/BOSS 走分区染色；角色与建筑保持原色。
## 植物与岩石路径：只给这些乘区色，建筑/道具不动。
func _is_veg_path(path: String) -> bool:
	var p := path.to_lower()
	for k in ["/quaternius/nature/", "/nature/vegetation_v4/", "/poly_nature", "/poly_nature_stylized",
			"/kenney_forest/tree", "/kenney_forest/rocks", "/desert/", "/holiday/tree",
			"/poly_park/", "/expand/mushroom/", "bush", "clover", "rock-", "rock_"]:
		if p.contains(k):
			return true
	return false


func _is_creature_path(path: String) -> bool:
	var p := path.to_lower()
	return p.contains("/monsters/") or p.contains("/poly_monsters") or p.contains("/poly_animals") or p.contains("poly_boss") or p.contains("monster_") or p.contains("/boss")


## 清空所有已摆物件（长按「删除最近」触发），立即落盘。
func clear_all() -> int:
	var n := 0
	while not placed.is_empty():
		var it: Node3D = placed.pop_back()
		if is_instance_valid(it):
			_remove_item(it)
			n += 1
	selected = null
	if ui != null:
		ui.call("refresh_state")
	save_now(false)
	_flash("已清空 %d 件摆件" % n)
	return n


## 旧存档按 path 回填可走标记：目录里 walk=true 的路径才可走。
func _catalog_walk(path: String) -> bool:
	for c in categories:
		for it in (c as Dictionary).get("items", []):
			if String((it as Dictionary).get("path", "")) == path:
				return bool((it as Dictionary).get("walk", false))
	return false


## 摆件落地时写一圈禁草区（草/树生成时读 world._clear_zones），房子旁边不再长草穿模。
func _register_build_zone(node: Node3D, data: Dictionary, size: Vector3, sc: float) -> void:
	var gx := float(data.get("x", 0.0))
	var gz := float(data.get("z", 0.0))
	var radius := maxf(size.x, size.z) * 0.5 * sc + 1.2
	node.set_meta("god_zone", Vector3(gx, gz, radius))
	if world != null and is_instance_valid(world) and world.has_method("add_build_zone"):
		world.call("add_build_zone", gx, gz, radius)


func _unregister_build_zone(node: Node3D) -> void:
	if node == null or not node.has_meta("god_zone"):
		return
	var z: Vector3 = node.get_meta("god_zone")
	if world != null and is_instance_valid(world) and world.has_method("remove_build_zone"):
		world.call("remove_build_zone", z.x, z.y, z.z)


func _select_item(node: Node3D) -> void:
	selected = node
	if node != null and is_instance_valid(node):
		var d: Dictionary = node.get_meta("god_data", {})
		_yaw = float(d.get("yaw", _yaw))
	_update_sel_ring()
	_refresh_ui()


func has_selection() -> bool:
	return selected != null and is_instance_valid(selected)


func _update_sel_ring() -> void:
	if sel_ring == null:
		return
	if not has_selection():
		sel_ring.visible = false
		return
	var d: Dictionary = selected.get_meta("god_data", {})
	var gx := float(d.get("x", 0.0))
	var gz := float(d.get("z", 0.0))
	var size: Vector3 = d.get("size", Vector3.ONE)
	var rad := clampf(maxf(size.x, size.z) * 0.5 * float(d.get("scale", 1.0)), 1.0, 40.0)
	sel_ring.visible = true
	sel_ring.global_position = Vector3(gx, _foot_base(gx, gz, size, float(d.get("scale", 1.0)), float(d.get("yaw", 0.0)), String(d.get("fit", "height"))) + float(d.get("off", 0.0)) + 0.15, gz)
	sel_ring.scale = Vector3(rad, 1.0, rad)


func _apply_selected() -> void:
	if not has_selection():
		return
	var d: Dictionary = selected.get_meta("god_data", {})
	var gx := float(d.get("x", 0.0))
	var gz := float(d.get("z", 0.0))
	selected.global_position = Vector3(gx, _foot_base(gx, gz, d.get("size", Vector3.ONE), float(d.get("scale", 1.0)), float(d.get("yaw", 0.0)), String(d.get("fit", "height"))) + float(d.get("off", 0.0)), gz)
	selected.rotation.y = float(d.get("yaw", 0.0))
	selected.scale = Vector3.ONE * clampf(float(d.get("scale", 1.0)), 0.2, 6.0)
	_update_sel_ring()
	_refresh_ui()


func nudge_height(delta: float) -> void:
	if not has_selection():
		_flash("先点选一个物件")
		return
	var d: Dictionary = selected.get_meta("god_data", {})
	d["off"] = clampf(float(d.get("off", 0.0)) + delta, -20.0, 80.0)
	_apply_selected()
	_flash("离地 %.1f m" % float(d["off"]))
	save_now(false)


func set_ground() -> void:
	if not has_selection():
		_flash("先点选一个物件")
		return
	var d: Dictionary = selected.get_meta("god_data", {})
	d["off"] = 0.0
	_apply_selected()
	_flash("已贴回地形")
	save_now(false)


func rotate_step(deg: float) -> void:
	if has_selection():
		var d: Dictionary = selected.get_meta("god_data", {})
		d["yaw"] = fposmod(float(d.get("yaw", 0.0)) + deg_to_rad(deg), TAU)
		_apply_selected()
		save_now(false)
	else:
		_yaw = fposmod(_yaw + deg_to_rad(deg), TAU)
		_update_ghost()
		_flash("预览朝向 %d°" % int(rad_to_deg(_yaw)))


func scale_step(mul: float) -> void:
	if not has_selection():
		_flash("先点选一个物件")
		return
	var d: Dictionary = selected.get_meta("god_data", {})
	d["scale"] = clampf(float(d.get("scale", 1.0)) * mul, 0.2, 6.0)
	_apply_selected()
	_flash("大小 %.2f 倍" % float(d["scale"]))
	save_now(false)


## —— 玩家外观（上帝模式）——
## 把选中的角色换成玩家：仍按 1.55m 归一化、重绑骨骼动画；会写 user://god_player.json 跨重启保留。
func _set_player_visual() -> void:
	if not has_selection():
		# 点不中物件时也能换：直接拿模型列表当前项当玩家外观。
		player_from_current()
		return
	if player == null:
		_flash("玩家不在场，换不了")
		return
	var d: Dictionary = selected.get_meta("god_data", {})
	_apply_player_path(String(d.get("path", "")), String(d.get("label", "角色")))


## 直接用“模型列表当前选中的那一项”换玩家外观（不需要选中地图上的物件）。
func player_from_current() -> void:
	var item := _current_item()
	if item.is_empty():
		_flash("先在模型列表里选一个角色")
		return
	_apply_player_path(String(item.get("path", "")), String(item.get("label", "角色")))


func _apply_player_path(path: String, label: String) -> void:
	if path == "":
		return
	if not (load(path) is PackedScene):
		_flash("这个模型不是带骨骼的 GLB 角色，换外观用不了")
		return
	if player == null:
		_flash("玩家不在场，换不了")
		return
	var vis = player.get("visual")
	if vis == null:
		_flash("玩家外观组件缺失，换不了")
		return
	vis.call("set_custom_model", path)
	_custom_player_path = path
	_save_player_visual()
	_flash("玩家已换成：" + label)
	_refresh_ui()


func _restore_player_visual() -> void:
	if player != null:
		var vis = player.get("visual")
		if vis != null:
			vis.call("clear_custom_model")
	_custom_player_path = ""
	_save_player_visual()
	_flash("玩家外观已恢复（按护甲自动换装）")
	_refresh_ui()


func _player_custom_active() -> bool:
	return _custom_player_path != ""


func _save_player_visual() -> void:
	var f := FileAccess.open(SAVE_PLAYER, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"v": 3, "path": _custom_player_path}, "	"))
	f.close()


func _load_player_visual() -> void:
	if player == null or player.get("visual") == null:
		return   # 宿主没有玩家外观接口：跳过，不影响建造功能
	if not FileAccess.file_exists(SAVE_PLAYER):
		# 首次启动：如果宿主配置了默认外观就套上（本插件默认不套）。
		_apply_default_player_visual()
		return
	var f := FileAccess.open(SAVE_PLAYER, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var path := String(parsed.get("path", ""))
	# 早期试玩存档里可能把默认骑士写成玩家外观；用户要的是「村民·骨骼」，迁移掉。
	if path.ends_with("characters/character-male-a.glb"):
		_apply_default_player_visual()
		_save_player_visual()
		return
	if path == "":
		# 老版本空档（没有 v 字段）= 从没主动选过外观，迁移成默认「村民·骨骼」；
		# v≥2 的空串 = 玩家主动恢复过默认护甲，尊重选择不再套默认角色。
		if int(parsed.get("v", 0)) < 2:
			_apply_default_player_visual()
			_save_player_visual()
		return
	if player == null:
		return
	if not (load(path) is PackedScene):
		return
	var vis = player.get("visual")
	if vis == null:
		return
	vis.call("set_custom_model", path)
	_custom_player_path = path


## 默认玩家外观：村民·骨骼（带骨骼、walk/run 动画）。
func _apply_default_player_visual() -> void:
	if DEFAULT_PLAYER_PATH == "" or player == null:
		return
	if not (load(DEFAULT_PLAYER_PATH) is PackedScene):
		return
	var vis = player.get("visual")
	if vis == null:
		return
	vis.call("set_custom_model", DEFAULT_PLAYER_PATH)
	_custom_player_path = DEFAULT_PLAYER_PATH


func _reset_scale() -> void:
	if not has_selection():
		_flash("先点选一个物件")
		return
	var d: Dictionary = selected.get_meta("god_data", {})
	d["scale"] = 1.0
	_apply_selected()
	_flash("大小已还原为 1.0 倍")
	save_now(false)


func delete_selected() -> void:
	if not has_selection():
		delete_last_placed()
		return
	var d: Dictionary = selected.get_meta("god_data", {})
	undo_stack.push_back({"kind": "delete", "data": d.duplicate(true)})
	_remove_item(selected)
	selected = null
	_update_sel_ring()
	_flash("已删除")
	save_now(false)
	_refresh_ui()


## 没选中也能删：直接删“最后放下的一件”，给点不中巨大物件的情况兜底。
func delete_last_placed() -> void:
	while not placed.is_empty() and not is_instance_valid(placed[placed.size() - 1]):
		placed.remove_at(placed.size() - 1)
	if placed.is_empty():
		_flash("地图上还没有物件")
		return
	var node: Node3D = placed[placed.size() - 1]
	var d: Dictionary = node.get_meta("god_data", {})
	undo_stack.push_back({"kind": "delete", "data": d.duplicate(true)})
	_remove_item(node)
	_update_sel_ring()
	_flash("已删除最近放下的一件：" + String(d.get("label", "物件")))
	save_now(false)
	_refresh_ui()


func has_placed() -> bool:
	return not placed.is_empty()


func undo_last() -> void:
	if undo_stack.is_empty():
		_flash("没有可撤销的操作")
		return
	var e: Dictionary = undo_stack.pop_back()
	match String(e.get("kind", "")):
		"place":
			var n = e.get("node")
			if is_instance_valid(n):
				_remove_item(n)
			_flash("撤销：撤回一件")
		"delete":
			var d: Dictionary = e.get("data", {})
			if not d.is_empty():
				var node := _spawn_item(d.duplicate(true))
				if node != null:
					_flash("撤销：恢复一件")
	save_now(false)
	_refresh_ui()


func _remove_item(node: Node3D) -> void:
	if node == null:
		return
	var idx := placed.find(node)
	if idx >= 0:
		placed.remove_at(idx)
	if node == selected:
		selected = null
	_unregister_build_zone(node)
	node.queue_free()


# ---------------------------------------------------------------- 存档 ----

func _layout_dict() -> Dictionary:
	var arr: Array = []
	for n in placed:
		if not is_instance_valid(n):
			continue
		var d: Dictionary = n.get_meta("god_data", {})
		if d.is_empty():
			continue
		arr.append({
			"path": String(d.get("path", "")),
			"label": String(d.get("label", "")),
			"x": float(d.get("x", 0.0)),
			"z": float(d.get("z", 0.0)),
			"off": float(d.get("off", 0.0)),
			"yaw": float(d.get("yaw", 0.0)),
			"scale": float(d.get("scale", 1.0)),
			"h": float(d.get("h", 4.0)),
			"solid": bool(d.get("solid", true)),
			"fit": String(d.get("fit", "height")),
			"walk": bool(d.get("walk", false)),
			"biome": int(d.get("biome", -1)),
		})
	return {"version": LAYOUT_VERSION, "count": arr.size(), "items": arr}


func save_now(show_tip: bool = true) -> void:
	var out := _layout_dict()
	var f := FileAccess.open(SAVE_USER, FileAccess.WRITE)
	if f == null:
		if show_tip:
			_flash("保存失败：user:// 不可写")
		return
	f.store_string(JSON.stringify(out, "\t"))
	f.close()
	if show_tip:
		_flash("已保存 %d 件到 %s" % [int(out.get("count", 0)), SAVE_USER])


func export_to_res() -> void:
	var out := _layout_dict()
	var f := FileAccess.open(SAVE_RES, FileAccess.WRITE)
	if f == null:
		save_now(false)
		_flash("导出失败：发布包 res:// 只读；已在 user:// 保存")
		return
	f.store_string(JSON.stringify(out, "\t"))
	f.close()
	_flash("已导出 %d 件到 %s" % [int(out.get("count", 0)), SAVE_RES])


func _load_layout() -> void:
	var path := ""
	if FileAccess.file_exists(SAVE_USER):
		path = SAVE_USER
	elif FileAccess.file_exists(SAVE_RES):
		path = SAVE_RES
	if path == "":
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var ver := int(parsed.get("version", 1))
	if ver < LAYOUT_VERSION:
		# v1 是试玩版存法（用户明确说试摆的可以删）：旧档直接清空并写回 v2。
		print("[GOD] 旧版布局 v", ver, "：按用户要求清空试摆件")
		save_now(false)
		return
	var rows = parsed.get("items", [])
	if typeof(rows) != TYPE_ARRAY:
		return
	for r in rows:
		if typeof(r) != TYPE_DICTIONARY:
			continue
		if String(r.get("path", "")) == "":
			continue
		_spawn_item(r)
	print("[GOD] 载入布局 ", path, "：", (rows as Array).size(), " 件")


# ---------------------------------------------------------------- 界面文本 ----

func _status_text() -> String:
	if not active:
		return "已放 %d 件 · 点顶部「建造模式」进入" % placed.size()
	var parts: Array = []
	if _cursor_valid:
		parts.append("落点 (%.1f, %.1f)　地面 %.1f m" % [_cursor.x, _cursor.z, _cursor.y])
	else:
		parts.append("落点未定：在地面上点一下")
	var item := _current_item()
	if not item.is_empty():
		parts.append("模型：" + String(item.get("label", "")))
	parts.append("已放 %d 件" % placed.size())
	if _status != "":
		parts.append(_status)
	return "　·　".join(parts)


func _selection_text() -> String:
	if not has_selection():
		return "未选中物件（点一下已放的物件可调整）"
	var d: Dictionary = selected.get_meta("god_data", {})
	return "已选：%s　离地 %.1f m　朝向 %d°　大小 %.2f 倍" % [
		String(d.get("label", "物件")),
		float(d.get("off", 0.0)),
		int(rad_to_deg(float(d.get("yaw", 0.0)))),
		float(d.get("scale", 1.0)),
	]


func _item_count() -> int:
	return placed.size()


func _flash(text: String) -> void:
	_status = text
	_status_timer = 3.2
	_refresh_ui()
