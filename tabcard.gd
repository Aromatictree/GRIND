extends VBoxContainer
## The info card, one design for every theme (2026-12-24): who's fighting what on top, the conversation on the left,
## quest, last battle, party and latest steps on the right. Colours and fonts come from the theme. main.gd builds the
## model; the older cards (Classic, Comms link, Mail) can still be picked in Settings.

signal go(what: String)      # ring, board, log

const Cfg := preload("res://cfg.gd")
const Look := preload("res://skin.gd")
const Comms := preload("res://commsview.gd")
const BattleLog := preload("res://battlelog.gd")
var model := {}
var _key := 0


func set_model(m: Dictionary) -> void:
	if m.hash() == _key and get_child_count() > 0:
		return
	var same: bool = str(m.get("sid", "")) == str(model.get("sid", ""))
	var was: Array = find_children("*", "ScrollContainer", true, false).map(func(s): return s.scroll_vertical) if same else []
	_key = m.hash()
	model = m
	_build()
	if not was.is_empty():
		var now := find_children("*", "ScrollContainer", true, false)
		for i in mini(was.size(), now.size()):
			now[i].set_deferred("scroll_vertical", was[i])


func _label(t: String, fs: int, c: Color, bold := false, wrap := false) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", Cfg.fs(fs))
	l.add_theme_color_override("font_color", c)
	if bold:
		l.add_theme_font_override("font", Cfg.bold_font())
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _panel(c: Color, title := "") -> VBoxContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(Look.col("panel_alt"), 0.75)
	sb.border_color = Color(c, 0.5)
	sb.set_border_width_all(1)
	sb.border_width_left = 4
	sb.set_corner_radius_all(mini(Look.radius(), 10))
	sb.set_content_margin_all(12)
	pc.add_theme_stylebox_override("panel", sb)
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	pc.add_child(v)
	if title != "":
		var h := _label(title, 13, Look.col("gold"))
		h.add_theme_font_override("font", Cfg.heading_font())
		v.add_child(h)
	return v


func _scroll_box(ratio: float) -> Array:
	var sc := preload("res://smoothscroll.gd").new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.size_flags_stretch_ratio = ratio
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 10)
	sc.add_child(v)
	return [sc, v]


func _bar(frac: float, c: Color, h := 10.0) -> Control:
	var b := Control.new()
	b.custom_minimum_size.y = h
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.draw.connect(func():
		b.draw_rect(Rect2(Vector2.ZERO, b.size), Color(1, 1, 1, 0.08), true)
		b.draw_rect(Rect2(Vector2.ZERO, Vector2(b.size.x * clampf(frac, 0.0, 1.0), b.size.y)), c, true))
	return b


func _build() -> void:
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()
	add_theme_constant_override("separation", 12)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var m := model
	var fight: bool = m["fighting"]
	var foe := Color(str(m["foe_hex"]))
	# ---- who against what
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	add_child(head)
	var img := Look.load_image("res://sprites/tonzoffun/portraits/%s-portrait.png" % m["art"]) if str(m["art"]) != "" else null
	if img:
		img.resize(96, 96, Image.INTERPOLATE_NEAREST)
		var tr := TextureRect.new()
		tr.texture = ImageTexture.create_from_image(img)
		tr.modulate = Color.WHITE if fight else Color(0.55, 0.55, 0.6)
		head.add_child(tr)
	var hv := VBoxContainer.new()
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.add_theme_constant_override("separation", 4)
	head.add_child(hv)
	var tl := _label(str(m["name"]), 26, Look.col("gold"))
	tl.add_theme_font_override("font", Cfg.heading_font())
	hv.add_child(tl)
	hv.add_child(_label(("Fighting " if fight else "Beat ") + str(m["foe"]) + "  ·  " + str(m["state"]), 14, foe.lightened(0.3) if fight else Look.dim(), true))
	if fight:
		hv.add_child(_bar(m["foe_hp"], Look.col("bad"), 9.0))
	var tiles := HBoxContainer.new()
	tiles.add_theme_constant_override("separation", 8)
	head.add_child(tiles)
	for t in m["tiles"]:
		var v := _panel(Color(str(t[2])))
		tiles.add_child(v.get_parent())
		(v.get_parent() as Control).size_flags_vertical = Control.SIZE_SHRINK_CENTER
		(v.get_parent() as Control).custom_minimum_size.x = 92.0 * Cfg.scale() / 1.2
		var n := _label(str(t[0]), 19, Color(str(t[2])), true)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(n)
		var l := _label(str(t[1]), 11, Look.dim())
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	# ---- the two halves
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	add_child(body)
	var lb := _scroll_box(1.35)
	var rb := _scroll_box(1.0)
	body.add_child(lb[0])
	body.add_child(rb[0])
	var left: VBoxContainer = lb[1]
	var right: VBoxContainer = rb[1]
	for say in [["You asked", m["you"], m["you_when"], Look.col("accent")], [str(m["speaker"]) + (" is answering…" if fight else " answered"), "" if fight else m["reply"], "" if fight else m["reply_when"], Comms.ai_col(m["ai"])]]:
		var v2 := _panel(say[3])
		left.add_child(v2.get_parent())
		var top := HBoxContainer.new()
		v2.add_child(top)
		var wl := _label(say[0], 14, (say[3] as Color).lightened(0.3), true)
		wl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(wl)
		top.add_child(_label(str(say[2]), 11, Look.dim()))
		if str(say[1]) != "":
			var rt := RichTextLabel.new()
			rt.bbcode_enabled = true
			rt.fit_content = true
			rt.selection_enabled = true
			rt.scroll_active = false
			rt.mouse_filter = Control.MOUSE_FILTER_PASS
			for fs in ["normal_font_size", "bold_font_size", "mono_font_size"]:
				rt.add_theme_font_size_override(fs, Cfg.fs(14))
			rt.text = Comms.to_bb(str(say[1]).left(9000))
			v2.add_child(rt)
		elif fight and say[0] != "You asked":
			v2.add_child(_label("Now: " + str(m["doing"]), 13, Look.dim(), false, true))
	# ---- quest
	var q: Dictionary = m["quest"]
	var qv := _panel(Look.col("gold"), "QUEST")
	right.add_child(qv.get_parent())
	if q.is_empty():
		qv.add_child(_label("This tab has no open quest on the board.", 13, Look.dim(), false, true))
	else:
		qv.add_child(_label("%s  %s" % [q["id"], q["name"]], 16, Look.col("text"), true, true))
		qv.add_child(_label("%s EXP  ·  %s" % [q["exp"], q["status"]], 12, Look.col("teal")))
		if q["next"] != "":
			qv.add_child(_label("Next: " + str(q["next"]), 13, Look.col("text"), false, true))
		if q["waiting"] != "":
			qv.add_child(_label("Waiting on: " + str(q["waiting"]), 12, Look.col("warn"), false, true))
	# ---- last battle
	if not (m["report"] as Array).is_empty():
		var bv := _panel(Look.col("accent"), "LAST BATTLE")
		right.add_child(bv.get_parent())
		var g := GridContainer.new()
		g.columns = 2
		g.add_theme_constant_override("h_separation", 18)
		bv.add_child(g)
		for row in m["report"]:
			g.add_child(_label(str(row[0]), 13, Look.dim()))
			g.add_child(_label(str(row[1]), 13, Look.col("gold") if row[2] == "gold" else (Look.dim() if row[2] == "dim" else Look.col("text"))))
		if m.get("can_replay", false):
			var again := Button.new()
			again.text = "▶  Watch it again"
			again.tooltip_text = "The whole fight, squeezed into under a minute"
			again.focus_mode = Control.FOCUS_NONE
			again.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			again.pressed.connect(func(): go.emit("replay"))
			bv.add_child(again)
	# ---- the helpers of this fight, or of the last one
	var line_of: Dictionary = m.get("timeline", {})
	if not (line_of.get("helpers", []) as Array).is_empty():
		var sums := _panel(Look.col("purple"), "SUMMONS  ·  %d  ·  %s" % [(line_of["helpers"] as Array).size(), "this fight" if fight else "last battle"])
		right.add_child(sums.get_parent())
		var sl: Control = preload("res://summonline.gd").new()
		sl.most = 12
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.mouse_filter = Control.MOUSE_FILTER_PASS
		sums.add_child(sl)
		sl.set_data(line_of)
	# ---- party
	var pv := _panel(Look.col("good"), "PARTY")
	right.add_child(pv.get_parent())
	var most := 1.0
	for h in m["party"]:
		most = maxf(most, h[2])
	for h in m["party"]:
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 10)
		pv.add_child(r)
		var c := Color(str(h[1]))
		var nl := _label(str(h[0]), 13, c.lightened(0.15) if h[2] > 0 else Look.dim())
		nl.custom_minimum_size.x = 130.0 * Cfg.scale() / 1.2
		nl.clip_text = true
		r.add_child(nl)
		var b := _bar(h[2] / most, c, 8.0)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(b)
		r.add_child(_label(BattleLog.many(int(h[2]), "move"), 12, Look.dim()))
	# ---- latest steps
	var sv := _panel(Look.col("border"), "LATEST STEPS")
	right.add_child(sv.get_parent())
	for e in m["steps"]:
		var l2 := _label("%s  %s" % [e[0], e[1]], 12, Color(str(e[2])))
		l2.clip_text = true
		l2.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		sv.add_child(l2)
	if (m["steps"] as Array).is_empty():
		sv.add_child(_label("None yet.", 12, Look.dim()))
	# ---- deeper
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	add_child(foot)
	for b2 in [["Read the chat", "log"], ["Its ring", "ring"], ["Quest Board", "board"]]:
		var bt := Button.new()
		bt.text = b2[0]
		bt.focus_mode = Control.FOCUS_NONE
		bt.pressed.connect(func(): go.emit(b2[1]))
		foot.add_child(bt)
