extends RefCounted
## The campfire scene.

const Cfg := preload("res://cfg.gd")
const Look := preload("res://skin.gd")
const CampSky := preload("res://campsky.gd")
const FW := 96
const FH := 104
const HIP := {"stranger": 0.6, "kite": 0.66, "abe": 0.62}
## hero, seat (share of the width), faces left, arrival delay
## Five seats since the Mage and Summoner joined (2026-12-16): three left of the fire, two right, facing it.
const SEATS := [["stranger", 0.09, false, 0.0], ["mage", 0.23, false, 0.45], ["abe", 0.37, false, 0.3], ["summoner", 0.76, true, 0.6], ["kite", 0.9, true, 0.15]]
const FIRE_X := 0.585

static var _tex := {}


static var _tex_ver := -1


static func textures() -> Dictionary:
	if _tex.is_empty() or _tex_ver != Look.version:   # reload when a sprite pick changes
		_tex_ver = Look.version
		for k in Look.SLOTS:
			var img: Image = Look.sprite(k)
			_tex[k] = ImageTexture.create_from_image(img) if img else null
	return _tex


## Who goes round with the food: the chosen crafter (realm/wardrobe.gd). [slot they'd sit in or "", sprite sheet].
static var _cook_kept := []

static func cook() -> Array:
	var id: String = preload("res://realm/wardrobe.gd").crafter()
	var tex := textures()
	for slot in SEATS:
		if Look.hero_pick(slot[0]) == id:
			return [slot[0], tex.get(slot[0])]
	if _cook_kept.is_empty() or _cook_kept[0] != id:
		var path := "res://sprites/tonzoffun/%s.png" % id
		var img: Image = Look.load_image(path) if id != "master" else null   # the Guild Master has no 2D sheet
		_cook_kept = [id, ImageTexture.create_from_image(img) if img else null]
	return ["", _cook_kept[1]] if _cook_kept[1] else ["kite", tex.get("kite")]


## The round: nearest the fire first. [[seat index, when the food changes hands], ...], and when the cook is done.
const ROUND := [2, 1, 0, 3, 4]
const FIRST := 1.75
const STEP := 0.52


static func _serve_at(i: int, skip: int) -> float:
	var at := FIRST
	for k in ROUND:
		if k == skip:
			continue
		if k == i:
			return at
		at += STEP + (0.35 if k == 0 else 0.0)   # back past the fire to the other side
	return at


static func _k(a: float, b: float, x: float) -> float:
	var v := clampf((x - a) / (b - a), 0.0, 1.0)
	return v * v * (3.0 - 2.0 * v)


## Draw the whole scene in rect v at time t. info: {what: "tea"|"food", col} for what's served (empty = nothing).
static func draw(ci: CanvasItem, v: Rect2, t: float, mode: String, info: Dictionary) -> void:
	var tex := textures()
	# The sky follows your clock (2026-12-24); it was always night before
	var sky := CampSky.at(CampSky.hour())
	CampSky.draw(ci, Rect2(v.position, Vector2(v.size.x, v.size.y * 0.86)), t)
	var tl := PackedVector2Array([Vector2(v.position.x, v.position.y + v.size.y * 0.84)])   # a dark treeline, for depth
	for k in 33:
		var fx := float(k) / 32.0
		var hh := 0.16 + 0.07 * sin(fx * 23.0) + 0.05 * sin(fx * 57.0 + 1.0) + (0.06 if k % 3 == 0 else 0.0)
		tl.append(Vector2(v.position.x + fx * v.size.x, v.position.y + v.size.y * (0.84 - hh)))
	tl.append(Vector2(v.end.x, v.position.y + v.size.y * 0.84))
	ci.draw_colored_polygon(tl, sky["trees"])
	var ground := v.position.y + v.size.y * 0.84
	ci.draw_rect(Rect2(v.position.x, ground - 10.0, v.size.x, v.end.y - ground + 10.0), sky["ground"], true)
	CampSky.fireflies(ci, Rect2(v.position, Vector2(v.size.x, v.size.y * 0.84)), t)
	var s := clampf(v.size.y / 210.0, 0.6, 1.5)
	var fire := Vector2(v.position.x + v.size.x * FIRE_X, ground)
	for i in 6:   # warm light on the ground
		var rr := (v.size.x * 0.28 - i * 18.0 * s) * (1.0 + 0.04 * sin(t * 8.0))
		_ellipse(ci, fire, rr, rr * 0.2, Color(1.0, 0.6, 0.25, 0.05))
	# Heroes: their own log under each, drawn first so the hero sits on it
	for i in SEATS.size():
		var hero: String = SEATS[i][0]
		var seat_cx := v.position.x + v.size.x * float(SEATS[i][1])
		var left_face: bool = SEATS[i][2]
		var delay: float = SEATS[i][3]
		var sw := FW * s
		var lh := FH * s * 0.2
		if not Look.is_v2(tex.get(hero)):   # heroes with a sitting pose sit on the ground
			_log(ci, Vector2(seat_cx, ground), sw * 0.8, lh)
	var tonzoffun := Look.originals() and Look.extra("camp/campfire") != null
	if tonzoffun:
		# Tonzoffun's camp set: a log behind the fire, the kettle or the pot beside it
		_prop(ci, "camp/log-seat", Vector2(v.position.x + v.size.x * 0.48, ground - 8.0 * s), 66.0 * s, sky_tint(sky))
		_prop(ci, "camp/kettle" if str(info.get("what", "")) == "tea" else "camp/cooking-pot", Vector2(v.position.x + v.size.x * 0.665, ground + 2.0 * s), 44.0 * s, Color.WHITE)
		ci.draw_texture_rect_region(Look.extra("camp/campfire"), Rect2(fire + Vector2(-48.0, -90.0) * s, Vector2(96, 96) * s), Rect2(int(t * 8.0) % 6 * 96, 0, 96, 96))
	else:
		_campfire(ci, fire, s, t)
	var who: Array = cook() if mode == "break" and not info.is_empty() else ["-", null]
	var mine := -1   # the cook's own seat, empty until the round is over
	for i in SEATS.size():
		if SEATS[i][0] == who[0]:
			mine = i
	var over := _serve_at(-1, mine) + 0.1
	for i in SEATS.size():
		var hero: String = SEATS[i][0]
		var seat_cx := v.position.x + v.size.x * float(SEATS[i][1])
		var left_face: bool = SEATS[i][2]
		var delay: float = SEATS[i][3] * 0.6
		var sw := FW * s
		var lh := FH * s * 0.2
		if i == mine and t < over + 0.7:
			continue
		var tint := Color(1.0, 0.9, 0.78).lerp(Color(1.0, 0.78, 0.55), clampf(1.0 - absf(seat_cx - fire.x) / (v.size.x * 0.5), 0.0, 1.0) * (0.6 + 0.2 * sin(t * 9.0 + i)))
		_shadow(ci, seat_cx, ground + 1.0, sw * 0.4)
		var arrive := 1.05 + delay if i != mine else 0.0   # when they reach their log
		if mode == "break" and t < arrive:
			# Running in from their side of the screen
			var from := v.position.x if not left_face else v.end.x - sw   # from the edge of the picture, never outside it
			tint.a = _k(delay, delay + 0.2, t)
			var x := lerpf(from, seat_cx - sw * 0.5, _k(delay, arrive, t))
			_sprite(ci, tex.get(hero), "run", int(t * 12.0) % 8, Vector2(x, ground + 2.0), s, left_face, tint)
			continue
		var settle := _k(arrive, arrive + 0.25, t) if mode == "break" else 1.0
		var frame := int(t * 3.0 * Cfg.pace() + i * 2) % 6
		var body := _seated(ci, tex.get(hero), hero, frame, seat_cx - sw * 0.5, ground, lh, s, left_face, tint, t, (1.0 - settle) * 6.0 * s)
		# What they hold: served one after another in a break; always in hand while resting with a meal on
		if info.is_empty():
			continue
		var dir := -1.0 if left_face else 1.0
		var chest := Vector2(seat_cx + dir * sw * 0.22, body.y + FH * s * 0.4)
		var mouth := Vector2(seat_cx + dir * sw * 0.2, body.y + FH * s * 0.2)
		var serve_at := (_serve_at(i, mine) if i != mine else over + 0.8) if mode == "break" else -1.0
		if t < serve_at:
			continue
		var wait := 0.5 + (i % 3) * 0.2 if mode == "break" else 1.0 + i * 0.7   # a moment, then the first taste
		var fly := _k(serve_at, serve_at + 0.25, t) if mode == "break" else 1.0
		var sip_t := fmod(t - serve_at - wait, 3.2)
		var sip := (t > serve_at + wait) and sip_t < 1.2
		var lift := sin(clampf(sip_t / 1.2, 0.0, 1.0) * PI) if sip else 0.0
		var hand := chest.lerp(mouth, lift)
		if fly < 1.0:   # they reach out and take it from the cook's hand
			hand += Vector2(dir * 12.0 * s, 0) * (1.0 - fly)
		var from := Vector2(seat_cx + dir * sw * 0.62, ground - FH * s * 0.42)   # where the cook holds it
		var pos := (from.lerp(hand, fly) if i != mine else hand)
		var bites := clampi(int((t - serve_at - wait) / 3.2), 0, 3) if fly >= 1.0 and mode == "break" else 0
		if str(info.get("what", "tea")) == "tea":
			_cup(ci, pos, s, info, fly >= 1.0, lift * 0.6 * dir, t)
		else:
			_food(ci, pos, s, str(info.get("name", "")), lift * 0.5 * dir, 1.0 - bites * 0.22)
		if sip and sip_t > 0.5:
			_heart(ci, Vector2(seat_cx, body.y - 4.0 - (sip_t - 0.5) * 36.0 * s), s, 1.0 - (sip_t - 0.5) / 0.7)
	if who[1]:
		_cook_round(ci, v, t, s, ground, fire, info, who[1], mine, over)


## The cook: from the pot, along the row, the food in hand until each one takes it, then to their own seat (or back to the fire).
static func _cook_round(ci: CanvasItem, v: Rect2, t: float, s: float, ground: float, fire: Vector2, info: Dictionary, tex: Texture2D, mine: int, over: float) -> void:
	if mine >= 0 and t >= over + 0.7:
		return   # sitting down with the others now
	var sw := FW * s
	var stops: Array = [[0.0, fire.x + v.size.x * 0.05], [FIRST - 0.35, fire.x + v.size.x * 0.05]]
	for k in ROUND:
		if k == mine:
			continue
		var at := _serve_at(k, mine)
		var x := v.position.x + v.size.x * float(SEATS[k][1]) + (-1.0 if SEATS[k][2] else 1.0) * sw * 0.72
		stops.append([at - 0.12, x])
		stops.append([at + 0.16, x])
	stops.append([over + 0.6, v.position.x + v.size.x * float(SEATS[mine][1]) if mine >= 0 else fire.x + v.size.x * 0.05])
	var x: float = stops[-1][1]
	var way := 0.0
	for i in range(1, stops.size()):
		if t < float(stops[i][0]):
			var k := _k(stops[i - 1][0], stops[i][0], t)
			x = lerpf(stops[i - 1][1], stops[i][1], k)
			way = signf(float(stops[i][1]) - float(stops[i - 1][1])) if absf(float(stops[i][1]) - float(stops[i - 1][1])) > 1.0 else 0.0
			break
	var left := way < 0.0 if way != 0.0 else x < fire.x   # standing: turned to whoever is being served
	var foot := Vector2(x - sw * 0.5, ground + 7.0 * s)   # a step in front of the others
	_shadow(ci, x, ground + 6.0 * s, sw * 0.4)
	var pose := "walk" if way != 0.0 else "idle"
	_sprite(ci, tex, pose, int(t * (14.0 if way != 0.0 else 3.0)) % int(Look.pose(tex, pose)[1]), foot, s, left, Color(1.0, 0.9, 0.78))
	if t > FIRST - 0.5 and t < _serve_at(-1, mine) - STEP + 0.02:   # the next portion in hand; it leaves with whoever takes it
		var given := false
		for k in ROUND:
			if k != mine and t >= _serve_at(k, mine) and t < _serve_at(k, mine) + 0.22:
				given = true
		if not given:
			var h := Vector2(x + (-1.0 if left else 1.0) * sw * 0.12, ground - FH * s * 0.42)
			if str(info.get("what", "tea")) == "tea":
				_cup(ci, h, s, info, true, 0.0, t)
			else:
				_food(ci, h, s, str(info.get("name", "")), 0.0, 1.0)


## Seated like the battle rooms: legs squeezed down the front of the log, the body above the hips on its top edge.
## Returns the top-left of the body so the cup can find the hands and mouth.
static func _seated(ci: CanvasItem, tex: Texture2D, k: String, frame: int, x: float, ground: float, seat_h: float, s: float, flip: bool, tint: Color, t: float, drop: float) -> Vector2:
	if Look.is_v2(tex):   # its own sitting pose, on the ground
		var foot := Vector2(x, ground + 2.0 - drop)
		_sprite(ci, tex, "sit", int(t * 3.0 * Cfg.pace() + k.length()) % 4, foot, s, flip, tint)
		return Vector2(x, ground - FH * s * 0.72)
	var pk := Look.hero_pick(k)
	var hip: float = (HIP.get(pk, 0.62) if pk in Look.CLASSIC else 0.6) if pk != "" else HIP.get(k, 0.62)
	var seat_y := ground - seat_h
	var bob := sin(t * 1.6 + k.length()) * 0.6
	var body_h := FH * s * hip
	var top := Vector2(x, seat_y - body_h + FH * s * 0.06 + bob - drop)
	if tex == null:
		ci.draw_circle(top + Vector2(FW * s * 0.5, 14.0), 10.0, Color.WHITE)
		return top
	var cx := x + FW * s * 0.5
	if flip:
		ci.draw_set_transform(Vector2(cx * 2.0, 0), 0.0, Vector2(-1, 1))
	var leg_src := Rect2(frame * FW, FH * hip, FW, FH * (0.985 - hip))
	var leg_h := seat_h + 3.0 * s
	ci.draw_texture_rect_region(tex, Rect2(Vector2(x + FW * s * 0.03, ground - leg_h + 1.0), Vector2(FW * s * 0.94, leg_h)), leg_src, tint)
	ci.draw_texture_rect_region(tex, Rect2(top, Vector2(FW * s, body_h)), Rect2(frame * FW, 0, FW, FH * hip), tint)
	if flip:
		ci.draw_set_transform(Vector2.ZERO)
	return top


static func _sprite(ci: CanvasItem, tex: Texture2D, pose: String, frame: int, foot: Vector2, s: float, flip: bool, tint: Color) -> void:
	var sz := Vector2(FW, FH) * s
	if tex == null:
		ci.draw_circle(foot + Vector2(sz.x * 0.5, -sz.y * 0.4), 12.0 * s, Color.WHITE)
		return
	var dst := Rect2(foot - Vector2(0, sz.y), sz)
	if flip:
		ci.draw_set_transform(Vector2(dst.position.x * 2.0 + dst.size.x, 0), 0.0, Vector2(-1, 1))
	ci.draw_texture_rect_region(tex, dst, Rect2(frame * FW, int(Look.pose(tex, pose)[0]) * FH, FW, FH), tint)
	if flip:
		ci.draw_set_transform(Vector2.ZERO)


static func sky_tint(sky: Dictionary) -> Color:
	return Color.WHITE.lerp(sky["ground"], 0.25)


## One of Tonzoffun's camp props, standing on foot.
static func _prop(ci: CanvasItem, path: String, foot: Vector2, side: float, tint: Color) -> void:
	var tex := Look.extra(path)
	if tex:
		ci.draw_texture_rect(tex, Rect2(foot - Vector2(side * 0.5, side), Vector2(side, side)), false, tint)


static func _log(ci: CanvasItem, base: Vector2, lw: float, lh: float) -> void:
	var r := Rect2(base.x - lw * 0.5, base.y - lh, lw, lh)
	var bark := Color("5A3A1E")
	ci.draw_rect(Rect2(r.position + Vector2(lh * 0.3, 0), Vector2(lw - lh * 0.6, lh)), bark, true)
	ci.draw_circle(Vector2(r.position.x + lh * 0.3, r.get_center().y), lh * 0.5, bark)
	ci.draw_rect(Rect2(r.position + Vector2(lh * 0.3, 0), Vector2(lw - lh * 0.6, maxf(2.0, lh * 0.22))), Color("7A4E2A"), true)
	ci.draw_rect(Rect2(r.position + Vector2(lh * 0.3, lh * 0.78), Vector2(lw - lh * 0.6, lh * 0.22)), bark.darkened(0.35), true)
	var ec := Vector2(r.end.x - lh * 0.3, r.get_center().y)
	_ellipse(ci, ec, lh * 0.32, lh * 0.5, Color("C8955A"))
	_ellipse(ci, ec, lh * 0.2, lh * 0.32, Color("A87440"))


static func _campfire(ci: CanvasItem, fire: Vector2, s: float, t: float) -> void:
	for st in [[-26, 6, 26, -4], [-26, -4, 26, 6]]:   # crossed logs, ring of stones
		ci.draw_line(fire + Vector2(st[0], st[1]) * s, fire + Vector2(st[2], st[3]) * s, Color("4a2e18"), 8.0 * s)
	for k in 7:
		var a := PI + k * PI / 6.0
		ci.draw_circle(fire + Vector2(cos(a) * 30.0, sin(a) * 6.0 + 2.0) * s, 5.0 * s, Color("5a5a62"))
	for k in 3:
		var fl := 0.8 + 0.2 * sin(t * (9.0 + k * 3.0) + k)
		var hh := (56.0 - k * 15.0) * fl * s
		var ww := (22.0 - k * 6.0) * s
		var col: Color = [Color("ff5a1a"), Color("ffa030"), Color("ffe08a")][k]
		ci.draw_colored_polygon(PackedVector2Array([fire + Vector2(-ww, -4 * s), fire + Vector2(-ww * 0.4, -hh * 0.6), fire + Vector2(sin(t * 6.0 + k) * 4.0 * s, -hh), fire + Vector2(ww * 0.4, -hh * 0.55), fire + Vector2(ww, -4 * s)]), col)
	for i in 5:
		var ph := fmod(t * 0.6 + i * 0.2, 1.0)
		ci.draw_rect(Rect2(fire + Vector2(sin(i * 7.0 + t * 2.0) * 10.0 * s, -22.0 * s - ph * 70.0 * s), Vector2(2, 2) * s * 1.5), Color(1.0, 0.75, 0.3, 1.0 - ph))


## A cup of tea or a bowl of food, tilted toward the mouth while sipping, steaming once it's in hand.
static func _cup(ci: CanvasItem, c: Vector2, s: float, info: Dictionary, steam: bool, tilt: float, t: float) -> void:
	var col := Color(str(info.get("col", "3e8fc0")))
	var u := 5.5 * s
	ci.draw_set_transform(c, tilt, Vector2.ONE)
	if str(info.get("what", "tea")) == "tea":
		ci.draw_colored_polygon(PackedVector2Array([Vector2(-u * 1.5, -u), Vector2(u * 1.5, -u), Vector2(u * 1.05, u * 1.4), Vector2(-u * 1.05, u * 1.4)]), Color("f4f1ea"))
		ci.draw_arc(Vector2(u * 1.6, 0), u * 0.55, -PI / 2, PI / 2, 8, Color("f4f1ea"), 2.0 * s)
	else:
		ci.draw_colored_polygon(PackedVector2Array([Vector2(-u * 2.0, -u * 0.8), Vector2(u * 2.0, -u * 0.8), Vector2(u * 1.2, u * 1.2), Vector2(-u * 1.2, u * 1.2)]), Color("a8774a"))
	ci.draw_line(Vector2(-u * 1.35, -u * 0.65), Vector2(u * 1.35, -u * 0.65), col, maxf(1.5, u * 0.55))
	ci.draw_set_transform(Vector2.ZERO)
	if steam:
		for i in 2:
			var ph := fmod(t * 0.7 + i * 0.5, 1.0)
			ci.draw_circle(c + Vector2(sin(ph * 6.0 + i) * u, -u * 2.0 - ph * u * 6.0), u * (0.45 + ph * 0.8), Color(1, 1, 1, 0.22 * (1.0 - ph)))


## Each dish as itself in the hand, a little smaller after each bite.
static func _food(ci: CanvasItem, c: Vector2, s: float, name: String, tilt: float, left: float) -> void:
	var u := 5.5 * s * maxf(0.4, left)
	var dish := Look.extra("icons/" + name.to_lower().replace(" ", "-"), clampi(roundi(u * 5.0), 8, 128)) if name != "" else null
	ci.draw_set_transform(c, tilt, Vector2.ONE)
	if dish:
		ci.draw_texture(dish, -dish.get_size() * 0.5)
		ci.draw_set_transform(Vector2.ZERO)
		return
	match name:
		"Burnt Toast":
			ci.draw_rect(Rect2(-u * 1.6, -u * 1.2, u * 3.2, u * 2.6), Color("1e140c"), true)
			ci.draw_circle(Vector2(-u * 0.8, -u * 1.2), u * 0.8, Color("1e140c"))
			ci.draw_circle(Vector2(u * 0.8, -u * 1.2), u * 0.8, Color("1e140c"))
			ci.draw_rect(Rect2(-u * 1.2, -u * 0.8, u * 2.4, u * 1.9), Color("3b2614"), true)
		"Star Candy":
			var pts := PackedVector2Array()
			for k in 10:
				pts.append(Vector2.from_angle(-PI / 2.0 + k * TAU / 10.0) * (u * 1.8 if k % 2 == 0 else u * 0.8))
			ci.draw_colored_polygon(pts, Color("cfe4ff"))
			ci.draw_line(Vector2(0, u * 0.6), Vector2(0, u * 3.0), Color("f4f1ea"), maxf(1.0, u * 0.3))
		"Spiced Jerky":
			ci.draw_colored_polygon(PackedVector2Array([Vector2(-u * 2.2, -u * 0.5), Vector2(u * 2.0, -u * 0.9), Vector2(u * 2.2, u * 0.3), Vector2(-u * 2.0, u * 0.7)]), Color("8a3a22"))
			ci.draw_line(Vector2(-u * 1.5, 0), Vector2(u * 1.5, -u * 0.3), Color("b8553a"), maxf(1.0, u * 0.25))
		"Honey Bread":
			ci.draw_rect(Rect2(-u * 2.0, -u * 0.6, u * 4.0, u * 1.8), Color("c98a40"), true)
			ci.draw_circle(Vector2(0, -u * 0.6), u * 2.0 * 0.62, Color("d9a250"))
			ci.draw_line(Vector2(-u, -u * 0.9), Vector2(u, -u * 0.9), Color("f0b030"), maxf(1.0, u * 0.35))
		"Mushroom Skewer":
			ci.draw_line(Vector2(-u * 3.0, u * 0.3), Vector2(u * 3.0, -u * 0.3), Color("c8a070"), maxf(1.0, u * 0.25))
			for k in 3:
				var p := Vector2(-u * 1.6 + k * u * 1.6, u * 0.15 - k * u * 0.15)
				ci.draw_circle(p, u * 0.75, Color("b8553a") if k != 1 else Color("7cf0c8"))
		"Fruit Bowl":
			ci.draw_colored_polygon(PackedVector2Array([Vector2(-u * 2.2, -u * 0.4), Vector2(u * 2.2, -u * 0.4), Vector2(u * 1.3, u * 1.3), Vector2(-u * 1.3, u * 1.3)]), Color("a8774a"))
			for k in 3:
				ci.draw_circle(Vector2(-u + k * u, -u * 0.6), u * 0.7, [Color("e8546a"), Color("3fae5a"), Color("f0b030")][k])
		"Crab Pie":
			ci.draw_colored_polygon(PackedVector2Array([Vector2(-u * 2.0, u), Vector2(u * 2.0, u), Vector2(0, -u * 1.8)]), Color("c9925a"))
			ci.draw_line(Vector2(-u * 2.0, u), Vector2(u * 2.0, u), Color("8a5a2e"), maxf(1.0, u * 0.5))
		"Crab Cakes":
			for k in 2:
				ci.draw_circle(Vector2(-u * 0.9 + k * u * 1.8, 0), u * 1.1, Color("b07a4a"))
				ci.draw_circle(Vector2(-u * 0.9 + k * u * 1.8, -u * 0.2), u * 0.7, Color("c98a5a"))
		"Roast Drake":
			ci.draw_line(Vector2(u * 0.6, u * 0.6), Vector2(u * 2.2, u * 1.8), Color("efe6cf"), maxf(1.5, u * 0.4))
			ci.draw_circle(Vector2(-u * 0.2, -u * 0.2), u * 1.4, Color("7a4a2a"))
		_:   # soups and stews: a wooden bowl
			ci.draw_colored_polygon(PackedVector2Array([Vector2(-u * 2.0, -u * 0.8), Vector2(u * 2.0, -u * 0.8), Vector2(u * 1.2, u * 1.2), Vector2(-u * 1.2, u * 1.2)]), Color("a8774a"))
			ci.draw_line(Vector2(-u * 1.35, -u * 0.65), Vector2(u * 1.35, -u * 0.65), Color("c8602a"), maxf(1.5, u * 0.55))
	ci.draw_set_transform(Vector2.ZERO)


static func _heart(ci: CanvasItem, c: Vector2, s: float, a: float) -> void:
	var r := 6.0 * s
	var col := Color(1.0, 0.45, 0.55, clampf(a, 0.0, 1.0))
	ci.draw_circle(c + Vector2(-r * 0.5, 0), r * 0.6, col)
	ci.draw_circle(c + Vector2(r * 0.5, 0), r * 0.6, col)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 1.05, r * 0.2), c + Vector2(r * 1.05, r * 0.2), c + Vector2(0, r * 1.3)]), col)


static func _shadow(ci: CanvasItem, cx: float, y: float, rx: float) -> void:
	_ellipse(ci, Vector2(cx, y), rx, maxf(2.0, rx * 0.18), Color(0, 0, 0, 0.28))


static func _ellipse(ci: CanvasItem, c: Vector2, rx: float, ry: float, col: Color) -> void:
	if rx < 0.75 or ry < 0.75:
		return
	var pts := PackedVector2Array()
	for k in 24:
		pts.append(c + Vector2(cos(k * TAU / 24.0) * rx, sin(k * TAU / 24.0) * ry))
	ci.draw_colored_polygon(pts, col)
