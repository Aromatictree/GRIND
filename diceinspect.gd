extends Control
## Dice inspector (2026-12-05: a pop-out
## over the app with one die in 3D on a felt pad. Drag to turn it, wheel to zoom, Toss to throw it on the pad.
## A toss here is only a look: it never spends a first roll or pays a bonus. Esc or Close ends it.

const Look := preload("res://skin.gd")
const Cfg := preload("res://cfg.gd")
const DiceLook := preload("res://dicelook.gd")

var guild: Control
var info := {}            # {mold, pig, fresh, n}
var _vp := SubViewport.new()
var _cam := Camera3D.new()
var _die: RigidBody3D
var _yaw := 0.6
var _pitch := -0.5
var _zoom := 9.0
var _drag := false
var _tossing := false
var _still := 0.0
var _result := ""
var _view := Rect2()
var _t := 0.0
var _buttons := HBoxContainer.new()


func open(g: Control, host: Control, set_info: Dictionary) -> void:
	guild = g
	info = set_info
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	host.add_child(self)
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("b4bdd8")
	env.environment.ambient_light_energy = 0.6
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_vp.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-55, -30, 0)
	key.light_energy = 1.4
	key.shadow_enabled = true
	_vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-15, 150, 0)
	rim.light_energy = 0.6
	_vp.add_child(rim)
	_cam.fov = 35
	_vp.add_child(_cam)
	# A round felt pad with invisible walls, so a toss stays in view
	var pad := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 5.5
	cm.bottom_radius = 5.6
	cm.height = 0.3
	pad.mesh = cm
	pad.position.y = -0.15
	var fm := StandardMaterial3D.new()
	fm.albedo_color = guild.call("felt_color")
	fm.roughness = 0.95
	pad.material_override = fm
	_vp.add_child(pad)
	var floor_ := StaticBody3D.new()
	var fs := CollisionShape3D.new()
	fs.shape = WorldBoundaryShape3D.new()
	floor_.add_child(fs)
	for k in 8:
		var wall := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = Vector3(4.6, 12, 0.4)
		wall.shape = bx
		var a := k * TAU / 8.0
		wall.position = Vector3(cos(a) * 5.2, 6, sin(a) * 5.2)
		wall.rotation.y = -a + PI / 2.0
		floor_.add_child(wall)
	_vp.add_child(floor_)
	var c := Color(str(guild.ITEMS.get(str(info["pig"]), ["", "", "", "C0C0C0"])[3]))
	_die = Dice3D.make(int(guild.call("faces", str(info["mold"]))), 1.5, c, Color.WHITE if c.get_luminance() < 0.6 else Color(0.08, 0.08, 0.1))
	DiceLook.apply(_die, str(info["pig"]))
	_die.freeze = true
	_die.position = Vector3(0, 1.6, 0)
	_vp.add_child(_die)
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons.add_theme_constant_override("separation", 10)
	add_child(_buttons)
	for b in [["Toss it", toss], ["Reset", reset], ["Close (Esc)", close]]:
		var bt := Button.new()
		bt.text = b[0]
		bt.focus_mode = Control.FOCUS_NONE
		bt.pressed.connect(b[1])
		_buttons.add_child(bt)
	grab_focus()


func toss() -> void:
	_result = ""
	_tossing = true
	_still = 0.0
	_die.freeze = false
	_die.position = Vector3(randf_range(-1.5, 1.5), 4.5, randf_range(-1.5, 1.5))
	_die.linear_velocity = Vector3(randf_range(-4, 4), -2, randf_range(-4, 4))
	_die.angular_velocity = Vector3(randf_range(-14, 14), randf_range(-14, 14), randf_range(-14, 14))
	_die.gravity_scale = 3.0


func reset() -> void:
	_tossing = false
	_result = ""
	_die.freeze = true
	_die.position = Vector3(0, 1.6, 0)
	_die.rotation = Vector3.ZERO


func close() -> void:
	queue_free()


func _process(dt: float) -> void:
	_t += dt
	if not _tossing and not _drag:
		_die.rotation.y += dt * 0.5   # turns slowly on show
	if _tossing:
		if _die.linear_velocity.length() < 0.05 and _die.angular_velocity.length() < 0.08:
			_still += dt
			if _still > 0.4 and _result == "":
				var v := Dice3D.value(_die)
				_result = "%02d" % v if int(_die.get_meta("sides")) == 100 else str(v)
		else:
			_still = 0.0
	DiceLook.eye_step(_die, not _tossing or _result != "", _cam.global_position, dt)
	_cam.basis = Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch)
	_cam.position = Vector3(0, 1.0, 0) + _cam.basis.z * _zoom
	queue_redraw()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed:
		if e.keycode == KEY_ESCAPE:
			close()
		elif e.keycode == KEY_SPACE:
			toss()
	elif e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			_zoom = maxf(4.0, _zoom - 0.6)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			_zoom = minf(18.0, _zoom + 0.6)
		elif e.button_index == MOUSE_BUTTON_LEFT:
			_drag = e.pressed and _view.has_point(e.position)
			if e.pressed and not _view.has_point(e.position) and not _card_rect().has_point(e.position):
				close()
	elif e is InputEventMouseMotion and _drag:
		if _tossing:   # dragging during a toss turns the view; on show it turns the die
			_yaw -= e.relative.x * 0.01
			_pitch = clampf(_pitch - e.relative.y * 0.01, -1.4, -0.1)
		else:
			_die.rotate(Vector3.UP, e.relative.x * 0.012)
			_die.rotate(_cam.basis.x, e.relative.y * 0.012)


func _card_rect() -> Rect2:
	var w := minf(size.x - 40.0, 560.0)
	var h := minf(size.y - 60.0, 560.0)
	return Rect2((size.x - w) / 2.0, (size.y - h) / 2.0, w, h)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55), true)
	var card := _card_rect()
	Look.glow(self, card, Look.col("accent"))
	Look.panel(self, card, Color(Look.col("panel"), 0.97), Color(Look.col("border"), 0.95))
	var head := Cfg.heading_font()
	var font := Cfg.font()
	var mold := str(info["mold"])
	var pig := str(info["pig"])
	var look := str(DiceLook.NAMES.get(pig, ""))
	Look.title(self, head, Vector2(card.position.x + 16, card.position.y + 32), "DICE INSPECTOR", HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(18), Look.col("gold"))
	var name := "%s %s" % [guild.call("_pig_name", pig), mold]
	draw_string(head, Vector2(card.position.x, card.position.y + 62), name, HORIZONTAL_ALIGNMENT_CENTER, card.size.x, Cfg.fs(16), Look.col("title"))
	var sub := ("%s look · " % look if look != "" else "") + ("you have %d · " % int(info.get("n", 1))) + ("first roll still to come" if info.get("fresh", false) else "rolled before")
	draw_string(font, Vector2(card.position.x, card.position.y + 82), sub, HORIZONTAL_ALIGNMENT_CENTER, card.size.x, Cfg.fs(12), Look.dim())
	_view = Rect2(card.position + Vector2(12, 94), Vector2(card.size.x - 24, card.size.y - 94 - 96))
	var vs := Vector2i(maxi(2, int(_view.size.x)), maxi(2, int(_view.size.y)))
	if _vp.size != vs:
		_vp.size = vs
	draw_texture_rect(_vp.get_texture(), _view, false)
	var line := "Drag to turn it · wheel to zoom · Toss (Space) to throw it on the pad"
	if _result != "":
		line = "Landed on %s  (a practice toss)" % _result
	elif _tossing:
		line = "Tossing…"
	draw_string(font if _result == "" else head, Vector2(card.position.x, card.end.y - 62), line, HORIZONTAL_ALIGNMENT_CENTER, card.size.x, Cfg.fs(13 if _result == "" else 15), Look.col("teal") if _result == "" else Look.col("gold"))
	_buttons.size = Vector2(card.size.x, 34)
	_buttons.position = Vector2(card.position.x, card.end.y - 46)
