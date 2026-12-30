extends ScrollContainer
## A scroll box that glides (2026-12-24. Each wheel notch moves a set distance
## (Settings > Window > Scroll speed) and the page eases there; quick notches add up. Dragging the bar works as before.

const Cfg := preload("res://cfg.gd")
signal scrolled                # moved, by any means
var _goal := -1.0              # where the glide is heading, -1 = not gliding
var _at := 0.0


func _ready() -> void:
	set_process(false)
	get_v_scroll_bar().value_changed.connect(func(_v): scrolled.emit())


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and not ev.ctrl_pressed and not ev.shift_pressed:
		if ev.pressed:
			nudge((-1.0 if ev.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0) * float(Cfg.data.get("scroll_speed", 180)) * maxf(ev.factor, 1.0 if ev.factor <= 0.0 else 0.0))
		accept_event()


func nudge(px: float) -> void:
	if _goal < 0.0:
		_at = float(scroll_vertical)
		_goal = _at
	var bar := get_v_scroll_bar()
	_goal = clampf(_goal + px, 0.0, maxf(0.0, bar.max_value - bar.page))
	set_process(true)


func _process(dt: float) -> void:
	if _goal < 0.0:
		set_process(false)
		return
	if absf(float(scroll_vertical) - _at) > 3.0:   # the bar was dragged or a Jump button used: let go
		_goal = -1.0
		return
	_at = lerpf(_at, _goal, 1.0 - exp(-dt * 18.0))
	if absf(_at - _goal) < 0.6:
		_at = _goal
		_goal = -1.0
	scroll_vertical = int(roundf(_at))
