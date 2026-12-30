extends Control
## The page background for the active theme (skin.gd): none, gradient, scanlines, grid, wave, circuit,
## aurora, stars, wood or phosphor. Wave, circuit and aurora move slowly; they redraw at 12 frames a second,
## and not at all when "Animated background" is off.

const Cfg := preload("res://cfg.gd")
const Look := preload("res://skin.gd")

var _t := 0.0
var _since := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func refresh() -> void:
	set_process(Look.effect() in ["wave", "circuit", "aurora", "radar", "runes", "rain"] and Cfg.moving("bg_anim"))
	queue_redraw()


func _process(delta: float) -> void:
	_t += delta
	_since += delta
	# Waves move every frame (smooth); code rain at 20 fps; the slow scenes at 12
	var step := 0.0 if Look.effect() == "wave" else (0.05 if Look.effect() == "rain" else 0.083)
	if _since >= step:
		_since = 0.0
		queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	var bg := Look.col("bg")
	draw_rect(Rect2(0, 0, w, h), bg, true)
	match Look.effect():
		"gradient":
			var top := bg.lerp(Look.col("panel_alt"), 0.45)
			draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, h), Vector2(0, h)]),
				PackedColorArray([top, top, bg, bg]))
		"scanlines":
			var c := Color(Look.col("accent"), 0.035)
			var y := 0.0
			while y < h:
				draw_line(Vector2(0, y + 0.5), Vector2(w, y + 0.5), c, 1.0)
				y += 3.0
			# a soft vignette at the edges
			var v := Color(0, 0, 0, 0.35)
			var z := Color(0, 0, 0, 0)
			draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w * 0.12, 0), Vector2(w * 0.12, h), Vector2(0, h)]), PackedColorArray([v, z, z, v]))
			draw_polygon(PackedVector2Array([Vector2(w * 0.88, 0), Vector2(w, 0), Vector2(w, h), Vector2(w * 0.88, h)]), PackedColorArray([z, v, v, z]))
		"grid":
			var gc := Color(Look.col("border"), 0.22)
			var cell := 24.0
			var x := 0.0
			while x < w:
				draw_line(Vector2(x + 0.5, 0), Vector2(x + 0.5, h), gc, 1.0)
				x += cell
			var gy := 0.0
			while gy < h:
				draw_line(Vector2(0, gy + 0.5), Vector2(w, gy + 0.5), gc, 1.0)
				gy += cell
		"wave":
			_waves(w, h, bg)
		"rain":
			_rain(w, h, bg)
		"circuit":
			_circuit(w, h, bg)
		"radar":
			_radar(w, h, bg)
		"runes":
			_runes(w, h, bg)
		"aurora":
			_aurora(w, h, bg)
		"stars":
			_stars(w, h, bg)
		"wood":
			_wood(w, h)
		"phosphor":
			var gl := bg.lerp(Look.col("accent"), 0.06)
			var center := Vector2(w * 0.5, h * 0.45)
			for i in 4:
				draw_circle(center, maxf(w, h) * (0.55 - i * 0.12), Color(gl, 0.25))
			var pc := Color(Look.col("accent"), 0.025)
			var py := 0.0
			while py < h:
				draw_line(Vector2(0, py + 0.5), Vector2(w, py + 0.5), pc, 1.0)
				py += 3.0


## Dusk Realm: faint circuit traces on a hidden grid, nodes at the joints, data dots running along them.
func _circuit(w: float, h: float, bg: Color) -> void:
	var glow := bg.lerp(Look.col("panel_alt"), 0.55)
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, h), Vector2(0, h)]),
		PackedColorArray([glow, bg, bg, glow]))
	var cell := 48.0
	var tc := Color(Look.col("accent"), 0.07)
	var nc := Color(Look.col("accent"), 0.16)
	var cols := int(w / cell) + 1
	var rows := int(h / cell) + 1
	var traces: Array = []
	for gx in cols:
		for gy in rows:
			var hsh := (gx * 73856093) ^ (gy * 19349663)
			if hsh % 5 != 0:
				continue
			var p := Vector2(gx * cell, gy * cell)
			var q := p + (Vector2(cell * (1 + hsh % 3), 0) if (hsh >> 3) % 2 == 0 else Vector2(0, cell * (1 + hsh % 2)))
			var m := Vector2(q.x, p.y) if (hsh >> 5) % 2 == 0 else Vector2(p.x, q.y)
			draw_polyline(PackedVector2Array([p, m, q + Vector2(cell * 0.5, cell * 0.5) * float((hsh >> 7) % 2)]), tc, 1.0)
			draw_circle(p, 2.0, nc)
			traces.append([p, m])
	# data dots run along a few traces
	for i in mini(traces.size(), 14):
		var tr: Array = traces[(i * 7) % traces.size()]
		var f := fmod(_t * 0.25 + i * 0.37, 1.0)
		draw_circle((tr[0] as Vector2).lerp(tr[1], f), 1.6, Color(Look.col("accent"), 0.5 * sin(f * PI)))


## Frostline: Nord night sky, with soft aurora bands drifting across the top.
func _aurora(w: float, h: float, bg: Color) -> void:
	var top := bg.lerp(Look.col("panel"), 0.35)
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, h), Vector2(0, h)]),
		PackedColorArray([top, top, bg, bg]))
	var bands := [[Look.col("good"), 0.10], [Look.col("teal"), 0.09], [Look.col("purple"), 0.07]]
	for k in 3:
		var c: Color = bands[k][0]
		var a: float = bands[k][1]
		var up := PackedVector2Array()
		var down := PackedVector2Array()
		var steps := 48
		for i in steps + 1:
			var x := w * float(i) / steps
			var ph := x / maxf(w, 1.0) * TAU
			var y := h * (0.10 + 0.05 * k) + sin(ph * (0.8 + 0.25 * k) + _t * 0.06 + k * 2.1) * h * 0.05
			up.append(Vector2(x, y))
			down.append(Vector2(x, y + h * (0.10 + 0.03 * sin(ph * 1.7 + k + _t * 0.04))))
		var poly := PackedVector2Array(up)
		var colors := PackedColorArray()
		for i in up.size():
			colors.append(Color(c, a * (0.5 + 0.5 * sin(float(i) / steps * PI))))
		for i in range(down.size() - 1, -1, -1):
			poly.append(down[i])
			colors.append(Color(c, 0.0))
		draw_polygon(poly, colors)


## Sovereign Window: a deep blue night with fixed stars (seeded, so they never jump).
func _stars(w: float, h: float, bg: Color) -> void:
	var top := bg.lerp(Look.col("panel"), 0.5)
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, h), Vector2(0, h)]),
		PackedColorArray([top, top, bg, bg]))
	var n := int(w * h / 9000.0)
	for i in n:
		var hx := float((i * 2654435761) % 10007) / 10007.0
		var hy := float((i * 40503 + 977) % 9973) / 9973.0
		var br := 0.25 + float((i * 131) % 7) / 10.0
		draw_rect(Rect2(hx * w, hy * h, 1.5 if i % 9 == 0 else 1.0, 1.5 if i % 9 == 0 else 1.0), Color(1, 1, 1, br * 0.5), true)


## Lantern Izakaya: the view from inside a tavern at night. Dark beams, shoji doors slid open on both sides,
## a moonlit cherry tree in blossom beyond, petals drifting down, and a row of paper lanterns along the beam.
## Static (drawn once per resize), seeded so it never changes between frames.
func _wood(w: float, h: float) -> void:
	var beam := Color("1E120B")
	var beam_hi := Color("3A2416")
	var door_w := clampf(w * 0.17, 90.0, 260.0)
	var top_h := clampf(h * 0.07, 36.0, 70.0)
	var sill_h := clampf(h * 0.035, 16.0, 34.0)
	var open := Rect2(door_w, top_h, w - 2.0 * door_w, h - top_h - sill_h)

	# Night sky through the opening: indigo above, plum near the hills
	var sky_top := Color("15132E")
	var sky_low := Color("3B2142")
	draw_polygon(PackedVector2Array([open.position, Vector2(open.end.x, open.position.y), open.end, Vector2(open.position.x, open.end.y)]),
		PackedColorArray([sky_top, sky_top, sky_low, sky_low]))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7741
	for i in int(open.size.x * open.size.y / 7000.0):
		draw_rect(Rect2(open.position.x + rng.randf() * open.size.x, open.position.y + rng.randf() * open.size.y * 0.55, 1.0, 1.0), Color(1, 1, 1, rng.randf_range(0.15, 0.5)), true)
	# The moon and its halo
	var mr := clampf(minf(w, h) * 0.06, 18.0, 60.0)
	var mc := Vector2(open.position.x + open.size.x * 0.72, open.position.y + open.size.y * 0.2)
	for k in 5:
		draw_circle(mc, mr * (1.6 + k * 0.6), Color("F6E7C1", 0.035))
	draw_circle(mc, mr, Color("F6E9CC"))
	draw_circle(mc + Vector2(mr * 0.25, -mr * 0.2), mr * 0.18, Color("E6D3AE", 0.6))
	# Far hills
	var hills := PackedVector2Array([Vector2(open.position.x, open.end.y)])
	for i in 13:
		var x := open.position.x + open.size.x * i / 12.0
		hills.append(Vector2(x, open.end.y - open.size.y * (0.16 + 0.07 * sin(i * 1.3) + 0.04 * sin(i * 2.9))))
	hills.append(open.end)
	draw_colored_polygon(hills, Color("1B1328"))

	# The cherry tree: trunk from the lower left of the opening, branches reaching up and right
	var base := Vector2(open.position.x + open.size.x * 0.22, open.end.y)
	var scale := clampf(open.size.y / 600.0, 0.5, 1.6)
	var bark := Color("2B1A14")
	var tips: Array = []
	_branch(base, -PI / 2.0 + 0.12, 150.0 * scale, 22.0 * scale, 0, bark, tips, rng)
	# Blossom clouds around the branch tips
	var pinks := [Color("F7C6D4"), Color("EFA6BD"), Color("FFDCE6"), Color("E48FAE")]
	for tp in tips:
		for j in 26:
			var off := Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.8, 0.6)) * 34.0 * scale
			draw_circle(tp + off, rng.randf_range(3.0, 7.5) * scale, Color(pinks[rng.randi() % 4], rng.randf_range(0.55, 0.9)))
	# Petals drifting down across the opening
	for i in int(open.size.x / 9.0):
		var p := Vector2(open.position.x + rng.randf() * open.size.x, open.position.y + rng.randf() * open.size.y)
		var a := rng.randf() * TAU
		var d := Vector2(cos(a), sin(a)) * 3.0 * scale
		draw_line(p - d, p + d, Color(pinks[rng.randi() % 4], 0.7), 2.0 * scale)

	# Shoji doors slid open: wooden frame, warm paper, lattice (kumiko)
	for side in [0, 1]:
		var dr := Rect2(0.0 if side == 0 else w - door_w, top_h, door_w, h - top_h - sill_h)
		var paper_top := Color("E9D3A6", 0.92)
		var paper_low := Color("B98E57", 0.92)
		draw_polygon(PackedVector2Array([dr.position, Vector2(dr.end.x, dr.position.y), dr.end, Vector2(dr.position.x, dr.end.y)]),
			PackedColorArray([paper_top, paper_top, paper_low, paper_low]))
		var cols := 3
		var rows := maxi(4, int(dr.size.y / 70.0))
		for c in range(1, cols):
			var x := dr.position.x + dr.size.x * c / cols
			draw_line(Vector2(x, dr.position.y), Vector2(x, dr.end.y), beam_hi, 3.0)
		for r in range(1, rows):
			var y := dr.position.y + dr.size.y * r / rows
			draw_line(Vector2(dr.position.x, y), Vector2(dr.end.x, y), beam_hi, 3.0)
		draw_rect(dr, beam, false, 8.0)
		# the door's inner edge post, a little lighter where the light catches it
		var ex := dr.end.x - 4.0 if side == 0 else dr.position.x + 4.0
		draw_line(Vector2(ex, dr.position.y), Vector2(ex, dr.end.y), beam_hi.lightened(0.15), 3.0)

	# Beam across the top and the sill below
	draw_rect(Rect2(0, 0, w, top_h), beam, true)
	draw_line(Vector2(0, top_h - 2.0), Vector2(w, top_h - 2.0), beam_hi, 3.0)
	for g in 3:
		draw_line(Vector2(0, 8.0 + g * top_h * 0.25), Vector2(w, 8.0 + g * top_h * 0.25 + 2.0), Color(beam_hi, 0.35), 1.0)
	draw_rect(Rect2(0, h - sill_h, w, sill_h), beam, true)
	draw_line(Vector2(0, h - sill_h + 1.0), Vector2(w, h - sill_h + 1.0), beam_hi, 2.0)

	# Paper lanterns: a row hanging in the open header space at the top right (the page buttons cover the rest)
	var lw := clampf(h * 0.045, 30.0, 40.0)
	var n := clampi(int(w * 0.4 / (lw * 2.6)), 2, 5)
	for i in n:
		var cx := w - 30.0 - lw * 0.5 - i * lw * 2.6
		var cy := 6.0 + lw * 0.7 + float(i % 2) * 4.0
		_lantern(Vector2(cx, cy), lw, 0.0)


func _branch(p: Vector2, ang: float, length: float, width: float, depth: int, bark: Color, tips: Array, rng: RandomNumberGenerator) -> void:
	var end := p + Vector2(cos(ang), sin(ang)) * length
	var mid := p.lerp(end, 0.5) + Vector2(-sin(ang), cos(ang)) * rng.randf_range(-0.12, 0.12) * length
	draw_polyline(PackedVector2Array([p, mid, end]), bark, maxf(1.5, width), true)
	if depth >= 4 or width < 2.5:
		tips.append(end)
		return
	var kids := 2 if depth < 2 else rng.randi_range(2, 3)
	for k in kids:
		var spread := rng.randf_range(0.35, 0.75) * (1.0 if k % 2 == 0 else -1.0)
		var lean := 0.18  # the tree leans toward the moon
		_branch(end, ang + spread + lean, length * rng.randf_range(0.62, 0.8), width * 0.62, depth + 1, bark, tips, rng)
	if depth >= 2:
		tips.append(end)


func _lantern(c: Vector2, lw: float, top_h: float) -> void:
	var warm := Look.col("accent").lerp(Look.col("gold"), 0.35)
	for r in 6:
		draw_circle(c, lw * (1.4 + r * 0.9), Color(warm, 0.03))
	draw_line(Vector2(c.x, top_h - 2.0), Vector2(c.x, c.y - lw * 0.75), Color(0, 0, 0, 0.7), 2.0)
	var body := Rect2(c - Vector2(lw * 0.5, lw * 0.7), Vector2(lw, lw * 1.4))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Look.col("accent")
	sb.set_corner_radius_all(int(lw * 0.45))
	sb.anti_aliasing = true
	draw_style_box(sb, body)
	# lit from inside: a brighter middle
	draw_circle(c, lw * 0.32, Color(Look.col("gold").lightened(0.35), 0.4))
	for k in 5:
		var ly := body.position.y + body.size.y * (k + 1) / 6.0
		draw_line(Vector2(body.position.x + 2, ly), Vector2(body.end.x - 2, ly), Color(0, 0, 0, 0.18), 1.0)
	var cap := Color("140B06")
	draw_rect(Rect2(c.x - lw * 0.32, body.position.y - lw * 0.1, lw * 0.64, lw * 0.14), cap, true)
	draw_rect(Rect2(c.x - lw * 0.32, body.end.y - lw * 0.04, lw * 0.64, lw * 0.14), cap, true)
	# a tassel
	draw_line(Vector2(c.x, body.end.y + lw * 0.1), Vector2(c.x, body.end.y + lw * 0.42), Color(Look.col("gold"), 0.8), 2.0)


## Nightwatch Ops: a faint grid, range rings and one slow radar sweep (6 s a turn) with a few blips.
func _radar(w: float, h: float, bg: Color) -> void:
	var gc := Color(Look.col("panel_alt"), 0.9)
	var cell := 32.0
	var x := 0.0
	while x < w:
		draw_line(Vector2(x + 0.5, 0), Vector2(x + 0.5, h), gc, 1.0)
		x += cell
	var y := 0.0
	while y < h:
		draw_line(Vector2(0, y + 0.5), Vector2(w, y + 0.5), gc, 1.0)
		y += cell
	var acc := Look.col("accent")
	var c := Vector2(w * 0.78, h * 0.72)
	var R := maxf(w, h) * 0.55
	for i in range(1, 5):
		draw_arc(c, R * i / 4.0, 0.0, TAU, 64, Color(acc, 0.06), 1.0, true)
	draw_line(c - Vector2(R, 0), c + Vector2(R, 0), Color(acc, 0.05), 1.0)
	draw_line(c - Vector2(0, R), c + Vector2(0, R), Color(acc, 0.05), 1.0)
	var ang := fmod(_t / 6.0, 1.0) * TAU
	var pts := PackedVector2Array([c])
	var cols := PackedColorArray([Color(acc, 0.10)])
	for i in 13:
		var a := ang - 0.5 * float(i) / 12.0
		pts.append(c + Vector2(cos(a), sin(a)) * R)
		cols.append(Color(acc, 0.09 * (1.0 - float(i) / 12.0)))
	draw_polygon(pts, cols)
	draw_line(c, c + Vector2(cos(ang), sin(ang)) * R, Color(acc, 0.25), 1.5)
	# blips light up as the sweep passes them, then fade
	for i in 7:
		var ba := float((i * 2654435761) % 6283) / 1000.0
		var br := R * (0.2 + float((i * 40503) % 70) / 100.0)
		var since := fmod(ang - ba + TAU * 2.0, TAU) / TAU
		var bp := c + Vector2(cos(ba), sin(ba)) * br
		var bc := Look.col("bad") if i % 3 == 0 else acc
		draw_circle(bp, 2.5, Color(bc, 0.6 * (1.0 - since)))


## Dusk Realm: violet dusk fading into navy, huge faint rune circles turning (rings in opposite directions),
## drifting patches of green hex mesh, and teal data motes rising.
func _runes(w: float, h: float, bg: Color) -> void:
	var dusk := Color("2A1840")
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, h * 0.45), Vector2(0, h * 0.45)]),
		PackedColorArray([dusk, dusk, bg, bg]))
	var acc := Look.col("accent")
	var centers := [[Vector2(w * 0.78, h * 0.62), minf(w, h) * 0.42, 1.0], [Vector2(w * 0.18, h * 0.25), minf(w, h) * 0.26, -1.0]]
	for cdef in centers:
		var c: Vector2 = cdef[0]
		var R: float = cdef[1]
		var dir: float = cdef[2]
		var rot := deg_to_rad(_t * 2.0) * dir
		for ring in 3:
			var rr := R * (1.0 - ring * 0.22)
			var al := 0.07 - ring * 0.015
			draw_arc(c, rr, 0.0, TAU, 96, Color(acc, al), 1.2, true)
			var ticks := 36 - ring * 8
			var rd := rot * (1.0 if ring % 2 == 0 else -1.3)
			for i in ticks:
				var a := rd + TAU * i / ticks
				var l := 6.0 if i % 3 == 0 else 3.0
				draw_line(c + Vector2(cos(a), sin(a)) * rr, c + Vector2(cos(a), sin(a)) * (rr - l), Color(acc, al * 1.2), 1.0)
			for i in 4:
				var a0 := rd + TAU * i / 4.0 + 0.2
				draw_arc(c, rr - 12.0, a0, a0 + 0.9, 16, Color(acc, al * 1.4), 2.0, true)
	# hex mesh patches
	var hexc := Color("5BF44C")
	for pidx in 5:
		var px := fmod(w * (0.15 + 0.19 * pidx) + _t * (4.0 + pidx), w + 120.0) - 60.0
		var py := h * (0.2 + 0.15 * ((pidx * 3) % 5))
		var fade := 0.05 * (0.5 + 0.5 * sin(_t * 0.4 + pidx * 1.7))
		var s := 11.0
		for q in 7:
			var hcx: float = px + [0, 1, -1, 0.5, -0.5, 0.5, -0.5][q] * s * 1.75
			var hcy: float = py + [0, 0, 0, 1, 1, -1, -1][q] * s * 1.5
			var hx := PackedVector2Array()
			for v in 7:
				var a := PI / 6.0 + TAU * v / 6.0
				hx.append(Vector2(hcx, hcy) + Vector2(cos(a), sin(a)) * s)
			draw_polyline(hx, Color(hexc, fade), 1.0)
	# data motes rising
	for i in 26:
		var mx := fmod(float(i * 2654435761 % 1000) / 1000.0 * w, w)
		var my := h - fmod(_t * (10.0 + i % 7 * 3.0) + i * 53.0, h + 20.0)
		draw_rect(Rect2(mx, my, 2.0, 2.0), Color(Look.col("teal"), 0.25), true)


## Crossbar Night: three light ribbons. Each one slowly shifts between two colors:
## blue <-> red, green <-> purple, gold <-> cyan. Thick polylines (no polygon triangulation) keep it cheap.
## Neon: electric blue <-> hot red, toxic green <-> ultraviolet, laser orange <-> ice cyan
const WAVE_PAIRS := [[Color("00B3FF"), Color("FF1744")], [Color("39FF14"), Color("B026FF")], [Color("FF9100"), Color("00FFF0")]]


func _waves(w: float, h: float, bg: Color) -> void:
	var top := bg.lerp(Look.col("panel_alt"), 0.35)
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, h), Vector2(0, h)]),
		PackedColorArray([top, top, bg, bg]))
	var steps := 40
	for k in 3:
		var pair: Array = WAVE_PAIRS[k]
		var mixv := 0.5 + 0.5 * sin(_t * (0.11 + 0.03 * k) + k * 2.1)
		var c: Color = (pair[0] as Color).lerp(pair[1], mixv)
		var pts := PackedVector2Array()
		for i in steps + 1:
			var px := w * float(i) / steps
			var ph := float(i) / steps * TAU
			var py := h * (0.56 + 0.07 * k) + sin(ph * (1.2 + 0.3 * k) + _t * (0.25 + 0.08 * k) + k * 1.7) * h * 0.07 \
				+ sin(ph * 2.7 - _t * 0.17 + k) * h * 0.025
			pts.append(Vector2(px, py))
		var band := h * (0.05 + 0.02 * k)
		var under := PackedVector2Array()
		for p in pts:
			under.append(p + Vector2(0, band * 0.5))
		draw_polyline(under, Color(c, 0.10), band, false)
		draw_polyline(pts, Color(c, 0.10), 14.0, true)   # outer neon glow
		draw_polyline(pts, Color(c, 0.28), 6.0, true)    # inner glow
		draw_polyline(pts, Color(c.lightened(0.35), 0.95), 2.0, true)  # hot core


## Code Rain: columns of katakana and digits falling, a bright head and a fading green trail.
## Each column has its own speed and length; glyphs flicker now and then. Drawn at 20 fps.
var _rain_font: Font
const RAIN_CHARS := "アイウエオカキクケコサシスセソタチツテトナニヌネノハヒフヘホマミムメモヤユヨラリルレロワヲン0123456789Z:=*+<>"


func _rain(w: float, h: float, bg: Color) -> void:
	if _rain_font == null:
		_rain_font = Cfg._load_font("ShipporiMincho-Bold.ttf")
	var fs := 17
	var cw := 19.0
	var rows := int(h / fs) + 2
	var acc := Look.col("accent")
	var cols := int(w / cw) + 1
	for ci in cols:
		var hsh := (ci * 2654435761) % 1000003
		if hsh % 7 == 0:
			continue  # a few columns stay empty, like gaps in the rain
		var speed := 5.0 + float(hsh % 9)        # rows per second
		var length := 8 + hsh % 14
		var head := fmod(_t * speed + float(hsh % 97), float(rows + length + 6))
		for j in length:
			var row := int(head) - j
			if row < 0 or row >= rows:
				continue
			var glyph_seed := (ci * 31 + row * 17 + int(_t * (1.5 + float(hsh % 3)) * (1 if j < 3 else 0))) % RAIN_CHARS.length()
			var ch := RAIN_CHARS.unicode_at(glyph_seed)
			var a := 1.0 - float(j) / length
			var c := Color(0.88, 1.0, 0.9, 1.0) if j == 0 else Color(acc, 0.85 * a)
			draw_char(_rain_font, Vector2(ci * cw + 2.0, row * fs), String.chr(ch), fs, c)
