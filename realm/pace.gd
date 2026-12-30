extends PanelContainer
## Keeps the 3D view from being a burden (2026-12-28). While 3D scenes are on the screen it looks at the pictures a second and at the
## time the graphics card needs for those scenes. Slow for ten seconds in a row, and the scenes are why: one step down, saved, and this
## card says so. A step is a coarser picture (Clear, Balanced, Retro) or, where that wins nothing because the rooms are small anyway,
## fewer rooms in 3D (8, 4, 2, 1). It only ever goes down, and never again once you chose one of the two yourself after that.

signal changed(what: String)    # a look, or "rooms"

const Cfg := preload("res://cfg.gd")
const Look := preload("res://skin.gd")
const Stage := preload("res://realm/stage3d.gd")
const NAMES := {"clear": "Clear", "balanced": "Balanced", "retro": "Retro pixels"}
const SPAN := 2.0               # seconds to one reading
const IN_ROW := 5               # slow readings in a row until it acts
const SLOW := 0.7               # below this part of the frame rate GRIND asks for (30 at rest) is slow
const HEAVY_MS := 9.0           # the scenes' own graphics work for one frame; less, and fewer pixels wouldn't help
const SETTLE := 6.0             # seconds after a scene opened or a step was taken: loading isn't slowness

var read_only := false
var was := ""                   # the look before the step, for the card
var was_rooms := 0              # or the number of rooms before it; 0 = the step was a look
var _drawn: Array = []          # the scenes of this frame
var _t := 0.0
var _n := 0
var _gpu := 0.0
var _slow := 0
var _calm := SETTLE
var _stages := 0


## Once a frame: how long it took, and the 3D scenes that are awake. True when it went a step down.
func frame(delta: float, stages: Array) -> bool:
	if stages.size() != _stages:
		if stages.size() > _stages:
			_calm = maxf(_calm, SETTLE)
		_stages = stages.size()
		_begin()
	if stages.is_empty() or delta > 1.0:   # a single long halt (a file dialog, waking up) says nothing about drawing
		_begin()
		return false
	var ms := 0.0
	_drawn = stages
	for s in stages:
		ms += s.gpu_ms()
	return note(delta, ms)


## The rule itself, apart from any window, so a test can feed it. gpu: milliseconds for all scenes in this frame, 0 = unknown.
func note(delta: float, gpu: float) -> bool:
	if _calm > 0.0:
		_calm -= delta
		return false
	_t += delta
	_n += 1
	_gpu += gpu
	if _t < SPAN:
		return false
	var a_second := _n / _t
	var each := _gpu / _n
	_begin(false)
	_slow = _slow + 1 if a_second < 30.0 * SLOW and (each <= 0.0 or each >= HEAVY_MS) else 0
	if _slow < IN_ROW or bool(Cfg.data.get("render3d_own", false)):
		return false
	return down()


func _begin(all := true) -> void:
	_t = 0.0
	_n = 0
	_gpu = 0.0
	if all:
		_slow = 0


## One step down, if there is one that helps.
func down() -> bool:
	_slow = 0
	_calm = SETTLE
	var real: Array = _drawn.filter(func(s): return is_instance_valid(s))
	var what := ""
	for l in Stage.LOOKS.slice(Stage.LOOKS.find(look_now()) + 1):
		if real.is_empty() or real.any(func(s): return s.left_in(l) < 0.75):
			what = l
			break
	if what != "":
		was = look_now()
		was_rooms = 0
		Cfg.data["render3d"] = what
	else:
		var n := mini(rooms_now(), real.size()) if not real.is_empty() else rooms_now()
		var fewer: Array = [4, 2, 1].filter(func(x): return x < n)
		if fewer.is_empty():
			return false
		was_rooms = rooms_now()
		Cfg.data["rooms3d"] = fewer[0]
		what = "rooms"
	Cfg.data["render3d_auto"] = true
	if not read_only:
		Cfg.save_cfg()
	changed.emit(what)
	_card()
	return true


static func rooms_now() -> int:
	var v: Variant = Cfg.data.get("rooms3d", 8)
	return clampi(int(v), 1, 8) if v is float or v is int else 8


static func look_now() -> String:
	var v := str(Cfg.data.get("render3d", Stage.LOOKS[0]))
	return v if v in Stage.LOOKS else str(Stage.LOOKS[0])


## You picked a look on the Settings page (or on the card). After an automatic step that is the last word.
static func chosen() -> void:
	if bool(Cfg.data.get("render3d_auto", false)):
		Cfg.data["render3d_own"] = true


func text() -> String:
	if was_rooms > 0:
		return "3D was slow here, so %s in 3D at the same time now." % ("only one room is" if rooms_now() == 1 else "at most %d rooms are" % rooms_now())
	return "3D was slow here, so its picture went from %s to %s." % [NAMES.get(was, "Clear"), NAMES[look_now()]]


# ---------- the card ----------

func _card() -> void:
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(Look.col("panel").darkened(0.1), 0.98)
	sb.border_color = Look.col("gold")
	sb.set_border_width_all(1)
	sb.border_width_left = 5
	sb.set_corner_radius_all(mini(Look.radius(), 10))
	sb.set_content_margin_all(12)
	add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	add_child(v)
	var l := Label.new()
	l.text = text() + " You can change it in Settings > Battles, In the fight. If you do, GRIND leaves it alone."
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 330.0
	l.add_theme_font_size_override("font_size", Cfg.fs(13))
	l.add_theme_color_override("font_color", Look.col("text"))
	v.add_child(l)
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 8)
	v.add_child(f)
	for b in [["Fine", shut], ["Back to " + (str(NAMES.get(was, "Clear")) if was_rooms == 0 else "%d rooms" % was_rooms), _back]]:
		var bt := Button.new()
		bt.text = b[0]
		bt.focus_mode = Control.FOCUS_NONE
		bt.add_theme_font_size_override("font_size", Cfg.fs(12))
		bt.pressed.connect(b[1])
		f.add_child(bt)
	reset_size()
	place()


## May it show now? Until you press a button it comes back whenever nothing else is in the way.
func show_if(free: bool) -> void:
	visible = free and get_child_count() > 0


func shut() -> void:
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()
	visible = false


func _back() -> void:
	if was_rooms > 0:
		Cfg.data["rooms3d"] = was_rooms
	else:
		Cfg.data["render3d"] = was
	chosen()
	if not read_only:
		Cfg.save_cfg()
	shut()
	changed.emit(was if was_rooms == 0 else "rooms")


func place() -> void:
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_right = -18.0
	offset_bottom = -18.0
	offset_left = -18.0
	offset_top = -18.0
