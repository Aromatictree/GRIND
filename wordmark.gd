extends Control
## The name GRIND (2026-12-28): Constantia Bold when this Windows has it, otherwise a bundled serif. Constantia is Microsoft's:
## it's asked for by name and never copied into GRIND. Pale letters, and a typing cursor in the theme's accent colour.
## The first time it shows after starting, a letter appears every 115 ms, each in its final place. Later it's simply there.

const Cfg := preload("res://cfg.gd")
const Look := preload("res://skin.gd")
const WORD := "GRIND"
const STEP_MS := 115
const BLINK_MS := 1250
const FAMILY := "Constantia"

static var family := FAMILY   # tests ask for a font that isn't there
static var typed_at := -1     # when the first one began; every other one follows the same clock, so nothing plays twice
static var _made := {}

var px := 64.0
var centred := false
var _was := Vector2i(-1, -1)


static func has_system_font() -> bool:
	return OS.get_system_font_path(family, 700) != ""


static func font() -> Font:
	if not _made.has(family):
		var f: Font
		if has_system_font():
			var s := SystemFont.new()
			s.font_names = PackedStringArray([family])
			s.font_weight = 700
			f = s
		else:
			f = Cfg._load_font("ShipporiMincho-Bold.ttf")
		_made[family] = f
	return _made[family]


static func still() -> bool:
	return bool(Cfg.data.get("calm", false))


## How many letters show, ms after the first one began.
static func letters(ms: int) -> int:
	return WORD.length() if still() else clampi(1 + floori(float(ms) / STEP_MS), 0, WORD.length())


static func cursor_on(ms: int) -> bool:
	return still() or ms < STEP_MS * WORD.length() or ms % BLINK_MS < BLINK_MS * 0.6


## The word plus its cursor, at this height.
static func measure(h: float) -> Vector2:
	var fs := maxi(8, int(h))
	return Vector2(font().get_string_size(WORD, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + h * 0.58, h * 1.15)


func _init(h := 64.0, middle := false) -> void:
	px = h
	centred = middle
	mouse_filter = Control.MOUSE_FILTER_IGNORE   # it never stands between you and a button
	custom_minimum_size = Vector2(0, h * 1.3)


func _process(_d: float) -> void:
	if not is_visible_in_tree():
		return
	var now := _look()
	if now != _was:
		queue_redraw()


func _look() -> Vector2i:
	var ms := Time.get_ticks_msec() - typed_at if typed_at >= 0 else 0
	return Vector2i(letters(ms), int(cursor_on(ms)))


func _draw() -> void:
	if typed_at < 0:
		typed_at = Time.get_ticks_msec()
	_was = _look()
	var h := px
	var m := measure(h)
	if size.x > 20.0 and m.x > size.x:   # a narrow window: smaller, never cut
		h *= size.x / m.x
		m = measure(h)
	var f := font()
	var fs := maxi(8, int(h))
	var at := Vector2((size.x - m.x) * 0.5 if centred else 0.0, (size.y - m.y) * 0.5 + h * 0.92).round()
	draw_string(f, at, WORD.left(_was.x), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Look.col("text").lerp(Color.WHITE, 0.35))
	if _was.y == 1:
		var w := f.get_string_size(WORD.left(_was.x), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_rect(Rect2(at + Vector2(w + h * 0.1, h * 0.04), Vector2(h * 0.45, maxf(2.0, h * 0.075))), Look.col("accent"), true)
