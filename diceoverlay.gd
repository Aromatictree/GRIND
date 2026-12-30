extends Control
## The dice table popped out of the Guild page (2026-12-04): it covers the whole app window, over every page,
## and the app shows through around the dice. Same dice, table and felt as the Guild panel (guildview.gd).
## Esc = close · Space = roll · 1-7 = table · R = reset the view.

const TowerView := preload("res://towerview.gd")
const Look := preload("res://skin.gd")
const Cfg := preload("res://cfg.gd")

var guild: Control
var view := TowerView.new()
var bar := HFlowContainer.new()
var tables: Array = []
var felt_btn: Button


func open(g: Control, host: Control) -> void:
	guild = g
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	host.add_child(self)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(view)
	view.pad = Vector2(120, 140)
	view.connect("clicked", roll)
	view.connect("settled", _settled)
	var back := PanelContainer.new()
	back.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE, 10)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(Look.col("panel"), 0.92)
	sb.border_color = Color(Look.col("border"), 0.9)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(Look.radius())
	sb.set_content_margin_all(6)
	back.add_theme_stylebox_override("panel", sb)
	bar.alignment = FlowContainer.ALIGNMENT_CENTER
	add_child(back)
	back.add_child(bar)
	back.resized.connect(picker.fit)   # the dice picker sits just under the bar, however many rows it wraps to
	for i in TowerView.OPEN + 1:
		var b := _button(TowerView.table_name(i), func(): pick(i))
		b.toggle_mode = true
		tables.append(b)
	felt_btn = _button("", func():
		guild.call("_row_clicked", ["felt"])
		_sync())
	_button("Roll ticked", func(): _use(true))
	_button("Practice set", func(): _use(false))
	_button("Reset view", func(): view.reset_view())
	_button("Close (Esc)", close)
	resized.connect(_fit_bar)
	_sync()
	_fit_bar()
	grab_focus()


func _button(text: String, f: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(f)
	bar.add_child(b)
	return b


## Short names when the window is narrow.
func _fit_bar() -> void:
	var narrow := size.x < 1100.0
	for k in tables.size():
		tables[k].text = TowerView.table_name(k).get_slice(" ", 0) if narrow else TowerView.table_name(k)


func _sync() -> void:
	var i: int = guild.call("_tower_i")
	view.set_felt(guild.call("felt_color"))
	view.pick(i)
	for k in tables.size():
		tables[k].set_pressed_no_signal(k == i)
		tables[k].modulate = Color.WHITE if guild.call("table_open", k) else Color(1, 1, 1, 0.45)   # locked: dim (a click spends a token)
	felt_btn.text = "Felt: %s" % guild.call("felt_name")
	felt_btn.visible = i >= 3 and i < TowerView.OPEN
	queue_redraw()


func pick(i: int) -> void:
	guild.call("_row_clicked", ["tower", i])
	_sync()


func _use(mine: bool) -> void:
	guild.set("tower_mine", mine)
	roll()


func roll() -> void:
	guild.call("tower_start", view)
	queue_redraw()


func _settled(res: Array) -> void:
	guild.call("tower_done", res)
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.22), true)   # a light veil so the dice stand out


func _process(_dt: float) -> void:
	if not visible:
		return
	# The results card sits over the 3D view, so it is drawn by a child on top
	if get_child_count() and get_child(get_child_count() - 1) != picker:
		move_child(_card, -1)
		move_child(picker, -1)


var _card := ResultCard.new()
var picker := DicePicker.new()


func _ready() -> void:
	_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.over = self
	add_child(_card)
	picker.over = self
	add_child(picker)
	resized.connect(picker.fit)
	picker.fit.call_deferred()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		_key(e.keycode)


func _unhandled_key_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		_key(e.keycode)
		get_viewport().set_input_as_handled()


func _key(k: int) -> void:
	if k == KEY_ESCAPE:
		close()
	elif k == KEY_SPACE:
		roll()
	elif k == KEY_R:
		view.reset_view()
	elif k >= KEY_1 and k <= KEY_7:
		pick(k - KEY_1)


func close() -> void:
	guild.set("overlay", null)
	queue_free()
	guild.queue_redraw()


## The dice picker on the left (2026-12-05, user: the pop-out needs the two trays too): NEW DICE and FREE TO
## ROLL, a row per set with a tick box, the die, its name and a − n + counter. Shares the Guild page's ticks
## (guild.picked), so a set ticked on either side shows on both. The ◂ tab folds it away.
class DicePicker extends Control:
	const W := 250.0
	const ROW := 34.0
	var over: Control
	var folded := false
	var scroll := 0.0
	var _hits: Array = []   # [Rect2, action]
	var _hover := -1
	var _content_h := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func fit() -> void:
		var top := 64.0
		var bar: Control = over.bar.get_parent()
		if bar:
			top = bar.position.y + bar.size.y + 10.0
		position = Vector2(10.0, top)
		size = Vector2(34.0 if folded else W, maxf(120.0, over.size.y - top - 20.0))
		queue_redraw()

	func _process(_dt: float) -> void:
		queue_redraw()

	func _act(a: Array) -> void:
		var g: Control = over.guild
		match a[0]:
			"fold":
				folded = not folded
				fit()
			"pick":
				g.call("pick_set", a[1])
			"cnt":
				g.call("pick_set", a[1], a[2])
			"roll":
				g.call("roll_picked")
			"clear":
				(g.get("picked") as Dictionary).clear()
			"inspect":
				g.call("inspect", a[1])
		g.queue_redraw()

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseMotion:
			_hover = _hit(e.position)
		elif e is InputEventMouseButton and e.pressed:
			if e.button_index == MOUSE_BUTTON_WHEEL_UP or e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				var step := -40.0 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 40.0
				scroll = clampf(scroll + step, 0.0, maxf(0.0, _content_h - size.y))
			elif e.button_index == MOUSE_BUTTON_LEFT:
				var i := _hit(e.position)
				if i >= 0:
					_act(_hits[i][1])
			accept_event()

	func _hit(p: Vector2) -> int:
		for i in range(_hits.size() - 1, -1, -1):
			if (_hits[i][0] as Rect2).has_point(p):
				return i
		return -1

	func _add(r: Rect2, a: Array) -> bool:
		_hits.append([r, a])
		return _hover == _hits.size() - 1

	func _btn(r: Rect2, text: String, a: Array, ok: bool, col: Color) -> void:
		var hov := _add(r, a) if ok else false
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(col.darkened(0.35), 0.75 if hov else 0.5) if ok else Color(1, 1, 1, 0.05)
		sb.border_color = Color(col, 0.95) if ok else Color(1, 1, 1, 0.18)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(6)
		draw_style_box(sb, r)
		var f := Cfg.font()
		var fs := Cfg.fs(12)
		draw_string(f, Vector2(r.position.x, r.get_center().y + fs * 0.35), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, Look.col("text") if ok else Color(1, 1, 1, 0.35))

	func _draw() -> void:
		var g: Control = over.guild
		_hits.clear()
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(Look.col("panel"), 0.9)
		bg.border_color = Color(Look.col("border"), 0.9)
		bg.set_border_width_all(1)
		bg.set_corner_radius_all(Look.radius())
		draw_style_box(bg, Rect2(Vector2.ZERO, size))
		var font := Cfg.font()
		var bold := Cfg.heading_font()
		if folded:
			_btn(Rect2(4, 4, 26, 26), "▸", ["fold"], true, Look.col("accent"))
			draw_set_transform(Vector2(24, 44), PI / 2.0)
			draw_string(bold, Vector2.ZERO, "DICE", HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(13), Look.col("gold"))
			draw_set_transform(Vector2.ZERO)
			return
		var groups: Array = g.call("dice_groups")
		var picked: Dictionary = g.get("picked")
		var n: int = g.call("picked_total")
		var lim: int = g.call("dice_limit")
		# Header and buttons stay put; the two trays scroll under them
		Look.title(self, bold, Vector2(12, 24), "YOUR DICE", HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(15), Look.col("gold"))
		_btn(Rect2(size.x - 30, 6, 24, 24), "◂", ["fold"], true, Look.col("accent"))
		_btn(Rect2(10, 36, size.x - 92, 28), "Roll ticked (%d)" % n, ["roll"], n > 0, Look.col("good"))
		_btn(Rect2(size.x - 78, 36, 68, 28), "Clear", ["clear"], n > 0, Look.col("text"))
		draw_string(font, Vector2(12, 80), "limit %d a roll (Settings)" % lim, HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(10), Look.dim())
		var top := 88.0
		draw_line(Vector2(8, top), Vector2(size.x - 8, top), Color(Look.col("border"), 0.6), 1.0)
		var clip := Rect2(0, top + 1, size.x, size.y - top - 4)
		var y := top + 8.0 - scroll
		var start := y
		for part in [[true, "NEW DICE", "first roll pays a bonus", "Forge one in Crafting."], [false, "FREE TO ROLL", "roll as often as you like", "Rolled dice land here."]]:
			var list := groups.filter(func(x): return x["fresh"] == part[0])
			if y >= clip.position.y and y + 30 <= clip.end.y:
				draw_string(bold, Vector2(12, y + 14), part[1], HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(12), Look.col("accent"))
				draw_string(font, Vector2(12, y + 28), part[2], HORIZONTAL_ALIGNMENT_LEFT, size.x - 24, Cfg.fs(10), Look.dim())
			y += 34.0
			if list.is_empty():
				if y >= clip.position.y and y + 16 <= clip.end.y:
					draw_string(font, Vector2(16, y + 12), part[3], HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(11), Look.dim())
				y += 22.0
			for s in list:
				if y >= clip.position.y and y + ROW - 4 <= clip.end.y:
					_row(g, s, int(picked.get(s["key"], 0)), n, lim, Rect2(8, y, size.x - 16, ROW - 4))
				y += ROW
			y += 8.0
		_content_h = y - start + top + 8.0
		scroll = clampf(scroll, 0.0, maxf(0.0, _content_h - size.y))

	func _row(g: Control, s: Dictionary, k: int, total: int, lim: int, r: Rect2) -> void:
		var on := k > 0
		var multi := int(s["n"]) > 1
		var cnt_w := 82.0 if multi else 0.0
		var ib := Rect2(r.end.x - cnt_w - 24.0, r.position.y + (r.size.y - 20.0) / 2.0, 20.0, 20.0)
		var ihov := _add(ib, ["inspect", s["key"]])
		var hov := _add(Rect2(r.position, Vector2(r.size.x - cnt_w - 26.0, r.size.y)), ["pick", s["key"]])
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(Look.col("accent").darkened(0.55), 0.8) if on else Color(Look.col("panel_alt"), 0.85 if hov else 0.55)
		sb.border_color = Look.col("gold") if on else Color(Look.col("border"), 0.7)
		sb.set_border_width_all(2 if on else 1)
		sb.set_corner_radius_all(6)
		draw_style_box(sb, r)
		var bx := Rect2(r.position + Vector2(6, (r.size.y - 14) / 2.0), Vector2(14, 14))
		draw_rect(bx, Color(0, 0, 0, 0.35), true)
		draw_rect(bx, Look.col("gold") if on else Color(1, 1, 1, 0.5), false, 1.5)
		if on:
			draw_polyline(PackedVector2Array([bx.position + Vector2(3, 7), bx.position + Vector2(6, 11), bx.position + Vector2(12, 3)]), Look.col("gold"), 2.0, true)
		var isb := StyleBoxFlat.new()
		isb.bg_color = Color(Look.col("accent").darkened(0.3), 0.7 if ihov else 0.35)
		isb.border_color = Color(Look.col("accent"), 0.9)
		isb.set_border_width_all(1)
		isb.set_corner_radius_all(5)
		draw_style_box(isb, ib)
		draw_arc(ib.position + Vector2(9, 9), 4.4, 0.0, TAU, 14, Look.col("text"), 1.6, true)
		draw_line(ib.position + Vector2(12, 12), ib.position + Vector2(16, 16), Look.col("text"), 2.0, true)
		var mold := str(s["mold"])
		g.call("_draw_die", Vector2(r.position.x + 38, r.get_center().y), 12.0, mold, str(s["pig"]), "", 0.0, self)
		var font := Cfg.font()
		var fs := Cfg.fs(12)
		var name := "%s ×%d" % [mold, s["n"]]
		draw_string(Cfg.heading_font(), Vector2(r.position.x + 56, r.position.y + 13), name, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 60 - cnt_w, fs, Look.col("text"))
		draw_string(font, Vector2(r.position.x + 56, r.position.y + 26), str(g.call("_pig_name", str(s["pig"]))), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 60 - cnt_w, Cfg.fs(10), Look.dim())
		if not multi:
			return
		var x := r.end.x - cnt_w
		var cy := r.position.y + (r.size.y - 22) / 2.0
		_btn(Rect2(x, cy, 24, 22), "−", ["cnt", s["key"], -1], k > 0, Look.col("accent"))
		draw_string(Cfg.heading_font(), Vector2(x + 24, cy + 16), str(k), HORIZONTAL_ALIGNMENT_CENTER, 30, Cfg.fs(13), Look.col("gold") if on else Look.dim())
		_btn(Rect2(x + 54, cy, 24, 22), "+", ["cnt", s["key"], 1], k < int(s["n"]) and total < lim, Look.col("accent"))


## The themed results card at the bottom.
class ResultCard extends Control:
	var over: Control

	func _process(_dt: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var g: Control = over.guild
		if g == null:
			return
		var w := minf(size.x - 40.0, 980.0)
		var note: String = g.call("notice_text")
		if note != "":   # nothing ticked: say so instead of rolling
			var f := Cfg.heading_font()
			var fs := Cfg.fs(16)
			var left := 270.0 if not over.picker.folded else 54.0   # keep clear of the dice panel
			var r := Rect2(left, size.y - 74.0, minf(size.x - left - 20.0, 640.0), 54.0)
			Look.panel(self, r, Color(Look.col("panel"), 0.95), Look.col("warn"))
			draw_string(f, Vector2(r.position.x, r.get_center().y + fs * 0.35), note, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, Look.col("warn"))
			return
		var h: float = g.call("results_height", w, true)
		if h <= 0.0:
			return
		g.call("draw_results", self, Rect2((size.x - w) / 2.0, size.y - h - 18.0, w, h), true)
