extends Control
## Campfire break pop-out.

const Look := preload("res://skin.gd")
const Cfg := preload("res://cfg.gd")
const LEN := 7.2             # 2026-12-28: was 9.5; the cook goes round instead of everyone waiting for a turn

var guild: Control
var info := {}            # {what: "tea"|"food", name, col}
var t := 0.0
var _buttons := HBoxContainer.new()


func play(g: Control, host: Control, data: Dictionary) -> void:
	guild = g
	info = data
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	host.add_child(self)
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons.visible = false
	add_child(_buttons)
	var b := Button.new()
	b.text = "Close (Esc)"
	b.pressed.connect(queue_free)
	_buttons.add_child(b)
	t = {"quick": LEN - 3.0, "instant": LEN - 1.0}.get(str(Cfg.data.get("craft_anim", "full")), 0.0)
	grab_focus()


static func _k(a: float, b: float, x: float) -> float:
	var v := clampf((x - a) / (b - a), 0.0, 1.0)
	return v * v * (3.0 - 2.0 * v)


func _process(dt: float) -> void:
	t += dt
	_buttons.visible = t > LEN - 1.0
	queue_redraw()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
		queue_free()
	elif e is InputEventKey and e.pressed and not e.echo and e.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		if t < LEN - 1.0:
			t = LEN - 1.0
		else:
			queue_free()
	elif e is InputEventMouseButton and e.pressed:
		if t < LEN - 1.0:
			t = LEN - 1.0   # skip the whole break; a second click closes
		else:
			queue_free()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55 * _k(0.0, 0.25, t)), true)   # nothing here is saved or spent: that happened before
	var w := minf(size.x - 40.0, 680.0)
	var h := minf(size.y - 60.0, 460.0)
	var card := Rect2((size.x - w) / 2.0, (size.y - h) / 2.0, w, h)
	Look.glow(self, card, Look.col("accent"))
	Look.panel(self, card, Color(Look.col("panel"), 0.97), Color(Look.col("border"), 0.95))
	var head := Cfg.heading_font()
	var font := Cfg.font()
	Look.title(self, head, Vector2(card.position.x + 16, card.position.y + 32), "CAMPFIRE BREAK", HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(18), Look.col("gold"))
	var v := Rect2(card.position + Vector2(12, 44), Vector2(card.size.x - 24, card.size.y - 44 - 96))
	preload("res://campscene.gd").draw(self, v, t, "break", info)   # shared with the Guild page's Campfire panel
	var line := str(info.get("name", "Blue Leaf Tea")) + " for the party"
	draw_string(head, Vector2(card.position.x, card.end.y - 70), line, HORIZONTAL_ALIGNMENT_CENTER, card.size.x, Cfg.fs(17), Look.col("title"))
	draw_string(font, Vector2(card.position.x, card.end.y - 50), "The party takes a break at the fire", HORIZONTAL_ALIGNMENT_CENTER, card.size.x, Cfg.fs(12), Look.col("teal"))
	_buttons.size = Vector2(card.size.x, 30)
	_buttons.position = Vector2(card.position.x, card.end.y - 40)
