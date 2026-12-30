extends Control
## A small 3D stage (2026-12-28). How fine the picture is, is the setting "render3d", the same for town, battles and camp:
##   clear     every pixel of the screen (the default)
##   balanced  about 60 percent of the height and width, stretched smoothly; small rooms stay whole
##   retro     about 210 rows, blown up by a whole number, so it looks like pixel art and stands still with the camera
## Clear and Balanced change without steps while a window grows, so the detail never jumps. Text belongs on top, at full
## resolution: `spot(p)` says where a point of the scene is on this control.
##
## Put things in `world`. The camera is `cam`: home(), orbit(rad), zoom(k). The stage stops by itself while it is hidden or the
## window is minimized; sleep(true) stops it by hand (the last picture stays).

const Cfg := preload("res://cfg.gd")
const LOOKS := ["clear", "balanced", "retro"]   # from fine to coarse
const RETRO_ROWS := 210
const FEW_ROWS := 360.0         # Balanced never draws fewer rows than this, unless the room itself is smaller
const SHARE := 0.62             # Balanced: the part of the height and width that is really drawn

var world: Node3D
var cam: Rig
var view: SubViewport
var sun: DirectionalLight3D
var rim: DirectionalLight3D
var env: Environment
var post: ShaderMaterial
var look := "":                 # "" = as the setting says; one of LOOKS, or "rows"
	set(v):
		look = v
		if is_inside_tree():
			set_box(_box)
var rows := RETRO_ROWS:         # set it for a picture of about this many rows, whatever the setting says
	set(v):
		rows = v
		look = "rows"
var fps := 30.0                 # pictures a second at most; the scene moves on every frame
var paint_self := true          # false: the owner draws `picture()` itself
var steer := false              # drag to turn the camera, wheel to zoom, double click for home
var k := 1                      # screen pixels to one picture pixel
var awake := true
var pictures := 0               # how many were drawn, for the tests

var _asleep := false
var _since := 1.0
var _box := Vector2.ZERO


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	clip_contents = true
	view = SubViewport.new()
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	view.msaa_3d = Viewport.MSAA_DISABLED
	view.positional_shadow_atlas_size = 0
	view.gui_disable_input = true
	view.size = Vector2i(320, 210)
	RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(), true)   # for pace.gd
	add_child(view)
	world = Node3D.new()
	view.add_child(world)
	cam = Rig.new()
	view.add_child(cam)

	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("8fb4d8")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("a9b4e0")
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	view.add_child(we)
	sun = DirectionalLight3D.new()
	sun.light_color = Color("fff0d8")
	sun.light_energy = 0.85
	sun.rotation = Vector3(-0.95, -0.7, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 34.0
	sun.shadow_blur = 0.6
	sun.shadow_normal_bias = 5.0   # less than this, and every pixel of a round face throws its shadow on its neighbour
	sun.shadow_bias = 0.15
	view.add_child(sun)
	# A cool light from behind draws an edge along heads and shoulders, so brown stands off from sand. It casts no shadow
	rim = DirectionalLight3D.new()
	rim.light_color = Color("9fc4ff")
	rim.light_energy = 0.4
	rim.light_specular = 0.0
	rim.rotation = Vector3(-0.6, PI - 0.35, 0)
	view.add_child(rim)

	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		_day = DirectionalLight3D.new()
		view.remove_child(sun)   # freed by hand below
		view.add_child(_day)

	var lens := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	lens.mesh = q
	lens.extra_cull_margin = 16384.0
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	post = ShaderMaterial.new()
	post.shader = preload("res://realm/post.gdshader")
	post.render_priority = -100   # soft shadows, sparks and beams go on after it
	lens.material_override = post
	cam.lens.add_child(lens)


func _ready() -> void:
	resized.connect(func(): set_box(size))
	set_box(size)


## Picture size for a box of this many screen pixels. An owner that draws the picture itself calls this.
func set_box(box: Vector2) -> void:
	if box.x < 2.0 or box.y < 2.0:
		return
	_box = box
	var how := now()
	var coarse := how in ["retro", "rows"]
	k = maxi(1, roundi(box.y / float(rows if how == "rows" else RETRO_ROWS))) if coarse else 1
	var part := share(box.y) if how == "balanced" else 1.0
	if not is_equal_approx(view.scaling_3d_scale, part):
		view.scaling_3d_scale = part
		_since = 99.0
	var smooth := Viewport.SCREEN_SPACE_AA_DISABLED if coarse else Viewport.SCREEN_SPACE_AA_FXAA
	if view.screen_space_aa != smooth and _day == null:   # OpenGL has none, and says so every time
		view.screen_space_aa = smooth
	_soft(how == "clear")
	post.set_shader_parameter("fine", 0.0 if coarse else 1.0)
	post.set_shader_parameter("line", 1.0 if coarse else line_for(box.y * part))
	var want := Vector2i(ceili(box.x / k), ceili(box.y / k))
	if view.size != want:
		view.size = want
		_since = 99.0
	queue_redraw()


## The setting changed: the same scene, drawn the new way.
func refit() -> void:
	set_box(_box)


## Milliseconds of the graphics card's time for one frame of the window: a picture's own time, times how often it is drawn.
func gpu_ms() -> float:
	if not awake:
		return 0.0
	var ms := RenderingServer.viewport_get_measured_render_time_gpu(view.get_viewport_rid())
	return ms * minf(1.0, rate() / maxf(1.0, Engine.get_frames_per_second()))


## The OpenGL engine draws a light with shadows in a second pass and adds it to the first as screen values instead of as light, so the ground
## came out nearly white (2026-12-30). There `sun` only says how the light should be; `_day` shines, as much weaker as it takes for the sum to
## look like the other engine. Exact for flat ground, close for the rest. Vulkan never gets here.
var _day: DirectionalLight3D
var _day_for := []


func _daylight() -> void:
	var want := [sun.light_energy, sun.light_color, sun.rotation, sun.visible, sun.shadow_enabled, env.ambient_light_color, env.ambient_light_energy, rim.light_energy, rim.light_color, rim.rotation, rim.visible]
	if want == _day_for:
		return
	_day_for = want
	for p in ["shadow_enabled", "directional_shadow_mode", "directional_shadow_max_distance", "shadow_blur", "shadow_normal_bias", "shadow_bias", "light_specular", "rotation"]:
		_day.set(p, sun.get(p))
	_day.visible = sun.visible
	_day.light_color = second_pass(sun, rim, env)
	_day.light_energy = 1.0


## The colour a light with shadows needs under OpenGL, at energy 1. The crafting pictures use it too.
static func second_pass(main: Light3D, back: Light3D, air: Environment) -> Color:
	var amb := air.ambient_light_color.srgb_to_linear() * air.ambient_light_energy + back.light_color.srgb_to_linear() * (back.light_energy * maxf(0.0, back.basis.z.y) if back.visible else 0.0)
	var up := maxf(0.05, main.basis.z.y)
	var day := main.light_color.srgb_to_linear() * main.light_energy * up
	return (Color(_added(amb.r, day.r), _added(amb.g, day.g), _added(amb.b, day.b)) / up).linear_to_srgb()


## How much light the second pass must bring (`more` is what it would be in one pass, on top of `base`), for a surface of middling brightness.
static func _added(base: float, more: float) -> float:
	const MID := 0.22
	var gap := Color(MID * (base + more), 0, 0).linear_to_srgb().r - Color(MID * base, 0, 0).linear_to_srgb().r
	return Color(maxf(0.0, gap), 0, 0).srgb_to_linear().r / MID


static var _is_soft := false


## Clear: smooth shadow edges. The usual few samples leave a net of dots on faces that Retro's large pixels hide. One switch for the
## whole program (the dice table's shadows get it too), so it's only touched when it changes.
static func _soft(on: bool) -> void:
	if on != _is_soft:
		_is_soft = on
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH if on else RenderingServer.SHADOW_QUALITY_SOFT_LOW)


## The look in use. Anything unknown in the settings is the default.
func now() -> String:
	var v := look if look != "" else str(Cfg.data.get("render3d", LOOKS[0]))
	return v if v in LOOKS or v == "rows" else str(LOOKS[0])


## The part of the pixels that would be left to draw in another look: 1 = nothing won, which is so in small rooms.
func left_in(other: String) -> float:
	var kk := maxf(1.0, roundf(_box.y / RETRO_ROWS))
	var then := 1.0 / (kk * kk) if other == "retro" else (pow(share(_box.y), 2.0) if other == "balanced" else 1.0)
	return then / (pow(view.scaling_3d_scale, 2.0) / (k * k))


## Balanced: how much of the height and width is drawn for a box this high. Grows evenly, without a step.
static func share(high: float) -> float:
	return clampf(maxf(SHARE, FEW_ROWS / maxf(1.0, high)), SHARE, 1.0)


## How wide the dark outline is, in pixels of the picture: one in a small room, three on a 1080 screen.
static func line_for(high: float) -> float:
	return clampf(high / 360.0, 1.0, 6.0)


func picture() -> Texture2D:
	return view.get_texture()


## Where a point of the scene is, in this control's pixels.
func spot(p: Vector3) -> Vector2:
	if not cam.lens.is_inside_tree() or cam.lens.is_position_behind(p):
		return Vector2(-9999, -9999)
	return cam.lens.unproject_position(p) * k


## How many screen pixels a metre is at that point.
func metre(p: Vector3) -> float:
	return spot(p).distance_to(spot(p + cam.lens.global_transform.basis.y)) if cam.lens.is_inside_tree() else 40.0


func sleep(on: bool) -> void:
	_asleep = on
	_wake_check()


func _wake_check() -> void:
	var on := not _asleep and is_visible_in_tree() and get_window() != null and not minimized(get_window())
	if on == awake:
		return
	awake = on
	view.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	if not on:
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_since = 99.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_inside_tree():
		_wake_check()
	elif what == NOTIFICATION_PREDELETE and _day and is_instance_valid(sun) and sun.get_parent() == null:
		sun.free()


## Without a screen (tests) Godot calls every window minimized.
static func minimized(w: Window) -> bool:
	return w.mode == Window.MODE_MINIMIZED and DisplayServer.get_name() != "headless"


## Pictures a second now: while you do something else, no more than the resting limit in the settings (Eco: 15).
func rate() -> float:
	return fps if Time.get_ticks_msec() - _touched < 1500 else minf(fps, resting())


static func resting() -> float:
	var v: Variant = Cfg.data.get("idle_fps", 30)
	return clampf(float(v), 5.0, 144.0) if v is float or v is int else 30.0


static var _touched := -9999    # when you last moved the mouse or pressed something in the window
var due := true                 # this frame gets a picture; whoever moves only for the picture can wait for it


## Will the frame that is this long get a picture? For an owner who runs before the stage does.
func due_in(delta: float) -> bool:
	return _since + delta >= 1.0 / rate() - 0.004


func _input(ev: InputEvent) -> void:
	if ev is InputEventMouse or ev is InputEventKey:
		_touched = Time.get_ticks_msec()


func _process(delta: float) -> void:
	_wake_check()
	if not awake:
		return
	if _day:
		_daylight()
	due = due_in(delta)
	_since += delta
	if due:
		_since = 0.0
		pictures += 1
		view.render_target_update_mode = SubViewport.UPDATE_ONCE


func _draw() -> void:
	if paint_self:
		draw_texture_rect(picture(), Rect2(Vector2.ZERO, Vector2(view.size * k)), false)


func _gui_input(ev: InputEvent) -> void:
	if not steer:
		return
	if ev is InputEventMouseMotion and ev.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_LEFT):
		cam.orbit(-ev.relative.x * 0.008)
		cam.tilt(ev.relative.y * 0.005)
		accept_event()
	elif ev is InputEventMouseButton and ev.pressed:
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			cam.zoom(1.12)
		elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cam.zoom(1.0 / 1.12)
		elif ev.double_click:
			cam.home()
		else:
			return
		accept_event()


## The camera: it looks at a point from a distance, raised and turned a little. Every change glides, then stops dead.
class Rig extends Node3D:
	var lens := Camera3D.new()
	var aim := Vector3(0, 0.8, 0)      # what it looks at; move it to follow someone
	var yaw := 0.0
	var pitch := 0.5
	var dist := 15.0
	var home_aim := Vector3(0, 0.8, 0)
	var home_yaw := 0.0
	var home_pitch := 0.5
	var home_dist := 15.0
	var closest := 0.45                # how close and how far zoom may go, against home
	var farthest := 1.6
	var shake := Vector2.ZERO
	var _now := [Vector3(0, 0.8, 0), 0.0, 0.5, 15.0]

	func _init() -> void:
		lens.fov = 30.0
		lens.near = 0.3
		lens.far = 120.0
		add_child(lens)
		_place()

	## Sets where home is and goes there at once.
	func set_home(at: Vector3, turn: float, raise: float, away: float) -> void:
		home_aim = at
		home_yaw = turn
		home_pitch = raise
		home_dist = away
		home(true)

	func home(at_once := false) -> void:
		aim = home_aim
		yaw = home_yaw + roundf((yaw - home_yaw) / TAU) * TAU   # the short way back after a full turn
		pitch = home_pitch
		dist = home_dist
		if at_once:
			_now = [aim, yaw, pitch, dist]
			_place()

	func orbit(rad: float) -> void:
		yaw += rad

	func tilt(rad: float) -> void:
		pitch = clampf(pitch + rad, 0.12, 1.35)

	## k > 1 comes closer.
	func zoom(by: float) -> void:
		dist = clampf(dist / maxf(0.05, by), home_dist * closest, home_dist * farthest)

	func moving() -> bool:
		return shake != Vector2.ZERO or _now != [aim, yaw, pitch, dist]

	func _process(delta: float) -> void:
		var want := [aim, yaw, pitch, dist]
		if _now != want:
			var u := 1.0 - exp(-9.0 * delta)
			_now[0] = aim if (_now[0] as Vector3).distance_to(aim) < 0.004 else (_now[0] as Vector3).lerp(aim, u)
			for i in [1, 2, 3]:
				_now[i] = want[i] if absf(float(want[i]) - float(_now[i])) < 0.0015 else lerpf(_now[i], want[i], u)
			_place()
		if lens.h_offset != shake.x or lens.v_offset != shake.y:
			lens.h_offset = shake.x
			lens.v_offset = shake.y

	func _place() -> void:
		var d := Vector3(sin(_now[1]) * cos(_now[2]), sin(_now[2]), cos(_now[1]) * cos(_now[2]))
		lens.transform = Transform3D(Basis(), (_now[0] as Vector3) + d * float(_now[3])).looking_at(_now[0], Vector3.UP)
