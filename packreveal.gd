extends Control
## Opens like a booster pack (2026-12-27): what you crafted, or what your finished quests dropped. Everything in it is already
## yours before this opens, so closing it early loses nothing. Click or Enter turns a card; Esc closes.
## A card is turned by its edge: the back narrows, the front widens (2026-12-28), and a new find gets one sweep of light. Reveal all
## turns everything at once without waiting. Calm mode and Instant crafting show every card face up from the start.

const Cfg := preload("res://cfg.gd")
const Look := preload("res://skin.gd")
signal treat_wanted
var cards: Array = []       # [{title, sub, draw: Callable(ci, centre, radius), fresh, n}], the new finds first
var _box: HFlowContainer
var _foot: HFlowContainer
var _down: Array = []       # the buttons still face down


func open(host: Control, title: String, note: String, list: Array, treat := "") -> void:
	cards = list
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	host.add_child(self)
	var mid := CenterContainer.new()
	mid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(mid)
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(Look.col("panel").lerp(Color.BLACK, 0.15), 1.0)
	sb.border_color = Look.col("gold")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(Look.radius())
	sb.set_content_margin_all(18)
	pc.add_theme_stylebox_override("panel", sb)
	mid.add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	var w := clampf(host.size.x - 60.0, 260.0, 660.0 * maxf(1.0, Cfg.scale() / 1.4))
	v.custom_minimum_size.x = w
	pc.add_child(v)
	for l in [[title, 22, Look.col("gold")], [note, 13, Look.dim()]]:
		var lb := Label.new()
		lb.text = l[0]
		lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lb.add_theme_font_size_override("font_size", Cfg.fs(l[1]))
		lb.add_theme_color_override("font_color", l[2])
		v.add_child(lb)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var cw := 118.0 * maxf(1.0, Cfg.scale() / 1.4)
	var per := maxi(1, int(w / (cw + 10.0)))
	sc.custom_minimum_size.y = minf(host.size.y - 230.0 * maxf(1.0, Cfg.scale() / 1.4), ceilf(float(cards.size()) / per) * (cw * 1.25 + 10.0) + 4.0)
	sc.custom_minimum_size.y = maxf(sc.custom_minimum_size.y, 90.0)
	v.add_child(sc)
	_box = HFlowContainer.new()
	_box.alignment = FlowContainer.ALIGNMENT_CENTER
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.add_theme_constant_override("h_separation", 10)
	_box.add_theme_constant_override("v_separation", 10)
	sc.add_child(_box)
	var hidden := 0
	for c in cards:
		var b := Button.new()
		b.custom_minimum_size = Vector2(cw, cw * 1.25)
		b.set_meta("card", c)
		var closed: bool = bool(c.get("fresh", false)) and hidden < 3 and not _still()   # up to three to turn over yourself
		hidden += 1 if closed else 0
		b.set_meta("closed", closed)
		b.tooltip_text = "A new find: click to turn it over" if closed else "%s\n%s" % [c["title"], c.get("sub", "")]
		if closed:
			_down.append(b)
		b.draw.connect(_paint.bind(b))
		b.pressed.connect(_turn.bind(b))
		_box.add_child(b)
	_foot = HFlowContainer.new()
	_foot.alignment = FlowContainer.ALIGNMENT_CENTER
	_foot.add_theme_constant_override("h_separation", 8)
	v.add_child(_foot)
	_buttons(treat)


func _buttons(treat: String) -> void:
	for x in _foot.get_children():
		_foot.remove_child(x)
		x.queue_free()
	var list: Array = []
	if not _down.is_empty():
		list.append(["Reveal all", reveal_all])
	if treat != "":
		list.append([treat, func(): treat_wanted.emit(); close()])
	list.append(["Done", close])
	set_meta("treat", treat)
	for x in list:
		var b := Button.new()
		b.text = x[0]
		b.pressed.connect(x[1])
		_foot.add_child(b)
	(_foot.get_child(0) as Button).grab_focus()


func close() -> void:
	if not is_queued_for_deletion():
		queue_free()


static func _still() -> bool:
	return bool(Cfg.data.get("calm", false)) or str(Cfg.data.get("craft_anim", "full")) == "instant"


## Everything face up now, however big the batch: no card waits for another.
func reveal_all() -> void:
	for b in _down.duplicate():
		_turn(b, true)


func _flip(k: float, b: Button) -> void:
	b.set_meta("turn", k)
	b.scale = Vector2(maxf(0.02, absf(cos(k * PI))), 1.0 + 0.05 * sin(k * PI))
	b.queue_redraw()


func _shine(k: float, b: Button) -> void:
	b.set_meta("shine", k)
	b.queue_redraw()


func _turn(b: Button, at_once := false) -> void:
	if not is_instance_valid(b) or not bool(b.get_meta("closed")):
		return
	b.set_meta("closed", false)
	_down.erase(b)
	var c: Dictionary = b.get_meta("card")
	b.tooltip_text = "%s\n%s" % [c["title"], c.get("sub", "")]
	if at_once or _still():
		b.set_meta("turn", 1.0)
		b.queue_redraw()
	else:
		var quick := str(Cfg.data.get("craft_anim", "full")) == "quick"
		b.pivot_offset = b.size * 0.5
		b.set_meta("turn", 0.0)
		var tw := b.create_tween()
		tw.tween_method(_flip.bind(b), 0.0, 1.0, 0.16 if quick else 0.34).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		if bool(c.get("fresh", false)):
			tw.tween_method(_shine.bind(b), 0.0, 1.0, 0.3 if quick else 0.55)
	if _down.is_empty():
		_buttons(str(get_meta("treat")))


func _paint(b: Button) -> void:
	var c: Dictionary = b.get_meta("card")
	var r := Rect2(Vector2.ZERO, b.size)
	var closed := bool(b.get_meta("closed")) or float(b.get_meta("turn", 1.0)) < 0.5   # the back until it stands on its edge
	var sb := StyleBoxFlat.new()
	sb.bg_color = Look.col("accent").darkened(0.65) if closed else Look.col("panel_alt")
	sb.border_color = Look.col("gold") if closed or bool(c.get("fresh", false)) or b.has_focus() else Look.col("border")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(9)
	b.draw_style_box(sb, r)
	var f := Cfg.font()
	var bold := Cfg.bold_font()
	if closed:
		b.draw_string(bold, Vector2(0, r.size.y * 0.5 + 10.0), "?", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, Cfg.fs(26), Look.col("gold"))
		return
	(c["draw"] as Callable).call(b, Vector2(r.size.x * 0.5, r.size.y * 0.38), r.size.x * 0.2)
	var fs := Cfg.fs(11)
	while fs > 7 and bold.get_string_size(str(c["title"]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > r.size.x - 8.0:
		fs -= 1   # "Bone White d1" could be a d10 or a d12: smaller, never cut
	b.draw_string(bold, Vector2(4, r.size.y * 0.76), str(c["title"]), HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 8.0, fs, Look.col("text"), TextServer.JUSTIFICATION_NONE)
	b.draw_string(f, Vector2(4, r.size.y * 0.91), "NEW" if bool(c.get("fresh", false)) else str(c.get("sub", "")), HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 8.0, Cfg.fs(10), Look.col("gold") if bool(c.get("fresh", false)) else Look.dim())
	var k := float(b.get_meta("shine", 1.0))
	if k > 0.0 and k < 1.0:   # one sweep of light over a new find, and a frame that fades
		var w := r.size.x * 0.34
		var x := lerpf(-w * 1.6, r.size.x + w * 0.6, k)
		var band := PackedVector2Array()
		for p: Vector2 in [Vector2(x + w * 0.6, 3), Vector2(x + w * 1.6, 3), Vector2(x + w, r.size.y - 3), Vector2(x, r.size.y - 3)]:
			band.append(Vector2(clampf(p.x, 3.0, r.size.x - 3.0), p.y))
		if band[1].x - band[0].x > 1.0 and band[2].x - band[3].x > 1.0:
			b.draw_colored_polygon(band, Color(1, 0.95, 0.75, 0.35 * sin(k * PI)))
		b.draw_rect(r.grow(-1.0 - 8.0 * k), Color(Look.col("gold"), 0.9 * (1.0 - k)), false, 2.5)
	if int(c.get("n", 1)) > 1:
		b.draw_string(bold, Vector2(0, 8.0 + Cfg.fs(12)), "×%d" % int(c["n"]), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 8.0, Cfg.fs(12), Look.col("gold"))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.7), true)


func _input(ev: InputEvent) -> void:
	if not ev is InputEventKey:
		return
	if ev.keycode == KEY_ESCAPE:
		if ev.pressed:
			close()
	elif ev.is_action("ui_accept") or ev.is_action("ui_focus_next") or ev.is_action("ui_focus_prev") or ev.is_action("ui_left") or ev.is_action("ui_right") or ev.is_action("ui_up") or ev.is_action("ui_down"):
		return   # the buttons take these
	get_viewport().set_input_as_handled()
