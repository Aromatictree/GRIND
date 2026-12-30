extends Control
## Potion effects (2026-12-06; designed in reward preview v3): drinking a potion plays a 15-second effect around the
## edges. Fire Tonic: flames rising from below (redone 2026-12-08: layered flame tongues, embers, a warm glow);
## Mana Draught: bubbles rising; Healing Potion: green sparkles and drifting leaves; Star Elixir: twinkling stars and
## a shooting star. Clicks pass through.
## Where it plays (Settings › Guild page › "Potion effect", user 2026-12-08): the whole window, every battle room,
## or both. The rooms read Cfg.potion and call draw_fx() on their own canvas.

const Cfg := preload("res://cfg.gd")
const LEN := 15.0
var kind := "Healing Potion"
var t := 0.0


## Drink: set Cfg.potion for the battle rooms and/or play over the window, as the setting says.
static func drink(host: Control, potion: String) -> void:
	var where := str(Cfg.data.get("potion_fx", "window"))
	if where in ["rooms", "both"]:
		Cfg.potion = {"kind": potion, "at": Time.get_ticks_msec() / 1000.0}
	if where in ["window", "both"]:
		load("res://potionfx.gd").new().play(host, potion)


## Seconds into the battle rooms' potion effect, or -1 when none is playing.
static func room_t() -> float:
	if Cfg.potion.is_empty():
		return -1.0
	var tt := Time.get_ticks_msec() / 1000.0 - float(Cfg.potion.get("at", 0.0))
	if tt > LEN:
		Cfg.potion = {}
		return -1.0
	return tt


func play(host: Control, potion: String) -> void:
	kind = potion
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(self)


func _process(dt: float) -> void:
	t += dt
	if t > LEN:
		queue_free()
	queue_redraw()


static func _fr(x: float) -> float:
	return x - floorf(x)


## A point on rect r's edge: u runs once round the frame; returns [position, inward direction].
static func _edge(r: Rect2, u: float) -> Array:
	var w := r.size.x
	var h := r.size.y
	var d := fmod(u, 1.0) * 2.0 * (w + h)
	var o := r.position
	if d < w:
		return [o + Vector2(d, h), Vector2.UP]
	d -= w
	if d < h:
		return [o + Vector2(w, h - d), Vector2.LEFT]
	d -= h
	if d < w:
		return [o + Vector2(w - d, 0), Vector2.DOWN]
	d -= w
	return [o + Vector2(0, d), Vector2.RIGHT]


func _draw() -> void:
	draw_fx(self, Rect2(Vector2.ZERO, size), kind, t, 1.0)


## Draw potion `kind` at time tt round rect r on canvas ci. sc scales the flames and sparkles (smaller in a room).
static func draw_fx(ci: CanvasItem, r: Rect2, kind: String, tt: float, sc: float) -> void:
	var fade := clampf(tt / 0.8, 0.0, 1.0) * clampf((LEN - tt) / 1.5, 0.0, 1.0)
	if fade <= 0.0:
		return
	if kind == "Fire Tonic":
		_fire(ci, r, tt, sc, fade)
		return
	var tint: Color = {"Mana Draught": Color("4aa3ff"), "Healing Potion": Color("6fdc7a"), "Star Elixir": Color("b9e6ff")}.get(kind, Color.WHITE)
	for k in 6:   # a soft glow round the frame
		ci.draw_rect(Rect2(r.position + Vector2(k * 4, k * 4), r.size - Vector2(k * 8, k * 8)), Color(tint, 0.05 * fade * (1.0 - k / 6.0)), false, 4.0)
	var n := int(clampf((r.size.x + r.size.y) / 18.0, 24.0, 90.0))
	for i in n:
		var p0 := _fr(i * 0.6180339 + 0.13)
		var p1 := _fr(i * 0.3819660 + 0.71)
		var sz := (0.6 + 0.8 * _fr(i * 0.7548776)) * sc
		var e := _edge(r, p0)
		var at: Vector2 = e[0]
		var inn: Vector2 = e[1]
		var ph := fmod(tt * 0.5 + p1, 1.0)
		match kind:
			"Mana Draught":   # bubbles drifting inward
				var c := at + inn * ph * 90.0 * sc + inn.orthogonal() * sin(ph * 9.0 + p1 * 6.0) * 6.0 * sc
				ci.draw_arc(c, 4.0 * sz + ph * 3.0 * sc, 0.0, TAU, 14, Color(tint, 0.7 * (1.0 - ph) * fade), 1.5, true)
				ci.draw_circle(c + Vector2(-1.5, -1.5) * sz, 1.2 * sz, Color(1, 1, 1, 0.6 * (1.0 - ph) * fade))
			"Healing Potion":   # sparkles and little leaves floating up
				var c2 := at + inn * (10.0 + ph * 60.0) * sc + Vector2(0, -ph * 30.0 * sc)
				if int(p1 * 10.0) % 3 == 0:
					var lf := PackedVector2Array([c2 + Vector2(-5, 0) * sz, c2 + Vector2(0, -3) * sz, c2 + Vector2(5, 0) * sz, c2 + Vector2(0, 3) * sz])
					ci.draw_colored_polygon(lf, Color(Color("3f9a3a"), 0.8 * (1.0 - ph) * fade))
				else:
					ci.draw_line(c2 - Vector2(4, 0) * sz, c2 + Vector2(4, 0) * sz, Color(tint, 0.9 * (1.0 - ph) * fade), 1.5)
					ci.draw_line(c2 - Vector2(0, 4) * sz, c2 + Vector2(0, 4) * sz, Color(tint, 0.9 * (1.0 - ph) * fade), 1.5)
			_:   # Star Elixir: twinkling stars near the edges
				var c3 := at + inn * (8.0 + p1 * 50.0) * sc
				var tw := 0.5 + 0.5 * sin(tt * 5.0 + p1 * 30.0)
				ci.draw_line(c3 - Vector2(5, 0) * sz * tw, c3 + Vector2(5, 0) * sz * tw, Color(1, 1, 1, 0.9 * fade), 1.5)
				ci.draw_line(c3 - Vector2(0, 5) * sz * tw, c3 + Vector2(0, 5) * sz * tw, Color(1, 1, 1, 0.9 * fade), 1.5)
	if kind == "Star Elixir":   # a shooting star every few seconds
		var sp := fmod(tt, 4.0) / 1.2
		if sp < 1.0:
			var a0 := r.position + Vector2(r.size.x * 0.15, r.size.y * 0.1)
			var a1 := r.position + Vector2(r.size.x * 0.75, r.size.y * 0.35)
			var head := a0.lerp(a1, sp)
			ci.draw_line(head - (a1 - a0).normalized() * 70.0 * sc, head, Color(1, 1, 1, 0.5 * fade), 2.0, true)
			ci.draw_circle(head, 3.0 * sc, Color(1, 1, 1, fade))


## Fire Tonic (redone 2026-12-08: fire always burns upward.
## A warm glow rises from the bottom; a row of flame tongues along the bottom edge, each three layers (red, orange,
## a yellow core) that flicker and sway; smaller tongues climb the lower part of both sides; embers float up.
static func _fire(ci: CanvasItem, r: Rect2, tt: float, sc: float, fade: float) -> void:
	var b := r.end.y
	var gh := minf(r.size.y * 0.45, 160.0 * sc)
	for k in 10:   # warm glow from below
		var f := float(k) / 10.0
		ci.draw_rect(Rect2(r.position.x, b - gh * (1.0 - f), r.size.x, gh / 10.0 + 1.0), Color(Color("ff6a1a"), 0.16 * fade * f * f), true)
	for k in 5:   # a faint hot rim round the sides
		ci.draw_rect(Rect2(r.position + Vector2(k * 3, k * 3), r.size - Vector2(k * 6, k * 6)), Color(Color("ff7a2a"), 0.035 * fade * (1.0 - k / 5.0)), false, 3.0)
	# Flames along the bottom, then up each side (lower 55%), shrinking as they climb
	var fw := 44.0 * sc
	var bottom_n := int(ceilf(r.size.x / (fw * 0.7)))
	var side_n := int(ceilf(r.size.y * 0.55 / (fw * 0.75)))
	for i in bottom_n:   # a taller back row, offset half a step, behind the front row
		var x := r.position.x + (float(i) + 1.0) * r.size.x / bottom_n
		_flame(ci, Vector2(x, b + 4.0 * sc), Vector2.UP, fw * 1.25, 1.35, 20.0 + i * 1.91, tt, sc, fade * 0.85)
	for i in bottom_n:
		var x := r.position.x + (float(i) + 0.5) * r.size.x / bottom_n
		_flame(ci, Vector2(x, b + 4.0 * sc), Vector2.UP, fw, 0.85, i * 1.37, tt, sc, fade)
	for side in [0, 1]:
		var x0 := r.position.x if side == 0 else r.end.x
		var inn := Vector2.RIGHT if side == 0 else Vector2.LEFT
		for j in side_n:
			var f := float(j) / maxf(1.0, side_n)
			var y := b - 10.0 * sc - f * r.size.y * 0.55
			# side flames lean inward at the base but still point up
			_flame(ci, Vector2(x0 - inn.x * 3.0 * sc, y), (Vector2.UP * 1.4 + inn * 0.6).normalized(), fw * 0.8, 1.0 - f * 0.65, 50.0 + j * 2.11 + side * 7.0, tt, sc, fade)
	# Embers: little sparks rising and drifting, fading out as they cool
	var en := int(clampf(r.size.x / 14.0, 16.0, 70.0))
	for i in en:
		var s0 := _fr(i * 0.6180339 + 0.29)
		var s1 := _fr(i * 0.4142135 + 0.57)
		var life := 2.2 + s1 * 1.6
		var ph := fmod(tt + s1 * 7.0, life) / life
		var ex := r.position.x + s0 * r.size.x + sin(tt * 2.0 + i) * 10.0 * sc * ph
		var ey := b - 8.0 * sc - ph * gh * 1.6
		var ec := Color("ffd27a").lerp(Color("ff4a10"), ph)
		var es := (1.0 + 1.6 * (1.0 - ph)) * sc
		ci.draw_rect(Rect2(ex - es * 0.5, ey - es * 0.5, es, es), Color(ec, 0.9 * fade * (1.0 - ph)), true)


## One flame tongue at base, pointing along up, width w; s (0..1) shrinks it; seed varies the flicker.
static func _flame(ci: CanvasItem, base: Vector2, up: Vector2, w: float, s: float, seed: float, tt: float, sc: float, fade: float) -> void:
	var side := up.orthogonal()
	var flick := 0.75 + 0.25 * sin(tt * 8.3 + seed * 3.1) + 0.12 * sin(tt * 13.7 + seed * 5.3)
	var h := (30.0 + 46.0 * _fr(seed * 0.618) ** 1.5 + 14.0 * sin(tt * 1.3 + seed)) * sc * s * flick   # uneven heights that rise and fall
	var sway := sin(tt * 3.1 + seed * 2.3) * 7.0 * sc * s
	var layers := [[1.0, 1.0, Color("c8260c"), 0.55], [0.72, 0.8, Color("ff6a14"), 0.75], [0.42, 0.55, Color("ffd34a"), 0.9]]
	for L in layers:
		var lw: float = w * s * float(L[0]) * 0.5
		var lh: float = h * float(L[1])
		var pts := PackedVector2Array()
		var steps := 9
		for k in steps + 1:   # left side up to the tip, then down the right: a teardrop
			var f := float(k) / steps
			var wid := lw * pow(1.0 - f, 1.2) * (0.8 + 0.4 * sin(PI * f))   # round body, pointed tip
			pts.append(base + up * lh * f + side * (-wid + sway * f * f))
		for k in range(steps - 1, -1, -1):
			var f := float(k) / steps
			var wid := lw * pow(1.0 - f, 1.2) * (0.8 + 0.4 * sin(PI * f))   # round body, pointed tip
			pts.append(base + up * lh * f + side * (wid + sway * f * f))
		ci.draw_colored_polygon(pts, Color(L[2] as Color, float(L[3]) * fade))
