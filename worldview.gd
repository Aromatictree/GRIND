extends Control
## The Radar page's world map.

signal go(what: String, field: Dictionary)   # "ring" (that tab's Radar), "card" (its info card), "board"

const Cfg := preload("res://cfg.gd")
const Look := preload("res://skin.gd")
const LANDS := ["forest", "mountain", "castle", "ruins", "lake", "tower", "cave"]

var fields: Array = []       # {name, sid, open, state, needs, hp, calls, size, foe, next, quests: [[id, name, exp, active]], n, when, report}
var hub: Dictionary = {}     # the Hub's own field, drawn as the town
var picked := ""
var _t := 0.0
var _since := 0.0
var _spots := {}             # name -> centre, as drawn
var _btns: Array = []        # [Rect2, what]
var _hover := ""
var _lands := {}             # name -> landmark


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_keys.spots = _key_spots
	_keys.press = _key_press
	add_child(_keys)


var _keys := preload("res://pagekeys.gd").new()
var _model_key := 0
var _look := 0


func _key_spots() -> Array:
	var out := _btns.map(func(b): return [b[0], ["btn", b[1]]])
	for nm in _spots:
		if picked == "" or not _panel_rect().has_point(_spots[nm]):
			out.append([Rect2(_spots[nm] - Vector2(42, 48), Vector2(84, 92)), ["place", nm]])
	return out


func _key_press(what: Array) -> void:
	if what[0] == "btn":
		_press(what[1])
	else:
		picked = "" if picked == what[1] else str(what[1])
		queue_redraw()


func _press(b: String) -> void:
	if b == "close":
		picked = ""
		queue_redraw()
	else:
		go.emit(b, _field(picked))


## Nobody uses a Hub tab here: the town is simply the middle of the map.
func _plain_town() -> bool:
	return not bool(hub.get("open", false)) and int(hub.get("n", 0)) == 0 and (hub.get("quests", []) as Array).is_empty()


func set_model(f: Array, h: Dictionary) -> void:
	var k := [f, h].hash()
	if k == _model_key:
		return
	_model_key = k
	fields = f
	hub = h
	_lands = lands_for(fields.map(func(x): return str(x["name"])))
	queue_redraw()


func _process(dt: float) -> void:
	if not is_visible_in_tree():
		return
	_t += dt
	_since += dt
	var busy := (fields + [hub]).any(func(x): return x.get("state", "") == "working" or bool(x.get("needs", false)))
	if not busy and not fields.any(func(x): return x["open"]):   # nothing on the map moves: draw again only for a new look
		var look := [Look.version, Look.t.hash(), Cfg.fs(100)].hash()
		if look != _look:
			_look = look
			queue_redraw()
		return
	if _since >= (0.066 if busy else 0.25):
		_since = 0.0
		queue_redraw()


static func _seed(name: String, salt: String) -> float:
	return float(absi((name + salt).hash()) % 10007) / 10007.0


## A landmark for each name: its own pick, unless that one is already used more than its fair share.
static func lands_for(names: Array) -> Dictionary:
	var out := {}
	var used := {}
	var most := ceili(names.size() / float(LANDS.size()))
	for nm in names:
		var k := int(_seed(nm, "land") * LANDS.size()) % LANDS.size()
		while int(used.get(k, 0)) >= most:
			k = (k + 1) % LANDS.size()
		used[k] = int(used.get(k, 0)) + 1
		out[nm] = LANDS[k]
	return out


## Where field i of n goes inside r: evenly round the town on two rings, nudged a little by its name.
static func spot(i: int, n: int, name: String, r: Rect2) -> Vector2:
	var a := -PI * 0.5 + TAU * (i + 0.5 * (_seed(name, "a") - 0.5)) / maxf(1.0, n)
	var ring := 0.94 if n <= 5 or i % 2 == 0 else 0.56
	return r.get_center() + Vector2(cos(a) * r.size.x * 0.5, sin(a) * r.size.y * 0.5) * ring


func _panel_w() -> float:
	return minf(clampf(size.x * 0.30, 280.0, 440.0), size.x - 20.0) if picked != "" else 0.0


## The panel floats over the map, on the side away from the place you picked. (It used to squeeze the map, so every
## place slid out from under the mouse and the next click hit something else, 2026-12-24.)
func _panel_rect() -> Rect2:
	var w := _panel_w()
	if w <= 0.0:
		return Rect2()
	var at: Vector2 = _spots.get(picked, Vector2.ZERO)
	return Rect2(10.0 if at.x > size.x * 0.5 else size.x - w - 10.0, 10.0, w, size.y - 20.0)


func _draw() -> void:
	var font := Cfg.font()
	var bold := Cfg.bold_font()
	_btns = []
	_spots = {}
	var W := size.x
	var area := Rect2(0, 0, W, size.y)
	draw_rect(Rect2(Vector2.ZERO, size), Color(Look.col("bg").lerp(Color("0c2233"), 0.5), 0.96), true)
	if size.y < 210.0 and not fields.is_empty():   # everything would lie on top of each other
		picked = ""
		draw_multiline_string(font, Vector2(16, size.y * 0.5 - Cfg.fs(13)), "The map needs a taller window. The buttons above open each tab's own radar.", HORIZONTAL_ALIGNMENT_CENTER, W - 32.0, Cfg.fs(13), -1, Look.col("text"))
		return
	for i in 60:   # ripples on the sea
		var p := Vector2(W * fposmod(i * 0.61803, 1.0), size.y * fposmod(i * 0.75488, 1.0))
		draw_line(p, p + Vector2(10, 0), Color(1, 1, 1, 0.04 + 0.03 * sin(_t + i)), 1.0)
	# One big island, its coast always the same
	var c := area.get_center()
	var coast := PackedVector2Array()
	var shoal := PackedVector2Array()
	for k in 72:
		var a := TAU * k / 72.0
		var wob := 0.93 + 0.035 * sin(a * 3.0 + 1.0) + 0.03 * sin(a * 7.0 + 0.4) + 0.018 * sin(a * 13.0)
		var d := Vector2(cos(a) * W * 0.5, sin(a) * size.y * 0.5)
		coast.append(c + d * wob)
		shoal.append(c + d * (wob + 0.025))
	draw_colored_polygon(shoal, Color(0.35, 0.65, 0.7, 0.22))
	draw_colored_polygon(coast, Look.col("panel_alt").lerp(Color("3c5a3a"), 0.45))
	draw_polyline(coast + PackedVector2Array([coast[0]]), Color("d9c99a", 0.6), 2.0, true)
	var lab := float(Cfg.fs(12))
	var foot := float(Cfg.fs(11)) + 14.0 if not fields.is_empty() and size.y > 400.0 else 0.0
	var inner := area.grow_individual(-minf(W * 0.13, 120.0), -56.0, -minf(W * 0.13, 120.0), -56.0 - lab - foot)
	for i in fields.size():
		_spots[fields[i]["name"]] = spot(i, fields.size(), str(fields[i]["name"]), inner)
	# Roads first, under everything
	for f in fields:
		_road(c, _spots[f["name"]], f)
	for f in fields:
		_place(f, _spots[f["name"]], font, bold)
	_town(c, bold)
	_spots["\u0001hub"] = c
	if fields.is_empty():
		_say(font, "Open a Claude tab and it appears here as a place.", Cfg.fs(14), Look.col("text"))
	elif foot > 0.0 and picked == "":
		var help := "Click a place for more  ·  crossed swords: working  ·  !: needs you  ·  campfire: resting  ·  faded: not open"
		for short in ["Click a place for more  ·  !: needs you  ·  faded: not open", "Click a place for more"]:
			if font.get_string_size(help, HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(11)).x > W - 20.0:
				help = short
		_say(font, help, Cfg.fs(11), Color(Look.col("text"), 0.8))
	if _panel_w() > 0.0:
		_draw_panel(_panel_rect(), font, bold)


func _say(font: Font, text: String, fs: int, c: Color) -> void:
	var p := Vector2(0, size.y - 10.0)
	draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, 5, Color(0, 0, 0, 0.7))
	draw_string(font, p, text, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, c)


func _road(a: Vector2, b: Vector2, f: Dictionary) -> void:
	var side := (b - a).orthogonal().normalized() * (_seed(str(f["name"]), "r") - 0.5) * 70.0
	var pts := PackedVector2Array()
	for k in 25:
		var u := k / 24.0
		pts.append(a.lerp(b, u) + side * sin(u * PI))
	var on: bool = f.get("state", "") == "working"
	var col := Color("d9c08a", 0.55 if f["open"] else 0.18)
	for k in range(0, 24, 2):
		draw_line(pts[k], pts[k + 1], Look.col("gold") if on else col, 3.0 if on else 2.0, true)
	if on:   # couriers running to the fight
		for j in 3:
			var u2 := fposmod(_t * 0.35 + j / 3.0, 1.0)
			var kk := mini(23, int(u2 * 24.0))
			draw_circle(pts[kk].lerp(pts[kk + 1], u2 * 24.0 - kk), 3.5, Color.WHITE)


func _place(f: Dictionary, p: Vector2, font: Font, bold: Font) -> void:
	var nm: String = f["name"]
	var a := 1.0 if f["open"] else 0.38
	var k := 1.0 + (0.08 if nm == _hover or nm == picked else 0.0)
	if nm == picked:
		draw_arc(p, 50.0, 0, TAU, 40, Look.col("accent"), 2.5, true)
	draw_set_transform(p, 0.0, Vector2.ONE * k * clampf(Cfg.scale() * 0.85, 0.9, 1.4))
	_land(_lands.get(nm, "forest"), a)
	draw_set_transform(Vector2.ZERO)
	var st := str(f.get("state", ""))
	if st == "working":
		var r := 46.0 + 1.5 * sin(_t * 2.5)   # a slow pulse, calm enough to click
		draw_arc(p, r, 0, TAU, 40, Look.col("bad"), 2.5, true)
		var q := p + Vector2(0, -48)
		for s in [-1.0, 1.0]:
			draw_line(q + Vector2(-8 * s, 8), q + Vector2(8 * s, -8), Color(0, 0, 0, 0.7), 5.0, true)
			draw_line(q + Vector2(-8 * s, 8), q + Vector2(8 * s, -8), Color.WHITE, 2.5, true)
	elif f["open"] and not f.get("needs", false):   # a small campfire: resting
		var q2 := p + Vector2(26, 16)
		draw_colored_polygon(PackedVector2Array([q2 + Vector2(-5, 4), q2 + Vector2(0, -8 - 2.0 * sin(_t * 5.0)), q2 + Vector2(5, 4)]), Color("ff9a3c"))
	if f.get("needs", false):
		var by := absf(sin(_t * 4.0)) * 6.0
		draw_circle(p + Vector2(0, -50 - by), 10.0, Look.col("warn"))
		draw_string(bold, p + Vector2(-10, -45 - by), "!", HORIZONTAL_ALIGNMENT_CENTER, 20, 15, Color(0.08, 0.08, 0.1))
	var fs := Cfg.fs(12)
	var tw := bold.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var lp := p + Vector2(-tw * 0.5, 38.0 + fs)
	draw_string_outline(bold, lp, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0, 0, 0, 0.75 * maxf(a, 0.6)))
	draw_string(bold, lp, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, maxf(a, 0.6)))
	var small := Cfg.fs(10)
	var sub := "%d calls" % int(f.get("calls", 0)) if st == "working" else ("%d quest%s" % [int(f["n"]), "" if int(f["n"]) == 1 else "s"] if int(f.get("n", 0)) > 0 else "")
	if sub != "":
		var sw := font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x
		draw_string_outline(font, p + Vector2(-sw * 0.5, 40.0 + fs + small), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, small, 4, Color(0, 0, 0, 0.7))
		draw_string(font, p + Vector2(-sw * 0.5, 40.0 + fs + small), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color(Look.col("gold"), maxf(a, 0.6)))


## Small landmarks around (0, 0), about 60 px wide.
func _land(kind: String, a: float) -> void:
	var tex := Look.extra("landmarks/" + kind)
	if tex:   # Tonzoffun's landmarks, 96 x 96
		draw_texture_rect(tex, Rect2(-39, -46, 78, 78), false, Color(1, 1, 1, a))
		return
	draw_circle(Vector2(0, 8), 26.0, Color(0.32, 0.47, 0.27, 0.55 * a))
	var stone := Color(0.72, 0.7, 0.66, a)
	var dark := Color(0.42, 0.4, 0.42, a)
	match kind:
		"forest":
			for t in [Vector2(-15, 10), Vector2(14, 12), Vector2(0, 2), Vector2(-6, 18), Vector2(8, 20)]:
				draw_rect(Rect2(t + Vector2(-1.5, 0), Vector2(3, 6)), Color(0.4, 0.27, 0.16, a), true)
				draw_colored_polygon(PackedVector2Array([t + Vector2(-9, 1), t + Vector2(0, -19), t + Vector2(9, 1)]), Color(0.2, 0.5, 0.28, a))
		"mountain":
			for m in [[Vector2(-12, 20), 15.0, 27.0], [Vector2(9, 22), 20.0, 40.0]]:
				var b: Vector2 = m[0]
				draw_colored_polygon(PackedVector2Array([b + Vector2(-m[1], 0), b + Vector2(0, -m[2]), b + Vector2(m[1], 0)]), dark)
				draw_colored_polygon(PackedVector2Array([b + Vector2(-m[1] * 0.32, -m[2] * 0.68), b + Vector2(0, -m[2]), b + Vector2(m[1] * 0.32, -m[2] * 0.68)]), Color(0.95, 0.96, 1.0, a))
		"castle":
			draw_rect(Rect2(-15, -2, 30, 22), stone, true)
			for x in [-20.0, 10.0]:
				draw_rect(Rect2(x, -14, 10, 34), stone.darkened(0.12), true)
				draw_colored_polygon(PackedVector2Array([Vector2(x - 2, -14), Vector2(x + 5, -27), Vector2(x + 12, -14)]), Color(0.7, 0.25, 0.25, a))
			draw_rect(Rect2(-4, 8, 8, 12), Color(0.2, 0.15, 0.15, a), true)
		"ruins":
			for x2 in [-18.0, -6.0, 6.0, 17.0]:
				var hh := 14.0 + 12.0 * fposmod(x2 * 0.37, 1.0)
				draw_rect(Rect2(x2 - 3, 20 - hh, 6, hh), stone, true)
				draw_rect(Rect2(x2 - 5, 18, 10, 4), dark, true)
			draw_rect(Rect2(-22, 3, 20, 4), stone, true)
		"lake":
			var pts := PackedVector2Array()
			for k in 24:
				pts.append(Vector2(cos(TAU * k / 24.0) * 24.0, 9.0 + sin(TAU * k / 24.0) * 13.0))
			draw_colored_polygon(pts, Color(0.25, 0.55, 0.75, a))
			for j in 3:
				draw_line(Vector2(-12 + j * 6, 4 + j * 5), Vector2(j * 6, 4 + j * 5), Color(1, 1, 1, 0.45 * a), 1.5)
		"tower":
			draw_rect(Rect2(-8, -16, 16, 38), stone, true)
			draw_rect(Rect2(-11, -20, 22, 6), dark, true)
			draw_colored_polygon(PackedVector2Array([Vector2(-11, -20), Vector2(0, -36), Vector2(11, -20)]), Color(0.35, 0.3, 0.6, a))
			draw_rect(Rect2(-3, -8, 6, 8), Color(1.0, 0.85, 0.4, a), true)
		_:
			draw_circle(Vector2(0, 8), 20.0, dark)
			draw_rect(Rect2(-22, 12, 44, 14), Color(0.32, 0.47, 0.27, a), true)
			draw_circle(Vector2(0, 8), 10.0, Color(0.08, 0.06, 0.1, a))
			draw_rect(Rect2(-10, 8, 20, 6), Color(0.08, 0.06, 0.1, a), true)


## The root town: houses round a gate ring that turns.
func _town(c: Vector2, bold: Font) -> void:
	if picked == "\u0001hub":
		draw_arc(c, 80.0, 0, TAU, 48, Look.col("accent"), 2.5, true)
	var town := Look.extra("landmarks/hub-town")
	if town:
		draw_texture_rect(town, Rect2(c - Vector2(72, 82), Vector2(144, 144)), false)
		_town_name(c, bold)
		return
	draw_circle(c, 54.0, Color("6d5a3e", 0.85))
	draw_arc(c, 54.0, 0, TAU, 48, Color("d9c99a"), 3.0, true)
	for i in 9:
		var p := c + Vector2.from_angle(TAU * i / 9.0 + 0.2) * 38.0
		draw_rect(Rect2(p - Vector2(7, 3), Vector2(14, 11)), Color("e8d8b0"), true)
		draw_colored_polygon(PackedVector2Array([p + Vector2(-9, -3), p + Vector2(0, -12), p + Vector2(9, -3)]), Color("b5533c") if i % 2 == 0 else Color("4f6fa5"))
	var g := Look.col("teal")
	draw_arc(c, 18.0, _t * 0.15, _t * 0.15 + PI * 1.5, 30, g, 3.0, true)
	draw_arc(c, 12.0, -_t * 0.2, -_t * 0.2 + PI * 1.3, 24, Look.col("gold"), 2.0, true)
	_town_name(c, bold)


func _town_name(c: Vector2, bold: Font) -> void:
	var fs := Cfg.fs(14)
	var nm := "Town" if _plain_town() else str(hub.get("name", "Hub"))
	var tw := bold.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string_outline(bold, c + Vector2(-tw * 0.5, 58.0 + fs), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color(0, 0, 0, 0.8))
	draw_string(bold, c + Vector2(-tw * 0.5, 58.0 + fs), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Look.col("gold"))
	if hub.get("needs", false):
		draw_circle(c + Vector2(40, -44), 10.0, Look.col("warn"))
		draw_string(bold, c + Vector2(30, -39), "!", HORIZONTAL_ALIGNMENT_CENTER, 20, 15, Color(0.08, 0.08, 0.1))


func _field(name: String) -> Dictionary:
	if name == "\u0001hub":
		return hub
	for f in fields:
		if f["name"] == name:
			return f
	return {}


func _draw_panel(r: Rect2, font: Font, bold: Font) -> void:
	var f := _field(picked)
	if f.is_empty():
		picked = ""
		return
	draw_rect(Rect2(r.position + Vector2(5, 7), r.size), Color(0, 0, 0, 0.35), true)
	Look.panel(self, r, Color(Look.col("panel"), 0.97), Look.col("accent"))
	var x := r.position.x + 16.0
	var w := r.size.x - 32.0
	var f1 := Cfg.fs(13)
	var f2 := Cfg.fs(11)
	var y := r.position.y + 14.0
	var hd := Cfg.fs(18)
	Look.title(self, Cfg.heading_font(), Vector2(x, y + hd), "Town" if picked == "\u0001hub" and _plain_town() else str(f.get("name", "?")), HORIZONTAL_ALIGNMENT_LEFT, w - 24.0, hd, Look.col("gold"))
	_btns.append([Rect2(r.end.x - 34.0, y, 24, 24), "close"])
	draw_string(bold, Vector2(r.end.x - 34.0, y + 18), "×", HORIZONTAL_ALIGNMENT_CENTER, 24, 18, Look.dim())
	y += hd + 12.0
	# GDScript lambdas copy locals, so the running height is kept in an array
	var yy := [y]
	var line := func(t: String, fnt: Font, fs: int, col: Color, most := 3) -> void:
		if yy[0] > r.end.y - 60.0:
			return
		var ht := fnt.get_multiline_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, w, fs, most).y
		draw_multiline_string(fnt, Vector2(x, yy[0] + fnt.get_ascent(fs)), t, HORIZONTAL_ALIGNMENT_LEFT, w, fs, most, col)
		yy[0] += ht + 4.0
	var st := str(f.get("state", ""))
	if picked == "\u0001hub" and _plain_town():
		line.call("The middle of the map. Every Claude tab is a place around it; its road lights up while it works.", font, f1, Look.col("text"), 5)
	else:
		line.call({"working": "In battle: %s" % str(f.get("foe", "")), "waiting": "Resting at camp"}.get(st, "Not open right now") if not f.get("needs", false) else "Waiting on your answer", bold, f1,
		Look.col("bad").lightened(0.2) if st == "working" else (Look.col("warn") if f.get("needs", false) else (Look.col("good") if st != "" else Look.dim())))
	if f.has("hp"):
		line.call("HP %d%%%s" % [int(f["hp"]), "  ·  %d calls this fight" % int(f["calls"]) if st == "working" else ""], font, f2, Look.dim())
	if str(f.get("report", "")) != "":
		line.call("Last battle: " + str(f["report"]), font, f2, Look.dim())
	if str(f.get("next", "")) != "":
		yy[0] += 6.0
		line.call("NEXT STEP", bold, f2, Look.col("gold"))
		line.call(str(f["next"]), font, f1, Look.col("text"), 6)
	if not (f.get("quests", []) as Array).is_empty():
		yy[0] += 6.0
		line.call("QUESTS", bold, f2, Look.col("gold"))
		for q in f["quests"]:
			line.call("%s  %s" % [q[0], q[1]], font, f1, Look.col("text") if q[3] else Color(Look.col("text"), 0.7), 2)
			line.call("%s EXP%s" % [q[2], "  ·  active" if q[3] else ""], font, f2, Look.col("teal") if q[3] else Look.dim())
	if str(f.get("when", "")) != "":
		yy[0] += 4.0
		line.call(str(f["when"]), font, f2, Look.dim())
	var btns: Array = ([["Live radar", "ring"], ["Info card", "card"]] if f.get("open", false) else []) + [["Quest Board", "board"]]
	var wide := func(b: Array) -> float: return font.get_string_size(b[0], HORIZONTAL_ALIGNMENT_LEFT, -1, f1).x + 18.0
	var bx := x
	var by := r.end.y - f1 - 30.0
	if btns.reduce(func(a, b): return a + wide.call(b) + 8.0, -8.0) > w:   # they wrap in a narrow panel
		by -= f1 + 20.0
	for b in btns:
		var bw: float = wide.call(b)
		if bx + bw > x + w and bx > x:
			bx = x
			by += f1 + 20.0
		var br := Rect2(bx, by, bw, f1 + 14.0)
		var hot := br.has_point(get_local_mouse_position())
		draw_rect(br, Color(Look.col("accent"), 0.3 if hot else 0.12), true)
		draw_rect(br, Look.col("accent"), false, 1.0)
		draw_string(font, br.position + Vector2(9, 6 + font.get_ascent(f1) * 0.95), b[0], HORIZONTAL_ALIGNMENT_LEFT, -1, f1, Look.col("text"))
		_btns.append([br, b[1]])
		bx += bw + 8.0


func at_point(p: Vector2) -> String:
	for nm in _spots:
		if p.distance_to(_spots[nm]) <= (56.0 if nm == "\u0001hub" else 38.0):
			return nm
	return ""


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion:
		var h := at_point(ev.position) if not _panel_rect().has_point(ev.position) else ""
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h != "" or _btns.any(func(b): return (b[0] as Rect2).has_point(ev.position)) else Control.CURSOR_ARROW
		if h != _hover:
			_hover = h
			queue_redraw()
	elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		for b in _btns:
			if (b[0] as Rect2).has_point(ev.position):
				_press(b[1])
				return
		if _panel_rect().has_point(ev.position):
			return
		var hit := at_point(ev.position)
		if ev.double_click and hit != "" and _field(hit).get("open", false):
			go.emit("ring", _field(hit))
			return
		picked = hit
		queue_redraw()
