extends Control
## Close-up of any hero, summon or monster. Click one in a battle, the Bestiary or the Guild's cards.
## Every animation on its sheet has a button; zoom, drag, turn it round, or flip through everyone. No slow motion or frame
## stepping on purpose. Monsters you haven't beaten stay out of the flipping, as in the Bestiary.

signal card_wanted(sid: String)

const Cfg := preload("res://cfg.gd")
const Look := preload("res://skin.gd")
const Monsters := preload("res://monsters.gd")
const HERO_POSES := [["Stand", "idle"], ["Walk", "walk"], ["Run", "run"], ["Attack", "attack"], ["Cast", "cast"], ["Take a hit", "hit"], ["Cheer", "cheer"], ["Knocked out", "ko"], ["Sit", "sit"]]
const V1_POSES := [["Stand", "idle"], ["Walk", "walk"], ["Wave", "wave"], ["Jump", "jump"], ["Act", "act"]]
const FPS := {"idle": 6.0, "sit": 3.0, "walk": 10.0, "run": 13.0, "ko": 6.0, "defeat": 7.0, "cheer": 6.0, "hit": 7.0}
const SUMMON_ABOUT := {"finder": "Tracks down files and facts by lantern light.", "worker": "Takes on the long jobs. Tired, kind, unstoppable.",
	"planner": "Measures twice and lays out the route first.", "twin": "A copy of the main AI, still loading at the edges.", "wildcard": "Whatever you need, it's somewhere in the cart."}

var list: Array = []          # [{id, name, about, kind: hero|summon|monster, path}]
var at := 0
var pose := "idle"
var zoom := 5.0
var pan := Vector2.ZERO
var flip := false
var sid := ""
var _t := 0.0
var _tex: Texture2D
var _cell := Vector2(96, 104)
var _rows := {}               # pose -> [row, frames]
var _bar: HFlowContainer
var _top: HFlowContainer
var _drag := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	visible = false
	_top = _flow()
	_bar = _flow()
	resized.connect(_place)


func _flow() -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 8)
	f.add_theme_constant_override("v_separation", 6)
	add_child(f)
	return f


## Everyone who can be looked at. beaten: species ids from the battle log; `now` is always included.
static func everyone(beaten: Dictionary, now := "") -> Array:
	var out: Array = []
	for ch in Cfg.HERO_CHOICES:
		var id := str(ch[1])
		var path := ("res://sprites/%s.png" if id in Look.CLASSIC else "res://sprites/tonzoffun/%s.png") % id
		out.append({"id": id, "name": str(Look.HERO_NAMES.get(id, id)), "about": str(Look.HERO_ABOUT.get(id, "A classic, from before Tonzoffun's art.")), "kind": "hero", "path": path})
	for s in Look.SUMMONS:
		out.append({"id": s, "name": s.capitalize(), "about": SUMMON_ABOUT[s], "kind": "summon", "path": "res://sprites/tonzoffun/%s.png" % s})
	for fs in Monsters.ORIGINALS:
		for m in Monsters.ORIGINALS[fs]:
			if beaten.has(m[0]) or str(m[0]) == now:
				out.append({"id": str(m[0]), "name": str(m[1]), "about": {"solo": "Shows up in small fights.", "party": "Shows up when the whole party is needed.", "boss": "A boss: long fights only."}[fs], "kind": "monster", "path": "res://sprites/tonzoffun/%s.png" % m[0]})
	return out


## id: a file id ("redline", "finder", "cache-rat"). title: the name it fights under, if it has one.
func open(id: String, beaten: Dictionary, session := "", title := "") -> void:
	list = everyone(beaten, id)
	at = 0
	for i in list.size():
		if list[i]["id"] == id:
			at = i
			if title != "":
				list[i]["title"] = title
	sid = session
	visible = true
	_load()
	grab_focus()


func close() -> void:
	visible = false


func go(d: int) -> void:
	at = posmod(at + d, list.size())
	_load()


func _load() -> void:
	var e: Dictionary = list[at]
	var img: Image = Look.load_image(e["path"])
	_tex = ImageTexture.create_from_image(img) if img else null
	_rows = {}
	if _tex:
		if e["kind"] == "monster":
			var c := _tex.get_width() / 6.0
			_cell = Vector2(c, c)
			_rows = {"idle": [0, 4], "hit": [1, 2], "defeat": [2, 6]}
			if _tex.get_height() >= c * 4.0:
				_rows["attack"] = [3, 4]
		else:
			_cell = Vector2(96, 104)
			for p in (HERO_POSES if Look.is_v2(_tex) else V1_POSES):
				var r: Array = Look.pose(_tex, p[1])
				if not img.get_region(Rect2i(0, int(r[0]) * 104, 96, 104)).is_invisible():   # the summons have only four rows
					_rows[p[1]] = r
	pose = "idle"
	_t = 0.0
	pan = Vector2.ZERO
	flip = false
	_fit()
	_buttons()


func _fit() -> void:
	var st := _stage()
	zoom = clampf(floorf(minf(st.size.x * 0.8 / _cell.x, st.size.y * 0.86 / _cell.y)), 1.0, 9.0)


func _button(t: String, cb: Callable, on := false, tip := "") -> Button:
	var b := Button.new()
	b.text = t
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", Cfg.fs(13))
	if on:
		for c in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(c, Look.col("gold"))
	b.pressed.connect(cb)
	return b


func _buttons() -> void:
	for f in [_top, _bar]:
		for ch in f.get_children():
			f.remove_child(ch)
			ch.queue_free()
	_top.add_child(_button("‹ Back", close, false, "Esc"))
	_top.add_child(_button("‹", go.bind(-1), false, "The one before (left arrow)"))
	_top.add_child(_button("›", go.bind(1), false, "The next one (right arrow)"))
	if sid != "":
		_top.add_child(_button("Open the tab's card", func():
			close()
			card_wanted.emit(sid)))
	var names := {"defeat": "Defeated", "idle": "Stand"}
	for p in HERO_POSES + V1_POSES:
		if not names.has(p[1]):
			names[p[1]] = p[0]
	for p in _rows:
		_bar.add_child(_button(names.get(p, p), func():
			pose = p
			_t = 0.0
			_buttons(), pose == p))
	_bar.add_child(_button("Turn round", func():
		flip = not flip
		queue_redraw()))
	_bar.add_child(_button("−", func(): _zoom(-1), false, "Mouse wheel works too; drag to move"))
	_bar.add_child(_button("+", func(): _zoom(1), false, "Mouse wheel works too; drag to move"))
	_place()


func _zoom(d: int) -> void:
	zoom = clampf(zoom + d, 1.0, 16.0)
	queue_redraw()


func _fps() -> float:
	return float(FPS.get(pose, 9.0))


func frame() -> int:
	return int(_t * _fps()) % int(_rows[pose][1]) if _rows.has(pose) else 0


func _place() -> void:
	if _top == null:
		return
	_top.position = Vector2(16, 12)
	_top.size = Vector2(maxf(60.0, size.x - 32.0), 0)
	_bar.size = Vector2(maxf(60.0, size.x - 32.0), 0)
	var h := _bar.get_combined_minimum_size().y
	_bar.position = Vector2(16, size.y - maxf(h, _bar.size.y) - 14.0)
	queue_redraw()


func _stage() -> Rect2:
	var top := 62.0 + float(Cfg.fs(22)) + float(Cfg.fs(13)) * 2.0
	var bottom := (_bar.size.y if _bar else 40.0) + 34.0
	return Rect2(16, top, maxf(40.0, size.x - 32.0), maxf(40.0, size.y - top - bottom))


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	if _bar and absf(_bar.position.y + _bar.size.y + 14.0 - size.y) > 1.0:
		_bar.position.y = size.y - _bar.size.y - 14.0
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(Look.col("bg").darkened(0.35), 0.97), true)
	if list.is_empty():
		return
	var e: Dictionary = list[at]
	var st := _stage()
	var y := 56.0 + float(Cfg.fs(22))
	Look.title(self, Cfg.bold_font(), Vector2(20, y), str(e.get("title", e["name"])), HORIZONTAL_ALIGNMENT_LEFT, size.x - 40.0, Cfg.fs(22), Look.col("gold"))
	draw_string(Cfg.font(), Vector2(20, y + Cfg.fs(13) + 7.0), "%s%s  ·  %d of %d" % [str(e["name"]) + ": " if e.has("title") else "", e["about"], at + 1, list.size()], HORIZONTAL_ALIGNMENT_LEFT, size.x - 40.0, Cfg.fs(13), Look.col("text"))
	# A quiet stage: a pool of light and the floor line
	var foot := Vector2(st.get_center().x, st.end.y - st.size.y * 0.07) + pan
	draw_rect(st, Color(Look.col("panel"), 0.7), true)
	draw_rect(st, Color(Look.col("border"), 0.5), false, 1.0)
	for i in 5:
		var pts := PackedVector2Array()
		for k in 32:
			pts.append(foot + Vector2(cos(k * TAU / 32.0) * _cell.x * zoom * (0.6 - i * 0.08), sin(k * TAU / 32.0) * _cell.x * zoom * (0.09 - i * 0.012)))
		draw_colored_polygon(pts, Color(Look.col("accent"), 0.05))
	if _tex == null:
		draw_string(Cfg.font(), st.get_center() - Vector2(st.size.x * 0.5, 0), "This one has no sheet of its own.", HORIZONTAL_ALIGNMENT_CENTER, st.size.x, Cfg.fs(14), Look.dim())
		return
	var f := frame()
	var sz := _cell * zoom
	var dst := Rect2((foot - Vector2(sz.x * 0.5, sz.y * 0.94)).round(), sz)
	var src := Rect2(Vector2(f, _rows[pose][0]) * _cell, _cell)
	if flip:
		draw_set_transform(Vector2(dst.position.x * 2.0 + dst.size.x, 0), 0.0, Vector2(-1, 1))
	draw_texture_rect_region(_tex, dst, src)
	draw_set_transform(Vector2.ZERO)
	draw_string(Cfg.font(), Vector2(st.position.x + 10, st.end.y - 10), "%d× size  ·  wheel zooms, drag moves" % int(zoom), HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(11), Look.dim())


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		if ev.pressed and ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom(1)
		elif ev.pressed and ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom(-1)
		elif ev.button_index == MOUSE_BUTTON_LEFT:
			_drag = ev.pressed
		accept_event()
	elif ev is InputEventMouseMotion and _drag:
		pan += ev.relative
		queue_redraw()


## Before the page's own shortcuts (Esc, arrows, M) get the key.
func _input(ev: InputEvent) -> void:
	if not visible or not (ev is InputEventKey) or not ev.pressed:
		return
	match ev.keycode:
		KEY_ESCAPE:
			close()
		KEY_LEFT:
			go(-1)
		KEY_RIGHT:
			go(1)
		KEY_F8:
			return
	get_viewport().set_input_as_handled()
