extends Control
## 上帝模式 · 触屏界面（2026-11-25）
##
## 全部代码搭建，不依赖 .tscn（和 touch_ui.gd 一致）。
## 排版按 1280×720 逻辑分辨率设计；按钮最小 56dp，单手可点。
## 根节点 mouse_filter = IGNORE，空白处的触摸会落到 god_mode 的射线逻辑；
## 只有面板/按钮吃掉触摸。

const C_BG := Color(0.055, 0.065, 0.085, 0.92)
const C_PANEL := Color(0.09, 0.10, 0.13, 0.94)
const C_LINE := Color(1.0, 0.96, 0.88, 0.14)
const C_ACCENT := Color("ffd580")
const C_TEXT := Color("f4ead6")
const C_DIM := Color(0.96, 0.91, 0.82, 0.55)
const CATS_PER_PAGE := 6

static var _cjk_font: Font = null
static var _cjk_probed := false

var mode: Node = null

var _entry: Button = null
var _top: PanelContainer = null
var _cat_box: HBoxContainer = null
var _list_panel: PanelContainer = null
var _list_view: Control = null
var _list: HBoxContainer = null
var _page_prev: Button = null
var _page_next: Button = null
var _list_scroll := 0.0
var _list_drag_from := Vector2.ZERO
var _list_drag_scroll := 0.0
var _list_dragging := false
var _last_touch_ms := 0
var _side: PanelContainer = null
var _sel_label: Label = null
var _status: Label = null
var _place: Button = null
var _cam_box: VBoxContainer = null

var _cat_buttons: Array = []
var _cat_prev: Button = null
var _cat_next: Button = null
var _cat_page := 0
var _item_buttons: Array = []
var _sel_buttons: Array = []
var _player_btn: Button = null
var _del_button: Button = null
var _del_hold: Timer = null
var _del_hold_fired := false
var _player_hold: Timer = null
var _player_hold_fired := false
var _active := false


func setup(mode_node: Node) -> void:
	mode = mode_node
	_apply_cjk_font()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_entry()
	_build_top()
	_build_list()
	_build_camera()
	_build_side()
	_build_place()
	_build_status()
	set_active(false)


# ---------------------------------------------------------------- 中文字体 ----
## 工程没有内置中文字体，Godot 默认字体只有拉丁字母（实测 has_char(0x4E2D)=false）。
## 先试 SystemFont（桌面 fontconfig / 平台 JNI），再直接读 Android 系统字体文件；
## 两条都不通就大声警告，而不是让界面静默变成方框。

func _apply_cjk_font() -> void:
	if _cjk_probed and _cjk_font != null:
		var cached := Theme.new()
		cached.default_font = _cjk_font
		theme = cached
		return
	if _cjk_probed:
		return
	_cjk_probed = true
	var font: Font = null
	# 先直接读系统字体文件（Android 一定有；桌面有 fontconfig 时走下面的 SystemFont）。
	for p in [
		"/system/fonts/NotoSansCJK-Regular.ttc",
		"/system/fonts/NotoSansCJKsc-Regular.otf",
		"/system/fonts/NotoSansSC-Regular.otf",
		"/system/fonts/DroidSansFallback.ttf",
	]:
		if not FileAccess.file_exists(p):
			continue
		var ff := FontFile.new()
		if ff.load_dynamic_font(p) == OK and ff.has_char(0x4E2D):
			font = ff
			print("[GOD] 中文字体：", p)
			break
	if font == null:
		var sys := SystemFont.new()
		sys.font_names = PackedStringArray([
			"Noto Sans CJK SC", "Noto Sans SC", "Source Han Sans SC",
			"Noto Sans CJK JP", "Droid Sans Fallback", "sans-serif",
		])
		if sys.has_char(0x4E2D):
			font = sys
			print("[GOD] 中文字体：SystemFont")
	if font == null:
		push_warning("[GOD] 没找到中文字体，界面汉字会显示成方框（需要内置字体）")
		return
	_cjk_font = font
	var th := Theme.new()
	th.default_font = font
	theme = th


# ---------------------------------------------------------------- 样式 ----

func _style(bg: Color, border: Color, radius: int = 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(2)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 10.0
	s.content_margin_right = 10.0
	s.content_margin_top = 6.0
	s.content_margin_bottom = 6.0
	return s


func _mk_button(text: String, min_size: Vector2, font_size: int = 20) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", C_TEXT)
	b.add_theme_color_override("font_disabled_color", Color(0.96, 0.91, 0.82, 0.30))
	b.add_theme_color_override("font_pressed_color", C_ACCENT)
	b.add_theme_color_override("font_hover_color", C_ACCENT)
	b.add_theme_stylebox_override("normal", _style(Color(0.14, 0.15, 0.19, 0.96), C_LINE))
	b.add_theme_stylebox_override("hover", _style(Color(0.20, 0.19, 0.16, 0.98), C_ACCENT * 0.7))
	b.add_theme_stylebox_override("pressed", _style(Color(0.32, 0.26, 0.13, 1.0), C_ACCENT))
	b.add_theme_stylebox_override("disabled",
		_style(Color(0.10, 0.11, 0.13, 0.70), Color(1, 1, 1, 0.06)))
	b.add_theme_stylebox_override("focus", _style(Color(0.18, 0.20, 0.24, 0.0), C_ACCENT))
	return b


func _mk_label(text: String, font_size: int = 18, col: Color = C_TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


# ---------------------------------------------------------------- 构件 ----

func _build_entry() -> void:
	_entry = _mk_button("建造模式", Vector2(220, 58), 22)
	_entry.anchor_left = 0.5
	_entry.anchor_right = 0.5
	_entry.offset_left = -110.0
	_entry.offset_right = 110.0
	_entry.offset_top = 78.0
	_entry.offset_bottom = 132.0
	_entry.pressed.connect(_on_entry)
	add_child(_entry)


func _build_top() -> void:
	_top = PanelContainer.new()
	_top.add_theme_stylebox_override("panel", _style(C_BG, C_LINE, 16))
	_top.anchor_right = 1.0
	_top.offset_left = 8.0
	_top.offset_right = -8.0
	_top.offset_top = 8.0
	_top.offset_bottom = 80.0
	add_child(_top)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	_top.add_child(hb)

	var title := _mk_label("上帝模式", 24, C_ACCENT)
	title.custom_minimum_size = Vector2(100, 0)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hb.add_child(title)

	_cat_prev = _mk_button("<", Vector2(44, 52), 22)
	_cat_prev.pressed.connect(func() -> void: _cat_page_step(-1))
	hb.add_child(_cat_prev)

	_cat_box = HBoxContainer.new()
	_cat_box.add_theme_constant_override("separation", 6)
	hb.add_child(_cat_box)

	_cat_next = _mk_button(">", Vector2(44, 52), 22)
	_cat_next.pressed.connect(func() -> void: _cat_page_step(1))
	hb.add_child(_cat_next)
	_rebuild_categories()

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(spacer)

	var save_btn := _mk_button("保存", Vector2(78, 52), 19)
	save_btn.pressed.connect(func() -> void: mode.call("save_now", true))
	hb.add_child(save_btn)

	var export_btn := _mk_button("导出", Vector2(78, 52), 19)
	export_btn.pressed.connect(func() -> void: mode.call("export_to_res"))
	hb.add_child(export_btn)

	var exit_btn := _mk_button("退出", Vector2(78, 52), 19)
	exit_btn.pressed.connect(func() -> void: mode.call("exit_mode"))
	hb.add_child(exit_btn)


func _rebuild_categories() -> void:
	for c in _cat_box.get_children():
		_cat_box.remove_child(c)
		c.queue_free()
	_cat_buttons.clear()
	if mode == null or _cat_prev == null:
		return
	var cats: Array = mode.call("get_categories")
	var total := cats.size()
	var pages := maxi(int(ceil(float(total) / float(CATS_PER_PAGE))), 1)
	_cat_page = clampi(_cat_page, 0, pages - 1)
	var start := _cat_page * CATS_PER_PAGE
	var stop := mini(start + CATS_PER_PAGE, total)
	for i in range(start, stop):
		var cat: Dictionary = cats[i]
		var b := _mk_button(String(cat.get("label", "?")), Vector2(76, 52), 18)
		b.set_meta("cat_index", i)
		b.pressed.connect(_on_category.bind(i))
		_cat_box.add_child(b)
		_cat_buttons.append(b)
	_cat_prev.disabled = _cat_page <= 0
	_cat_next.disabled = _cat_page >= pages - 1
	_highlight()


func _cat_page_step(dir: int) -> void:
	if mode == null:
		return
	var cats: Array = mode.call("get_categories")
	var pages := maxi(int(ceil(float(cats.size()) / float(CATS_PER_PAGE))), 1)
	_cat_page = clampi(_cat_page + dir, 0, pages - 1)
	_rebuild_categories()


func _build_list() -> void:
	_list_panel = PanelContainer.new()
	_list_panel.add_theme_stylebox_override("panel", _style(C_BG, C_LINE, 16))
	_list_panel.anchor_top = 1.0
	_list_panel.anchor_bottom = 1.0
	_list_panel.anchor_right = 1.0
	_list_panel.offset_left = 8.0
	_list_panel.offset_right = -8.0
	_list_panel.offset_top = -186.0
	_list_panel.offset_bottom = -8.0
	add_child(_list_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	_list_panel.add_child(vb)

	var head := _mk_label("模型库 · 左右滑动挑选，或点「上一页 / 下一页」；点一下选中", 15, C_DIM)
	vb.add_child(head)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(row)

	_page_prev = _mk_button("上一页", Vector2(78, 64), 16)
	_page_prev.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_page_prev.pressed.connect(func() -> void: _page(-1))
	row.add_child(_page_prev)

	# 不用 ScrollContainer：它的触摸滚动会被子按钮截走（用户实测"有时候滑不动"）。
	# 自己拿一个裁剪 Control + 手动平移 HBox，拖动/点击的判定完全在自己手里。
	_list_view = Control.new()
	_list_view.clip_contents = true
	_list_view.mouse_filter = Control.MOUSE_FILTER_STOP
	_list_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list_view.gui_input.connect(_on_list_gui_input)
	_list_view.resized.connect(func() -> void: _set_list_scroll(_list_scroll))
	row.add_child(_list_view)

	_list = HBoxContainer.new()
	_list.add_theme_constant_override("separation", 10)
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list_view.add_child(_list)

	_page_next = _mk_button("下一页", Vector2(78, 64), 16)
	_page_next.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_page_next.pressed.connect(func() -> void: _page(1))
	row.add_child(_page_next)


func _build_camera() -> void:
	_cam_box = VBoxContainer.new()
	_cam_box.add_theme_constant_override("separation", 8)
	_cam_box.anchor_left = 0.0
	_cam_box.anchor_right = 0.0
	_cam_box.offset_left = 12.0
	_cam_box.offset_right = 84.0
	_cam_box.offset_top = 96.0
	_cam_box.offset_bottom = 452.0
	add_child(_cam_box)

	var rows := [
		["视左", func() -> void: mode.call("orbit", -20.0)],
		["视右", func() -> void: mode.call("orbit", 20.0)],
		["视角上", func() -> void: mode.call("pitch_step", 12.0)],
		["视角下", func() -> void: mode.call("pitch_step", -12.0)],
		["拉近", func() -> void: mode.call("zoom_step", 0.85)],
		["拉远", func() -> void: mode.call("zoom_step", 1.18)],
	]
	for r in rows:
		var b := _mk_button(String(r[0]), Vector2(72, 52), 17)
		b.pressed.connect(r[1])
		_cam_box.add_child(b)


func _build_side() -> void:
	_side = PanelContainer.new()
	_side.add_theme_stylebox_override("panel", _style(C_PANEL, C_LINE, 16))
	_side.anchor_left = 1.0
	_side.anchor_right = 1.0
	_side.offset_left = -300.0
	_side.offset_right = -8.0
	_side.offset_top = 88.0
	_side.offset_bottom = 500.0
	add_child(_side)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_side.add_child(vb)

	_sel_label = _mk_label("未选中物件", 16, C_DIM)
	_sel_label.custom_minimum_size = Vector2(0, 28)
	_sel_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sel_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	vb.add_child(_sel_label)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 4)
	vb.add_child(grid)

	var actions := [
		["抬高 0.5m", func() -> void: mode.call("nudge_height", 0.5)],
		["落下 0.5m", func() -> void: mode.call("nudge_height", -0.5)],
		["贴回地面", func() -> void: mode.call("set_ground")],
		["撤销", func() -> void: mode.call("undo_last")],
		["左转 15°", func() -> void: mode.call("rotate_step", -15.0)],
		["右转 15°", func() -> void: mode.call("rotate_step", 15.0)],
		["放大", func() -> void: mode.call("scale_step", 1.10)],
		["缩小", func() -> void: mode.call("scale_step", 1.0 / 1.10)],
		["聚焦选中", func() -> void: mode.call("focus_selected")],
		["站上去", func() -> void: mode.call("stand_on_selected")],
	]
	for a in actions:
		var b := _mk_button(String(a[0]), Vector2(128, 48), 18)
		b.pressed.connect(a[1])
		grid.add_child(b)
		_sel_buttons.append(b)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	vb.add_child(row)

	var reset := _mk_button("还原大小", Vector2(84, 46), 15)
	reset.pressed.connect(func() -> void: mode.call("_reset_scale"))
	row.add_child(reset)
	_sel_buttons.append(reset)

	var del := _mk_button("删除选中", Vector2(84, 46), 15)
	del.add_theme_color_override("font_color", Color(1.0, 0.72, 0.66))
	del.pressed.connect(_on_del_pressed)
	row.add_child(del)
	_del_button = del
	# 长按「删除最近」0.8 秒 = 清空全部（试摆件一键清掉）。
	_del_hold = Timer.new()
	_del_hold.wait_time = 0.8
	_del_hold.one_shot = true
	add_child(_del_hold)
	_del_hold.timeout.connect(_on_del_hold)
	del.button_down.connect(func() -> void: _del_hold.start())
	del.button_up.connect(func() -> void: _del_hold.stop())

	_player_btn = _mk_button("设为玩家", Vector2(84, 46), 15)
	_player_btn.pressed.connect(_on_player_btn)
	row.add_child(_player_btn)

	# 长按「设为玩家」= 恢复默认外观（短按才是换外观），按钮不用加行。
	_player_hold = Timer.new()
	_player_hold.wait_time = 0.65
	_player_hold.one_shot = true
	add_child(_player_hold)
	_player_hold.timeout.connect(_on_player_hold)
	_player_btn.button_down.connect(func() -> void: _player_hold.start())
	_player_btn.button_up.connect(func() -> void: _player_hold.stop())


func _on_del_pressed() -> void:
	if _del_hold_fired:
		_del_hold_fired = false
		return
	mode.call("delete_selected")


func _on_del_hold() -> void:
	_del_hold_fired = true
	_del_hold.stop()
	mode.call("clear_all")


func _build_place() -> void:
	_place = _mk_button("放　下", Vector2(284, 84), 30)
	_place.add_theme_stylebox_override("normal", _style(Color(0.30, 0.26, 0.14, 0.96), C_ACCENT, 18))
	_place.add_theme_color_override("font_color", C_ACCENT)
	_place.anchor_left = 1.0
	_place.anchor_right = 1.0
	_place.anchor_top = 1.0
	_place.anchor_bottom = 1.0
	_place.offset_left = -292.0
	_place.offset_right = -8.0
	_place.offset_top = -280.0
	_place.offset_bottom = -196.0
	_place.pressed.connect(func() -> void: mode.call("place_current"))
	add_child(_place)


func _build_status() -> void:
	_status = _mk_label("", 16, C_TEXT)
	_status.anchor_top = 1.0
	_status.anchor_bottom = 1.0
	_status.anchor_right = 1.0
	_status.offset_left = 14.0
	_status.offset_right = -312.0
	_status.offset_top = -214.0
	_status.offset_bottom = -186.0
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status.clip_text = true
	add_child(_status)


# ---------------------------------------------------------------- 状态 ----

func _on_entry() -> void:
	if mode != null:
		mode.call("enter_mode")


func _on_player_btn() -> void:
	if mode == null:
		return
	if _player_hold_fired:
		_player_hold_fired = false
		return
	mode.call("_set_player_visual")


func _on_player_hold() -> void:
	if mode == null:
		return
	_player_hold_fired = true
	if bool(mode.call("_player_custom_active")):
		mode.call("_restore_player_visual")
	else:
		_flash_restore_hint()


func _flash_restore_hint() -> void:
	if mode != null:
		mode.call("_flash", "长按只在换了外观后可恢复默认")


func _on_category(i: int) -> void:
	if mode == null:
		return
	mode.call("set_category", i)
	_rebuild_items()
	refresh_state()


func _on_item(i: int) -> void:
	if mode == null:
		return
	mode.call("set_item", i)
	_highlight()
	refresh_state()


func _rebuild_items() -> void:
	if mode == null:
		return
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_item_buttons.clear()
	var cats: Array = mode.call("get_categories")
	if cats.is_empty():
		return
	var ci: int = clampi(int(mode.call("get_cat_index")), 0, cats.size() - 1)
	var cat: Dictionary = cats[ci]
	var items: Array = cat.get("items", [])
	var sel: int = int(mode.call("get_item_index"))
	for i in range(items.size()):
		var it: Dictionary = items[i]
		var b := _mk_button(String(it.get("label", "?")), Vector2(136, 104), 18)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_list.add_child(b)
		_item_buttons.append(b)
		if i == sel:
			b.modulate = Color(1.15, 1.04, 0.78)
	_list.queue_sort()
	_list_scroll = 0.0
	_list.position.x = 0.0
	call_deferred("_set_list_scroll", 0.0)
	_highlight()


func _on_list_gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_last_touch_ms = Time.get_ticks_msec()
		var t := event as InputEventScreenTouch
		if t.pressed:
			_list_drag_from = t.position
			_list_drag_scroll = _list_scroll
			_list_dragging = false
		else:
			if not _list_dragging:
				_list_tap(t.position)
			_list_dragging = false
	elif event is InputEventScreenDrag:
		_last_touch_ms = Time.get_ticks_msec()
		var d := event as InputEventScreenDrag
		var dx := d.position.x - _list_drag_from.x
		if absf(dx) > 10.0:
			_list_dragging = true
		if _list_dragging:
			_set_list_scroll(_list_drag_scroll - dx)
	elif event is InputEventMouseButton:
		if Time.get_ticks_msec() - _last_touch_ms < 500:
			return
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_set_list_scroll(_list_scroll - 180.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_set_list_scroll(_list_scroll + 180.0)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_list_drag_from = mb.position
				_list_drag_scroll = _list_scroll
				_list_dragging = false
			elif not _list_dragging:
				_list_tap(mb.position)
	elif event is InputEventMouseMotion:
		if Time.get_ticks_msec() - _last_touch_ms < 500:
			return
		var mm := event as InputEventMouseMotion
		if (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			var dx := mm.position.x - _list_drag_from.x
			if absf(dx) > 8.0:
				_list_dragging = true
			if _list_dragging:
				_set_list_scroll(_list_drag_scroll - dx)


## 点选：按钮设成了 IGNORE（为了不抢拖动），所以命中判定自己做。
func _list_tap(view_pos: Vector2) -> void:
	var p := view_pos + Vector2(_list_scroll, 0.0)
	for i in range(_item_buttons.size()):
		var b: Button = _item_buttons[i]
		if Rect2(b.position, b.size).has_point(p):
			_on_item(i)
			return


func _page(dir: int) -> void:
	var step := maxf(_list_view.size.x - 60.0, 160.0)
	_set_list_scroll(_list_scroll + float(dir) * step)


func _set_list_scroll(v: float) -> void:
	if _list == null or _list_view == null:
		return
	var maxv := maxf(0.0, _list.size.x - _list_view.size.x)
	_list_scroll = clampf(v, 0.0, maxv)
	_list.position.x = -_list_scroll
	_update_page_state()


func _update_page_state() -> void:
	if _page_prev == null or _page_next == null or _list == null or _list_view == null:
		return
	var maxv := maxf(0.0, _list.size.x - _list_view.size.x)
	_page_prev.disabled = _list_scroll <= 0.5
	_page_next.disabled = _list_scroll >= maxv - 0.5


func _highlight() -> void:
	var ci: int = 0
	if mode != null:
		ci = int(mode.call("get_cat_index"))
	for b in _cat_buttons:
		var btn: Button = b
		var on := int(btn.get_meta("cat_index", -1)) == ci
		btn.modulate = Color(1.18, 1.06, 0.78) if on else Color(1, 1, 1)
	var si: int = 0
	if mode != null:
		si = int(mode.call("get_item_index"))
	for i in range(_item_buttons.size()):
		var b: Button = _item_buttons[i]
		b.modulate = Color(1.18, 1.06, 0.78) if i == si else Color(1, 1, 1)


func set_active(on: bool) -> void:
	_active = on
	_entry.visible = not on
	_top.visible = on
	_list_panel.visible = on
	_cam_box.visible = on
	_side.visible = on
	_place.visible = on
	_status.visible = on
	if on:
		if mode != null:
			_cat_page = int(mode.call("get_cat_index")) / CATS_PER_PAGE
		_rebuild_categories()
		_rebuild_items()
		refresh_state()


func refresh_state() -> void:
	if mode == null:
		return
	if _status != null:
		_status.text = String(mode.call("_status_text"))
	if _sel_label != null:
		_sel_label.text = String(mode.call("_selection_text"))
	var has: bool = bool(mode.call("has_selection"))
	for b in _sel_buttons:
		(b as Button).disabled = not has
	var custom := bool(mode.call("_player_custom_active"))
	if _del_button != null:
		_del_button.text = "删除选中" if has else "删除最近"
		_del_button.disabled = false
	if _player_btn != null:
		if has:
			_player_btn.text = "设为玩家"
		elif custom:
			_player_btn.text = "换外观"
		else:
			_player_btn.text = "当前模型"
		_player_btn.disabled = false
	if _entry != null:
		_entry.text = "建造模式"


func is_active() -> bool:
	return _active
