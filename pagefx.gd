extends Control
## Page change animation (2026-12-02, then "3 kind of page
## transition and then just make an option to turn it off").
## Wipe: a curtain in the theme's background color covers the new page and pulls back across it, led by a
## glowing edge in the theme's gold with accent sparkles riding it (about 0.3 s). Going to a later page the
## curtain pulls back to the right, to an earlier page to the left.
## Gate: the new page opens from its center inside a widening gold ring (like the gate rings), with a
## second, fainter ring trailing and sparkles circling the edge (about 0.4 s).
## Fade is handled in main.gd (modulate). Drawn over the pages but under the CRT overlay; clicks pass through.

const Look := preload("res://skin.gd")
const GATE_SLOWER := 1.35  # the gate covers more ground than the wipe, so it gets a little longer
var dur := 0.3  # test aid --flip=PAGE:SECONDS:MODE slows it for screenshots

var _rect := Rect2()
var _dir := 1
var _mode := "wipe"
var _t := -1.0
var _sparks: Array = []   # [position fraction (y for wipe, angle for gate), phase, size]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)


func play(rect: Rect2, dir: int, mode := "wipe") -> void:
	_rect = Rect2(rect.position - global_position, rect.size)
	_dir = 1 if dir >= 0 else -1
	_mode = mode
	_t = 0.0
	_sparks.clear()
	for i in (14 if mode == "wipe" else 18):
		_sparks.append([randf(), randf() * TAU, randf_range(1.5, 3.5)])
	set_process(true)
	queue_redraw()


func _length() -> float:
	return dur * GATE_SLOWER if _mode == "gate" else dur


func _process(delta: float) -> void:
	_t += delta
	if _t >= _length():
		_t = -1.0
		set_process(false)
	queue_redraw()


func _draw() -> void:
	if _t < 0.0 or _rect.size.x <= 0.0 or _rect.size.y <= 0.0:
		return
	var k := clampf(_t / _length(), 0.0, 1.0)
	var e := 1.0 - pow(1.0 - k, 3.0)  # ease out: fast start, soft landing
	var fade := 1.0 - smoothstep(0.75, 1.0, k)
	if _mode == "gate":
		_draw_gate(e, fade)
	else:
		_draw_wipe(e, fade)


## The curtain colour: the theme's background, nearly opaque.
func _curtain() -> Color:
	return Color(Look.col("bg"), 0.97)


## Faint scanlines so the curtain reads as a screen, not a hole.
func _scanlines(r: Rect2) -> void:
	var c := Color(Look.col("accent"), 0.05)
	var y := r.position.y
	while y < r.end.y:
		draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), c, 1.0)
		y += 4.0


## A four-point star, like the gate rings' sparkles.
func _star(p: Vector2, r: float, c: Color) -> void:
	draw_line(p - Vector2(r * 2.0, 0), p + Vector2(r * 2.0, 0), c, 1.0)
	draw_line(p - Vector2(0, r * 2.0), p + Vector2(0, r * 2.0), c, 1.0)
	draw_circle(p, r * 0.5, c)


func _draw_wipe(e: float, fade: float) -> void:
	var w := _rect.size.x
	var edge := _rect.position.x + (e * w if _dir > 0 else (1.0 - e) * w)
	var gold := Look.col("gold")
	var acc := Look.col("accent")
	# The curtain: the part of the new page not shown yet
	var cover := Rect2(edge, _rect.position.y, _rect.end.x - edge, _rect.size.y) if _dir > 0 \
		else Rect2(_rect.position.x, _rect.position.y, edge - _rect.position.x, _rect.size.y)
	if cover.size.x > 0.0:
		draw_rect(cover, _curtain())
		_scanlines(cover)
	# The leading edge: a soft glow, then a bright core line
	for g in [[18.0, 0.10], [8.0, 0.22], [3.0, 0.55]]:
		var gw: float = g[0]
		draw_rect(Rect2(edge - gw * 0.5, _rect.position.y, gw, _rect.size.y), Color(gold, float(g[1]) * fade))
	draw_line(Vector2(edge, _rect.position.y), Vector2(edge, _rect.end.y), Color(gold.lightened(0.4), 0.95 * fade), 1.5)
	# Sparkles riding the edge
	for s in _sparks:
		var sy: float = _rect.position.y + float(s[0]) * _rect.size.y
		var tw := 0.5 + 0.5 * sin(float(s[1]) + _t * 30.0)
		var r: float = float(s[2]) * (0.6 + 0.6 * tw)
		_star(Vector2(edge - _dir * 4.0, sy), r, Color(acc.lightened(0.3), 0.85 * fade * tw))


func _draw_gate(e: float, fade: float) -> void:
	var c := _rect.get_center()
	var reach := c.distance_to(_rect.position) + 12.0  # center to a corner, plus the ring's glow
	var rad := e * reach
	var gold := Look.col("gold")
	var acc := Look.col("accent")
	# The curtain: the page minus the open circle. Cut each half separately; the circle's center sits on
	# the halves' shared edge, so the cut never leaves a hole (which draw_colored_polygon can't show).
	if rad < 1.0:
		draw_rect(_rect, _curtain())
		_scanlines(_rect)
	else:
		var circle := PackedVector2Array()
		for i in 48:
			circle.append(c + Vector2.from_angle(TAU * i / 48.0) * rad)
		var halves := [
			Rect2(_rect.position, Vector2(c.x - _rect.position.x, _rect.size.y)),
			Rect2(Vector2(c.x, _rect.position.y), Vector2(_rect.end.x - c.x, _rect.size.y)),
		]
		for h: Rect2 in halves:
			var box := PackedVector2Array([h.position, Vector2(h.end.x, h.position.y), h.end, Vector2(h.position.x, h.end.y)])
			for poly: PackedVector2Array in Geometry2D.clip_polygons(box, circle):
				if poly.size() >= 3 and not Geometry2D.triangulate_polygon(poly).is_empty():   # a sliver can't be filled
					draw_colored_polygon(poly, _curtain())
		# Scanlines only in the corners still covered: short strips outside the circle
		var sc := Color(acc, 0.05)
		var y := _rect.position.y
		while y < _rect.end.y:
			var dy := absf(y - c.y)
			var half := sqrt(maxf(rad * rad - dy * dy, 0.0))
			var lx := c.x - half
			var rx := c.x + half
			if lx > _rect.position.x:
				draw_line(Vector2(_rect.position.x, y), Vector2(lx, y), sc, 1.0)
			if rx < _rect.end.x:
				draw_line(Vector2(rx, y), Vector2(_rect.end.x, y), sc, 1.0)
			y += 4.0
	# The ring: soft glow, bright core, and a fainter ring trailing inside it (kept inside the page)
	for g in [[16.0, 0.10], [7.0, 0.22], [3.0, 0.55]]:
		_ring(c, rad, Color(gold, float(g[1]) * fade), float(g[0]))
	_ring(c, rad, Color(gold.lightened(0.4), 0.95 * fade), 1.5)
	if rad > 20.0:
		_ring(c, rad * 0.72, Color(gold, 0.30 * fade), 1.5)
	# Sparkles circling the ring, turning with the page direction
	for s in _sparks:
		var ang: float = float(s[0]) * TAU + _dir * _t * 4.0
		var p := c + Vector2.from_angle(ang) * rad
		if not _rect.has_point(p):
			continue
		var tw := 0.5 + 0.5 * sin(float(s[1]) + _t * 30.0)
		var r: float = float(s[2]) * (0.6 + 0.6 * tw)
		_star(p, r, Color(acc.lightened(0.3), 0.85 * fade * tw))


## A circle drawn in short pieces, skipping the pieces outside the page so it never covers the nav bar.
func _ring(c: Vector2, rad: float, col: Color, width: float) -> void:
	var inner := _rect.grow(-width * 0.5)
	if not inner.has_area():
		return
	var prev := c + Vector2(rad, 0)
	for i in range(1, 97):
		var p := c + Vector2.from_angle(TAU * i / 96.0) * rad
		if inner.has_point(prev) and inner.has_point(p):
			draw_line(prev, p, col, width)
		prev = p
