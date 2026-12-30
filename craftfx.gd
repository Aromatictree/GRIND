extends "res://craftkitchen.gd"
## Crafting pop-out (2026-12-05 in 3D; reworked 2026-12-28 with a worker, closer pictures and Full / Quick / Instant).
## Covers the app window like the dice pop-out. This file is the card around the scene: size, title, captions, the result line,
## the buttons, and how fast it all goes. The scenes: craftforge.gd and craftkitchen.gd; the bench and the hands: craftstage.gd;
## the worker: craftworker.gd.
##
## It is only a picture. What was made is saved before this opens (guildview.gd), so skipping, closing in the middle, a crash or
## a replay changes nothing. A click, Enter or Space skips to the result, Esc closes.
## The setting craft_anim: "full"; "quick" (starts at the last step, about 1.5 s); "instant" (the finished picture at once).

const LEN := {"die": 4.6, "brew": 4.8, "fuse": 3.0, "mold": 3.9, "tea": 10.0, "soup": 10.0, "candy": 8.0, "toast": 8.0, "fruit": 6.0, "melt": 2.8}
const QUICK := {"die": 2.5, "brew": 2.85, "fuse": 0.95, "mold": 2.4, "tea": 7.5, "soup": 7.7, "candy": 5.6, "toast": 5.4, "fruit": 4.0, "melt": 1.3}
const TITLES := {"die": "THE FORGE", "brew": "ALCHEMY", "fuse": "MOLD FUSING", "mold": "POURING A MOLD", "melt": "RECYCLING"}
const MODES := [["full", "Full"], ["quick", "Quick"], ["instant", "Instant"]]
## What is happening, until when.
const CAPTIONS := {
	"die": [[0.9, "Bracing the mold…"], [1.75, "Pouring the resin…"], [2.45, "Setting…"], [3.36, "Out it comes…"]],
	"brew": [[1.1, "Adding the ingredients…"], [2.3, "Grinding…"], [3.5, "Pouring…"], [4.3, "Cork and label…"]],
	"fuse": [[0.95, "Loading the press…"], [1.5, "Pressing…"], [2.3, "One size up"]],
	"mold": [[0.7, "Holding the box…"], [1.5, "Pouring the resin…"], [2.4, "Tapping out the bubbles…"], [3.3, "Out of the box…"], [3.75, "Does it open?"]],
	"melt": [[0.9, "Melting the spare ones…"], [1.6, "All resin again…"], [2.3, "Pouring it off…"]],
	"tea": [[1.6, "Leaves into the kettle…"], [2.6, "It sings!"], [7.1, "Pouring…"], [8.6, "Here you are…"]],
	"soup": [[1.4, "Into the pot…"], [2.9, "Stirring…"], [6.9, "Ladling…"], [7.6, "A few herbs…"], [8.8, "Here you are…"]],
	"candy": [[1.0, "Sugar and stardust…"], [2.3, "Stirring the syrup…"], [4.6, "Filling the stars…"], [5.6, "Setting…"], [7.0, "Out of the tray…"]],
	"fruit": [[1.9, "Cutting the melon…"], [4.1, "Into the bowl…"], [5.0, "A little sugar…"]],
}
const GRILLING := {"slice": [[1.4, "Slicing the bread…"], [5.4, "Toasting…"], [7.0, "Onto the board…"]], "turn": [[1.6, "Onto the grill…"], [5.4, "Turning…"], [7.0, "Onto the plate…"]],
	"flip": [[1.6, "Onto the grill…"], [5.4, "Flipping…"], [7.0, "Onto the plate…"]], "pan": [[1.6, "Onto the fire…"], [5.4, "Baking…"], [7.0, "Onto the plate…"]]}

var mode := "full"
var _buttons := HFlowContainer.new()
var _view := Rect2()
var _shown := false          # the result line is up
var _mode_button: Button


func play(g: Control, host: Control, what: String, data: Dictionary) -> void:
	guild = g
	kind = what if LEN.has(what) else "mold"
	info = data
	calm = bool(Cfg.data.get("calm", false))
	mode = str(Cfg.data.get("craft_anim", "full"))
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	host.add_child(self)
	if g and g.is_visible_in_tree():
		g.visibility_changed.connect(_guild_left)
	_buttons.alignment = FlowContainer.ALIGNMENT_CENTER
	_buttons.add_theme_constant_override("h_separation", 8)
	_buttons.add_theme_constant_override("v_separation", 4)
	_buttons.visible = false
	add_child(_buttons)
	_buttons.resized.connect(_resize_card)
	resized.connect(_resize_card)
	if kind == "die":
		_button("Roll it now", func():
			var key := "%s|%s|new" % [info["mold"], info["pig"]]
			close()
			guild.call("roll_group", key))
	_button("Watch again", replay).tooltip_text = "Replay for free. No materials are spent or items created."
	_mode_button = _button("", _next_mode)
	_mode_button.tooltip_text = "How crafting plays from now on: the whole scene, only the last step, or just the result"
	_label_mode()
	_button("Close (Esc)", close)
	_room()
	call("set_" + kind)
	t = {"quick": float(QUICK[kind]), "instant": float(LEN[kind])}.get(mode, 0.0)
	_was = t
	_step()
	grab_focus()


func _button(text: String, what: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(what)
	_buttons.add_child(b)
	return b


func _label_mode() -> void:
	for m in MODES:
		if m[0] == mode:
			_mode_button.text = "Animation: " + m[1]


func _next_mode() -> void:
	var i := 0
	for k in MODES.size():
		if MODES[k][0] == mode:
			i = k
	mode = MODES[(i + 1) % MODES.size()][0]
	Cfg.data["craft_anim"] = mode
	Cfg.save_cfg()
	_label_mode()


## The whole scene again, whatever the setting. It makes nothing: it never speaks to the workshop.
func replay() -> void:
	_go(0.0)
	grab_focus()


func skip() -> void:
	if t < LEN[kind]:
		_go(LEN[kind])


func _go(to: float) -> void:
	set_process(true)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	t = to
	_jumped = true
	for p: CPUParticles3D in [_drops, _glint, _steam, _bubbles, _sugar]:   # nothing left hanging in the air
		if p.is_inside_tree():
			p.restart()
		p.emitting = false
	_step()


func close() -> void:
	if not is_queued_for_deletion():
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		queue_free()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:   # the pieces this scene had no use for never got a parent
		for n: Node in [_top, _ring, _sugar]:
			if is_instance_valid(n) and n.get_parent() == null:
				n.free()


# ---------- frame ----------

func _process(dt: float) -> void:
	_was = t
	_jumped = false
	t += minf(dt, 0.1) * (1.25 if mode == "quick" and t < LEN[kind] else 1.0)
	_step()
	# Let the reveal settle, then retain its final frame until replay or resize.
	if t >= float(LEN[kind]) + 1.0:
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		set_process(false)


func _resize_card() -> void:
	if not _cam.is_inside_tree() or is_queued_for_deletion():
		return
	_layout()
	_aim(_foot_part() * _foot_in())
	if not is_processing():
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	queue_redraw()


func _step() -> void:
	var over: bool = t >= LEN[kind]
	if over != _shown:
		_shown = over
		_buttons.visible = over
		if over and has_focus():
			(_buttons.get_child(-1) as Button).grab_focus()
	_layout()
	call("pose_" + kind)
	_aim(_foot_part() * _foot_in())
	queue_redraw()


## 0 → 1 as the result line comes up.
func _foot_in() -> float:
	return _k(LEN[kind] - 0.5, LEN[kind] - 0.05, t)


func _foot_h() -> float:
	var h := 14.0 + Cfg.fs(17) + maxf(_buttons.size.y, _buttons.get_combined_minimum_size().y) + 14.0
	return h + (Cfg.fs(12) + 6.0 if str(info.get("note", "")) != "" else 0.0)


func _foot_part() -> float:
	return clampf(_foot_h() / maxf(1.0, _view.size.y), 0.0, 0.5)


func _card() -> Rect2:
	var w := minf(size.x - 24.0, 760.0)
	var h := minf(size.y - 24.0, minf(w * 0.86 + 44.0, 620.0))
	var slide := 0.0 if calm or mode == "instant" else (1.0 - _k(0.0, 0.3, t)) * 30.0
	return Rect2((size.x - w) / 2.0, (size.y - h) / 2.0 + slide, maxf(w, 60.0), maxf(h, 90.0))


func _head_h() -> float:
	return maxf(44.0, Cfg.fs(17) + 18.0)


## The size a text may have to fit a width, never under 8.
static func _fit(f: Font, text: String, w: float, fs: int) -> int:
	while fs > 8 and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > w:
		fs -= 1
	return fs


func _layout() -> void:
	var card := _card()
	var top := _head_h()
	_view = Rect2(card.position + Vector2(10, top), card.size - Vector2(20, top + 10.0))
	var vs := Vector2i(maxi(2, int(_view.size.x)), maxi(2, int(_view.size.y)))
	if _vp.size != vs:
		_vp.size = vs
	_buttons.size.x = _view.size.x - 12.0
	_buttons.position = Vector2(_view.position.x + 6.0, _view.end.y - maxf(_buttons.size.y, _buttons.get_combined_minimum_size().y) - 6.0)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_ESCAPE:
			close()
		elif e.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			skip()
		accept_event()
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		skip()


## While a button has the focus: Esc still closes, and the other keys stay here, or 1 to 9 and M would turn the page behind the card.
## F8 (Streamer mode) always works.
func _unhandled_key_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and e.keycode != KEY_F8 and not is_queued_for_deletion():
		if e.keycode == KEY_ESCAPE:
			close()
		get_viewport().set_input_as_handled()


## Another page came up (not by a click: the card covers the buttons). The craft is saved, so the picture just goes.
func _guild_left() -> void:
	if is_instance_valid(guild) and not guild.is_visible_in_tree():
		close()


func _caption() -> String:
	var list: Array = GRILLING[(_gear["row"] as Array)[5]] if kind == "toast" else CAPTIONS[kind]
	if kind == "toast" and bool(_gear["burnt"]) and t > 4.45 and t < 7.0:
		return "Oh no, burning!"
	for c in list:
		if t < c[0]:
			return c[1]
	return "" if _shown else "Click or press Enter to skip"


# ---------- drawing ----------

func _tag(f: Font, at: Vector3, text: String, fs: int, col: Color, a: float) -> void:
	var p := _cam.unproject_position(at) + _view.position
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	p.x = clampf(p.x - w * 0.5, _view.position.x + 4.0, maxf(_view.position.x + 4.0, _view.end.x - w - 4.0))
	draw_string_outline(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(4, fs / 4), Color(0, 0, 0, 0.7 * a))
	draw_string(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(col, a))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.6 * (1.0 if mode == "instant" else _k(0.0, 0.25, t - (float(QUICK[kind]) if mode == "quick" else 0.0) if t < LEN[kind] else 9.0))), true)
	var card := _card()
	Look.glow(self, card, Look.col("accent"))
	Look.panel(self, card, Color(Look.col("panel"), 0.97), Color(Look.col("border"), 0.95))
	var head := Cfg.heading_font()
	var font := Cfg.font()
	var title: String = TITLES.get(kind, "THE KITCHEN")
	var base := card.position.y + _head_h() * 0.5 + Cfg.fs(17) * 0.36
	var tw := head.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(17)).x
	Look.title(self, head, Vector2(card.position.x + 14, base), title, HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(17), Look.col("gold"))
	var room := card.size.x - tw - 44.0
	if room > 60.0:
		draw_string(font, Vector2(card.end.x - 16.0 - room, base - 1.0), _caption(), HORIZONTAL_ALIGNMENT_RIGHT, room, _fit(font, _caption(), room, Cfg.fs(12)), Look.dim())
	draw_texture_rect(_vp.get_texture(), _view, false)
	_tags(head)
	var a := _foot_in()
	if a <= 0.0:
		return
	var foot := Rect2(_view.position.x, _view.end.y - _foot_h() * a, _view.size.x, _foot_h() * a)
	draw_rect(foot, Color(Look.col("panel"), 0.96), true)
	draw_rect(Rect2(foot.position, Vector2(foot.size.x, 1.5)), Color(Look.col("gold"), 0.8 * a), true)
	if a < 0.5:
		return
	var y := foot.position.y + 8.0 + Cfg.fs(17)
	draw_string(head, Vector2(foot.position.x + 6.0, y), str(info.get("line", "")), HORIZONTAL_ALIGNMENT_CENTER, foot.size.x - 12.0, _fit(head, str(info.get("line", "")), foot.size.x - 12.0, Cfg.fs(17)), Color(Look.col("title"), a))
	if str(info.get("note", "")) != "":
		draw_string(font, Vector2(foot.position.x + 6.0, y + Cfg.fs(12) + 6.0), str(info["note"]), HORIZONTAL_ALIGNMENT_CENTER, foot.size.x - 12.0, _fit(font, str(info["note"]), foot.size.x - 12.0, Cfg.fs(12)), Color(Look.col("teal"), a))


## Words that belong to things in the scene: counts and sizes.
func _tags(head: Font) -> void:
	var gold := Look.col("gold")
	var n := int(info.get("count", 1))
	match kind:
		"die":
			if _tray and t > 3.7:
				_tag(head, _tray.position + Vector3(0, 3.6, 0), "×%d" % n, Cfg.fs(24), gold, _k(3.7, 3.95, t))
		"fuse":
			if t > 2.3:
				var a := _k(2.3, 2.6, t)
				_tag(head, _big_ghost.position + Vector3(0, 6.0, 0), str(info.get("to", "")) + (" ×%d" % n if n > 1 else ""), Cfg.fs(24), gold, a)
				_tag(head, (_bits[3] as Node3D).position + Vector3(0, 3.6, 0), str(info.get("from", "")), Cfg.fs(17), Look.col("text"), a)
		"tea":
			if t > 1.8 and t < 2.7:
				_tag(head, (P["Kettle"] as Node3D).position + Vector3(6.5, 8.0 + (t - 1.8), 0), "Wheeee!", Cfg.fs(18), Look.col("title"), _io(1.8, 1.95, 2.5, 2.7, t))
		"melt":
			var kept: Array = []
			for size in ["d4", "d6"]:
				if int(info.get(size, 0)) > 0:
					kept.append("%d %s" % [int((info.get("left", {}) as Dictionary).get(size, info.get("keep", 3))), size])
			_tag(head, Vector3(-11.0, 4.0, 0.9), "Kept: " + ", ".join(kept), Cfg.fs(14), Look.col("text"), 1.0)
			if t > 2.2:
				_tag(head, (P["Bowl"] as Node3D).position + Vector3(0, 4.4, 0), "+%d resin" % int(info.get("resin", 0)), Cfg.fs(20), gold, _k(2.2, 2.45, t))
