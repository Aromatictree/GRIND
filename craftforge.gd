extends "res://craftstage.gd"
## The forge and the potion bench (2026-12-28): casting a die, brewing, fusing molds, pouring a mold, recycling molds.
## set_<kind>() puts the props on stage once, pose_<kind>() places everything for the moment t.

const M := 0.8               # size of the big mold, the jug and the resin box
const V := 0.86              # mortar and flask
const PR := 0.74             # the press
const PZ := 0.8              # stove and pot while recycling
const JUG_GRIP := Vector3(-4.75, 4.7, 0)
const KNOCKS := [1.92, 2.1, 2.28]
var _die: RigidBody3D
var _die_mesh: MeshInstance3D
var _die_mat: Material
var _die_fill: ShaderMaterial
var _die_face := Basis()     # turns the best number to the camera
var _tray: Node3D
var _tray_dice: Array = []
var _liquid: ShaderMaterial
var _top := MeshInstance3D.new()   # the potion's surface inside the flask
var _bits: Array = []        # brew: [node, id, hand, start, home]; fuse, mold, melt: the small pieces
var _press: Array = []       # frame, plate, lever
var _big_ghost: Node3D
var _ring := MeshInstance3D.new()
var _badge: Node3D
var _fills: Array = []       # what is in the pot, and in the bowl


func _face_count(mold: String) -> int:
	if guild:
		return int(guild.call("faces", mold))
	return 100 if mold == "d%" else int(mold.trim_prefix("d"))


## A pale die floating in a mold's cavity, so you can see which size the mold makes.
func _ghost(mold: String) -> Node3D:
	var d := Dice3D.make(_face_count(mold), 1.9, Color("e9eef7"), Color("39404d"))
	d.freeze = true
	d.basis = Basis(Vector3.RIGHT, -0.2) * _best_face(d)
	var m := _mat(Color("f3ecdc"), 0.3)
	m.emission_enabled = true
	m.emission = Color("ffe9b0") * 0.25
	(d.find_children("*", "MeshInstance3D", false, false)[0] as MeshInstance3D).material_override = m
	d.position = Vector3(0, 3.7, 0)
	return d


## A whole small mold with its die inside, as one thing.
func _mini(mold: String, s: float) -> Node3D:
	var g := Node3D.new()
	for n in ["MoldL", "MoldR", "MoldFunnel"]:
		var d: Node3D = P[n].duplicate()
		d.visible = true
		g.add_child(d)
	g.add_child(_ghost(mold))
	g.scale = Vector3.ONE * s
	_vp.add_child(g)
	return g


## Which way to hold a die so its highest number faces the camera, upright.
static func _best_face(d: Node3D) -> Basis:
	var best := -1
	var out := Basis()
	for l: Label3D in d.find_children("*", "Label3D", false, false):
		var n := int(l.text.trim_suffix("."))
		if n > best:
			best = n
			out = l.transform.basis.orthonormalized().inverse()
	return out


# ---------- a die ----------

func set_die() -> void:
	_col = Color(str(guild.ITEMS.get(str(info.get("pig", "")), ["", "", "", "C0C0C0"])[3])) if guild else Color("2f7de1")
	for n in ["Jug", "MoldL", "MoldR", "MoldFunnel"]:
		P[n].visible = true
		P[n].scale = Vector3.ONE * M
	_die = _new_die(1.65)
	_die_mesh = _die.find_children("*", "MeshInstance3D", false, false)[0]
	_die_mat = _die_mesh.material_override
	_die_fill = _fill_mat(RESIN, 0.0)
	_die_face = _best_face(_die)
	var n := int(info.get("count", 1))
	if n > 1:
		_tray = _tool("DiceTray", 0.72)
		for k in mini(n, 8):
			var d := _new_die(0.88)
			d.basis = Basis.from_euler(Vector3(-0.9, 0.35 * (k % 3) - 0.3, 0)) * _best_face(d)
			_tray_dice.append(d)


func _new_die(r: float) -> RigidBody3D:
	var ink := Color.WHITE if _col.get_luminance() < 0.6 else Color(0.08, 0.08, 0.1)
	var d := Dice3D.make(_face_count(str(info.get("mold", "d6"))), r, _col, ink)
	d.freeze = true
	preload("res://dicelook.gd").apply(d, str(info.get("pig", "")))   # the pigment's fancy look
	_vp.add_child(d)
	return d


## 4.6 s: brace the mold, tip the jug, let it set, pull it apart, catch the die, show it.
func pose_die() -> void:
	_shot(Vector3(0.4, 8.5, 0), 26.0, 20.5)
	_close_in(_k(3.4, 4.4, t), Vector3(1.2, 7.6, 0), 24.5, 17.0)
	_begin()
	var mold := Vector3(0.6, 0, 0.4)
	var spot := mold + Vector3(0, 3.7 * M, 0)
	var top := mold + Vector3(0, 9.0 * M, 0)
	# the jug
	var jug: Node3D = P["Jug"]
	var lip := (P["JugLip"] as Node3D).position
	var lift := _io(0.28, 0.75, 1.75, 2.15, t)
	_tip(jug, lip, (Vector3(-7.9, 0, 0.2) + lip * M).lerp(top + Vector3(-0.9, 2.3, 0.1), lift), 1.12 * _io(0.6, 0.95, 1.6, 1.85, t))
	var fill := _lin(0.98, 1.7, t)
	_pour(jug.transform * lip, top.lerp(spot + Vector3(0, lerpf(-1.5, 1.5, fill), 0), _k(0.92, 1.02, t)), RESIN.lerp(_col, 0.25), _io(0.88, 1.0, 1.62, 1.74, t), 0.3)
	# the mold, clear, filling from the bottom; it sets; the halves come apart and lie down
	var opened := _k(2.45, 2.85, t)
	_die_fill.set_shader_parameter("fill_y", lerpf(spot.y - 1.8, spot.y + 1.8, fill) if t > 0.98 else -100.0)
	_die_fill.set_shader_parameter("col", RESIN.lerp(_col, _k(1.3, 2.35, t)))
	_die_fill.set_shader_parameter("glow", 0.4 * _k(1.9, 2.3, t))
	var shaking := 0.0 if calm else sin(t * 48.0) * 0.05 * _io(2.25, 2.4, 2.45, 2.5, t)
	for side in [["MoldL", -1.0], ["MoldR", 1.0]]:
		var x: float = side[1]
		_put(P[side[0]], mold + Vector3(x * opened * 3.9 + shaking, 0.75 * sin(opened * PI), -opened), Vector3(0, 0, -x * 0.12 * sin(opened * PI)))
	_put(P["MoldFunnel"], mold + Vector3(-3.9 * opened + shaking, 0.75 * sin(opened * PI), -opened))
	# hands: the left braces the mold from the start, the right works the jug
	_grab("L", _io(0.0, 0.3, 2.86, 3.1, t), P["MoldR"], Vector3(3.9, 4.6, 0.6), Vector3.LEFT, Vector3(0, 0.25, 1), true)
	_grab("R", _io(0.02, 0.28, 2.12, 2.3, t), jug, JUG_GRIP, Vector3.UP, Vector3(0.6, 0, 1))
	_grab("R", _io(2.18, 2.4, 2.86, 3.05, t), P["MoldL"], Vector3(-3.9, 4.6, 0.6), Vector3.RIGHT, Vector3(0, 0.25, 1), true)
	# the die jumps out and is caught in the open right hand, then held up with its best number to you
	var palm: Vector3 = _keys(t, [[2.9, Vector3(0.2, 2.6, 2.6)], [3.3, Vector3(-0.6, 5.2, 3.6)], [3.42, Vector3(-0.6, 4.6, 3.6)], [3.85, Vector3(-0.4, 4.9, 4.4)]])
	_grab("R", _k(2.88, 3.2, t), null, palm, Vector3.UP, Vector3(0.25, 0, 1), true)
	var hop := _lin(2.72, 3.36, t)
	var out := t >= 2.72
	_die_mesh.material_override = _die_mat if out else _die_fill
	if _hit(2.72):
		_spark(spot)
	for l: Label3D in _die.find_children("*", "Label3D", false, false):
		l.visible = out
	if _die.has_meta("eye"):
		(_die.get_meta("eye") as Node3D).visible = out
	_die.position = spot.lerp(palm + Vector3(0, 1.55, 0.1), hop) + Vector3(0, sin(hop * PI) * 4.6, 0)
	var show := _k(3.36, 3.8, t)
	var facing := Basis(Vector3.RIGHT, -0.26) * Basis(Vector3.UP, 0.0 if calm else sin(t * 1.3) * 0.12) * _die_face
	var spin := Basis.from_euler(Vector3(hop * TAU, hop * PI, 0.0))
	_die.basis = Basis(Quaternion(spin.orthonormalized()).slerp(Quaternion(facing.orthonormalized()), show)).scaled(Vector3.ONE * (1.0 + 0.35 * show))
	if _tray:   # one cast shown; the rest come in on a tray
		_put(_tray, Vector3(lerpf(20.0, 7.8, _k(3.35, 3.95, t)), 0, 3.0))
		for k in _tray_dice.size():
			_tray_dice[k].position = _tray.position + Vector3((k % 4 - 1.5) * 1.72, 1.25, -0.85 + floorf(k / 4.0) * 1.75)
		_grab("L", _k(3.1, 3.4, t), _tray, Vector3(2.0, 1.7, -3.9), Vector3.UP, Vector3.BACK, true)
	else:
		_grab("L", _k(3.2, 3.6, t), null, Vector3(3.6, 4.6, 3.0), Vector3(-0.35, 1, 0.1), Vector3(-0.2, 0, 1), true)
	worker.look(spot.lerp(_die.position, _k(2.7, 2.9, t)))
	worker.lean(Vector3(0, 0, 1.2 * _io(0.5, 1.0, 1.9, 2.3, t)))
	worker.mood("joy" if t > 3.36 else ("work" if t > 2.2 and t < 2.75 else "ok"))
	_flash.position = palm + Vector3(0, 5, 5)
	_flash.light_energy = 0.0 if calm else 1.4 * _io(3.36, 3.5, 3.5, 4.2, t)
	_sound("thud", 2.5)
	_sound("exp", 3.4)
	_finish()


# ---------- a potion ----------

func set_brew() -> void:
	_col = Color(str(info.get("col", "e0405f")))
	for n in ["Mortar", "MortarPaste", "Pestle", "Flask", "FlaskLiquid", "Cork", "FlaskLabel", "CorkWax"]:
		P[n].visible = true
		P[n].scale = Vector3.ONE * V
	_liquid = _fill_mat(_col, 0.15)
	(P["FlaskLiquid"] as MeshInstance3D).material_override = _liquid
	(P["FlaskLiquid"] as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_liquid.set_shader_parameter("solid_back", false)
	var cm := CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.0
	cm.height = 0.05
	_top.mesh = cm
	var tm := _mat(_col.lightened(0.18), 0.05)
	tm.emission_enabled = true
	tm.emission = _col * 0.2
	_top.material_override = tm
	_top.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vp.add_child(_top)
	var ids: Array = (info.get("need", {"mushroom": 1, "herb": 1}) as Dictionary).keys()   # exactly what the recipe names
	var jar := ids.filter(func(id): return id in ["water", "honey"])
	var free := 0.05   # when the right hand is free again
	for i in mini(ids.size(), 3):
		var side := "R" if i != 1 or not jar.is_empty() else "L"
		var from := 0.03 + i * 0.27
		if not jar.is_empty():   # the left hand sees to the jar, which has to go back; the right one does the rest
			side = "L" if ids[i] in jar else "R"
			from = 0.03 if side == "L" else free
			free += 0.42 if side == "R" else 0.0
		var n := _ingredient(ids[i])
		n.set_meta("s", n.scale.x)
		_bits.append([n, ids[i], side, from, Vector3(-0.6 + i * 2.5 - (ids.size() - 2) * 1.0, 0.0, 4.2)])
	_badge = _tool("StarCandy", 0.5)
	(_badge as MeshInstance3D).material_override = _mat(_col, 0.4)


## 4.8 s: the recipe's own ingredients go in, are ground to a paste, poured, corked and labelled.
func pose_brew() -> void:
	_shot(Vector3(0.7, 8.4, 0), 27.0, 20.5)
	_close_in(_k(3.7, 4.6, t), Vector3(1.6, 7.3, 0), 23.0, 17.5)
	_begin(0.4)
	var mortar: Node3D = P["Mortar"]
	var home := Vector3(-5.2, 0, 0.8)
	var fpos := Vector3(6.6, 0, 0.8)
	var rim := Vector3(5.1, 5.0, 0)
	# the mortar: at home, then lifted over the flask and tipped
	_tip(mortar, rim, (home + rim * V).lerp(fpos + Vector3(-0.75, 9.8, 0), _io(2.35, 2.8, 3.45, 3.8, t)), _io(2.65, 2.92, 3.38, 3.6, t) * 1.12)
	# ingredients: the hands take turns, right first
	var grind := _lin(1.2, 2.2, t)
	var mix := Color(0, 0, 0)
	for i in _bits.size():
		var n: Node3D = _bits[i][0]
		var id: String = _bits[i][1]
		var a: float = _bits[i][3]
		var up := _k(a + 0.14, a + 0.44, t)
		var spot: Vector3 = _bits[i][4]
		var pours: bool = id in ["water", "honey"]   # comes in a jar: tipped in, and the jar goes back
		var at := spot.lerp(home + Vector3(0.6 - i * 0.9, 6.6, 0.4), up) + Vector3(0, sin(up * PI) * 1.6, 0)
		var s: float = n.get_meta("s")
		var late := 0.24 if pours else 0.0
		if pours:
			at = at.lerp(spot, _k(a + 0.62, a + 0.85, t))
			_put(n, at, Vector3(0, 0, 2.0 * _io(a + 0.36, a + 0.48, a + 0.6, a + 0.72, t)), s)
		else:
			var drop := _lin(a + 0.46, a + 0.62, t)
			at = at.lerp(home + Vector3(0.9 - i * 0.9, 1.9, 0.3), drop * drop)
			_put(n, at, Vector3(0.2 * up, 0, 0.5 * up), s * (1.0 - 0.97 * _k(0.0, 0.7, grind)))
			n.visible = grind < 0.7
		_grab(_bits[i][2], _io(a, a + 0.14, a + 0.46 + late, a + 0.64 + late, t), null, at + Vector3(0, 1.5 * s, -0.35), Vector3(0.3, 1, 0), Vector3.BACK)
		mix += _ingredient_color(id) * (1.0 / _bits.size())
	# the paste grows while the pestle works and leaves with the pour
	var out := _lin(2.9, 3.4, t)
	var paste: Node3D = P["MortarPaste"]
	paste.transform = mortar.transform * Transform3D(Basis.from_scale(Vector3(1.0, maxf(0.05, _k(0.0, 0.8, grind) * (1.0 - out * 0.9)), 1.0)), Vector3.ZERO)
	paste.visible = grind > 0.03 and out < 0.98
	((paste as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = mix.lerp(_col, _k(0.25, 0.95, grind))
	# the pestle: the wrist leads it round, the tip rolls along the bowl
	var pestle: Node3D = P["Pestle"]
	var pin := _io(0.9, 1.18, 2.2, 2.42, t)
	var a2 := (t - 1.18) * (8.0 if calm else 15.0)
	var turn := Vector3(cos(a2), 0, sin(a2)) * _io(1.1, 1.3, 2.15, 2.25, t)
	var laid := Transform3D(Basis(Quaternion(Vector3.UP, Vector3(-0.35, 0.09, 1).normalized())), Vector3(-10.9, 0.95, -1.0))
	var work := Transform3D(Basis(Quaternion(Vector3.UP, Vector3(-turn.x * 0.42 - 0.12, 1.0, -turn.z * 0.42 - 0.25).normalized())), home + Vector3(turn.x * 1.5, 1.55 + absf(sin(a2)) * 0.25, turn.z * 1.3))
	var pt := laid.interpolate_with(work, pin)
	pt.origin.y += sin(pin * PI) * 3.4
	pestle.transform = Transform3D(pt.basis * Basis.from_scale(Vector3.ONE * V), pt.origin)
	_grab("R", _io(0.86, 0.98, 2.38, 2.5, t), pestle, Vector3(0, 7.6, 0), Vector3.UP, Vector3(0.4, 0, 1))
	_grab("L", _io(1.02, 1.2, 2.15, 2.3, t), mortar, Vector3(4.2, 4.9, -2.6), Vector3(0.5, 1, 0), Vector3(-1, 0, 0.6))
	# both hands lift the mortar
	_grab("R", _io(2.4, 2.55, 3.72, 3.9, t), mortar, Vector3(-5.2, 3.2, 0.9), Vector3.UP, Vector3(0.7, 0, 1))
	_grab("L", _io(2.28, 2.45, 3.62, 3.75, t), mortar, Vector3(1.6, 0.3, 3.4), Vector3(0, 0.2, 1), Vector3(-0.2, -0.9, 0.4), true)
	# the flask fills; the stream goes down its neck to the liquid
	var lvl := lerpf(0.2, 5.6, _lin(2.98, 3.5, t))
	_pour(mortar.transform * rim, fpos + Vector3(0, maxf(lvl, 0.6) * V, 0), _col, _io(2.86, 2.98, 3.36, 3.48, t), 0.26)
	for n in ["Flask", "FlaskLiquid"]:
		_put(P[n], fpos)
	_liquid.set_shader_parameter("fill_y", lvl * V if lvl > 0.25 else -100.0)
	var rr := _flask_r(lvl) * 0.985 * V
	_top.position = fpos + Vector3(0, lvl * V, 0)
	_top.scale = Vector3(rr, 1, rr)
	_top.visible = lvl > 0.45
	_bubbles.position = fpos + Vector3(0, 2.4, 0)
	_bubbles.emitting = lvl > 3.0 and not calm
	((_bubbles.mesh as SphereMesh).material as StandardMaterial3D).albedo_color = Color(_col.lightened(0.6), 0.8)
	_glow.position = fpos + Vector3(0, 2.6, 2.0)
	_glow.light_color = _col
	_glow.light_energy = 1.3 * _k(3.1, 3.7, t)
	# the cork: from the bench into the neck, with a push
	var ck := _k(3.66, 3.98, t)
	var lying := Transform3D(Basis(Vector3(0, 0, 1), 1.45), Vector3(19.0, 0.55, 3.2))
	var ct := lying.interpolate_with(Transform3D(Basis(), fpos + Vector3(0, 1.1 * (1.0 - _k(3.98, 4.1, t)), 0)), ck)
	ct.origin.y += sin(ck * PI) * 2.0
	P["Cork"].transform = Transform3D(ct.basis * Basis.from_scale(Vector3.ONE * V), ct.origin)
	P["CorkWax"].transform = P["Cork"].transform
	_grab("L", _io(3.6, 3.72, 4.14, 4.35, t), P["Cork"], Vector3(0, 10.6, -0.3), Vector3.UP, Vector3(-0.4, 0, 1))
	# the label: the right hand smooths it on
	var lab := _k(4.0, 4.22, t)
	_grab("R", _io(3.9, 4.12, 4.3, 4.55, t), null, fpos + Vector3(-1.0 + lab * 1.6, 2.7, 4.5), Vector3(0, 0, -1), Vector3(0.7, 0.5, 0), true)
	_grab("R", _k(4.4, 4.6, t), mortar, Vector3(4.4, 5.1, -2.4), Vector3(0.6, 0.2, 1), Vector3(-0.3, -1, 0.2))   # done: a hand on the rim
	P["FlaskLabel"].visible = lab > 0.15
	P["FlaskLabel"].transform = Transform3D(Basis.from_scale(Vector3(V * 1.005, V * 2.4, V * 1.005)), fpos + Vector3(0, -4.34 * V, 0))
	_badge.visible = lab > 0.6
	_badge.transform = Transform3D(Basis(Vector3.RIGHT, PI / 2) * Basis.from_scale(Vector3(0.52, 0.12, 0.52)), fpos + Vector3(0, 3.12 * V, 3.62 * V))
	if _hit(4.3):
		_spark(fpos + Vector3(0, 5, 2))
	_sound("crunch", 1.3)
	_sound("crunch", 1.75)
	_sound("thud", 4.08)
	_sound("heal", 4.35)
	worker.look(home.lerp(fpos, _k(2.4, 2.9, t)) + Vector3(0, 3, 0))
	worker.lean(Vector3(lerpf(-0.6, 0.9, _k(2.3, 2.8, t)), 0, 0.8) * _io(0.1, 0.4, 4.2, 4.6, t))
	worker.mood("joy" if t > 4.25 else ("work" if t > 1.1 and t < 2.3 else "ok"))
	_finish()


# ---------- three molds become a bigger one ----------

func set_fuse() -> void:
	_press = [_tool("Press", PR), _tool("PressPlate", PR), _tool("PressLever", PR)]
	for k in 4:   # three to press, and one more for beside the result, to compare
		_bits.append(_mini(str(info.get("from", "d6")), 0.29))
	_big_ghost = _mini(str(info.get("to", "d8")), 0.52)
	var tm := TorusMesh.new()
	tm.inner_radius = 0.92
	tm.outer_radius = 1.0
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	tm.material = m
	_ring.mesh = tm
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vp.add_child(_ring)


## 3 s: three molds go into the press, one pull of the lever, a short flash, and the bigger mold beside a small one.
func pose_fuse() -> void:
	_shot(Vector3(1.0, 8.2, 0), 26.0, 20.0)
	_close_in(_k(2.0, 2.7, t), Vector3(0.6, 5.7, 0), 23.0, 17.5)
	_begin(1.0)
	var bed := 1.85 * PR
	var at := Vector3(0, 0, 0.2)
	_put(_press[0], at)
	for k in 3:   # loading: right, left, right
		var a: float = [0.0, 0.14, 0.4][k]
		var from: Vector3 = [Vector3(-7.6, 0, 3.4), Vector3(7.6, 0, 3.4), Vector3(-10.2, 0, 2.2)][k]
		var go := _k(a + 0.1, a + 0.36, t)
		var n: Node3D = _bits[k]
		_put(n, from.lerp(at + Vector3([-2.15, 2.15, 0.0][k], bed, 0.6), go) + Vector3(0, sin(go * PI) * 1.8, sin(go * PI) * 1.5), Vector3.ZERO, 0.29)
		n.visible = t < 1.36
		_grab(["R", "L", "R"][k], _io(a, a + 0.1, a + 0.37, a + 0.5, t), n, Vector3(0, 6.6, -1.6), Vector3.UP, Vector3.BACK)
	# one stroke of the lever
	var pull := _io(0.98, 1.34, 1.5, 1.82, t)
	var lever: Node3D = _press[2]
	lever.transform = Transform3D(Basis(Vector3(0, 0, 1), lerpf(0.5, -0.5, pull)) * Basis.from_scale(Vector3.ONE * PR), at + Vector3(6.3, 12.2, 0) * PR)
	_put(_press[1], at + Vector3(0, lerpf(6.4, bed + 0.7, pull), 0))
	if t < 1.36 and pull > 0.6:
		for k in 3:
			(_bits[k] as Node3D).scale.y = 0.29 * (1.0 - 0.72 * _lin(0.6, 1.0, pull))
	_grab("L", _io(0.72, 0.92, 1.8, 1.96, t), lever, Vector3(8.6, 0, 1.6), Vector3.LEFT, Vector3(0, -0.4, 1))
	_grab("R", _io(1.0, 1.15, 1.5, 1.72, t), _press[0], Vector3(-5.2, 8.2, 0.2), Vector3.UP, Vector3(0.5, 0, 1))
	# the new mold: lifted out and set down in front, next to a small one
	var big := _big_ghost
	var takeout := _k(1.86, 2.3, t)
	big.visible = t >= 1.36
	_put(big, (at + Vector3(0, bed, 0.6)).lerp(Vector3(2.6, 0, 4.9), takeout) + Vector3(0, sin(takeout * PI) * 1.4, 0), Vector3(0, 0.0 if calm else sin(maxf(0.0, t - 2.4) * 1.4) * 0.25, 0), minf(lerpf(0.40, 0.56, takeout), maxf(0.05, ((_press[1] as Node3D).position.y - bed - 0.1) / 9.3) if t < 1.86 else 1.0))   # it grows as the plate lifts off
	_grab("R", _io(1.7, 1.86, 2.3, 2.5, t), big, Vector3(-4.0, 3.6, 0), Vector3.RIGHT, Vector3(0, 0.1, 1), true)
	_grab("L", _io(1.84, 1.95, 2.3, 2.5, t), big, Vector3(4.0, 3.6, 0), Vector3.LEFT, Vector3(0, 0.1, 1), true)
	var small: Node3D = _bits[3]
	small.visible = t > 2.25
	_put(small, Vector3(-3.2, 0, 4.9), Vector3.ZERO, 0.29 * maxf(0.02, _back(2.25, 2.5, t)))
	# the flash, once
	var wave := _lin(1.36, 1.8, t)
	_ring.visible = wave > 0.0 and wave < 1.0 and not calm
	_ring.position = at + Vector3(0, bed + 0.2, 0.4)
	_ring.scale = Vector3.ONE * (1.5 + wave * 8.0)
	((_ring.mesh as TorusMesh).material as StandardMaterial3D).albedo_color = Color(1.0, 0.9, 0.55, 0.8 * (1.0 - wave))
	_flash.position = at + Vector3(0, 4, 5)
	_flash.light_energy = 0.0 if calm else 4.0 * _io(1.28, 1.36, 1.38, 1.7, t)
	if _hit(1.38):
		_spark(at + Vector3(0, 3, 2))
	_sound("thud", 1.34)
	_sound("exp", 2.3)
	worker.look(at + Vector3(0, 3, 2) if t < 1.9 else big.position + Vector3(0, 2, 0))
	worker.lean(Vector3(0.6 * pull, -0.5 * pull, 0.8))
	worker.mood("work" if t > 0.95 and t < 1.4 else ("joy" if t > 2.2 else "ok"))
	_finish()


# ---------- pouring a d6 mold ----------

func set_mold() -> void:
	for n in ["Jug", "ResinBox", "ResinBoxFill", "MoldL", "MoldR", "MoldFunnel"]:
		P[n].visible = true
		P[n].scale = Vector3.ONE * M
	_big_ghost = _ghost("d6")
	_big_ghost.scale = Vector3.ONE * M * 0.95
	_vp.add_child(_big_ghost)
	for k in 5:   # the bubbles that are tapped out
		var b := MeshInstance3D.new()
		b.mesh = Worker._ball(0.34)
		b.material_override = _mat(Color("fffaf0"), 0.1, 0.0, 0.75)
		_vp.add_child(b)
		_bits.append(b)


## 3.9 s: hold the box, pour, knock the bubbles out, lift the mold and try it on the bench.
func pose_mold() -> void:
	_shot(Vector3(0.8, 8.3, 0), 26.0, 20.0)
	_close_in(_k(2.9, 3.7, t), Vector3(1.8, 6.6, 0), 24.0, 19.0)
	_begin(3.2 * _k(2.8, 3.16, t))
	var box_at := Vector3(-0.4, 0, 1.0)
	var jug: Node3D = P["Jug"]
	var lip := (P["JugLip"] as Node3D).position
	_tip(jug, lip, (Vector3(-8.6, 0, 0.0) + lip * M).lerp(box_at + Vector3(-1.3, 7.4, 0), _io(0.26, 0.6, 1.4, 1.72, t)), 1.12 * _io(0.48, 0.78, 1.28, 1.5, t))
	var full := _lin(0.85, 1.4, t)
	_pour(jug.transform * lip, box_at + Vector3(0.2, 0.7 + 2.7 * full, 0), RESIN, _io(0.72, 0.85, 1.3, 1.42, t), 0.36)
	# three knocks on the side; the box jumps a little each time and bubbles come up and pop
	var away := 9.0   # how far the fist is drawn back
	var jolt := 0.0
	for a in KNOCKS:
		away = minf(away, absf(t - a) / 0.09)
		if t >= a:
			jolt = maxf(jolt, 1.0 - _lin(a, a + 0.12, t)) if t < a + 0.12 else 0.0
		_sound("thud", a)
	var box: Node3D = P["ResinBox"]
	_put(box, box_at + Vector3(0.0 if calm else 0.18 * jolt, 0, 0))
	var fill: MeshInstance3D = P["ResinBoxFill"]
	fill.transform = Transform3D(Basis.from_scale(Vector3(M, M * maxf(0.02, full), M)), box.position + Vector3(0, 0.5 * M, 0))
	fill.visible = full > 0.01 and t < 2.56
	(fill.material_override as StandardMaterial3D).albedo_color = RESIN.lerp(Color("bfe3ff"), _k(2.0, 2.5, t))
	for k in _bits.size():
		var a := 1.55 + k * 0.17
		var u := _lin(a, a + 0.42, t)
		var b: Node3D = _bits[k]
		b.visible = u > 0.0 and u < 1.0
		_put(b, box.position + Vector3(sin(k * 2.4) * 2.0, 3.5 + 0.35 * u, cos(k * 2.4) * 1.7), Vector3.ZERO, sin(u * PI) * (0.8 + 0.15 * k))
	# out of the box, over to the free side, and a squeeze to see that it opens
	var over := _k(2.82, 3.16, t)
	var land := Vector3(7.3, 0, 2.6)
	var base := (box_at + Vector3(0, 0.4 + 4.4 * _k(2.56, 2.86, t), 0)).lerp(land, over) + Vector3(0, sin(over * PI) + (1.0 - _bounce(3.1, 3.3, t)) * 0.7 * over, 0)
	var gap := _io(3.34, 3.5, 3.58, 3.74, t)
	for x in [["MoldL", -1.0], ["MoldR", 1.0]]:
		P[x[0]].visible = t >= 2.56
		_put(P[x[0]], base + Vector3(x[1] * gap, 0, 0), Vector3(0, 0, -x[1] * 0.1 * gap))
	P["MoldFunnel"].visible = t >= 2.56
	_put(P["MoldFunnel"], base + Vector3(-gap, 0, 0))
	_big_ghost.visible = t >= 2.56
	_big_ghost.position = base + Vector3(0, 3.7 * M, 0)
	# hands
	_grab("L", _io(0.0, 0.26, 2.3, 2.44, t), box, Vector3(4.75, 2.9, 0.4), Vector3.LEFT, Vector3(0, 0.2, 1), true)
	_grab("R", _io(0.02, 0.26, 1.7, 1.84, t), jug, JUG_GRIP, Vector3.UP, Vector3(0.6, 0, 1))
	_grab("R", _io(1.76, 1.88, 2.34, 2.46, t), null, box_at + Vector3(-4.7 - 1.7 * clampf(away, 0.0, 1.0), 2.4, 0.9), Vector3.UP, Vector3(1, 0, 0.4))
	_grab("R", _io(2.42, 2.56, 3.76, 3.88, t), P["MoldL"], Vector3(-3.9, 5.4, 0.2), Vector3.RIGHT, Vector3(0, 0.1, 1), true)
	_grab("L", _io(2.42, 2.56, 3.76, 3.88, t), P["MoldR"], Vector3(3.9, 5.4, 0.2), Vector3.LEFT, Vector3(0, 0.1, 1), true)
	_grab("R", _k(3.8, 3.9, t), null, land + Vector3(-4.2, 2.2, 1.2), Vector3(1, 0.3, 0), Vector3(0.1, 0.1, 1), true)
	if _hit(3.72):
		_spark(land + Vector3(0, 5, 2))
	_sound("thud", 3.2)
	_sound("exp", 3.72)
	worker.look(box_at + Vector3(0, 3, 0) if t < 2.7 else base + Vector3(0, 3, 0))
	worker.lean(Vector3(0, 0, _io(0.4, 0.8, 2.3, 2.6, t)))
	worker.mood("joy" if t > 3.7 else ("work" if t > 1.8 and t < 2.9 else "ok"))
	_finish()


# ---------- recycling spare molds ----------

func set_melt() -> void:
	for n in ["Stove", "StoveFire", "Pot", "Bowl"]:
		P[n].visible = true
		P[n].scale = Vector3.ONE * (1.35 if n.begins_with("Bowl") else PZ)
	_fills = [_liquid_in("pot", PZ, RESIN), _liquid_in("bowl", 1.35, RESIN)]
	var out: Array = []
	for size in ["d4", "d6"]:
		for k in int((info.get("left", {}) as Dictionary).get(size, info.get("keep", 3))) if int(info.get(size, 0)) > 0 else 0:   # the ones that stay
			if k < 3:
				var n := _mini(size, 0.24)
				n.set_meta("stay", Vector3(-13.2 + k * 2.1, 0, 0.9 if size == "d4" else 3.9))
				_bits.append(n)
		for k in int(info.get(size, 0)):
			out.append(size)
	var show := mini(out.size(), 4)
	for k in show:   # up to four stand for the whole batch
		var n := _mini(out[int(float(k) * out.size() / show)], 0.24)
		n.set_meta("melts", k)
		_bits.append(n)


## 2.8 s, once for the whole batch: the kept molds stay on their side, the spare ones go into the pot, resin comes out.
func pose_melt() -> void:
	_shot(Vector3(-0.8, 7.8, 0), 28.0, 20.0)
	_close_in(_k(1.9, 2.6, t), Vector3(-0.4, 6.7, 0), 27.5, 17.5)
	_begin(1.4)
	var stove := Vector3(0.4, 0, 0.2)
	var top := 4.0 * PZ
	_put(P["Stove"], stove)
	_put(P["StoveFire"], stove + Vector3(0, top, 0))
	((P["StoveFire"] as MeshInstance3D).material_override as StandardMaterial3D).emission_energy_multiplier = 1.4
	var pot: Node3D = P["Pot"]
	var rim := (P["PotRim"] as Node3D).position
	var home := stove + Vector3(0, top + 0.05, 0)
	var bowl := Vector3(8.6, 0, 3.0)
	_tip(pot, rim, (home + rim * PZ).lerp(bowl + Vector3(-1.0, 5.2, 0), _io(1.35, 1.65, 2.2, 2.5, t)), 0.95 * _io(1.55, 1.78, 2.05, 2.25, t))
	var level := _k(0.5, 1.2, t) * (1.0 - 0.9 * _lin(1.75, 2.15, t))
	_pot_level(_fills[0], pot, 0.6 + 2.6 * level, rim, 0.95 * _io(1.55, 1.78, 2.05, 2.25, t))
	((_fills[0] as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("col", Color("bfe3ff").lerp(RESIN, _k(0.9, 1.4, t)))
	_put(P["Bowl"], bowl)
	_put(_fills[1], bowl)
	var f := _lin(1.8, 2.2, t)
	_level(_fills[1], lerpf(0.7, 2.1, f) if f > 0.0 else -100.0)
	_pour(pot.transform * rim, bowl + Vector3(0, 0.8 + 1.2 * f, 0), RESIN, _io(1.72, 1.82, 2.1, 2.2, t), 0.34)
	for n: Node3D in _bits:
		if n.has_meta("stay"):
			_put(n, n.get_meta("stay"), Vector3.ZERO, 0.24)
			continue
		var k: int = n.get_meta("melts")
		var a := 0.02 + k * 0.2
		var go := _k(a + 0.12, a + 0.42, t)
		var sink := _k(a + 0.42, a + 0.56, t)
		_put(n, Vector3(-3.4 + k * 2.2, 0, 5.2).lerp(home + Vector3(0, 4.6, 0.5), go) + Vector3(0, sin(go * PI) * 1.8 - sink * 3.4, 0), Vector3(0, 0, -0.6 * go), 0.24)
		n.visible = sink < 0.95
		_grab("R" if k % 2 == 0 else "L", _io(a, a + 0.12, a + 0.42, a + 0.5, t), n, Vector3(0, 6.8, -1.6), Vector3.UP, Vector3.BACK)
	_grab("R", _io(1.18, 1.36, 2.5, 2.65, t), pot, Vector3(-4.8, 3.5, 0), Vector3(0, 0, 1), Vector3(0.7, 0.3, 0.4))
	_grab("L", _io(1.18, 1.36, 2.5, 2.65, t), pot, Vector3(1.4, 0.2, 3.3), Vector3(0, 0.2, 1), Vector3(-0.2, -0.9, 0.4), true)
	_steam.position = home + Vector3(0, 3.6, 0)
	_steam.emitting = t > 0.6 and t < 1.4
	if _hit(2.3):
		_spark(bowl + Vector3(0, 3, 0))
	_sound("thud", 0.45)
	_sound("exp", 2.3)
	worker.look(pot.position + Vector3(0, 3, 0) if t < 2.2 else bowl)
	worker.mood("joy" if t > 2.3 else "ok")
	_finish()
