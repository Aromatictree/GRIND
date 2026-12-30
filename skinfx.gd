extends Control
## Drawn over the whole window (mouse passes through): CRT scanlines and a vignette for themes with
## "overlay": "crt" (Code Rain), or when Settings › Look › Screen overlay is On. Static: drawn once per resize.
## Texture tear (Dusk Realm, 2026-11-28): themes with "tear": true, while Animated background is on, get a short
## glitch every 25-45 s: 1-2 strips of the screen, 8-20 px tall, shifted sideways for 120 ms with a teal tint.

const Cfg := preload("res://cfg.gd")
const Look := preload("res://skin.gd")

const TEAR_SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float shift_px = 8.0;
uniform vec4 tint : source_color = vec4(0.42, 1.0, 1.0, 0.18);
void fragment() {
	vec4 c = texture(screen_tex, SCREEN_UV - vec2(shift_px * SCREEN_PIXEL_SIZE.x, 0.0));
	COLOR = vec4(mix(c.rgb, tint.rgb, tint.a), 1.0);
}
"""

var crt := false
var tear_on := false
var _strips: Array[ColorRect] = []
var _gen := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	var sh := Shader.new()
	sh.code = TEAR_SHADER
	for i in 2:
		var s := ColorRect.new()
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var m := ShaderMaterial.new()
		m.shader = sh
		s.material = m
		s.visible = false
		add_child(s)
		_strips.append(s)


func refresh() -> void:
	var o := str(Cfg.data.get("screen_fx", "theme"))
	crt = (str(Look.shape("overlay", "")) == "crt") if o == "theme" else o == "crt"
	var want := bool(Look.shape("tear", false)) and Cfg.moving("bg_anim")
	if want != tear_on:
		tear_on = want
		_gen += 1  # stops an old timer chain
		if tear_on:
			_schedule(_gen)
	queue_redraw()


## Test aid (--tear-at=T): one tear held for a screenshot; it doesn't start a second timer chain.
func tear_now(hold := 0.12) -> void:
	_tear(_gen, hold, false)


func _schedule(gen: int) -> void:
	get_tree().create_timer(randf_range(25.0, 45.0)).timeout.connect(func(): _tear(gen))


func _tear(gen: int, hold := 0.12, chain := true) -> void:
	if gen != _gen or not tear_on:
		return
	var n := randi_range(1, 2)
	for i in _strips.size():
		var s: ColorRect = _strips[i]
		s.visible = i < n
		if i >= n:
			continue
		var hpx := randf_range(8.0, 20.0)
		s.position = Vector2(0, randf_range(0.1, 0.9) * maxf(0.0, size.y - hpx))
		s.size = Vector2(size.x, hpx)
		var dir := 1.0 if randf() < 0.5 else -1.0
		(s.material as ShaderMaterial).set_shader_parameter("shift_px", dir * randf_range(5.0, 10.0))
	get_tree().create_timer(hold).timeout.connect(func():
		for s2 in _strips:
			s2.visible = false
		if chain and gen == _gen and tear_on:
			_schedule(gen))


func _draw() -> void:
	if not crt:
		return
	var w := size.x
	var h := size.y
	var tint := str(Look.shape("overlay_tint", ""))
	if tint != "":
		draw_rect(Rect2(0, 0, w, h), Color(Color(tint), 0.05), true)
	var y := 0.0
	var c := Color(0, 0, 0, 0.16)
	while y < h:
		draw_line(Vector2(0, y + 0.5), Vector2(w, y + 0.5), c, 1.0)
		y += 3.0
	var v := Color(0, 0, 0, 0.30)
	var z := Color(0, 0, 0, 0)
	var e := minf(w, h) * 0.10
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(e, 0), Vector2(e, h), Vector2(0, h)]), PackedColorArray([v, z, z, v]))
	draw_polygon(PackedVector2Array([Vector2(w - e, 0), Vector2(w, 0), Vector2(w, h), Vector2(w - e, h)]), PackedColorArray([z, v, v, z]))
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, e), Vector2(0, e)]), PackedColorArray([v, v, z, z]))
	draw_polygon(PackedVector2Array([Vector2(0, h - e), Vector2(w, h - e), Vector2(w, h), Vector2(0, h)]), PackedColorArray([z, z, v, v]))
