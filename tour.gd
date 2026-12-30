extends Control
## The first-run tour (2026-12-24, user pick D): dims the window, lights up one thing at a time and says what it's for.
## Runs by itself only when GRIND has never saved settings on this PC; otherwise from Settings > Files & tools.
## Next / Back / Skip, or the arrow keys and Esc. It only looks: nothing it does changes your settings or layout.
## main.gd gives the steps: {page, title, text, at: Callable -> Rect2 (window
## coordinates; an empty rect = no spotlight), before: Callable (optional, e.g. scroll there)}.

signal go_page(page: String)
signal ended

const Cfg := preload("res://cfg.gd")
const Look := preload("res://skin.gd")
const PAD := 6.0

var steps: Array = []
var at := 0
var _hole := Rect2()         # where the light is now (glides)
var _goal := Rect2()
var _card: PanelContainer
var _title: Label
var _text: Label
var _scroll: ScrollContainer   # a small window with big letters: the text scrolls, the buttons stay in view
var _count: Label
var _back: Button
var _next: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func start(list: Array) -> void:
	steps = list
	if steps.is_empty():
		return
	_build()
	visible = true
	_hole = Rect2(size * 0.5, Vector2.ZERO)
	show_step(0)


func finish() -> void:
	if not visible:
		return
	visible = false
	ended.emit()


func _build() -> void:
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()
	_card = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Look.col("panel").lerp(Color.BLACK, 0.15)
	sb.bg_color.a = 1.0
	sb.border_color = Look.col("gold")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(Look.radius())
	sb.set_content_margin_all(18)
	_card.add_theme_stylebox_override("panel", sb)
	add_child(_card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_card.add_child(v)
	_title = Label.new()
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.add_theme_font_override("font", Cfg.bold_font())
	_title.add_theme_font_size_override("font_size", Cfg.fs(18))
	_title.add_theme_color_override("font_color", Look.col("gold"))
	v.add_child(_title)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.add_theme_font_size_override("font_size", Cfg.fs(14))
	_text.add_theme_color_override("font_color", Look.col("text"))
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(_scroll)
	_scroll.add_child(_text)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	var skip := _button("Skip the tour", finish)
	row.add_child(skip)
	_count = Label.new()
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count.add_theme_font_size_override("font_size", Cfg.fs(12))
	_count.add_theme_color_override("font_color", Look.dim())
	row.add_child(_count)
	_back = _button("Back", func(): show_step(at - 1))
	row.add_child(_back)
	_next = _button("Next", func(): show_step(at + 1))
	row.add_child(_next)


func _button(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", Cfg.fs(13))
	b.pressed.connect(cb)
	return b


func show_step(i: int) -> void:
	if i >= steps.size():
		finish()
		return
	at = maxi(0, i)
	var s: Dictionary = steps[at]
	if str(s.get("page", "")) != "":
		go_page.emit(str(s["page"]))
	if s.get("before") is Callable:
		(s["before"] as Callable).call()
	_title.text = str(s["title"])
	_text.text = str(s["text"])
	_scroll.scroll_vertical = 0
	_count.text = "%d of %d" % [at + 1, steps.size()]
	_back.disabled = at == 0
	_next.text = "Done" if at == steps.size() - 1 else "Next"


## Follows its target every frame: pages settle over a few frames, and the window can be resized mid-tour.
func _process(delta: float) -> void:
	if not visible or steps.is_empty():
		return
	var c: Variant = steps[at].get("at")
	var r := Rect2()
	if c is Callable and (c as Callable).is_valid():
		r = c.call()
	if r.has_area():
		r = r.grow(PAD).intersection(Rect2(Vector2.ZERO, size))
	_goal = r if r.has_area() else Rect2(size * 0.5, Vector2.ZERO)
	var k := 1.0 - exp(-delta * 12.0)
	_hole = Rect2(_hole.position.lerp(_goal.position, k), _hole.size.lerp(_goal.size, k))
	_place()
	queue_redraw()


## The card goes under the light if it fits there, else above, else beside it, else in the middle.
func _place() -> void:
	var w := minf(size.x - 24.0, 360.0 * Cfg.scale())
	_card.size = Vector2(w, 0.0)
	var rest := _card.get_combined_minimum_size().y - _scroll.custom_minimum_size.y
	var tall := clampf(_text.get_combined_minimum_size().y, 20.0, maxf(20.0, size.y - 24.0 - rest))
	if not is_equal_approx(_scroll.custom_minimum_size.y, tall):
		_scroll.custom_minimum_size.y = tall
	var h := rest + tall
	_card.size = Vector2(w, h)
	var p := (size - Vector2(w, h)) * 0.5
	if _goal.has_area():
		p.x = _goal.get_center().x - w * 0.5
		if _goal.end.y + h + 14.0 <= size.y:
			p.y = _goal.end.y + 12.0
		elif _goal.position.y - h - 14.0 >= 0.0:
			p.y = _goal.position.y - h - 12.0
		elif _goal.end.x + w + 14.0 <= size.x:
			p = Vector2(_goal.end.x + 12.0, _goal.position.y)
		elif _goal.position.x - w - 14.0 >= 0.0:
			p = Vector2(_goal.position.x - w - 12.0, _goal.position.y)
		else:
			p.y = size.y - h - 20.0
	_card.position = Vector2(clampf(p.x, 12.0, maxf(12.0, size.x - w - 12.0)), clampf(p.y, 12.0, maxf(12.0, size.y - h - 12.0)))


func _draw() -> void:
	var dark := Color(0, 0, 0, 0.72)
	var h := _hole
	if not _goal.has_area():
		draw_rect(Rect2(Vector2.ZERO, size), dark, true)
		return
	draw_rect(Rect2(0, 0, size.x, h.position.y), dark, true)
	draw_rect(Rect2(0, h.end.y, size.x, size.y - h.end.y), dark, true)
	draw_rect(Rect2(0, h.position.y, h.position.x, h.size.y), dark, true)
	draw_rect(Rect2(h.end.x, h.position.y, size.x - h.end.x, h.size.y), dark, true)
	draw_rect(h, Look.col("gold"), false, 2.0)


func _input(ev: InputEvent) -> void:
	if not visible or not (ev is InputEventKey):
		return
	get_viewport().set_input_as_handled()   # page keys wait until the tour is over
	if not ev.pressed or ev.echo:
		return
	match ev.keycode:
		KEY_ESCAPE:
			finish()
		KEY_RIGHT, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			show_step(at + 1)
		KEY_LEFT:
			show_step(at - 1)
		KEY_DOWN, KEY_PAGEDOWN:
			_scroll.scroll_vertical += 60
		KEY_UP, KEY_PAGEUP:
			_scroll.scroll_vertical -= 60
