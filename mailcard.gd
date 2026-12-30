extends Control
## Mail (2026-11-27, test run): the top of the info card as a message opening on an in-game desktop,
## for Dusk Realm theme (or Settings › Info card style › Mail). An envelope drops in and its flap opens,
## the letter slides up into a mail window: From / To / Subject / Date, your message quoted, the reply
## revealed line by line, the monster attached as a .dat file.

const Cfg := preload("res://cfg.gd")
const Look := preload("res://skin.gd")

const OPEN_S := 1.0
const LPS := 14.0          # body lines revealed per second

var sender := ""
var subject := ""
var when := ""
var quoted := ""
var body := ""
var attach := ""
var face: Texture2D          # the attached monster's portrait
var _t := 0.0
var _since := 0.0
var _lines: Array = []
var _quote_lines: Array = []
var _wrapped_w := -1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	set_process(false)
	resized.connect(func(): _wrapped_w = -1.0)


func open_mail(from_tab: String, subj: String, date_text: String, said: String, replied: String, attachment: String, art := "") -> void:
	face = null
	if art != "":
		var img: Image = load("res://skin.gd").load_image("res://sprites/tonzoffun/portraits/%s-portrait.png" % art)
		face = ImageTexture.create_from_image(img) if img else null
	sender = from_tab
	subject = subj
	when = date_text
	quoted = _clean(said).left(260)
	body = _clean(replied).left(900)
	attach = attachment
	_t = 0.0
	_wrapped_w = -1.0
	custom_minimum_size = Vector2(0, _height())
	set_process(true)
	queue_redraw()


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		_t = maxf(_t, OPEN_S + 60.0)  # click: skip to the whole letter
		queue_redraw()


func _process(delta: float) -> void:
	_t += delta
	_since += delta
	if _since >= 1.0 / 30.0:
		_since = 0.0
		queue_redraw()
	if _t > OPEN_S + float(_lines.size() + 2) / LPS + 0.5:
		set_process(false)  # fully open: nothing moves any more
		queue_redraw()


func _height() -> float:
	return clampf(size.x * 0.62, 340.0, 520.0)


static func _clean(t: String) -> String:
	t = t.replace("**", "").replace("`", "").replace("\r", "")
	while t.contains("\n\n\n"):
		t = t.replace("\n\n\n", "\n\n")
	return t.strip_edges()


func _wrap(t: String, font: Font, fs: int, width: float) -> Array:
	var out: Array = []
	for para in t.split("\n"):
		var line := ""
		for word in str(para).split(" ", false):
			var trial: String = word if line == "" else line + " " + word
			if font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width and line != "":
				out.append(line)
				line = word
			else:
				line = trial
		out.append(line)
	return out


func _draw() -> void:
	var W := size.x
	var H := _height()
	if absf(custom_minimum_size.y - H) > 1.0:
		set_deferred("custom_minimum_size", Vector2(0, H))  # reserve exactly the window's height (width is known now)
	var font: Font = Cfg.font()
	var bold: Font = Cfg.bold_font()
	var head: Font = Cfg.heading_font()
	var acc := Look.col("accent")
	var gold := Look.col("gold")
	var hi := Color(str(Look.t.get("colors", {}).get("plate_hi", "49B4E2")))
	var mid := Color(str(Look.t.get("colors", {}).get("plate_mid", "007EAB")))
	var C := Vector2(W * 0.5, H * 0.45)
	# 0.0-0.35 s: an envelope drops in   0.35-0.6 s: its flap opens   0.6-1.0 s: the letter rises into the window
	if _t < 0.6:
		var drop := _ease(clampf(_t / 0.35, 0.0, 1.0))
		var ew := minf(W * 0.36, 260.0)
		var eh := ew * 0.62
		var e := Rect2(C.x - ew * 0.5, lerpf(-eh, C.y - eh * 0.5, drop), ew, eh)
		draw_rect(e, Color("E9F4F8"), true)
		draw_rect(e, mid, false, 2.0)
		draw_line(e.position + Vector2(0, eh), Vector2(C.x, e.position.y + eh * 0.45), Color(mid, 0.5), 1.5)
		draw_line(Vector2(e.end.x, e.end.y), Vector2(C.x, e.position.y + eh * 0.45), Color(mid, 0.5), 1.5)
		var flap := clampf((_t - 0.35) / 0.25, 0.0, 1.0)
		var tip_y := lerpf(e.position.y + eh * 0.55, e.position.y - eh * 0.45, _ease(flap))
		draw_colored_polygon(PackedVector2Array([e.position, Vector2(e.end.x, e.position.y), Vector2(C.x, tip_y)]), hi if flap < 0.5 else Color(hi, 0.85))
		draw_polyline(PackedVector2Array([e.position, Vector2(C.x, tip_y), Vector2(e.end.x, e.position.y)]), mid, 2.0, true)
		# the wax seal in the middle until the flap lifts
		if flap < 0.3:
			draw_circle(Vector2(C.x, e.position.y + eh * 0.5), eh * 0.1, gold)
		return
	var open_k := _ease(clampf((_t - 0.6) / 0.4, 0.0, 1.0))
	var full := Rect2(4, 4, W - 8, H - 8)
	var win := Rect2(C.lerp(full.position + full.size * 0.5, open_k) - full.size * 0.5 * lerpf(0.3, 1.0, open_k), full.size * lerpf(0.3, 1.0, open_k))
	# The mail window
	Look.panel(self, win, Color(Look.col("panel"), 0.97), Color(hi, 0.9), 2.0)
	var tb := Rect2(win.position + Vector2(2, 2), Vector2(win.size.x - 4, 30))
	draw_polygon(PackedVector2Array([tb.position, Vector2(tb.end.x, tb.position.y), tb.end, Vector2(tb.position.x, tb.end.y)]),
		PackedColorArray([hi, hi, mid, mid]))
	_envelope_icon(tb.position + Vector2(18, 15), 9.0, gold)
	Look.title(self, head, tb.position + Vector2(34, 21), "MAIL", HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(15), Color.WHITE)
	for i in 3:
		var bx := tb.end.x - 18.0 - i * 22.0
		var br := Rect2(bx - 8, tb.position.y + 7, 16, 16)
		draw_rect(br, Color(0, 0, 0, 0.25), true)
		draw_rect(br, Color(1, 1, 1, 0.6), false, 1.0)
		match i:
			0:
				draw_line(br.position + Vector2(4, 4), br.end - Vector2(4, 4), Color.WHITE, 1.5)
				draw_line(Vector2(br.end.x - 4, br.position.y + 4), Vector2(br.position.x + 4, br.end.y - 4), Color.WHITE, 1.5)
			1:
				draw_rect(Rect2(br.position + Vector2(4, 4), Vector2(8, 8)), Color.WHITE, false, 1.0)
			2:
				draw_line(Vector2(br.position.x + 4, br.end.y - 5), Vector2(br.end.x - 4, br.end.y - 5), Color.WHITE, 1.5)
	if open_k < 1.0:
		return
	var x := win.position.x + 16.0
	var y := tb.end.y + 10.0
	var fs := Cfg.fs(14)
	var small := Cfg.fs(12)
	# Toolbar (looks only)
	var tx := x
	for lbl in ["Reply", "Forward", "Delete", "Inbox"]:
		var w2 := font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x + 16.0
		var r := Rect2(tx, y, w2, float(small) + 8.0)
		draw_rect(r, Color(Look.col("panel_alt"), 0.9), true)
		draw_rect(r, Color(hi, 0.4), false, 1.0)
		draw_string(font, r.position + Vector2(8, 3 + small), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, small, Look.dim())
		tx += w2 + 6.0
	y += float(small) + 18.0
	# Header fields
	var lw := 78.0
	for f in [["From", sender + "  <party@board>"], ["To", "you"], ["Subject", subject], ["Date", when]]:
		draw_string(bold, Vector2(x, y + fs), str(f[0]) + ":", HORIZONTAL_ALIGNMENT_LEFT, lw, fs, gold)
		draw_string(font, Vector2(x + lw, y + fs), str(f[1]), HORIZONTAL_ALIGNMENT_LEFT, win.size.x - lw - 40, fs, Look.col("text"))
		y += float(fs) + 6.0
	draw_line(Vector2(x, y + 4), Vector2(win.end.x - 16, y + 4), Color(hi, 0.5), 1.0)
	y += 12.0
	# Body: your message quoted, then the reply, revealed line by line
	var bw := win.size.x - 40.0
	if _wrapped_w != bw:
		_wrapped_w = bw
		_quote_lines = _wrap(quoted, font, small, bw - 16.0)
		_lines = _wrap(body, font, fs, bw)
	var shown := int(maxf(0.0, _t - OPEN_S) * LPS) + 1
	var bottom := win.end.y - (float(small) + 44.0)  # keeps clear of the attachment chip
	var n := 0
	for ql in _quote_lines.slice(0, 3):
		if n >= shown or y + small > bottom:
			break
		draw_rect(Rect2(x, y + 2, 3, small + 2), Color(acc, 0.6), true)
		draw_string(font, Vector2(x + 10, y + small), str(ql), HORIZONTAL_ALIGNMENT_LEFT, bw - 16, small, Look.dim())
		y += float(small) + 4.0
		n += 1
	y += 8.0
	for bl in _lines:
		if n >= shown:
			break
		if y + fs > bottom:
			draw_string(font, Vector2(x, y + small), "… (the full reply is in the tab)", HORIZONTAL_ALIGNMENT_LEFT, -1, small, Look.dim())
			break
		draw_string(font, Vector2(x, y + fs), str(bl), HORIZONTAL_ALIGNMENT_LEFT, bw, fs, Look.col("text"))
		y += float(fs) + 4.0
		n += 1
	# Attachment
	if attach != "" and n >= _quote_lines.slice(0, 3).size() + 1:
		var ar := Rect2(x, win.end.y - float(small) - 22.0, font.get_string_size(attach, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x + 40.0, float(small) + 10.0)
		draw_rect(ar, Color(Look.col("panel_alt"), 0.95), true)
		draw_rect(ar, Color(gold, 0.6), false, 1.0)
		_clip_icon(ar.position + Vector2(13, ar.size.y * 0.5), gold)
		draw_string(font, ar.position + Vector2(26, 4 + small), attach, HORIZONTAL_ALIGNMENT_LEFT, -1, small, gold)
		if face:   # its picture, at the right end of the attachment line
			var fr := Rect2(win.end.x - 66.0, win.end.y - 62.0, 48.0, 48.0)
			draw_rect(fr.grow(2.0), Color(0, 0, 0, 0.45), true)
			draw_texture_rect(face, fr, false)
			draw_rect(fr.grow(2.0), Color(gold, 0.7), false, 1.0)


func _envelope_icon(c: Vector2, s: float, col: Color) -> void:
	var r := Rect2(c - Vector2(s, s * 0.65), Vector2(s * 2.0, s * 1.3))
	draw_rect(r, col, false, 1.5)
	draw_polyline(PackedVector2Array([r.position, Vector2(c.x, c.y + s * 0.1), Vector2(r.end.x, r.position.y)]), col, 1.5)


func _clip_icon(c: Vector2, col: Color) -> void:
	draw_arc(c + Vector2(0, -2), 3.0, PI, TAU, 8, col, 1.5)
	draw_line(c + Vector2(-3, -2), c + Vector2(-3, 4), col, 1.5)
	draw_line(c + Vector2(3, -2), c + Vector2(3, 3), col, 1.5)
	draw_arc(c + Vector2(0, 4), 3.0, 0.0, PI, 8, col, 1.5)


static func _ease(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return 1.0 - pow(1.0 - x, 3.0)
