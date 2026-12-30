extends RefCounted
## Fancy dice looks.

const STYLE := {
	"watermelon": {"a": "e8384f", "b": "16c34a", "split": 0.05, "soft": 0.05, "alphaA": 0.95, "alphaB": 0.62, "swirl": "ff8ea0", "swirlAmt": 0.3, "swirlZone": 1, "speck": "0d0706", "speckDen": 0.55, "speckScale": 3.4, "speckSize": 0.24, "speckZone": 2, "ink": "ffffff", "inkShadow": true, "rough": 0.22, "inner": 0.3, "axis": [0.2, -1, 0.15]},
	"crimson": {"a": "17121a", "b": "17121a", "split": 9.0, "soft": 0.1, "swirl": "c4161f", "swirlAmt": 1.0, "swirlZone": 0, "speck": "ff3b2f", "speckDen": 0.1, "speckScale": 7.0, "speckZone": 0, "speckGlow": 0.5, "ink": "f2c14e", "rough": 0.3, "inner": 0.0, "glow": "3a0400"},
	"verdant": {"a": "0b4f2f", "b": "14794a", "split": 0.0, "soft": 0.6, "swirl": "2f9a62", "swirlAmt": 0.55, "swirlZone": 0, "ink": "f4f7f2", "rough": 0.35, "inner": 0.05, "frame": "f4f7f2"},
	"goldleaf": {"a": "4c3423", "b": "2f3b4a", "split": 0.0, "soft": 0.7, "swirl": "6b4a2e", "swirlAmt": 0.4, "swirlZone": 0, "glitter": 1.0, "ink": "e7b350", "rough": 0.4, "metal": 0.25, "frame": "e7b350"},
	"azure": {"a": "0fa39a", "b": "1f58c9", "split": 0.0, "soft": 0.8, "alphaA": 0.8, "alphaB": 0.8, "swirl": "8ff3ff", "swirlAmt": 0.3, "swirlZone": 0, "ink": "ffffff", "inkShadow": true, "rough": 0.15, "inner": 0.35},
	"bone": {"a": "efe6d2", "b": "e2d6bb", "split": 0.0, "soft": 0.8, "swirl": "d3c4a3", "swirlAmt": 0.35, "swirlZone": 0, "ink": "1b1b1b", "rough": 0.45},
	"ink": {"a": "15151c", "b": "1d2030", "split": 0.0, "soft": 0.8, "swirl": "3a3d55", "swirlAmt": 0.45, "swirlZone": 0, "glitter": 0.7, "glitCol": "cfd8ff", "ink": "d7deea", "rough": 0.3},
	"amethyst": {"a": "f1e6c8", "b": "7b3fc8", "split": 0.0, "soft": 0.28, "swirl": "a05be0", "swirlAmt": 0.65, "swirlZone": 0, "ink": "e05fd0", "rough": 0.3},
	"eye": {"a": "f2b640", "b": "d98f1c", "split": 0.0, "soft": 0.9, "alphaA": 0.36, "alphaB": 0.36, "swirl": "fff0b0", "swirlAmt": 0.1, "swirlZone": 0, "ink": "ecbc4e", "inkStroke": "4a2c06", "rough": 0.06, "inner": 0.1, "eye": true},
	"sky": {"a": "3d9be6", "b": "93d4ff", "split": 0.1, "soft": 0.9, "axis": [0, 1, 0], "swirl": "ffffff", "swirlAmt": 0.0, "cloud": 1.0, "ink": "ffffff", "inkStroke": "1b5ea8", "rough": 0.4, "inner": 0.06},
	"starlight": {"a": "0e1d4a", "b": "3a2a7c", "split": 0.0, "soft": 0.8, "alphaA": 0.88, "alphaB": 0.88, "swirl": "4a6bd0", "swirlAmt": 0.35, "swirlZone": 0, "speck": "ffffff", "speckDen": 0.22, "speckScale": 9.0, "speckZone": 0, "speckGlow": 1.0, "ink": "d6ecff", "rough": 0.15, "inner": 0.25, "glow": "0a1440"},
	"d20gold": {"a": "c99a2e", "b": "f3cf6a", "split": 0.0, "soft": 0.7, "swirl": "fff0b8", "swirlAmt": 0.35, "swirlZone": 0, "glitter": 0.8, "glitCol": "fff3c4", "ink": "3a2606", "rough": 0.25, "metal": 0.7},
}
const NAMES := {"watermelon": "Watermelon", "crimson": "Ember Swirl", "verdant": "Filigree", "goldleaf": "Gilded Rune", "azure": "Tidepool",
	"bone": "Bone & Ink", "ink": "Midnight Ink", "amethyst": "Amethyst Cream", "eye": "Floating Eye", "sky": "Cloudy Sky", "starlight": "Starlight", "d20gold": "Gold"}

const BODY := """
shader_type spatial;
render_mode cull_back;
uniform vec3 uA : source_color; uniform vec3 uB : source_color; uniform vec3 uSw : source_color; uniform vec3 uSp : source_color;
uniform vec3 uGlow : source_color; uniform vec3 uGlitCol : source_color;
uniform vec3 uAx = vec3(0.0, 1.0, 0.0);
uniform float uSplit; uniform float uSoft; uniform float uSwAmt; uniform float uSwZone; uniform float uSpDen; uniform float uSpScale = 6.0;
uniform float uSpZone; uniform float uSpGlow; uniform float uGlit; uniform float uSeed; uniform float uAlA = 1.0; uniform float uAlB = 1.0;
uniform float uInner; uniform float uCloud; uniform float uSpSize = 0.11; uniform float uRough = 0.3; uniform float uMetal = 0.0;
uniform float uScale = 1.0;   // the die's size: the patterns were tuned on dice about 1.1 across
varying vec3 vObj;
float h31(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float vn(vec3 x) { vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h31(i), h31(i + vec3(1,0,0)), f.x), mix(h31(i + vec3(0,1,0)), h31(i + vec3(1,1,0)), f.x), f.y),
	           mix(mix(h31(i + vec3(0,0,1)), h31(i + vec3(1,0,1)), f.x), mix(h31(i + vec3(0,1,1)), h31(i + vec3(1,1,1)), f.x), f.y), f.z); }
float fbm(vec3 p) { float s = 0.0; float a = 0.5; for (int i = 0; i < 4; i++) { s += a * vn(p); p *= 2.03; a *= 0.5; } return s; }
void vertex() { vObj = VERTEX / uScale; }
void fragment() {
	vec3 p = vObj + uSeed;
	float warp = fbm(p * 1.7);
	float t = dot(normalize(uAx), vObj) + (warp - 0.5) * 0.35;
	float m = smoothstep(uSplit - uSoft, uSplit + uSoft, t);
	vec3 col = mix(uA, uB, m);
	float v = fbm(p * 2.4 + warp * 2.2);
	float vein = smoothstep(0.42, 0.56, v) * (1.0 - smoothstep(0.56, 0.74, v));
	float cloud = smoothstep(0.45, 0.75, fbm(p * 1.3 + 4.0));
	float zone = uSwZone > 0.5 ? (1.0 - m) : 1.0;
	col = mix(col, uSw, clamp(vein * 0.9 + cloud * 0.35, 0.0, 1.0) * uSwAmt * zone);
	float puffN = fbm(p * 1.15 + 9.0) * 0.7 + fbm(p * 2.7 + 3.0) * 0.45;
	float puff = smoothstep(0.52, 0.7, puffN);
	col = mix(col, uSw, puff * uCloud * 0.95);
	col -= uCloud * smoothstep(0.52, 0.58, puffN) * (1.0 - puff) * vec3(0.06, 0.04, 0.0);
	vec3 sc = p * uSpScale; vec3 ci = floor(sc); vec3 fr = fract(sc);
	vec3 off = vec3(h31(ci + 1.7), h31(ci + 3.1), h31(ci + 5.3)) * 0.5 + 0.25;
	vec3 dd = fr - off; dd.y *= 1.7;
	float sp = step(h31(ci), uSpDen) * (1.0 - smoothstep(uSpSize, uSpSize + 0.04, length(dd)));
	float spz = uSpZone > 0.5 ? (1.0 - smoothstep(0.0, 0.25, m)) : 1.0;
	if (uSpZone > 1.5) {   // watermelon (polish 2026-12-05): seeds sit in a band through the red flesh, clear of the rind
		float d = uSplit - t;
		spz = smoothstep(0.1, 0.22, d) * (1.0 - smoothstep(0.55, 0.75, d));
	}
	col = mix(col, uSp, sp * spz);
	ALBEDO = col;
	ROUGHNESS = uRough;
	METALLIC = uMetal;
	CLEARCOAT = 0.9;
	CLEARCOAT_ROUGHNESS = 0.12;
	float g = step(0.982, h31(floor(p * 55.0))) * uGlit;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);   // a soft light along the edges, so every face reads
	EMISSION = g * uGlitCol * 1.4 + sp * spz * uSpGlow * uSp * 0.9 + col * uInner + uGlow + col * rim * 0.18;
	//ALPHA
}
"""

## The eyeball: pupil, a yellow iris ring with fine streaks, a white with red veins, drawn per pixel from the
## sphere's own direction (the pupil looks along +Z), so the iris stays round. Same recipe as the preview's texture.
const EYE := """
shader_type spatial;
varying vec3 vObj;
void vertex() { vObj = VERTEX; }
void fragment() {
	vec3 n = normalize(vObj);
	float ang = acos(clamp(n.z, -1.0, 1.0));
	float az = atan(n.y, n.x);
	vec3 c;
	if (ang < 0.27) {
		c = vec3(14.0, 9.0, 18.0) / 255.0;
		if (ang > 0.2 && abs(az - 2.2) < 0.4) c = vec3(60.0) / 255.0;
	} else if (ang < 0.6) {
		float k = (ang - 0.27) / 0.33;
		float st2 = 0.82 + 0.18 * sin(az * 38.0 + sin(az * 5.0) * 3.0);
		c = vec3(246.0 - 26.0 * k, 220.0 - 60.0 * k, 86.0 - 40.0 * k) / 255.0 * st2;
		if (ang > 0.55) c *= vec3(0.45, 0.4, 0.3);
	} else {
		float back = clamp((ang - 1.6) / 1.4, 0.0, 1.0);
		c = vec3(246.0 - 40.0 * back, 240.0 - 52.0 * back, 228.0 - 50.0 * back) / 255.0;
		float vein = 0.0;
		for (int i = 0; i < 11; i++) {
			float k = float(i);
			float a0 = k * 0.571 + 0.2 * sin(k * 3.1);
			float w = az - a0 - 0.22 * sin(ang * 5.0 + k * 1.7) - 0.08 * sin(ang * 13.0 + k);
			float d = abs(atan(sin(w), cos(w))) * sin(min(ang, 1.5));
			float width = 0.022 * (1.6 - min(1.0, (ang - 0.6) / 1.0));
			if (ang < 0.75 + mod(k, 3.0) * 0.35 + 0.3) vein = max(vein, 1.0 - d / width);
		}
		vein = clamp(vein, 0.0, 1.0) * (1.0 - back);
		c = mix(c, vec3(205.0, 40.0, 48.0) / 255.0, vein);
	}
	ALBEDO = c;
	ROUGHNESS = 0.3;
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = 0.08;
}
"""

static var _shaders := {}
## Your own dice skins: three blank slots, user://dice_skins/skin1.json to skin3.json, with the same
## keys as STYLE (a, b, swirl, speck, ink ... see README.txt there). Made on first use from a plain template; edit a
## file, then "Reload skins" on the Forge. Want more slots? Add ids to SKINS here and to guildview.gd ITEMS.
const SKINS := ["skin1", "skin2", "skin3"]
static var SKIN_DIR: String:
	get: return preload("res://cfg.gd").at("user://dice_skins")
static var custom := {}


static func load_skins() -> void:
	if preload("res://cfg.gd").demo or preload("res://cfg.gd").hold:
		return
	DirAccess.make_dir_recursive_absolute(SKIN_DIR)
	if not FileAccess.file_exists(SKIN_DIR + "/README.txt"):
		var r := FileAccess.open(SKIN_DIR + "/README.txt", FileAccess.WRITE)
		if r:
			r.store_string("Dice skins for the Party Window. Each skinN.json is one look; colours are hex (no #).
" +
				"a / b: the two main colours, split along 'axis' at 'split' (soft = how soft the edge is).
" +
				"swirl + swirlAmt: marbling. speck + speckDen/speckScale/speckSize: spots (speckGlow makes them glow).
" +
				"glitter (0-1) + glitCol, alphaA/alphaB (below 1 = see-through), inner (glow from inside), glow, cloud (0-1),
" +
				"ink (number colour), inkStroke (outline), rough, metal, eye (true = a floating eye). 'name' shows in the Forge.
" +
				"Copy any look from dicelook.gd STYLE to start. Then press Reload skins on the Guild page's Forge.
")
	for i in SKINS.size():
		var id: String = SKINS[i]
		var path := "%s/%s.json" % [SKIN_DIR, id]
		if not FileAccess.file_exists(path):
			var f := FileAccess.open(path, FileAccess.WRITE)
			if f:
				f.store_string(JSON.stringify({"name": "Custom Skin %d" % (i + 1), "a": ["c0c4cc", "d9c08a", "8ab0d9"][i], "b": ["8a8f99", "a8884a", "4a6a99"][i],
					"split": 0.0, "soft": 0.7, "swirl": "ffffff", "swirlAmt": 0.25, "swirlZone": 0, "ink": "1b1b1b", "rough": 0.3}, "  "))
		var txt := FileAccess.get_file_as_string(path)
		var j: Variant = JSON.parse_string(txt)
		if j is Dictionary:
			custom[id] = j


static func skin_name(id: String) -> String:
	return str((custom.get(id, {}) as Dictionary).get("name", id))


static func _shader(key: String) -> Shader:
	if not _shaders.has(key):
		var s := Shader.new()
		match key:
			"see":
				s.code = BODY.replace("//ALPHA", "ALPHA = mix(uAlA, uAlB, m);")
			"eye":
				s.code = EYE
			_:
				s.code = BODY
		_shaders[key] = s
	return _shaders[key]


static func has_look(pig: String) -> bool:
	return STYLE.has(pig) or custom.has(pig)


## Dress a die made by Dice3D.make() in a pigment's look: body shader, ink colour and outline, and the eye.
static func apply(die: Node3D, pig: String, seed := -1.0) -> void:
	if pig in SKINS and custom.is_empty():
		load_skins()
	if not STYLE.has(pig) and not custom.has(pig):
		return
	var st: Dictionary = custom[pig] if custom.has(pig) else STYLE[pig]
	var see: bool = float(st.get("alphaA", 1.0)) < 1.0 or float(st.get("alphaB", 1.0)) < 1.0
	var m := ShaderMaterial.new()
	m.shader = _shader("see" if see else "solid")
	var C := func(k: String, def: String) -> Color: return Color(str(st.get(k, def)))
	m.set_shader_parameter("uA", C.call("a", "808080"))
	m.set_shader_parameter("uB", C.call("b", str(st.get("a", "808080"))))
	m.set_shader_parameter("uSw", C.call("swirl", str(st.get("a", "808080"))))
	m.set_shader_parameter("uSp", C.call("speck", "000000"))
	m.set_shader_parameter("uGlow", C.call("glow", "000000"))
	m.set_shader_parameter("uGlitCol", C.call("glitCol", "ffd98a"))
	var ax: Array = st.get("axis", [0, 1, 0])
	m.set_shader_parameter("uAx", Vector3(ax[0], ax[1], ax[2]))
	for pair in [["uSplit", "split", 0.0], ["uSoft", "soft", 0.5], ["uSwAmt", "swirlAmt", 0.0], ["uSwZone", "swirlZone", 0.0], ["uSpDen", "speckDen", 0.0],
			["uSpScale", "speckScale", 6.0], ["uSpZone", "speckZone", 0.0], ["uSpGlow", "speckGlow", 0.0], ["uGlit", "glitter", 0.0], ["uAlA", "alphaA", 1.0],
			["uAlB", "alphaB", 1.0], ["uInner", "inner", 0.0], ["uCloud", "cloud", 0.0], ["uSpSize", "speckSize", 0.11], ["uRough", "rough", 0.3], ["uMetal", "metal", 0.0]]:
		m.set_shader_parameter(pair[0], float(st.get(pair[1], pair[2])))
	m.set_shader_parameter("uSeed", seed if seed >= 0.0 else randf() * 50.0)
	var mi: MeshInstance3D = die.find_children("*", "MeshInstance3D", false, false)[0]
	var size := mi.mesh.get_aabb().size.x
	m.set_shader_parameter("uScale", maxf(0.01, size / 2.2))   # the preview's dice were about 2.2 across
	mi.material_override = m
	if see:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_frames(die, str(st.get("frame", "")), see)
	var ink := Color(str(st.get("ink", "ffffff")))
	for l: Label3D in die.find_children("*", "Label3D", false, false):
		l.modulate = ink
		l.outline_size = 0
		if st.has("inkStroke"):
			l.outline_size = 14
			l.outline_modulate = Color(str(st["inkStroke"]))
		elif st.get("inkShadow", false):
			l.outline_size = 10
			l.outline_modulate = Color(0.24, 0.08, 0.12, 0.55)
		if see:
			l.render_priority = 1   # numbers draw over the see-through body
	if st.get("eye", false):
		_add_eye(die, mi)


## The floating eye: a sphere at 80% of the die's inner radius (its distance to the nearest face).
static func _add_eye(die: Node3D, mi: MeshInstance3D) -> void:
	var inr := 1e9
	var arr := mi.mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	for i in vs.size():
		inr = minf(inr, ns[i].dot(vs[i]))
	var eye := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = inr * 0.8
	sm.height = inr * 1.6
	sm.radial_segments = 32
	sm.rings = 20
	eye.mesh = sm
	var em := ShaderMaterial.new()
	em.shader = _shader("eye")
	eye.material_override = em
	eye.name = "Eye"
	eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	die.add_child(eye)
	die.set_meta("eye", eye)


## Each frame for a die with an eye: while it rolls the eye floats, lagging behind the spin; once it has stopped the
## eye turns to look up at the camera.
static func eye_step(die: Node3D, settled: bool, cam_pos: Vector3, dt: float) -> void:
	if not die.has_meta("eye"):
		return
	var eye: Node3D = die.get_meta("eye")
	var dq := die.global_basis.get_rotation_quaternion()
	var wq: Quaternion = die.get_meta("eye_q", dq)
	if settled:
		var to := (cam_pos - die.global_position).normalized()
		var want := Basis.looking_at(-to, Vector3.UP if absf(to.y) < 0.99 else Vector3.FORWARD).get_rotation_quaternion()   # +Z (the pupil) toward the camera
		wq = wq.slerp(want, 1.0 - exp(-dt * 2.4))
	else:
		wq = wq.slerp(dq, 1.0 - exp(-dt * 3.0))
	die.set_meta("eye_q", wq)
	eye.global_basis = Basis(wq).scaled(eye.global_basis.get_scale())


## Framed faces: one mesh of thin bands (an outer ring at 82% of the face, a fine one at 70%) and a dot by each
## corner (76%), in the frame colour, just above the face. The numbers shrink to 78% to sit inside.
## colour "" removes the frames (and restores the number size) when a die changes look.
static func _frames(die: Node3D, colour: String, see: bool) -> void:
	var old := die.get_node_or_null("Frames")
	if old:
		old.free()
	var framed := colour != ""
	if bool(die.get_meta("framed", false)) != framed:
		for l: Label3D in die.find_children("*", "Label3D", false, false):
			l.pixel_size *= (0.78 if framed else 1.0 / 0.78)
		die.set_meta("framed", framed)
	if not framed or not die.has_meta("outlines"):
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for o in die.get_meta("outlines"):
		var c: Vector3 = o[0]
		var nrm: Vector3 = o[1]
		var pts: PackedVector3Array = o[2]
		var r := 0.0
		for q in pts: r = maxf(r, (q - c).length())
		var lift := nrm * 0.011
		var P := func(q: Vector3, s: float) -> Vector3: return c + (q - c) * s + lift
		for band in [[0.82, 0.045], [0.70, 0.02]]:
			var k: float = band[0]
			var w: float = band[1] * 2.1   # widths are shares of the face's radius
			for i in pts.size():
				var a: Vector3 = pts[i]
				var b: Vector3 = pts[(i + 1) % pts.size()]
				var a1: Vector3 = P.call(a, k)
				var b1: Vector3 = P.call(b, k)
				var a2: Vector3 = P.call(a, k - w * 0.5)
				var b2: Vector3 = P.call(b, k - w * 0.5)
				for v in [a1, b1, b2, a1, b2, a2]:
					st.set_normal(nrm)
					st.add_vertex(v)
		var dr := r * 0.035
		var t1 := (pts[0] - c).normalized()
		var t2 := nrm.cross(t1)
		for q in pts:
			var dc: Vector3 = P.call(q, 0.76)
			for j in 8:
				var a0 := TAU * j / 8.0
				var a3 := TAU * (j + 1) / 8.0
				for v in [dc, dc + (t1 * cos(a0) + t2 * sin(a0)) * dr, dc + (t1 * cos(a3) + t2 * sin(a3)) * dr]:
					st.set_normal(nrm)
					st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.name = "Frames"
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(colour)
	if see:
		m.render_priority = 1
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	die.add_child(mi)
