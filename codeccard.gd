extends Control
## Comms link (2026-11-27): the top of the info card as a stealth-game comms call (Nightwatch Ops, or
## Settings › Info card style). Two portrait frames with static and scanlines (our own sprites: Attacker left,
## the tab's monster right), the frequency in the middle (140.0N for tab N) with a signal meter and PTT /
## MEMORY tags, and the last exchange typed out as subtitles. Opens with a ring, a line that splits open,
## portraits coming out of static and the digits rolling up. Inspired by 1990s comms screens; nothing copied.

const Cfg := preload("res://cfg.gd")
const Look := preload("res://skin.gd")
const RoomScript := preload("res://room.gd")

const OPEN_S := 0.9
const CPS := 45.0         # subtitle letters per second
const FW := 96
const FH := 104

var room: Control
var tab_index := 1
var tab_name := ""
var you := ""
var aura := ""
var _t := 0.0
var _since := 0.0
var _mono: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_process(false)


## Start a call: the open animation plays from the top, then the subtitles type out.
func open_for(r: Control, index: int, name: String, said: String, replied: String) -> void:
	room = r
	tab_index = index
	tab_name = name
	you = _clip(said, 220)
	aura = _clip(replied, 320)
	_t = 0.0
	custom_minimum_size = Vector2(0, _height())
	set_process(true)
	queue_redraw()


func _gui_input(ev: InputEvent) -> void:
	# A click skips to the end of the typing
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		_t = maxf(_t, OPEN_S + float(you.length() + aura.length()) / CPS + 1.0)
		queue_redraw()


func _process(delta: float) -> void:
	_t += delta
	_since += delta
	if _since >= 1.0 / 30.0:
		_since = 0.0
		queue_redraw()
	# Once typed out, keep the static moving at a calm 10 fps
	if _t > OPEN_S + float(you.length() + aura.length()) / CPS + 1.0:
		_since -= delta * 0.66


func _height() -> float:
	return clampf(size.x * 0.42, 260.0, 380.0)


static func _clip(t: String, n: int) -> String:
	t = t.replace("\n", " ").replace("**", "").replace("`", "").strip_edges()
	while t.contains("  "):
		t = t.replace("  ", " ")
	return t if t.length() <= n else t.substr(0, n).strip_edges() + " …"


func _draw() -> void:
	var W := size.x
	var H := _height()
	if _mono == null:
		_mono = Cfg._load_font("ShareTechMono-Regular.ttf")
	var acc := Look.col("accent")
	var dim := Color(acc, 0.35)
	var open_k := clampf((_t - 0.3) / 0.25, 0.0, 1.0)  # the split opening
	var rng := RandomNumberGenerator.new()
	rng.seed = int(_t * 12.0) + 3
	# 0.0-0.3 s: the ring. Two pulses of the frame before it opens.
	if _t < 0.3:
		var pulse := absf(sin(_t / 0.3 * TAU))
		draw_rect(Rect2(0, H * 0.5 - 1, W, 2), Color(acc, 0.4 + 0.5 * pulse), true)
		return
	# 0.3-0.55 s: a line grows, then splits open from the middle
	var oh := H * _ease(open_k)
	var top := H * 0.5 - oh * 0.5
	draw_rect(Rect2(0, top, W, oh), Color(0, 0.02, 0.01, 0.96), true)
	draw_rect(Rect2(0, top, W, oh), Color(acc, 0.55), false, 1.0)
	if open_k < 1.0:
		return
	# Frames
	var pw := clampf(W * 0.2, 120.0, 190.0)
	var ph := clampf(H - 140.0, 110.0, 230.0)  # leaves room for the names above the subtitles
	var py := 18.0
	var lf := Rect2(20, py, pw, ph)
	var rf := Rect2(W - 20 - pw, py, pw, ph)
	var appear := clampf((_t - 0.55) / 0.25, 0.0, 1.0)  # out of static
	_portrait_left(lf, appear, acc, rng)
	_portrait_right(rf, appear, acc, rng)
	for fr in [lf, rf]:
		_brackets(fr, acc)
	draw_string(_mono, Vector2(lf.position.x, lf.end.y + 16), "CLAUDE", HORIZONTAL_ALIGNMENT_CENTER, pw, Cfg.fs(13), acc)
	draw_string(_mono, Vector2(rf.position.x, rf.end.y + 16), tab_name.to_upper().left(16), HORIZONTAL_ALIGNMENT_CENTER, pw, Cfg.fs(13), acc)
	# Center column: signal meter, frequency, arrows, PTT and MEMORY
	var cx0 := lf.end.x + 16.0
	var cw := rf.position.x - 16.0 - cx0
	var typing := _t < OPEN_S + float(you.length() + aura.length()) / CPS
	var bars := 10
	var bw := 6.0
	var gap := 3.0
	var mx := cx0 + cw * 0.5 - (bars * (bw + gap)) * 0.5
	for i in bars:
		var hh := 4.0 + i * 2.6
		var lit := i < (7 + (rng.randi_range(-3, 2) if typing else 0))
		draw_rect(Rect2(mx + i * (bw + gap), py + 34.0 - hh, bw, hh), acc if lit else dim, true)
	var fsz := clampi(int(H * 0.17), 34, 60)
	var roll := clampf((_t - 0.55) / 0.3, 0.0, 1.0)
	var target := 140.0 + float(tab_index) / 100.0
	var shown := lerpf(100.0, target, _ease(roll))
	var freq := "%.2f" % shown
	draw_string(_mono, Vector2(cx0, py + 44.0 + fsz), freq, HORIZONTAL_ALIGNMENT_CENTER, cw, fsz, Color(acc.lightened(0.2), 1.0))
	var fwid := _mono.get_string_size(freq, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
	var ay := py + 44.0 + fsz * 0.62
	var lx := cx0 + cw * 0.5 - fwid * 0.5 - 18.0
	var rx := cx0 + cw * 0.5 + fwid * 0.5 + 18.0
	draw_colored_polygon(PackedVector2Array([Vector2(lx, ay), Vector2(lx + 9, ay - 7), Vector2(lx + 9, ay + 7)]), dim)
	draw_colored_polygon(PackedVector2Array([Vector2(rx, ay), Vector2(rx - 9, ay - 7), Vector2(rx - 9, ay + 7)]), dim)
	var tag_y := py + 58.0 + fsz
	_tag(Vector2(cx0 + cw * 0.5 - 64, tag_y), "PTT", typing, acc)
	_tag(Vector2(cx0 + cw * 0.5 + 8, tag_y), "MEMORY", false, acc)
	# Subtitles: YOU first, then CLAUDE, typed out
	var sub := Rect2(10, H - 86.0, W - 20, 78.0)
	draw_rect(sub, Color(0, 0, 0, 0.9), true)
	draw_rect(sub, Color(acc, 0.3), false, 1.0)
	var n := int(maxf(0.0, _t - OPEN_S) * CPS)
	var fs := Cfg.fs(14)
	var line_y := sub.position.y + 8.0
	if n > 0 and you != "":
		line_y = _typed(Vector2(sub.position.x + 10, line_y), sub.size.x - 20, "YOU", you.left(n), fs, acc)
	var n2 := n - you.length()
	if n2 > 0 and aura != "":
		_typed(Vector2(sub.position.x + 10, line_y + 4), sub.size.x - 20, "CLAUDE", aura.left(n2), fs, acc)
	# Scanlines over the whole screen of the call
	var y := 0.0
	while y < H:
		draw_line(Vector2(0, y + 0.5), Vector2(W, y + 0.5), Color(0, 0, 0, 0.18), 1.0)
		y += 3.0


func _typed(p: Vector2, width: float, who: String, text: String, fs: int, acc: Color) -> float:
	var label := who + ": "
	var lw := _mono.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(_mono, p + Vector2(0, fs), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, acc)
	var font: Font = Cfg.font()
	# Wrap to at most 2 lines; the newest words stay in view
	var words := text.split(" ", false)
	var lines: Array = [""]
	for w in words:
		var trial: String = w if lines[-1] == "" else str(lines[-1]) + " " + w
		if font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width - lw:
			lines.append(w)
		else:
			lines[-1] = trial
	var show := lines.slice(maxi(0, lines.size() - 2))
	for i in show.size():
		draw_string(font, p + Vector2(lw, fs + i * (fs + 3)), str(show[i]), HORIZONTAL_ALIGNMENT_LEFT, width - lw, fs, Color(0.92, 1.0, 0.94))
	return p.y + show.size() * (fs + 3) + 2.0


func _tag(p: Vector2, text: String, lit: bool, acc: Color) -> void:
	var fs := Cfg.fs(12)
	var w := _mono.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 14.0
	var r := Rect2(p, Vector2(w, float(fs) + 8.0))
	draw_rect(r, Color(acc, 0.85) if lit else Color(acc, 0.08), true)
	draw_rect(r, Color(acc, 0.8), false, 1.0)
	draw_string(_mono, p + Vector2(7, 3 + fs), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Look.col("bg") if lit else acc)


func _brackets(r: Rect2, acc: Color) -> void:
	draw_rect(r, Color(acc, 0.45), false, 1.0)
	var L := 12.0
	for c in [[r.position, Vector2(1, 1)], [Vector2(r.end.x, r.position.y), Vector2(-1, 1)], [r.end, Vector2(-1, -1)], [Vector2(r.position.x, r.end.y), Vector2(1, -1)]]:
		var o: Vector2 = c[0]
		var d: Vector2 = c[1]
		draw_line(o, o + Vector2(d.x * L, 0), acc, 2.0)
		draw_line(o, o + Vector2(0, d.y * L), acc, 2.0)


func _static(r: Rect2, amount: float, rng: RandomNumberGenerator) -> void:
	var n := int(r.size.x * r.size.y / 60.0 * amount)
	for i in n:
		var v := rng.randf_range(0.3, 1.0)
		draw_rect(Rect2(r.position + Vector2(rng.randf() * (r.size.x - 2), rng.randf() * (r.size.y - 2)), Vector2(2, 2)), Color(v, v, v, 0.5 * amount + 0.1))


## Left: Attacker's idle frame, desaturated and tinted green, mouth-flap blink while typing.
func _portrait_left(r: Rect2, appear: float, acc: Color, rng: RandomNumberGenerator) -> void:
	draw_rect(r, Color(0, 0.04, 0.02), true)
	var tex: Texture2D = RoomScript._tex.get("kite")
	if tex and appear > 0.0:
		var src := Rect2(0, 0, FW, FH * 0.62)  # head and shoulders
		var s := minf(r.size.x / src.size.x, r.size.y / src.size.y) * 0.98
		var sz := src.size * s
		var dst := Rect2(r.position + (r.size - sz) * 0.5, sz)
		draw_texture_rect_region(tex, dst, src, Color(acc.lerp(Color.WHITE, 0.25), appear))
	_static(r, 1.0 - appear * 0.85, rng)
	_scan(r)


static var _ptex := {}


## Right: the tab's monster (from its room), big pixels in green.
func _portrait_right(r: Rect2, appear: float, acc: Color, rng: RandomNumberGenerator) -> void:
	draw_rect(r, Color(0, 0.04, 0.02), true)
	# Tonzoffun's art (2026-12-14): the monster's own 48 px portrait, tinted like the left one
	if room and appear > 0.0:
		var art := str(load("res://monsters.gd").for_prompt(room.quest, room.quest_name, str(room.data.get("size", "solo"))).get("art", ""))
		if art != "":
			if not _ptex.has(art):
				var img: Image = load("res://skin.gd").load_image("res://sprites/tonzoffun/portraits/%s-portrait.png" % art)
				_ptex[art] = ImageTexture.create_from_image(img) if img else null
			var ptex: Texture2D = _ptex[art]
			if ptex:
				var side := floorf(minf(r.size.x, r.size.y) * 0.9 / 48.0) * 48.0
				if side < 48.0:
					side = minf(r.size.x, r.size.y) * 0.9
				draw_texture_rect(ptex, Rect2(r.position + (r.size - Vector2(side, side)) * 0.5, Vector2(side, side)), false, Color(acc.lerp(Color.WHITE, 0.25), appear))
				_static(r, 1.0 - appear * 0.85, rng)
				_scan(r)
				return
	var grid: Array = room._grid if room and not (room._grid as Array).is_empty() else []
	if grid.is_empty() and room:
		var spec: Array = RoomScript.MONSTER_GRID["party"]
		grid = room._invader(absi(str(room._who).hash()) % 2147483646 + 1, int(spec[0]), int(spec[1]))
	if not grid.is_empty() and appear > 0.0:
		var cols := (grid[0] as Array).size()
		var px := floorf(minf(r.size.x * 0.8 / cols, r.size.y * 0.8 / grid.size()))
		var o := r.position + (r.size - Vector2(cols * px, grid.size() * px)) * 0.5
		for y in grid.size():
			var row: Array = grid[y]
			for x in row.size():
				if row[x] != 0:
					var c: Color = acc.lightened(0.3) if row[x] == 3 else (acc.darkened(0.35) if row[x] == 2 else acc)
					draw_rect(Rect2(o + Vector2(x * px, y * px), Vector2(px, px)), Color(c, appear))
	_static(r, 1.0 - appear * 0.85, rng)
	_scan(r)


func _scan(r: Rect2) -> void:
	var y := r.position.y
	while y < r.end.y:
		draw_line(Vector2(r.position.x, y + 0.5), Vector2(r.end.x, y + 0.5), Color(0, 0, 0, 0.3), 1.0)
		y += 2.0


static func _ease(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return 1.0 - pow(1.0 - x, 3.0)
