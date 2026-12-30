extends Control
## The workshop the crafting pop-out plays in (2026-12-05, reworked 2026-12-28): the bench, the light, the materials, the props,
## the worker behind the bench and the helpers every scene uses. craftforge.gd and craftkitchen.gd hold the scenes themselves,
## craftfx.gd the card around them. Props: assets/craft/craft_props.glb and craft_tools.glb (sources beside them in blender/).
##
## Every scene sets everything for the moment t, so skipping, replaying and jumping always land in the same place.
## The order inside a scene: place the props, then put the hands on them (_grab), last _finish().

const Look := preload("res://skin.gd")
const Cfg := preload("res://cfg.gd")
## Loaded when the first crafting picture opens, then kept. As a preload they came with the program's start, and with them the graphics
## card's programs for every surface: 200 MB for something most sessions never open (measured 2026-12-29).
static var _kits: Dictionary[String, PackedScene] = {}


static func _kit(what: String) -> PackedScene:
	if not _kits.has(what):
		var path := "res://assets/craft/%s.glb" % what
		if not ResourceLoader.exists(path):
			return null
		var scene := load(path) as PackedScene
		if scene == null or not scene.can_instantiate():
			return null
		_kits[what] = scene
	return _kits[what]


## Check before creating the viewport and its lights. The craft itself is already saved.
static func kits_ready() -> bool:
	return _kit("craft_props") != null and _kit("craft_tools") != null


const Worker := preload("res://craftworker.gd")
const RESIN := Color("EADFC0")
const WORKER_Z := -6.8
## Glass that bends what's behind it.
const GLASS := """
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_opaque;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(0.88, 0.95, 1.0);
void fragment() {
	float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
	vec2 off = NORMAL.xy * 0.05 * (0.35 + fr);
	vec3 behind = textureLod(screen_tex, SCREEN_UV - off, 0.0).rgb;
	ALBEDO = vec3(0.0);
	ROUGHNESS = 0.03;
	SPECULAR = 1.0;
	EMISSION = behind * tint * (0.95 - fr * 0.45) + vec3(0.85, 0.93, 1.0) * fr * 0.5;
	ALPHA = 1.0;
}
"""
const FILL := """
shader_type spatial;
render_mode cull_disabled;
uniform vec4 col : source_color = vec4(1.0);
uniform float fill_y = 1000.0;     // world height: nothing above it is drawn
uniform float glow = 0.0;
uniform float rough = 0.12;
uniform bool solid_back = true;   // false: a separate disc draws the liquid's top
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	if (wpos.y > fill_y) discard;
	float edge = smoothstep(0.35, 0.0, fill_y - wpos.y);
	vec3 c = col.rgb;
	if (!FRONT_FACING && !solid_back) discard;
	if (!FRONT_FACING) {            // the inside of the shell reads as the liquid's flat top: one even colour
		NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
		edge = 0.0;
		c = c * 1.12 + 0.03;
	}
	ALBEDO = mix(c, c * 1.3 + 0.06, edge);
	ROUGHNESS = rough;
	SPECULAR = 0.7;
	EMISSION = c * glow;
}
"""
const FLASK_IN := [[0.3, 0.0], [0.35, 1.65], [0.85, 2.65], [1.95, 3.25], [3.2, 3.3], [4.5, 2.85], [5.45, 1.65], [6.1, 0.75], [8.3, 0.75]]


## The flask's inner radius at height y (from the FlaskLiquid profile in craft_props.py).
static func _flask_r(y: float) -> float:
	for i in FLASK_IN.size() - 1:
		var a: Array = FLASK_IN[i]
		var b: Array = FLASK_IN[i + 1]
		if y <= float(b[0]):
			return lerpf(float(a[1]), float(b[1]), clampf((y - float(a[0])) / (float(b[0]) - float(a[0])), 0.0, 1.0))
	return 0.75

var guild: Control
var kind := "die"
var info := {}
var t := 0.0
var calm := false            # Calm mode: no flash, no shaking, no camera drift
var worker: Node3D
var guest: Node3D            # who the food is for; only in the kitchen
var P := {}                  # prop name -> node (craft_props.glb, one of each)
var _was := 0.0              # t one frame ago
var _jumped := true          # t was set by hand: nothing goes off on the way
var _vp := SubViewport.new()
var _cam := Camera3D.new()
var _props: Node3D
var _tools: Node3D           # one of each tool, never shown: _tool() copies them
var _hands := {}             # side -> {at, up, front, open}, built up by _grab
var _stream := MeshInstance3D.new()
var _stream_mat := StandardMaterial3D.new()
var _drops := CPUParticles3D.new()
var _glint := CPUParticles3D.new()
var _bubbles := CPUParticles3D.new()
var _steam: CPUParticles3D
var _flash := OmniLight3D.new()
var _glow := OmniLight3D.new()
var _col := RESIN
var _fill_shader := Shader.new()
var _shots := {"at": Vector3.ZERO, "w": 30.0, "h": 22.0}


# ---------- timing ----------

static func _k(a: float, b: float, x: float) -> float:   # 0 → 1 between a and b, eased
	var v := clampf((x - a) / (b - a), 0.0, 1.0)
	return v * v * (3.0 - 2.0 * v)


static func _lin(a: float, b: float, x: float) -> float:
	return clampf((x - a) / (b - a), 0.0, 1.0)


static func _back(a: float, b: float, x: float) -> float:   # eased with a small overshoot, for pops and landings
	var v := _lin(a, b, x)
	var c := 1.7
	return 1.0 + (c + 1.0) * pow(v - 1.0, 3.0) + c * pow(v - 1.0, 2.0)


static func _bounce(a: float, b: float, x: float) -> float:   # a fall that bounces twice
	var v := _lin(a, b, x)
	if v < 0.6:
		return pow(v / 0.6, 2.0)
	if v < 0.85:
		return 1.0 - 0.12 * sin((v - 0.6) / 0.25 * PI)
	return 1.0 - 0.03 * sin((v - 0.85) / 0.15 * PI)


## 0 → 1 between a and b, and back to 0 between c and d.
static func _io(a: float, b: float, c: float, d: float, x: float) -> float:
	return _k(a, b, x) * (1.0 - _k(c, d, x))


## Keyframes [[time, value], ...], eased from one to the next.
static func _keys(x: float, list: Array) -> Variant:
	for i in range(1, list.size()):
		if x < float(list[i][0]):
			return lerp(list[i - 1][1], list[i][1], _k(float(list[i - 1][0]), float(list[i][0]), x))
	return list[-1][1]


## True in the one frame that passes `at`; never after a jump.
func _hit(at: float) -> bool:
	return not _jumped and _was < at and t >= at


# ---------- materials ----------

func _mat(c: Color, rough := 0.6, metal := 0.0, alpha := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c, alpha)
	m.roughness = rough
	m.metallic = metal
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.rim_enabled = true
		m.rim = 0.6
		m.rim_tint = 0.2
	return m


## A grain or speckle texture laid on with triplanar mapping, so the plain Blender shapes read as wood and stone.
func _grain(m: StandardMaterial3D, dark: Color, light: Color, stretch: Vector3, freq: float) -> StandardMaterial3D:
	var nt := NoiseTexture2D.new()
	nt.width = 512
	nt.height = 512
	nt.seamless = true
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = 4
	nt.noise = n
	var g := Gradient.new()
	g.set_color(0, dark)
	g.set_color(1, light)
	nt.color_ramp = g
	m.albedo_texture = nt
	m.albedo_color = Color.WHITE
	m.uv1_triplanar = true
	m.uv1_scale = stretch
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


func _fill_mat(c: Color, glow := 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _fill_shader
	m.set_shader_parameter("col", c)
	m.set_shader_parameter("glow", glow)
	m.set_shader_parameter("fill_y", -100.0)
	return m


func _paint(name: String, m: Material) -> void:
	var n: Node = P.get(name)
	if n is MeshInstance3D:
		(n as MeshInstance3D).material_override = m
		if m is StandardMaterial3D and (m as StandardMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# ---------- props ----------

## A copy of one of the tools, on stage.
func _tool(name: String, s := 1.0) -> MeshInstance3D:
	var n: MeshInstance3D = _tools.get_node(name).duplicate()
	n.visible = true
	n.scale = Vector3.ONE * s
	_vp.add_child(n)
	return n


## A copy of one of the older props, with its material.
func _copy(name: String, s := 1.0) -> MeshInstance3D:
	var n: MeshInstance3D = P[name].duplicate()
	n.visible = true
	n.scale = Vector3.ONE * s
	_vp.add_child(n)
	return n


## One named colour of a tool, made changeable. Returns the material.
static func _own(n: MeshInstance3D, mat_name: String) -> StandardMaterial3D:
	for i in n.mesh.get_surface_count():
		var m: Material = n.mesh.surface_get_material(i)
		if m is StandardMaterial3D and m.resource_name == mat_name:
			var c: StandardMaterial3D = m.duplicate()
			n.set_surface_override_material(i, c)
			return c
	return StandardMaterial3D.new()


## Puts a prop down (or in the air) with a turn, keeping its size.
static func _put(n: Node3D, at: Vector3, rot := Vector3.ZERO, s := -1.0) -> void:
	var k := s if s >= 0.0 else n.scale.x
	n.transform = Transform3D(Basis.from_euler(rot) * Basis.from_scale(Vector3.ONE * maxf(k, 0.001)), at)


## Puts a vessel so that its pour point `lip` (in its own space) sits at `target`, tipped by `tilt` round Z.
static func _tip(n: Node3D, lip: Vector3, target: Vector3, tilt: float) -> void:
	var s := n.scale.x
	n.transform = Transform3D(Basis(Vector3(0, 0, 1), -tilt) * Basis.from_scale(Vector3.ONE * s), Vector3.ZERO)
	n.position = target - n.basis * lip


## A star prism (candy), lying flat: outer and inner radius, thickness.
func _star_mesh(ro: float, ri: float, h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array = []
	for k in 10:
		var a := -PI / 2.0 + k * TAU / 10.0
		pts.append(Vector2(cos(a), sin(a)) * (ro if k % 2 == 0 else ri))
	for k in 10:
		var p0: Vector2 = pts[k]
		var p1: Vector2 = pts[(k + 1) % 10]
		for tri in [[Vector3(0, h, 0), Vector3(p1.x, h, p1.y), Vector3(p0.x, h, p0.y)], [Vector3(0, 0, 0), Vector3(p0.x, 0, p0.y), Vector3(p1.x, 0, p1.y)]]:
			st.set_normal(Vector3.UP if tri[0].y > 0.0 else Vector3.DOWN)
			for v in tri:
				st.add_vertex(v)
		var n := Vector3(p1.y - p0.y, 0, -(p1.x - p0.x)).normalized() * -1.0
		for v in [Vector3(p0.x, 0, p0.y), Vector3(p1.x, h, p1.y), Vector3(p1.x, 0, p1.y), Vector3(p0.x, 0, p0.y), Vector3(p0.x, h, p0.y), Vector3(p1.x, h, p1.y)]:
			st.set_normal(n)
			st.add_vertex(v)
	return st.commit()


## What a recipe is made of, one piece of each, about 2 to 3 units big, standing on its origin.
func _ingredient(id: String) -> Node3D:
	match id:
		"mushroom", "glowcap", "cordyceps":
			var n: Node3D = P["Mushroom"].duplicate()
			n.visible = true
			_vp.add_child(n)
			if id != "mushroom":
				var c := Color("7cf0c8") if id == "glowcap" else Color("d89040")
				for ch: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
					if str(ch.name).begins_with("MushroomCap"):
						var m := _mat(c, 0.35)
						m.emission_enabled = id == "glowcap"
						m.emission = c * 0.5
						ch.material_override = m
			return n
		"herb", "blueleaf":
			var n: Node3D = P["Herb"].duplicate()
			n.visible = true
			_vp.add_child(n)
			if id == "blueleaf":
				for ch: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
					ch.material_override = _mat(Color("4f8fe0") if str(ch.name).begins_with("HerbLeaves") else Color("2f5f9a"), 0.45)
			return n
		"rootveg", "mandragora":
			var n := _tool("Root")
			if id == "mandragora":
				_own(n, "root").albedo_color = Color("8a6a4a")
			return n
	var row: Array = {"ember": ["Pepper"], "amdust": ["Crystal"], "honey": ["HoneyPot"], "water": ["Vial"], "stardust": ["Stardust"], "frostberry": ["Berry", 1.6],
		"sugar": ["Pouch"], "salt": ["Pouch"], "flour": ["Pouch"], "melon": ["MelonWedge", 0.7]}.get(id, ["Pouch"])
	return _tool(row[0], row[1] if row.size() > 1 else 1.0)


static func _ingredient_color(id: String) -> Color:
	return Color({"mushroom": "c21d18", "herb": "3f9a3a", "blueleaf": "4f8fe0", "glowcap": "7cf0c8", "ember": "e0482a", "amdust": "b07af0", "honey": "f0b030", "water": "8fd3ff",
		"stardust": "f4f0ff", "frostberry": "7fc4f5", "cordyceps": "d89040", "rootveg": "c07a3a", "salt": "e8e0d8"}.get(id, "b8a070"))


## What fills a cup, a bowl or the pot: the inside of the vessel as a solid, cut off at a height by the fill shader (_level).
func _liquid_in(vessel: String, s: float, col: Color, glow := 0.12) -> MeshInstance3D:
	var prof: Array = {"cup": [[0.0, 0.42], [0.8, 0.46], [1.25, 1.0], [1.52, 1.7], [1.6, 2.02], [0.0, 2.02]],
		"bowl": [[0.0, 0.52], [1.0, 0.56], [1.72, 1.05], [2.08, 1.5], [2.2, 1.74], [0.0, 1.74]],
		"pot": [[0.0, 0.62], [2.9, 0.75], [3.4, 1.3], [3.62, 2.2], [3.62, 4.0], [0.0, 4.0]]}[vessel]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in prof.size() - 1:
		for k in 36:
			var a := k * TAU / 36.0
			var b := (k + 1) * TAU / 36.0
			var q: Array = []
			for c in [[prof[i], a], [prof[i], b], [prof[i + 1], b], [prof[i + 1], a]]:
				q.append(Vector3(cos(c[1]) * c[0][0], c[0][1], sin(c[1]) * c[0][0]))
			for v in [q[0], q[1], q[2], q[0], q[2], q[3]]:
				st.add_vertex(v)
	st.generate_normals()
	var n := MeshInstance3D.new()
	n.mesh = st.commit()
	n.material_override = _fill_mat(col, glow)
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.scale = Vector3.ONE * s
	_vp.add_child(n)
	return n


## The liquid in a pot that is being tipped: level at `y` (in the pot's own space) while it stands, up to the lip while it pours.
func _pot_level(fill: Node3D, pot: Node3D, y: float, lip: Vector3, tilt: float) -> void:
	fill.transform = pot.transform
	var flat := pot.transform * Vector3(0, y, 0)
	_level(fill, lerpf(flat.y, minf((pot.transform * lip).y - 0.05, flat.y + 2.0), clampf(tilt * 1.6, 0.0, 1.0)))


# ---------- hands ----------

## Puts a hand on something: `lp` and `lup` are the grip point and the way it runs, in the prop's own space (n null: the scene's).
## k 0 leaves the hand where it was, 1 holds on. Calls add up in order, so a hand can go from one thing to the next.
func _grab(side: String, k: float, n: Node3D, lp: Vector3, lup := Vector3.UP, front := Vector3.BACK, open := false) -> void:
	if k <= 0.0:
		return
	var h: Dictionary = _hands[side]
	var at := n.transform * lp if n else lp
	var up := ((n.transform.basis * lup) if n else lup).normalized()
	h["at"] = (h["at"] as Vector3).lerp(at, k)
	if k > 0.98 or (h["up"] as Vector3).angle_to(up) > 3.0:
		h["up"] = up
	else:
		h["up"] = (h["up"] as Vector3).slerp(up, k).normalized()
	h["front"] = (h["front"] as Vector3).lerp(front, k)
	if k > 0.5:
		h["open"] = open


## Everyone at rest; scenes then move the hands.
func _begin(x := 0.0, guest_x := 99.0) -> void:
	worker.position = Vector3(x, 0, WORKER_Z)
	worker.rest(t)
	_hands = {}
	for side in ["R", "L"]:
		_hands[side] = {"at": Vector3(x + (-4.6 if side == "R" else 4.6), 1.1, -2.2), "up": Vector3(0.3 if side == "R" else -0.3, 0.9, 0.2).normalized(), "front": Vector3.BACK, "open": false}
	if guest:
		guest.visible = guest_x < 40.0
		guest.position = Vector3(guest_x, 0, WORKER_Z + 0.6)
		guest.rest(t + 1.3)
		for side in ["R", "L"]:
			_hands["g" + side] = {"at": Vector3(guest_x + (-3.6 if side == "R" else 3.6), 1.1, -1.8), "up": Vector3.UP, "front": Vector3.BACK, "open": false}


func _finish() -> void:
	for side in ["R", "L"]:
		var h: Dictionary = _hands[side]
		worker.hand(side, h["at"], h["up"], h["front"], h["open"])
		if guest and guest.visible:
			h = _hands["g" + side]
			guest.hand(side, h["at"], h["up"], h["front"], h["open"])
	worker.settle(t)
	if guest and guest.visible:
		guest.settle(t + 1.3)


# ---------- liquid ----------

## A stream from `a` down to `b`: it leaves the spout sideways, then falls straight, thinning on the way.
func _pour(a: Vector3, b: Vector3, col: Color, amount: float, r := 0.4) -> void:
	_stream.visible = amount > 0.01
	_drops.emitting = amount > 0.5 and not calm
	if not _stream.visible:
		return
	_stream_mat.albedo_color = col
	_stream_mat.emission = col * 0.25
	(_drops.mesh as SphereMesh).material = _stream_mat
	_drops.position = b
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	var segs := 14
	var side := 10
	for i in segs + 1:
		var u := float(i) / segs
		var h := sin(minf(u * 1.5, 1.0) * PI * 0.5)
		var wob := 0.0 if calm else 0.05 * u
		var c := Vector3(lerpf(a.x, b.x, h), lerpf(a.y, b.y, u * u * 0.6 + u * 0.4), lerpf(a.z, b.z, h)) + Vector3(sin(t * 23.0 + u * 9.0), 0, cos(t * 19.0 + u * 7.0)) * wob
		var rr := lerpf(r, r * 0.55, u) * clampf(amount, 0.2, 1.0)
		var ring: Array = []
		for k in side:
			var ang := k * TAU / side
			ring.append([c + Vector3(cos(ang) * rr, 0, sin(ang) * rr), Vector3(cos(ang), 0.15, sin(ang)).normalized()])
		rings.append(ring)
	for i in segs:
		for k in side:
			var k2 := (k + 1) % side
			for p: Array in [rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i][k], rings[i + 1][k2], rings[i + 1][k]]:
				st.set_normal(p[1])
				st.add_vertex(p[0])
	_stream.mesh = st.commit()


func _no_pour() -> void:
	_stream.visible = false
	_drops.emitting = false


## How high the liquid stands in a cup or bowl drawn with the fill shader.
static func _level(n: Node3D, y: float) -> void:
	((n as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("fill_y", y)


func _spark(at: Vector3) -> void:
	if calm:
		return
	_glint.position = at
	_glint.restart()


# ---------- the camera ----------

## Fits a box of w x h round `target` into the window, whatever its shape. `foot` is the part of the height the result line covers.
func _aim(foot: float) -> void:
	var asp := float(_vp.size.x) / maxf(1.0, _vp.size.y)
	var half := tan(deg_to_rad(_cam.fov * 0.5))
	var d := maxf(float(_shots["h"]) * 0.5 / half / (1.0 - foot), float(_shots["w"]) * 0.5 / (half * asp))
	var target: Vector3 = _shots["at"]
	var tilt := deg_to_rad(17.0)
	_cam.position = target + Vector3(0, sin(tilt), cos(tilt)) * d
	_cam.look_at(target)
	_cam.v_offset = -foot * d * half


func _shot(target: Vector3, w: float, h: float) -> void:
	_shots = {"at": target, "w": w, "h": h}


## Moves in on the result: k 0 → 1.
func _close_in(k: float, target: Vector3, w: float, h: float) -> void:
	if k > 0.0:
		_shot((_shots["at"] as Vector3).lerp(target, k), lerpf(_shots["w"], w, k), lerpf(_shots["h"], h, k))


# ---------- the room ----------

func _particles(p: CPUParticles3D, r: float, col: Color, amount: int, life: float) -> void:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 12
	m.rings = 6
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	mat.vertex_color_use_as_albedo = true
	if col.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.material = mat
	p.mesh = m
	p.amount = amount
	p.lifetime = life
	p.emitting = false
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vp.add_child(p)


func _make_steam(dark := false) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	_particles(p, 0.55, Color(0.2, 0.2, 0.22, 0.4) if dark else Color(1, 1, 1, 0.13), 34, 1.6)
	p.direction = Vector3.UP
	p.spread = 14.0
	p.lifetime_randomness = 0.4
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.7
	p.initial_velocity_min = 1.6
	p.initial_velocity_max = 2.8
	p.gravity = Vector3(0, 1.2, 0)
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(1, 2.4))
	p.scale_amount_curve = curve
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.8))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	p.color_ramp = fade
	return p


func _room() -> void:
	_fill_shader.code = FILL
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("2a2024")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c2c4dc")
	env.environment.ambient_light_energy = 0.62
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_vp.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-48, -32, 0)
	key.light_energy = 1.35
	key.light_color = Color("fff1dc")
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 110.0
	_vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, 150, 0)
	rim.light_energy = 0.6
	rim.light_color = Color("ffd9a8")
	_vp.add_child(rim)
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":   # there a light with shadows counts for far more (stage3d.gd)
		var c: Color = preload("res://realm/stage3d.gd").second_pass(key, rim, env.environment)
		key.light_color = c.lerp(Color(c.r, c.r, c.r), 0.45)   # the film curve on top of it eats blue: by eye and by the picture's mean
		key.light_energy = 1.05
	_flash.omni_range = 30.0
	_flash.light_energy = 0.0
	_flash.light_color = Color("fff2c8")
	_vp.add_child(_flash)
	_glow.omni_range = 12.0
	_glow.light_energy = 0.0
	_vp.add_child(_glow)
	_cam.fov = 30
	_vp.add_child(_cam)
	_props = _kit("craft_props").instantiate()
	_vp.add_child(_props)
	for n in _props.find_children("*", "Node3D", true, false):
		P[n.name] = n
	_tools = _kit("craft_tools").instantiate()
	_tools.visible = false
	_vp.add_child(_tools)
	# A plain plastered wall, one even colour that falls off from the lamp: nothing on it competes with the hands
	var wall := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(220, 120)
	wall.mesh = qm
	wall.position = Vector3(0, 12, -17)
	wall.material_override = _mat(Color("4b3a3a"), 1.0)
	wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vp.add_child(wall)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(-9, 20, -7)
	lamp.light_color = Color("ffc98a")
	lamp.light_energy = 2.2
	lamp.omni_range = 34.0
	_vp.add_child(lamp)
	_materials()
	for n in P:   # every prop starts hidden; each scene shows its own
		if P[n].get_parent() == _props:
			P[n].visible = false
	P["Bench"].visible = true
	P["Bench"].scale = Vector3(1.5, 1, 0.62)
	_stream_mat.roughness = 0.1
	_stream_mat.emission_enabled = true
	_stream.material_override = _stream_mat
	_stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stream.visible = false
	_vp.add_child(_stream)
	_particles(_drops, 0.13, Color.WHITE, 14, 0.35)
	_drops.direction = Vector3.UP
	_drops.spread = 65.0
	_drops.initial_velocity_min = 1.5
	_drops.initial_velocity_max = 3.5
	_drops.gravity = Vector3(0, -26, 0)
	_particles(_glint, 0.13, Color("ffe9a0"), 30, 0.8)
	_glint.one_shot = true
	_glint.explosiveness = 0.9
	_glint.direction = Vector3.UP
	_glint.spread = 180.0
	_glint.initial_velocity_min = 3.0
	_glint.initial_velocity_max = 7.0
	_glint.gravity = Vector3(0, -6, 0)
	_particles(_bubbles, 0.1, Color(1, 1, 1, 0.75), 22, 0.8)
	_bubbles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_bubbles.emission_sphere_radius = 1.4
	_bubbles.direction = Vector3.UP
	_bubbles.spread = 8.0
	_bubbles.initial_velocity_min = 1.2
	_bubbles.initial_velocity_max = 2.2
	_bubbles.gravity = Vector3.ZERO
	_steam = _make_steam()
	worker = Worker.new()
	_vp.add_child(worker)
	worker.setup(_crafter())


## The chosen crafter (realm/wardrobe.gd); only a picture, the live party isn't asked or changed.
func _crafter() -> String:
	return str(info["who"]) if info.has("who") else preload("res://realm/wardrobe.gd").crafter()


## Somebody else from your party, for the food.
func _call_guest() -> void:
	var me := _crafter()
	var who := "ping"
	for slot in Look.SLOTS:
		var h := Look.hero_pick(slot)
		if h != "" and h != me:
			who = h
			break
	guest = Worker.new()
	_vp.add_child(guest)
	guest.setup(who)


func _materials() -> void:
	_paint("Bench", _grain(_mat(Color.WHITE, 0.78), Color("7d5332"), Color("99693f"), Vector3(0.02, 0.35, 0.35), 0.03))
	var stone := _grain(_mat(Color.WHITE, 0.92), Color("8d8880"), Color("b8b3a8"), Vector3(0.6, 0.6, 0.6), 0.09)
	_paint("Mortar", stone)
	_paint("Pestle", stone)
	_paint("MortarPaste", _mat(Color("6b6a2e"), 0.55))
	var gs := Shader.new()
	gs.code = GLASS
	var glass := ShaderMaterial.new()
	glass.shader = gs
	(P["Flask"] as MeshInstance3D).material_override = glass
	(P["Flask"] as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(P["Flask"] as MeshInstance3D).sorting_offset = 2.0
	_paint("FlaskLabel", _mat(Color("e6d3a4"), 0.9))
	var wax := _mat(Color("8c1622"), 0.25)
	wax.clearcoat_enabled = true
	_paint("CorkWax", wax)
	var copper := _mat(Color("d08a52"), 0.3, 0.7)
	_paint("Kettle", copper)
	_paint("KettleLid", copper)
	_paint("Stove", _mat(Color("41434c"), 0.6, 0.3))
	var fire := _mat(Color("3a1406"), 0.8)
	fire.emission_enabled = true
	fire.emission = Color("ff4a0a")
	_paint("StoveFire", fire)
	var china := _mat(Color("f4f1ea"), 0.18)
	china.clearcoat_enabled = true
	_paint("Cup", china)
	_paint("Saucer", china)
	var iron := _mat(Color("4a4c56"), 0.5, 0.35)
	_paint("Pot", iron)
	_paint("PotLid", iron)
	_paint("Bowl", _grain(_mat(Color.WHITE, 0.55), Color("7a5230"), Color("a8774a"), Vector3(0.3, 0.3, 0.3), 0.08))
	_paint("Cork", _mat(Color("b0824f"), 0.9))
	_paint("Jug", _mat(Color("c06a3e"), 0.3))
	(P["Jug"].material_override as StandardMaterial3D).clearcoat_enabled = true
	_paint("JugResin", _mat(RESIN, 0.15))
	var sil := _mat(Color("9fd4ff"), 0.2, 0.0, 0.3)
	sil.rim = 0.3
	sil.cull_mode = BaseMaterial3D.CULL_BACK
	_paint("MoldL", sil)
	_paint("MoldR", sil)
	_paint("MoldFunnel", _mat(Color("a9cff0"), 0.25, 0.0, 0.75))
	_paint("ResinBox", _grain(_mat(Color.WHITE, 0.65), Color("7a5230"), Color("b58553"), Vector3(0.05, 0.3, 0.3), 0.05))
	_paint("ResinBoxFill", _mat(RESIN, 0.15))
	_paint("MushroomCap", _mat(Color("c21d18"), 0.38))
	_paint("MushroomStem", _mat(Color("efe6cf"), 0.7))
	_paint("MushroomSpots", _mat(Color("fbf8f0"), 0.6))
	_paint("HerbStem", _mat(Color("3c7a2a"), 0.6))
	_paint("HerbLeaves", _mat(Color("3f9a3a"), 0.45))


## A sound, as loud as your settings say (none when sounds are off). Small ones only, never on a replayed jump.
func _sound(ev: String, at: float) -> void:
	if not _hit(at) or guild == null:
		return
	var host: Node = get_parent()
	var s: Variant = host.get("sfx") if host else null
	if s is Node:
		(s as Node).call("play", ev, false, "")
