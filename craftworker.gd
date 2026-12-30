extends Node3D
## The person at the workbench (2026-12-28). One set of functions for two bodies: the hero's own model
## (realm/actors/hero_<id>.glb, posed by its bones) when there is one, else a plain stand-in in that hero's colours.
## Everything is set anew for each moment, never added up, so a skip or a replay always lands in the same place.
##   hand("R", at, up, front, open)   put a hand there: `up` is the way the handle runs (or the palm faces when open),
##                                    `front` the way the fingers face. The elbow follows by itself.
##   rest(t)                          both hands on the bench, breathing
##   look(at), lean(v), mood("ok" | "work" | "oh" | "joy")
## Units are the craft scene's: the bench top is y 0. "R" is the worker's own right hand, so it is on the left of the picture.

const Wardrobe := preload("res://realm/wardrobe.gd")
const Models := preload("res://realm/models.gd")
## Stand-in colours: tunic, trim, skin, hair, what's on the head (hood, hair or helm).
const LOOKS := {
	"patch-knight": ["4a3f4e", "8f2f45", "e9bd9b", "ece2d6", "hair"], "redline": ["b98a5a", "c8313a", "c98d62", "4a2a22", "hair"],
	"voidcast": ["3a2f73", "6b4fb0", "15131f", "3a2f73", "hood"], "saint-failsafe": ["f1ece6", "cf4a4a", "f3cda8", "f1ece6", "hood"],
	"query": ["1f4a52", "d7a94a", "e8bd98", "1f4a52", "hood"], "ping": ["3b4048", "a7c93a", "eabf98", "6a4c33", "hair"],
	"lady-latency": ["6d2348", "d8a544", "efc6a6", "4b1d3c", "hair"], "tether": ["c78a45", "f1e2c2", "e2ad82", "5b3a28", "hair"],
	"master": ["efe6d6", "7a5236", "eabf98", "6a4530", "hair"],
	"rubber-duck": ["f2c33c", "3f7fc8", "f3cda8", "f2c33c", "hood"], "restore-point": ["3f8f86", "f1e2c2", "e2ad82", "2f4a57", "hood"],
}
const UPPER := 5.2
const LOWER := 5.0

var id := ""
var body: Node3D            # the hero model, or null for the stand-in
var skel: Skeleton3D
var _anim: AnimationPlayer
var _scale := 1.0
var _bones := {}
var _parts := {}
var _targets := {}
var _head_at := Vector3.ZERO
var _lean := Vector3.ZERO


static func _file(hero: String) -> String:
	return Models.file(_key(hero), "res://realm/actors/%s.glb" % _key(hero))


static func _key(hero: String) -> String:
	return hero if hero == "master" else "hero_" + hero


static func has_model(hero: String) -> bool:
	return ResourceLoader.exists(_file(hero)) or Models.trial(_key(hero)) != ""


func setup(hero: String) -> void:
	id = hero
	if has_model(hero):
		_load_hero()
	if skel == null:
		_build()


# ---------- the stand-in ----------

func _mat(c: Color, rough := 0.8, line := 0.11) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.rim_enabled = true
	m.rim = 0.35
	if line > 0.0:
		var o := StandardMaterial3D.new()
		o.albedo_color = Color("1b1520")
		o.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		o.cull_mode = BaseMaterial3D.CULL_FRONT
		o.grow = true
		o.grow_amount = line
		m.next_pass = o
	return m


func _add(to: Node3D, mesh: Mesh, m: Material, at := Vector3.ZERO, s := Vector3.ONE, rot := Vector3.ZERO) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = m
	n.position = at
	n.scale = s
	n.rotation = rot
	to.add_child(n)
	return n


static func _ball(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 24
	m.rings = 12
	return m


static func _tube(top: float, bottom: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = h
	m.radial_segments = 20
	return m


static func _pill(r: float, h: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = h
	m.radial_segments = 14
	m.rings = 5
	return m


func _build() -> void:
	var l: Array = LOOKS.get(id, LOOKS["ping"])
	var tunic := _mat(Color(str(l[0])))
	var trim := _mat(Color(str(l[1])))
	var skin := _mat(Color(str(l[2])), 0.7)
	var hair := _mat(Color(str(l[3])), 0.75)
	var apron := _mat(Color("7a5236"), 0.9)
	var glove := _mat(Color("b07c4c"), 0.8, 0.09)
	var torso := Node3D.new()
	add_child(torso)
	_parts["torso"] = torso
	_add(torso, _tube(2.7, 3.7, 12.0), tunic, Vector3(0, 2.4, 0), Vector3(1.12, 1, 0.8))
	_add(torso, _ball(2.75), tunic, Vector3(0, 8.0, 0), Vector3(1.22, 0.62, 0.8))
	_add(torso, _tube(2.3, 3.75, 9.6), apron, Vector3(0, 1.2, 0.75), Vector3(0.88, 1, 0.8))   # a leather work apron
	_add(torso, _tube(3.45, 3.5, 1.0), trim, Vector3(0, 0.6, 0.25), Vector3(1.08, 1, 0.9))
	for x in [-1.0, 1.0]:
		_add(torso, _ball(1.55), trim, Vector3(3.3 * x, 7.7, 0), Vector3(1, 0.9, 1))
	var head := Node3D.new()
	add_child(head)
	_parts["head"] = head
	_add(head, _ball(3.7), skin, Vector3.ZERO, Vector3(1, 0.95, 0.94))
	if l[4] == "hood":
		_add(head, _ball(4.15), hair, Vector3(0, 0.45, -0.75), Vector3(1.03, 1.02, 0.94))
		_add(head, _tube(0.1, 1.7, 3.2), hair, Vector3(0, 4.0, -2.3), Vector3.ONE, Vector3(-0.75, 0, 0))
		var rm := TorusMesh.new()
		rm.inner_radius = 3.0
		rm.outer_radius = 3.75
		_add(head, rm, trim, Vector3(0, 0.1, 1.35), Vector3(1, 1, 1.0), Vector3(PI / 2, 0, 0))
	else:
		_add(head, _ball(3.95), hair, Vector3(0, 0.75, -0.75), Vector3(1.03, 1.0, 0.95))
		for k in 7:   # tufts, so the outline reads as hair
			var a := (k - 3) * 0.42
			_add(head, _tube(0.05, 1.15, 2.4), hair, Vector3(sin(a) * 3.0, 3.1 + cos(a) * 0.9, 0.9 - absf(a) * 0.9), Vector3.ONE, Vector3(0.55, 0, -a * 1.1 + 0.25))
	var dark := _mat(Color("8ff0ff") if id == "voidcast" else Color("211a26"), 0.3, 0.0)
	if id == "voidcast":
		dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for x in [-1.0, 1.0]:
		_parts["eye%d" % int(x)] = _add(head, _ball(0.48), dark, Vector3(1.25 * x, -0.15, 3.32), Vector3(0.85, 1.35, 0.4))
		_parts["brow%d" % int(x)] = _add(head, _pill(0.16, 1.3), hair if l[4] != "hood" else dark, Vector3(1.3 * x, 1.05, 3.28), Vector3.ONE, Vector3(0, 0, PI / 2))
		_add(head, _ball(0.5), _mat(Color(str(l[2])).lerp(Color("e8604f"), 0.35), 0.9, 0.0), Vector3(2.05 * x, -1.15, 2.72), Vector3(1, 0.6, 0.35))
	_parts["mouth"] = _add(head, _ball(0.45), _mat(Color("7a2f2f"), 0.6, 0.0), Vector3(0, -1.55, 3.12), Vector3(1.3, 0.35, 0.3))
	if id == "voidcast":
		for k in ["mouth", "brow-1", "brow1"]:
			_parts[k].visible = false
	for side in ["R", "L"]:
		_parts["up" + side] = _add(self, _pill(1.12, UPPER + 1.6), tunic)
		_parts["low" + side] = _add(self, _tube(0.98, 1.12, LOWER), tunic)
		_parts["cuff" + side] = _add(self, _tube(1.2, 1.28, 1.0), trim)
		var hd := Node3D.new()
		add_child(hd)
		_parts["hand" + side] = hd
		var m := 1.0 if side == "R" else -1.0
		var fist := Node3D.new()   # closed round the local Y axis
		hd.add_child(fist)
		_add(fist, _ball(1.12), glove, Vector3(0, 0, -0.42), Vector3(0.98, 1.08, 0.85))
		for k in 3:
			_add(fist, _pill(0.42, 1.9), glove, Vector3(0.0, 0.72 - k * 0.72, 0.52), Vector3.ONE, Vector3(0, 0, PI / 2))
		_add(fist, _pill(0.4, 1.5), glove, Vector3(0.62 * m, 0.95, 0.15), Vector3.ONE, Vector3(0.9, 0, 0.5 * m))
		var flat := Node3D.new()   # the palm faces local +Y, fingers along +Z
		hd.add_child(flat)
		_add(flat, _ball(1.2), glove, Vector3(0, -0.45, -0.1), Vector3(1.08, 0.5, 1.05))
		for k in 3:
			_add(flat, _pill(0.42, 2.0), glove, Vector3(-0.72 + k * 0.72, -0.25, 1.15), Vector3.ONE, Vector3(PI / 2 - 0.35, 0, 0))
		_add(flat, _pill(0.42, 1.7), glove, Vector3(1.15 * m, -0.2, 0.35), Vector3.ONE, Vector3(PI / 2 - 0.3, 0.6 * m, 0))
		_parts["fist" + side] = fist
		_parts["flat" + side] = flat
	rest(0.0)


# ---------- the hero's own model ----------

func _load_hero() -> void:
	var pack := Models.scene(_file(id))
	if pack == null:
		return
	body = pack.instantiate()
	var sk := body.find_children("*", "Skeleton3D", true, false)
	if sk.is_empty():
		body.free()
		body = null
		return
	skel = sk[0]
	for b in ["hips", "spine", "chest", "neck", "head", "upper_arm.R", "upper_arm.L", "lower_arm.R", "lower_arm.L", "hand.R", "hand.L", "grip.R", "grip.L"]:
		var i := skel.find_bone(b)
		if i < 0:
			i = skel.find_bone(b.replace(".", "_"))
		_bones[b] = i
	if ["upper_arm.R", "upper_arm.L", "lower_arm.R", "lower_arm.L", "hand.R", "hand.L", "head"].any(func(b): return _bones[b] < 0):
		push_warning("craftworker: %s has no usable arm bones, using the stand-in" % id)
		body.free()
		body = null
		skel = null
		return
	add_child(body)
	# 1.7 m tall in the model; here the eyes should look over the bench and the shoulders sit about 8 above it
	_scale = 27.0 / 1.7 * clampf(Models.num(_key(id), "scale", 1.0), 0.01, 100.0)
	body.rotation.y = deg_to_rad(Models.num(_key(id), "yaw", 0.0))
	var sh := (skel.get_bone_global_rest(_bones["upper_arm.R"]).origin.y) * _scale
	body.scale = Vector3.ONE * _scale
	body.position.y = 7.6 - sh
	var pl := body.find_children("*", "AnimationPlayer", true, false)
	if not pl.is_empty():
		_anim = pl[0]
	for m in body.find_children("*", "MeshInstance3D", true, false):
		var part := str(m.name)
		if part.begins_with("outfit_"):
			(m as Node3D).visible = part == "outfit_" + Wardrobe.outfit(id)
		elif part == "weapon" or part.begins_with("weapon_"):
			(m as Node3D).visible = false   # nobody cooks with a sword on their back


# ---------- posing ----------

## Straight ahead, breathing, hands on the bench. Call it first; hand() then overrides.
func rest(t: float) -> void:
	_lean = Vector3(0, sin(t * 2.1) * 0.12, 0)
	_head_at = Vector3(0, 6.0, 30.0)
	_targets = {}
	hand("R", rest_at("R"), Vector3.UP * 0.4 + Vector3.RIGHT * 0.2, Vector3.BACK)
	hand("L", rest_at("L"), Vector3.UP * 0.4 + Vector3.LEFT * 0.2, Vector3.BACK)
	mood("ok")


func rest_at(side: String) -> Vector3:   # in the scene, on the bench edge in front of them
	return global_transform * Vector3(-4.2 if side == "R" else 4.2, 1.0, 4.4) if is_inside_tree() else Vector3.ZERO


func lean(v: Vector3) -> void:
	_lean += v


func look(at: Vector3) -> void:
	_head_at = to_local(at)


func hand(side: String, at: Vector3, up := Vector3.UP, front := Vector3.BACK, open := false) -> void:
	var y := up.normalized()
	var x := y.cross(front)
	x = Vector3.RIGHT if x.length() < 0.01 else x.normalized()
	_targets[side] = [Transform3D(global_basis.inverse() * Basis(x, y, x.cross(y)), to_local(at)), open]


func mood(m: String) -> void:
	if skel or not _parts.has("mouth"):
		return
	var mouth: Node3D = _parts["mouth"]
	mouth.scale = {"ok": Vector3(1.3, 0.35, 0.3), "work": Vector3(0.8, 0.3, 0.3), "oh": Vector3(1.1, 1.7, 0.3), "joy": Vector3(2.1, 1.0, 0.3)}[m]
	for x in [-1, 1]:
		(_parts["brow%d" % x] as Node3D).position.y = {"ok": 1.05, "work": 0.8, "oh": 1.7, "joy": 1.35}[m]
		(_parts["brow%d" % x] as Node3D).rotation.z = PI / 2 + x * {"ok": 0.0, "work": -0.25, "oh": 0.3, "joy": 0.12}[m]


## Works out the arms. Call once after every hand() of this moment.
func settle(t: float) -> void:
	if skel:
		_settle_hero(t)
		return
	var torso: Node3D = _parts["torso"]
	torso.position = Vector3(_lean.x * 0.3, _lean.y, _lean.z * 0.3)
	torso.rotation = Vector3(_lean.z * 0.05, 0, -_lean.x * 0.05)
	var head: Node3D = _parts["head"]
	head.position = Vector3(0, 13.0, 0.3) + _lean
	var d := (_head_at - head.position)
	head.rotation = Vector3(clampf(-atan2(d.y, Vector2(d.x, d.z).length()), -0.5, 0.42), clampf(atan2(d.x, d.z), -0.6, 0.6), 0)
	var blink := fmod(t + 0.7, 2.9) < 0.12
	for x in [-1, 1]:
		(_parts["eye%d" % x] as Node3D).scale.y = 0.15 if blink else 1.35
	for side in ["R", "L"]:
		var tr: Transform3D = _targets[side][0]
		var open: bool = _targets[side][1]
		(_parts["hand" + side] as Node3D).transform = tr
		(_parts["fist" + side] as Node3D).visible = not open
		(_parts["flat" + side] as Node3D).visible = open
		var sgn := -1.0 if side == "R" else 1.0
		var a := torso.transform * Vector3(3.3 * sgn, 7.6, 0.2)
		var wrist := tr.origin - tr.basis.z * 0.9 if not open else tr.origin - tr.basis.z * 1.0 - tr.basis.y * 0.4
		var e := _elbow(a, wrist, UPPER, LOWER, Vector3(sgn * 0.9, -0.7, -0.35))
		_limb(_parts["up" + side], a, e, UPPER + 1.0)
		_limb(_parts["low" + side], e, wrist, LOWER)
		var dir := (wrist - e).normalized()
		_limb(_parts["cuff" + side], wrist - dir * 1.0, wrist, 1.0)


## Where the elbow goes, bent toward `pole`. Arms stretch a little when the bench is just out of reach.
static func _elbow(a: Vector3, w: Vector3, u: float, l: float, pole: Vector3) -> Vector3:
	var d := a.distance_to(w)
	var k := maxf(1.0, d / ((u + l) * 0.985))
	u *= k
	l *= k
	var dir := (w - a) / maxf(d, 0.001)
	var x := clampf((u * u - l * l + d * d) / (2.0 * maxf(d, 0.001)), -u, u)
	var side := (pole - dir * pole.dot(dir)).normalized()
	return a + dir * x + side * sqrt(maxf(0.0, u * u - x * x))


static func _limb(n: Node3D, a: Vector3, b: Vector3, length: float) -> void:
	var y := (b - a)
	var len := maxf(y.length(), 0.01)
	y /= len
	var x := y.cross(Vector3.BACK)
	x = Vector3.RIGHT if x.length() < 0.01 else x.normalized()
	n.transform = Transform3D(Basis(x, y, x.cross(y)) * Basis.from_scale(Vector3(1, len / length, 1)), (a + b) * 0.5)


func _settle_hero(t: float) -> void:
	skel.reset_bone_poses()
	if _anim and _anim.has_animation("idle"):
		_anim.play("idle")
		_anim.seek(fmod(t, _anim.get_animation("idle").length), true)
		_anim.pause()
	var to_skel := (global_transform.affine_inverse() * skel.global_transform).affine_inverse()
	# a small lean, and the head turned to the work
	var ch: int = _bones["chest"]
	if ch >= 0 and _lean.length() > 0.01:
		skel.set_bone_pose_rotation(ch, skel.get_bone_pose_rotation(ch) * Quaternion.from_euler(Vector3(_lean.z * 0.05, 0, -_lean.x * 0.05)))
	var hi: int = _bones["head"]
	var hg := skel.get_bone_global_pose(hi)
	var d := (to_skel * _head_at) - hg.origin
	var turn := Basis.from_euler(Vector3(clampf(-atan2(d.y, Vector2(d.x, d.z).length()), -0.45, 0.4), clampf(atan2(d.x, d.z), -0.6, 0.6), 0))
	skel.set_bone_global_pose(hi, Transform3D(turn * hg.basis, hg.origin))
	for side in ["R", "L"]:
		var ua: int = _bones["upper_arm." + side]
		var la: int = _bones["lower_arm." + side]
		var ha: int = _bones["hand." + side]
		var gr: int = _bones["grip." + side]
		var sgn := -1.0 if side == "R" else 1.0
		var want: Transform3D = to_skel * (_targets[side][0] as Transform3D)
		var up := want.basis.y.normalized()
		var out := want.basis.z.normalized()
		# our hand has the fingers on +Z; a hero's grip has them on +X (ACTORS.md). Open: the palm turns up instead
		if _targets[side][1]:
			var z := up * sgn
			want.basis = Basis(out, z.cross(out), z)
		else:
			want.basis = Basis(out, up, out.cross(up))
		var grip := skel.get_bone_rest(gr) if gr >= 0 and skel.get_bone_parent(gr) == ha else Transform3D(Basis(), Vector3(0, 0.05, 0))
		var hand := want * Transform3D(grip.basis.orthonormalized(), grip.origin).affine_inverse()
		var a := skel.get_bone_global_pose(ua).origin
		var u := a.distance_to(skel.get_bone_global_pose(la).origin)
		var l := skel.get_bone_global_pose(la).origin.distance_to(skel.get_bone_global_pose(ha).origin)
		var e := _elbow(a, hand.origin, u, l, Vector3(sgn * 0.9, -0.7, -0.35))
		_aim(ua, a, e)
		_aim(la, e, hand.origin)
		skel.set_bone_global_pose(ha, hand)


## Points a bone (they run along their own +Y) from a to b, keeping its roll as near as it was.
func _aim(i: int, a: Vector3, b: Vector3) -> void:
	var g := skel.get_bone_global_pose(i)
	var q := Quaternion(g.basis.y.normalized(), (b - a).normalized())
	skel.set_bone_global_pose(i, Transform3D(Basis(q) * g.basis.orthonormalized(), a))


## The skin and colour names of a hero, for the hands of someone who only reaches in.
static func look_of(hero: String) -> Array:
	return LOOKS.get(hero, LOOKS["ping"])
