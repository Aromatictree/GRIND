extends Control
## Using a page without a mouse (2026-12-30): Shift + Down and Shift + Up step through what can be pressed on the page you're
## looking at, Enter presses it, Escape lets go. A thick frame shows where you are. Tab and the arrows still change pages.
## The page hands in two functions: spots.call() -> [[Rect2 in the page's coordinates, what to press], ...] and press.call(what).

var spots := Callable()
var press := Callable()
var at := -1
var _what: Variant = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process(false)
	(get_parent() as Control).draw.connect(func(): if at >= 0: queue_redraw())
	(get_parent() as Control).visibility_changed.connect(let_go)


func let_go() -> void:
	at = -1
	_what = null
	set_process(false)
	queue_redraw()


## A page made of real buttons (Comms) moves them without drawing itself: follow them.
func _process(_dt: float) -> void:
	if at >= 0 and typeof(_what) == TYPE_OBJECT:
		queue_redraw()


## Every button, list and text box you can see in `page`, as spots; press_control() is their press.
static func controls_in(page: Control) -> Array:
	var out: Array = []
	var inv := page.get_global_transform().affine_inverse()
	for c in page.find_children("*", "Control", true, false):
		if not (c is BaseButton and not c.disabled or c is LineEdit or c is TextEdit) or c is ScrollBar or not c.is_visible_in_tree():
			continue
		out.append([inv * (c as Control).get_global_rect(), c])
	return out


static func press_control(c: Control) -> void:
	if not is_instance_valid(c):
		return
	if c is OptionButton or c is MenuButton:
		c.show_popup()
	elif c is ColorPickerButton:
		c.get_popup().popup_centered()
	elif c is BaseButton:
		if c.toggle_mode:
			c.button_pressed = not c.button_pressed
		c.pressed.emit()
	else:
		c.grab_focus()


## The page may have drawn itself again since: find the same thing, or stay at the same place in the list.
func _find(list: Array) -> void:
	if at < 0:
		return
	if list.is_empty():
		at = -1
		return
	at = mini(at, list.size() - 1)
	if not _same(list[at][1]):
		for i in list.size():
			if _same(list[i][1]):
				at = i
				return


func _same(x: Variant) -> bool:
	if typeof(_what) == TYPE_OBJECT and not is_instance_valid(_what):
		return false
	return typeof(x) == typeof(_what) and x == _what


## Reading order: top to bottom, left to right inside a row.
func _list() -> Array:
	var out: Array = spots.call() if spots.is_valid() else []
	out = out.filter(func(s): return (s[0] as Rect2).size.x > 1.0)
	out.sort_custom(func(a, b):
		var p: Vector2 = (a[0] as Rect2).position
		var q: Vector2 = (b[0] as Rect2).position
		var pr := int(p.y / 12.0)
		var qr := int(q.y / 12.0)
		return p.x < q.x if pr == qr else pr < qr)
	return out


func step(by: int) -> void:
	var list := _list()
	if list.is_empty():
		return
	_find(list)
	at = (0 if by > 0 else list.size() - 1) if at < 0 else posmod(at + by, list.size())
	_what = list[at][1]
	set_process(true)
	_show(list[at][0])
	queue_redraw()


## Scroll the page (or the list inside it) until the frame can be seen.
func _show(r: Rect2) -> void:
	var n: Node = _what if _what is Control else get_parent()
	while n and not n is ScrollContainer:
		n = n.get_parent()
	var sc := n as ScrollContainer
	if sc == null:
		return
	if _what is Control:
		sc.ensure_control_visible(_what)
	elif r.position.y < sc.scroll_vertical + 8.0:
		sc.scroll_vertical = int(r.position.y - 24.0)
	elif r.end.y > sc.scroll_vertical + sc.size.y - 8.0:
		sc.scroll_vertical = int(r.end.y - sc.size.y + 24.0)


func _unhandled_key_input(ev: InputEvent) -> void:
	if not ev is InputEventKey or not ev.pressed or not is_visible_in_tree() or ev.ctrl_pressed or ev.alt_pressed:
		return
	if ev.shift_pressed and ev.keycode in [KEY_DOWN, KEY_UP]:
		step(1 if ev.keycode == KEY_DOWN else -1)
	elif at >= 0 and ev.keycode in [KEY_ENTER, KEY_KP_ENTER] and not ev.echo:
		var list := _list()
		_find(list)
		if at < 0 or not _same(list[at][1]):   # what the frame was on is gone: press nothing by surprise
			let_go()
		else:
			press.call(list[at][1])
			_stay()
	elif at >= 0 and ev.keycode == KEY_ESCAPE:
		let_go()
	else:
		return
	get_viewport().set_input_as_handled()


## After a press the page is often built again: the frame stays at the same place in the list.
func _stay() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if at < 0 or not is_visible_in_tree():
		return
	var list := _list()
	_find(list)
	if at >= 0:
		_what = list[at][1]
	queue_redraw()


func _draw() -> void:
	if at < 0:
		return
	var list := _list()
	_find(list)
	if at < 0:
		return
	var r: Rect2 = (list[at][0] as Rect2).grow(3.0)
	draw_rect(r, Color(0, 0, 0, 0.85), false, 5.0)
	draw_rect(r, Color(1.0, 0.93, 0.45), false, 2.5)
