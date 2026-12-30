extends Control
## A 3D dice table (2026-12-04): three dice towers, three trays, or an open table with nothing but the dice.
## Used by the Guild page's Dice Table panel, the pop-out (diceoverlay.gd) and the stand-alone test (tower_test.tscn).
##   Towers: left drag = spin the view any way · right drag = move it · click = roll.
##   Trays and open table: left drag = throw the dice that way · click = roll · right drag = spin · middle drag = move.
##   Wheel = zoom (on a page: Ctrl + wheel, so the page still scrolls). Shift + wheel = turn.
##   Two handles at the bottom left do the same with the left button: drag the first to turn, the second to move
##   (Batch 10, 2026-12-24). The owner keeps each table's view (view_changed / view_state / use_view).
## It only draws and runs its physics while something moves.

signal clicked              # a plain click: the owner decides what to roll
signal view_changed         # turned, moved or zoomed by hand
signal settled(results)     # every die has stopped: [[sides, value], ...] in the order they were dropped

const Cfg := preload("res://cfg.gd")
const DiceKit := preload("res://dice3d.gd")
const DiceLook := preload("res://dicelook.gd")
## Name, model, where dice enter and how they're pushed in (tower's own space, centimetres).
const TOWERS := [
	["Purple Worm", "purple_worm_v2", Vector3(-0.28, 16.0, -3.84), Vector3(0, -5.5, 4.3)],
	["Mimic Chest", "mimic_chest_v2", Vector3(-1.2, 9.8, -1.6), Vector3(0, -5, -8)],
	["Weeping Willow", "weeping_willow_v2", Vector3(0, 8.8, -5.1), Vector3(0, -2, 12)],
]
## Trays: name, model. Their inner shapes match tray_sculpt.py.
const TRAYS := [["Oak & Felt", "tray_oak"], ["Velvet Hex", "tray_hex"], ["Round Leather", "tray_round"]]
const OPEN := 6             # table number of the open table (0-2 towers, 3-5 trays)
const DROP_GAP := 0.35
## Trays and the open table: how a thrown die behaves (tuned 2026-12-04 with life.gd.
const TOSS := 8.0           # upward speed at the throw
const SPIN := 24.0          # extra random tumble
const DIE_GRIP := 0.2
const DIE_BOUNCE := 0.35
const TRAY_GRAVITY := 13.0 # towers keep 25 (their chutes need it); a lighter pull lets thrown dice hop and roll
const LIVELY := 1.8         # seconds before a die starts to slow down      # seconds between dice
const STUCK_AFTER := 2.0    # seconds without moving, still high up: give the die a nudge
const GIVE_UP := 9.0        # seconds after the last drop: read the dice as they lie
const TICKS := 240          # small fast dice need fine physics steps (only while rolling)

var which := -1
var tower: Node3D
var dice: Array[RigidBody3D] = []
var rolling := false
var felt := Color("1f5a3a") # tray floor colour
var felt_mat: ShaderMaterial
var _poly := PackedVector2Array()   # the tray's inner edge (x, z)
var _walls_body: StaticBody3D
var _aim := {}              # a throw waiting for its dice: {from, dir, speed}
var _aiming := false
var _mouse := Vector2.ZERO
var pad := Vector2.ZERO     # open table: pixels kept free at the top and bottom (buttons, results)
var _auto := true           # the zoom follows the window until you change it
var page_wheel := false     # true on a page: plain wheel scrolls the page, Ctrl + wheel zooms
var yaw := 0.0
var pitch := -0.63
var pivot := Vector3(0, 7.2, 0)
var zoom := 39.0
var cam := Camera3D.new()
var _vp := SubViewport.new()
var _queue: Array = []
var _gap := 0.0
var _after := 0.0
var _rest := 0.0
var _press := Vector2.ZERO
var _dragged := false
var _hover := false
var _again := 0             # pictures still to redraw: the first one can be taken before the camera is in place
var _grab := ""             # the handle being dragged: "turn" or "move"
var _eye_t := 0.0   # how long eye dice have been still (they keep turning for a moment)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	clip_contents = true
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("aab4d0")
	env.environment.ambient_light_energy = 0.55
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_vp.add_child(env)
	for l in [[Vector3(-50, 35, 0), 1.5, true], [Vector3(-25, -140, 0), 0.6, false]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = l[0]
		sun.light_energy = l[1]
		sun.shadow_enabled = l[2]
		if not l[2]:
			sun.light_cull_mask = 1   # layer 2 = the open table's shadow catcher: only the shadow light may touch it
		_vp.add_child(sun)
	cam.fov = 35
	_vp.add_child(cam)
	var lamp := DirectionalLight3D.new()   # travels with the view, so the underside is lit too
	lamp.light_energy = 0.35
	lamp.light_cull_mask = 1
	cam.add_child(lamp)
	resized.connect(_fit)
	mouse_entered.connect(func(): _hover = true; queue_redraw())
	mouse_exited.connect(func(): _hover = false; queue_redraw())
	visibility_changed.connect(func(): _again = 4; touch())
	_fit()


func _exit_tree() -> void:
	_busy(false)


static func table_name(i: int) -> String:
	return "Open table" if i >= OPEN else str(TOWERS[i][0] if i < 3 else TRAYS[i - 3][0])


func _fit() -> void:
	_vp.size = Vector2i(maxi(2, int(size.x)), maxi(2, int(size.y)))
	if _auto:
		zoom = _home_zoom()
	_again = 4
	touch()
	queue_redraw()


func _draw() -> void:
	draw_texture_rect(_vp.get_texture(), Rect2(Vector2.ZERO, size), false)
	if _hover or _grab != "":
		_draw_handles()
	if _aiming and _dragged:   # the throw: an arrow that grows with its power
		var v := _mouse - _press
		var c := Color(1.0, 0.85, 0.35).lerp(Color(1.0, 0.35, 0.2), clampf(v.length() / 320.0, 0.0, 1.0))
		draw_line(_press, _mouse, Color(0, 0, 0, 0.5), 9.0, true)
		draw_line(_press, _mouse, c, 5.0, true)
		var n := v.normalized()
		draw_colored_polygon(PackedVector2Array([_mouse + n * 16.0, _mouse + n.orthogonal() * 10.0, _mouse - n.orthogonal() * 10.0]), c)


func _handle(id: String) -> Vector2:
	return Vector2(26.0 if id == "turn" else 66.0, size.y - 26.0 - pad.y)


func _handle_at(p: Vector2) -> String:
	for id in (["turn", "move"] if which < OPEN else []):   # the open table is the whole window: nothing to turn or move
		if p.distance_to(_handle(id)) <= 17.0:
			return id
	return ""


func _draw_handles() -> void:
	if which >= OPEN:
		return
	for id in ["turn", "move"]:
		var c := _handle(id)
		var on: bool = _grab == id or (_grab == "" and get_local_mouse_position().distance_to(c) <= 17.0)
		var ink := Color(1, 1, 1, 0.95 if on else 0.6)
		draw_circle(c, 17.0, Color(0, 0, 0, 0.6 if on else 0.4))
		draw_arc(c, 17.0, 0, TAU, 32, ink * Color(1, 1, 1, 0.6), 1.5, true)
		if id == "turn":
			draw_arc(c, 8.5, -PI * 0.35, PI * 1.25, 20, ink, 2.0, true)
			var e := c + Vector2.from_angle(-PI * 0.35) * 8.5
			draw_colored_polygon(PackedVector2Array([e + Vector2(-5, -2), e + Vector2(4, -4), e + Vector2(2, 5)]), ink)
		else:
			for k in 4:
				var d := Vector2.from_angle(k * PI * 0.5)
				draw_line(c, c + d * 9.0, ink, 2.0, true)
				draw_colored_polygon(PackedVector2Array([c + d * 12.0, c + d * 8.0 + d.orthogonal() * 3.5, c + d * 8.0 - d.orthogonal() * 3.5]), ink)


## The view as plain numbers, to be kept and put back.
func view_state() -> Dictionary:
	return {"yaw": yaw, "pitch": pitch, "x": pivot.x, "y": pivot.y, "z": pivot.z, "zoom": 0.0 if _auto else zoom}


func use_view(v: Dictionary) -> void:
	reset_view()
	if v.is_empty():
		return
	yaw = float(v.get("yaw", yaw))
	pitch = float(v.get("pitch", pitch))
	pivot = Vector3(clampf(float(v.get("x", pivot.x)), -30, 30), clampf(float(v.get("y", pivot.y)), -30, 30), clampf(float(v.get("z", pivot.z)), -30, 30))
	if float(v.get("zoom", 0.0)) > 0.0:
		_auto = false
		zoom = clampf(float(v["zoom"]), 14.0, 80.0)
	touch()


func _turn(rel: Vector2) -> void:
	yaw -= rel.x * 0.01 * (1.0 if cos(pitch) >= 0.0 else -1.0)
	pitch -= rel.y * 0.01


func _shift(rel: Vector2) -> void:
	pivot += (cam.basis.y * rel.y - cam.basis.x * rel.x) * zoom * 0.0007


## Draw one fresh picture (the view then sleeps again).
func touch() -> void:
	cam.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	cam.position = pivot + cam.basis.z * zoom
	if is_visible_in_tree() and _vp.render_target_update_mode != SubViewport.UPDATE_ALWAYS:
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


## How far back the camera sits so the whole table fits.
func _home_zoom() -> float:
	var asp := maxf(0.3, size.x / maxf(1.0, size.y))
	if which >= OPEN:
		return clampf(size.y * 0.028, 20.0, 60.0)   # dice stay about the same size on screen
	var room := 1.0 + (pad.x + pad.y) / maxf(1.0, size.y)   # the pop-out keeps space for its buttons and results
	if which >= 3:
		return maxf(21.5 / 0.63, 25.0 / (0.63 * asp)) * room
	return maxf(24.6 / 0.63, 19.0 / (0.63 * asp))


func reset_view() -> void:
	yaw = 0.0
	pitch = -0.63 if which < 3 else (-1.05 if which < OPEN else -1.4)
	pivot = Vector3(0, 7.2, 0) if which < 3 else Vector3(0, 0.5, 0)
	_auto = true
	zoom = _home_zoom()
	touch()


## Put a tower on the table.
## Crisper textures on a slant (2026-12-05, user: trays looked blurry): anisotropic filtering on every model material.
func _sharpen(root: Node) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for k in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(k) as BaseMaterial3D
			if m:
				m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


func pick(i: int) -> void:
	if i == which and tower:
		return
	var old := which
	which = clampi(i, 0, OPEN)
	_again = 4
	clear_dice()
	if tower:
		tower.queue_free()
	if old < 0 or (old < 3) != (which < 3) or (old >= OPEN) != (which >= OPEN):
		reset_view()
	if which >= 3:
		_make_tray()
		return
	tower = (load("res://assets/dice_towers/%s.glb" % TOWERS[which][1]) as PackedScene).instantiate()
	_vp.add_child(tower)
	_sharpen(tower)
	if which == 0:
		tower.rotation.y = -0.9   # the worm's mouth points sideways: turn it to face you
	for b: StaticBody3D in tower.find_children("*", "StaticBody3D", true, false):
		b.physics_material_override = _surface(0.08, 0.1)
		for c: CollisionShape3D in b.find_children("*", "CollisionShape3D", true, false):
			if c.shape is ConcavePolygonShape3D:
				c.shape.backface_collision = true
	# Leaves and coins carry painted colours instead of a texture; Godot ignores those unless told
	for mi: MeshInstance3D in tower.find_children("*", "MeshInstance3D", true, false):
		for k in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(k) as BaseMaterial3D
			if mat and mat.albedo_texture == null:
				mi.set_surface_override_material(k, _painted("coins" in mi.name))
	# A felt pad underneath, like a real tower
	var pad := MeshInstance3D.new()
	pad.mesh = CylinderMesh.new()
	pad.mesh.top_radius = 8.0
	pad.mesh.bottom_radius = 7.9
	pad.mesh.height = 0.12
	pad.position.y = -0.07
	var cloth := StandardMaterial3D.new()
	cloth.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cloth.albedo_color = Color("2a2430")
	pad.material_override = cloth
	tower.add_child(pad)
	# An invisible rim, so no die can jump out of the tray
	var rim := StaticBody3D.new()
	tower.add_child(rim)
	for k in 36:
		var a := k * TAU / 36.0
		var wall := CollisionShape3D.new()
		wall.shape = BoxShape3D.new()
		wall.shape.size = Vector3(0.6, 4.5, 1.7)
		wall.position = Vector3(cos(a) * 8.2, 2.6, sin(a) * 8.2)
		wall.rotation.y = -a
		rim.add_child(wall)
	# A grippy floor, so dice stop where they land (the slick surface is only meant for inside the tower)
	var felt := StaticBody3D.new()
	felt.physics_material_override = _surface(0.3, 0.0)
	var plate := CollisionShape3D.new()
	plate.shape = CylinderShape3D.new()
	plate.shape.radius = 4.2
	plate.shape.height = 0.3
	plate.position = Vector3(0, 0.67, 4.0)
	felt.add_child(plate)
	tower.add_child(felt)
	touch()


# ---------- trays and the open table ----------

func _make_tray() -> void:
	tower = Node3D.new()
	_vp.add_child(tower)
	_poly = PackedVector2Array()
	var ground := StaticBody3D.new()
	ground.physics_material_override = _surface(0.3, 0.3)
	var gs := CollisionShape3D.new()
	gs.shape = BoxShape3D.new()
	gs.shape.size = Vector3(400, 4, 400)
	gs.position.y = -2.0 if which >= OPEN else -1.45
	ground.add_child(gs)
	tower.add_child(ground)
	var floor_mesh := MeshInstance3D.new()
	tower.add_child(floor_mesh)
	if which >= OPEN:
		# Nothing to see but the dice and their shadows
		floor_mesh.mesh = PlaneMesh.new()
		floor_mesh.mesh.size = Vector2(300, 300)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color.BLACK
		m.shadow_to_opacity = true
		floor_mesh.material_override = m
		floor_mesh.layers = 2
		touch()
		return
	match which:
		3: _poly = PackedVector2Array([Vector2(-8.8, -6.0), Vector2(8.8, -6.0), Vector2(8.8, 6.0), Vector2(-8.8, 6.0)])
		4: for k in 6: _poly.append(Vector2.from_angle(k * TAU / 6.0) * 9.0)
		_: for k in 36: _poly.append(Vector2.from_angle(k * TAU / 36.0) * 8.5)
	var body: Node = _stacked(TRAYS[which - 3][1])   # this copy only has the light trays
	if body == null:
		body = (load("res://assets/dice_trays/%s.glb" % TRAYS[which - 3][1]) as PackedScene).instantiate()
	tower.add_child(body)
	_sharpen(body)
	for b in body.find_children("*", "StaticBody3D", true, false):
		b.queue_free()   # simple straight walls roll better than the sculpted rim
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for k in _poly.size():
		for p: Vector2 in [Vector2.ZERO, _poly[k], _poly[(k + 1) % _poly.size()]]:
			st.add_vertex(Vector3(p.x, 0.54, p.y) * Vector3(1.02, 1, 1.02))
	floor_mesh.mesh = st.commit()
	felt_mat = ShaderMaterial.new()
	felt_mat.shader = load("res://assets/dice_trays/felt.gdshader")
	floor_mesh.material_override = felt_mat
	set_felt(felt)
	_make_walls()
	touch()


## The same tray from flat picture slices stacked up (sprite stacking; baked by notes/dev/bake_stacks.gd): about a
## hundredth of the 3D file. Null when the slices aren't there.
static func _stacked(id: String) -> Node3D:
	var about: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/stacks/stacks.json")) if FileAccess.file_exists("res://assets/stacks/stacks.json") else null
	if not (about is Dictionary and about.has(id)) or not ResourceLoader.exists("res://assets/stacks/%s.webp" % id):
		return null
	var a: Dictionary = about[id]
	var tex: Texture2D = load("res://assets/stacks/%s.webp" % id)
	var root := Node3D.new()
	var cols := int(a["cols"])
	var rows := ceili(float(a["n"]) / cols)
	for i in int(a["n"]):
		var mi := MeshInstance3D.new()
		var q := PlaneMesh.new()
		q.size = Vector2(a["w"], a["w"])
		mi.mesh = q
		mi.position = Vector3(a["x"], float(a["y"]) + (i + 1) * float(a["h"]), a["z"])
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_texture = tex
		m.uv1_scale = Vector3(1.0 / cols, 1.0 / rows, 1)
		m.uv1_offset = Vector3(float(i % cols) / cols, float(int(i / cols)) / rows, 0)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.texture_repeat = false
		mi.material_override = m
		root.add_child(mi)
	return root


func set_felt(c: Color) -> void:
	felt = c
	if felt_mat:
		felt_mat.set_shader_parameter("felt", c)
	touch()


## Invisible walls along _poly, so no die leaves.
func _make_walls() -> void:
	if is_instance_valid(_walls_body):
		_walls_body.free()
	_walls_body = StaticBody3D.new()
	_walls_body.physics_material_override = _surface(0.2, 0.55)
	for k in _poly.size():
		var a := _poly[k]
		var b := _poly[(k + 1) % _poly.size()]
		var mid := (a + b) * 0.5
		var out := (b - a).orthogonal().normalized()
		if out.dot(mid - _center()) < 0.0:
			out = -out
		var cs := CollisionShape3D.new()
		cs.shape = BoxShape3D.new()
		cs.shape.size = Vector3(a.distance_to(b) + 2.0, 40, 2)
		cs.position = Vector3(mid.x + out.x, 15, mid.y + out.y)
		cs.rotation.y = -(b - a).angle()
		_walls_body.add_child(cs)
	tower.add_child(_walls_body)


func _center() -> Vector2:
	var c := Vector2.ZERO
	for p in _poly:
		c += p / _poly.size()
	return c


## Where a screen point touches the table.
func _ground_at(p: Vector2) -> Vector2:
	var o := cam.project_ray_origin(p)
	var d := cam.project_ray_normal(p)
	var t := (0.8 - o.y) / minf(d.y, -0.05)
	return Vector2(o.x + d.x * t, o.z + d.z * t)


## Throw a handful: all the dice leave together, from one side or the way you dragged.
func _throw() -> void:
	if which >= OPEN:   # the window's edges are the walls
		_poly = PackedVector2Array([_ground_at(Vector2(0, pad.x)), _ground_at(Vector2(size.x, pad.x)), _ground_at(Vector2(size.x, size.y - pad.y)), _ground_at(Vector2(0, size.y - pad.y))])
		var m := _center()
		for k in 4:
			_poly[k] = m + (_poly[k] - m) * 0.97
		_make_walls()
	var mid := _center()
	var dir: Vector2 = _aim.get("dir", Vector2.from_angle(randf() * TAU))
	var speed: float = _aim.get("speed", randf_range(15.0, 21.0))
	var from: Vector2 = _aim.get("from", mid - dir * 30.0)
	_aim = {}
	for k in 60:   # start well inside the walls
		if Geometry2D.is_point_in_polygon(mid + (from - mid) * 1.9, _poly):
			break
		from = mid + (from - mid) * 0.93
	var side := dir.orthogonal()
	for i in _queue.size():
		var d := _make_die(_queue[i])
		var at := from + side * ((i % 3) - 1.0) * 1.9
		d.global_position = Vector3(at.x, 3.2 + floori(i / 3.0) * 1.9, at.y)
		d.rotation = Vector3(randf(), randf(), randf()) * TAU
		var v := dir.rotated(randf_range(-0.16, 0.16)) * speed * randf_range(0.85, 1.15)
		# A toss, not a shove: up a little, spinning the way it rolls, so it tumbles and hops before it settles
		d.linear_velocity = Vector3(v.x, randf_range(TOSS * 0.7, TOSS * 1.2), v.y)
		d.angular_velocity = Vector3(v.y, 0, -v.x) * randf_range(0.9, 1.5) + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * SPIN
		d.physics_material_override = _surface(DIE_GRIP, DIE_BOUNCE)
		d.gravity_scale = TRAY_GRAVITY
	_queue.clear()


func _tray_physics(dt: float) -> bool:
	var calm := true
	for d in dice:
		if d.global_position.y < -3.0:   # left the table: drop it back in the middle
			var c := _center()
			d.global_position = Vector3(c.x, 6, c.y)
			d.linear_velocity = Vector3.ZERO
			calm = false
		var t: float = float(d.get_meta("low")) + dt
		d.set_meta("low", t)
		d.linear_damp = 0.05 if t < LIVELY else (1.6 if t < 3.6 else 6.0)
		d.angular_damp = 0.15 if t < LIVELY else (2.2 if t < 3.6 else 8.0)
		var still := 0.3 if t < 3.6 else 1.2   # a die leaning on another one trembles a little: that counts as stopped
		if d.linear_velocity.length() > still or d.angular_velocity.length() > still:
			calm = false
	return calm


func _surface(friction: float, bounce: float) -> PhysicsMaterial:
	var m := PhysicsMaterial.new()
	m.friction = friction
	m.bounce = bounce
	return m


func _painted(coins: bool) -> Material:
	if coins:
		var gold := StandardMaterial3D.new()
		gold.vertex_color_use_as_albedo = true
		gold.metallic = 0.55
		gold.roughness = 0.3
		return gold
	var sway := ShaderMaterial.new()
	sway.shader = load("res://assets/dice_towers/willow_sway.gdshader")
	return sway


# ---------- rolling ----------

func clear_dice() -> void:
	for d in dice:
		d.queue_free()
	dice.clear()
	_queue.clear()
	_busy(false)


## Roll these dice: [{"sides": 20, "color": Color, "ink": Color}, ...] (100 = a percentile die).
func roll(dice_set: Array) -> void:
	if tower == null or dice_set.is_empty():
		return
	clear_dice()
	_queue = dice_set.duplicate()
	_gap = 0.0
	_after = 0.0
	_rest = 0.0
	_busy(true)
	if which >= 3:
		_throw()


func _busy(on: bool) -> void:
	if rolling == on:
		return
	rolling = on
	Engine.physics_ticks_per_second = TICKS if on else 60
	Engine.max_physics_steps_per_frame = 24 if on else 8
	for d in dice:
		if is_instance_valid(d):
			d.freeze = not on
	touch()


func _make_die(spec: Dictionary) -> RigidBody3D:
	var n := int(spec.get("sides", 6))
	var d := DiceKit.make(n, {4: 0.88, 6: 0.90}.get(n, 0.80), spec.get("color", Color("7a4fd0")), spec.get("ink", Color("ffe9a8")))
	DiceLook.apply(d, str(spec.get("pig", "")))   # the pigment's fancy look (dicelook.gd), if it has one
	d.gravity_scale = 25.0   # the models are in centimetres
	d.set_meta("stop_z", randf_range(1.0, 3.5))
	d.set_meta("aim", randf_range(-0.7, 0.7))
	_vp.add_child(d)
	dice.append(d)
	d.set_meta("low", 0.0)
	return d


func _launch(d: RigidBody3D) -> void:
	d.global_position = tower.global_transform * (TOWERS[which][2] as Vector3)
	d.rotation = Vector3(randf(), randf(), randf()) * TAU
	d.linear_velocity = tower.global_basis * (TOWERS[which][3] as Vector3)
	d.angular_velocity = Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9))
	d.set_meta("low", 0.0)
	d.set_meta("push", 0.0)
	d.set_meta("still", 0.0)


func _physics_process(dt: float) -> void:
	if not rolling:
		return
	_gap -= dt
	if not _queue.is_empty() and _gap <= 0.0:
		_launch(_make_die(_queue.pop_front()))
		_gap = DROP_GAP
	var calm := _queue.is_empty()
	if which >= 3:
		calm = _tray_physics(dt)
	for d in (dice if which < 3 else []):
		var at := tower.to_local(d.global_position)
		if at.y < -1.0:
			_launch(d)   # fell off the table: try again
			calm = false
			continue
		var low: float = d.get_meta("low")
		var in_tray := at.y < 2.4
		if which > 0 and at.y < 3.2 and at.z < float(d.get_meta("stop_z")) and low < 0.1 and float(d.get_meta("push")) < 2.0:
			d.set_meta("push", float(d.get_meta("push")) + dt)
			in_tray = false   # still in the doorway: a gentle push carries the die out to its own spot
			d.apply_central_force(tower.global_basis * Vector3(float(d.get_meta("aim")) if at.z > 0.8 else -at.x * 0.5, 0, 1) * 130.0 * d.mass)
		low += dt if in_tray else 0.0
		d.set_meta("low", low)
		d.linear_damp = 3.0 if low > 0.7 else 0.6   # roll out first, then settle
		d.angular_damp = 4.0 if low > 0.7 else 1.0
		var moving := d.linear_velocity.length() > 0.3 or d.angular_velocity.length() > 0.3
		if moving or not in_tray:
			calm = false
		if d.linear_velocity.length() < 0.6 and at.y > 3.5:
			d.set_meta("still", float(d.get_meta("still")) + dt)
			if float(d.get_meta("still")) > STUCK_AFTER:
				d.set_meta("still", 0.0)
				d.linear_velocity = Vector3(randf_range(-8, 8), 5, randf_range(-8, 8))
		else:
			d.set_meta("still", 0.0)
	_rest = _rest + dt if calm else 0.0
	_after = _after + dt if _queue.is_empty() else 0.0
	if _rest > 0.3 or _after > GIVE_UP:
		var out: Array = []
		for d in dice:
			out.append([int(d.get_meta("sides")), DiceKit.value(d)])
		_busy(false)
		settled.emit(out)


func _process(dt: float) -> void:
	if _again > 0 and is_visible_in_tree():
		_again -= 1
		touch()
	# Eye dice: the eye floats while rolling and turns to look at you once the die has stopped (about 2.5 s)
	var eyes := false
	for d in dice:
		if is_instance_valid(d) and d.has_meta("eye"):
			DiceLook.eye_step(d, not rolling, cam.global_position, dt)
			eyes = true
	if eyes and not rolling:
		_eye_t += dt
	else:
		_eye_t = 0.0
	# The willow's strands sway while the mouse is over it; otherwise the picture sleeps
	var live := is_visible_in_tree() and (rolling or (_hover and which == 2) or (eyes and _eye_t < 3.0))
	if live:
		_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	elif _vp.render_target_update_mode == SubViewport.UPDATE_ALWAYS:
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


# ---------- mouse ----------

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if e.shift_pressed and which < OPEN:
				if e.pressed:
					yaw += deg_to_rad(15.0) * (1.0 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0)
					touch()
					view_changed.emit()
				accept_event()
				return
			if page_wheel and not e.ctrl_pressed:
				return   # let the page scroll
			if e.pressed:
				_auto = false
				zoom = clampf(zoom + (-2.0 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 2.0), 14.0, 80.0)
				touch()
				view_changed.emit()
			accept_event()
		elif e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			if e.pressed and e.button_index == MOUSE_BUTTON_LEFT and _handle_at(e.position) != "":
				_grab = _handle_at(e.position)
				accept_event()
				return
			if not e.pressed and _grab != "":
				_grab = ""
				view_changed.emit()
				queue_redraw()
				accept_event()
				return
			if not e.pressed and _dragged and not _aiming and which < OPEN:
				view_changed.emit()
			if e.pressed:
				_press = e.position
				_mouse = e.position
				_dragged = false
				_aiming = e.button_index == MOUSE_BUTTON_LEFT and which >= 3
			elif e.button_index == MOUSE_BUTTON_LEFT and (_aiming or not _dragged):
				if _aiming and _dragged:
					var a := _ground_at(_press)
					var b := _ground_at(e.position)
					if a.distance_to(b) > 0.3:
						_aim = {"from": a, "dir": (b - a).normalized(), "speed": clampf(e.position.distance_to(_press) * 0.06, 5.0, 24.0)}
				_aiming = false
				clicked.emit()
				_aim = {}
			queue_redraw()
			accept_event()
	elif e is InputEventMouseMotion and e.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
		if _grab != "":
			if _grab == "turn":
				_turn(e.relative)
			else:
				_shift(e.relative)
			touch()
			queue_redraw()
			accept_event()
			return
		_mouse = e.position
		if _dragged or e.position.distance_to(_press) > 5.0:
			_dragged = true
			if _aiming:
				queue_redraw()
				accept_event()
				return
			if which >= OPEN:
				accept_event()
				return
			if e.button_mask & (MOUSE_BUTTON_MASK_MIDDLE if which >= 3 else MOUSE_BUTTON_MASK_RIGHT):
				_shift(e.relative)
			else:
				_turn(e.relative)
			touch()
		accept_event()
