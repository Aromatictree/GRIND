extends RefCounted
## The gate warp and the Rift Gate.
## A ring of light the party steps through, drawn from scratch.

const RING := Color(1.0, 0.92, 0.52)
const GLYPH := Color(0.62, 0.48, 0.12)
const SPARK := Color(0.6, 0.92, 1.0)
const GATE_BLUE := Color(0.22, 0.55, 1.0)
const GATE_GOLD := Color(0.93, 0.78, 0.36)
const IN_S := 1.25     # rings land and fade
const OUT_S := 0.95
const SPARK_S := 1.7


## How solid the body is t seconds into a warp (in: fades in as the rings pass; out: fades away).
static func body_alpha(tt: float, warp_in: bool) -> float:
	if warp_in:
		return clampf((tt - 0.12) / 0.7, 0.0, 1.0)
	return clampf(1.0 - (tt - 0.15) / 0.6, 0.0, 1.0)


## How white the body glows (the warp light), 0..1.
static func body_white(tt: float, warp_in: bool) -> float:
	if warp_in:
		return clampf(1.0 - (tt - 0.1) / 0.8, 0.0, 0.7)
	return clampf(tt / 0.35, 0.0, 0.85)


static func done(tt: float, warp_in: bool) -> bool:
	return tt >= (maxf(IN_S, SPARK_S) if warp_in else OUT_S)


## The three bands. h = body height in px, w = body width; front = the half nearer the viewer.
static func rings(ci: CanvasItem, foot: Vector2, h: float, w: float, tt: float, warp_in: bool, front: bool, spin: float) -> void:
	var rx := w * 0.62
	var ry := maxf(3.0, rx * 0.26)
	var band := clampf(h * 0.07, 3.0, 9.0)
	for i in 3:
		var d := float(i) * 0.1  # the bands follow one another
		var k := clampf((tt - d) / (0.8 if warp_in else 0.65), 0.0, 1.0)
		var ke := 1.0 - pow(1.0 - k, 2.0) if warp_in else k * k
		var up_h: float   # height above the feet, in body heights
		var a := 1.0
		if warp_in:
			# start spread above the head, end stacked at the feet (bottom ring lowest)
			up_h = lerpf(1.08 + 0.17 * (2 - i), 0.05 + 0.08 * (2 - i), ke)
			a = clampf((tt - d) / 0.12, 0.0, 1.0) * clampf((IN_S - tt) / 0.3, 0.0, 1.0)
		else:
			up_h = lerpf(0.05 + 0.08 * i, 1.15 + 0.17 * i, ke)
			a = clampf((tt - d) / 0.08, 0.0, 1.0) * clampf((OUT_S - tt) / 0.25, 0.0, 1.0)
		if a <= 0.0:
			continue
		var c := foot + Vector2(0, -h * up_h)
		_band(ci, c, rx * (1.0 + 0.04 * i), ry, band, a * (0.72 if front else 0.34), front, spin * (1.6 + 0.4 * i) + i * 1.7)


## One elliptical band with glyph ticks running along it (they slide as it spins).
static func _band(ci: CanvasItem, c: Vector2, rx: float, ry: float, band: float, a: float, front: bool, spin: float) -> void:
	var n := 24
	var a0 := 0.0 if front else PI
	var pts := PackedVector2Array()
	for j in n + 1:
		var ang := a0 + PI * j / n
		pts.append(c + Vector2(cos(ang) * rx, sin(ang) * ry))
	ci.draw_polyline(pts, RING * Color(1, 1, 1, a), band, true)
	ci.draw_polyline(pts, Color(1, 1, 1, a * 0.55), maxf(1.0, band * 0.22), true)
	# glyph ticks: short dark marks spaced around the band
	for g in 14:
		var ang := fmod(spin + TAU * g / 14.0, TAU)
		if (ang < PI) != front:
			continue
		var p := c + Vector2(cos(ang) * rx, sin(ang) * ry)
		var tick := band * (0.55 if g % 3 else 0.85)
		var skew := absf(sin(ang))  # ticks narrow toward the sides of the ellipse
		ci.draw_line(p + Vector2(0, -tick * 0.45), p + Vector2(0, tick * 0.45), GLYPH * Color(1, 1, 1, a * (0.4 + 0.5 * skew)), maxf(1.0, band * 0.28 * skew))


## Cyan four-point sparkles twinkling around a body for SPARK_S seconds after a gate-in (or during a gate-out).
static func sparkles(ci: CanvasItem, foot: Vector2, h: float, w: float, tt: float, seed_v: int) -> void:
	if tt < 0.0 or tt > SPARK_S:
		return
	var fade := clampf((SPARK_S - tt) / 0.5, 0.0, 1.0)
	for i in 9:
		var hs := float(absi((seed_v + i * 7919) * 2654435761) % 1000) / 1000.0
		var hs2 := float(absi((seed_v + i * 104729) * 40503) % 1000) / 1000.0
		var p := foot + Vector2((hs - 0.5) * w * 1.3, -h * (0.1 + hs2 * 0.95) - tt * 10.0 * hs)
		var tw := absf(sin(tt * 7.0 + i * 1.9))
		var r := (2.0 + 4.0 * tw) * clampf(h / 90.0, 0.6, 1.4)
		var col := SPARK * Color(1, 1, 1, fade * (0.35 + 0.65 * tw))
		ci.draw_line(p + Vector2(-r, 0), p + Vector2(r, 0), col, 1.5, true)
		ci.draw_line(p + Vector2(0, -r * 1.3), p + Vector2(0, r * 1.3), col, 1.5, true)
		ci.draw_circle(p, 1.2, Color(1, 1, 1, fade * tw))


## The Rift Gate: a blue oval in a gold frame, spinning about its upright axis. open = 0..1 (size).
static func chaos_gate(ci: CanvasItem, c: Vector2, h: float, open: float, spin: float, a: float) -> void:
	if open <= 0.04 or a <= 0.0 or h * open < 4.0:
		return  # too small to draw (a sliver fails to triangulate)
	var ry := h * 0.5 * open
	var face := absf(cos(spin))                 # 1 = facing us, 0 = edge-on
	var rx := maxf(1.5, h * 0.3 * open * face)
	var oval := PackedVector2Array()
	for j in 33:
		var ang := TAU * j / 32.0
		oval.append(c + Vector2(cos(ang) * rx, sin(ang) * ry))
	ci.draw_colored_polygon(oval, GATE_BLUE * Color(1, 1, 1, 0.75 * a))
	# light bands inside (the "data" ripple)
	for b in 3:
		var yy := c.y - ry * 0.6 + ry * 0.6 * b + sin(spin * 3.0 + b) * ry * 0.1
		var half := rx * sqrt(maxf(0.0, 1.0 - pow((yy - c.y) / ry, 2.0))) * 0.85
		ci.draw_line(Vector2(c.x - half, yy), Vector2(c.x + half, yy), Color(0.8, 0.95, 1.0, 0.45 * a), maxf(1.0, ry * 0.08), true)
	ci.draw_polyline(oval, GATE_GOLD * Color(1, 1, 1, a), clampf(h * 0.04, 1.5, 4.0), true)
	# the small halo on top
	var top := c + Vector2(0, -ry - h * 0.06 * open)
	ci.draw_arc(top, h * 0.07 * open, 0.0, TAU, 16, GATE_GOLD * Color(1, 1, 1, 0.8 * a), 1.5, true)


## Three gold glyph rings circling the gate at three heights (seen while someone gates out).
static func gate_rings(ci: CanvasItem, c: Vector2, h: float, spin: float, a: float, front: bool) -> void:
	for i in 3:
		var rr := h * (0.62 - 0.08 * i)
		var cy := c.y + h * (0.22 - 0.22 * i)
		_band(ci, Vector2(c.x, cy), rr, rr * 0.24, clampf(h * 0.05, 2.5, 7.0), a * (0.8 if front else 0.35), front, spin * (2.0 + 0.5 * i) + i)
