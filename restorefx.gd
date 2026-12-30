extends Control
## "MP RESTORED" / "WEEK RESTORED" (2026-11-30): when a 5-hour or weekly limit resets while the window is open
## (or refills early from a reset credit), a short full-heal moment plays over the whole window: a soft green
## wash, healing motes rising, a gold band with the words. Clicks pass through. About 2.8 s.

const Cfg := preload("res://cfg.gd")
const Look := preload("res://skin.gd")
const DUR := 2.8

var _t := -1.0
var _text := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)


func play(text: String) -> void:
	_text = text
	_t = 0.0
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	_t += delta
	if _t >= DUR:
		_t = -1.0
		set_process(false)
	queue_redraw()


func _draw() -> void:
	if _t < 0.0:
		return
	var W := size.x
	var H := size.y
	var k := _t / DUR
	var fade := clampf(minf(_t / 0.25, (DUR - _t) / 0.6), 0.0, 1.0)
	# Green wash, brightest at the start
	draw_rect(Rect2(0, 0, W, H), Color(0.35, 1.0, 0.6, 0.16 * fade * (1.0 - k * 0.6)), true)
	# Healing motes rise from the bottom
	for i in 40:
		var hs := float((i * 7919) % 1000) / 1000.0
		var hs2 := float((i * 104729) % 1000) / 1000.0
		var y := H - fmod(_t * (90.0 + 120.0 * hs2) + hs * H, H + 40.0)
		var x := hs * W + sin(_t * 3.0 + i) * 10.0
		var c := Color(0.55, 1.0, 0.7) if i % 3 else Color(1.0, 0.9, 0.5)
		var r := 1.5 + 2.5 * hs2
		draw_rect(Rect2(x, y, r, r), Color(c, 0.85 * fade))
		if i % 5 == 0:  # a few cross-shaped sparkles
			draw_line(Vector2(x - 5, y), Vector2(x + 5, y), Color(1, 1, 1, 0.7 * fade), 1.0)
			draw_line(Vector2(x, y - 5), Vector2(x, y + 5), Color(1, 1, 1, 0.7 * fade), 1.0)
	# The band with the words, sliding in
	var bh := float(Cfg.fs(30)) + 24.0
	var slide := 1.0 - pow(1.0 - clampf(_t / 0.35, 0.0, 1.0), 3.0)
	var by := H * 0.42 - bh * 0.5
	var bw := W * slide
	draw_rect(Rect2((W - bw) * 0.5, by, bw, bh), Color(0.02, 0.06, 0.05, 0.78 * fade), true)
	draw_rect(Rect2((W - bw) * 0.5, by, bw, 2), Color(Look.col("gold"), fade), true)
	draw_rect(Rect2((W - bw) * 0.5, by + bh - 2, bw, 2), Color(Look.col("gold"), fade), true)
	if slide > 0.6:
		var head: Font = Cfg.heading_font()
		var fs := Cfg.fs(30)
		var glow := 0.5 + 0.5 * sin(_t * 6.0)
		draw_string(head, Vector2(0, by + bh * 0.5 + fs * 0.36 + 1.5), _text, HORIZONTAL_ALIGNMENT_CENTER, W, fs, Color(0, 0, 0, 0.6 * fade))
		draw_string(head, Vector2(0, by + bh * 0.5 + fs * 0.36), _text, HORIZONTAL_ALIGNMENT_CENTER, W, fs, Color(0.75, 1.0, 0.8).lerp(Color(1.0, 0.95, 0.6), glow) * Color(1, 1, 1, fade))
