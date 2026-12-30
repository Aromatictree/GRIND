extends "res://craftforge.gd"
## The kitchen (2026-12-28): tea, soups, star candy, everything from the grill, and the fruit bowl.

const KS := 0.85             # stove, pot and kettle
const STOVE_TOP := 4.0 * KS
const LADLE_CUP := Vector3(1.55, -6.5, 0)
const BLADE := Vector3(0, -6.95, 1.39)      # the middle of the spatula's blade
var _sets: Array = []        # tea, soup: [cup or bowl, what's in it, saucer or garnish]
var _wisps: Array = []       # steam over each one
var _ladle: Node3D
var _ladle_fill: Node3D
var _soup: StandardMaterial3D
var _pot_fill: Node3D
var _food: Array = []        # grill and candy: the pieces
var _cook: Array = []        # their materials that brown
var _sugar := CPUParticles3D.new()
var _gear := {}              # platter, board, knife, spatula, ...


func _stove(at: Vector3, heat: float) -> void:
	_put(P["Stove"], at)
	_put(P["StoveFire"], at + Vector3(0, STOVE_TOP, 0))
	var flick := 1.0 if calm else 1.0 + 0.2 * sin(t * 17.0) + 0.15 * sin(t * 29.0)
	((P["StoveFire"] as MeshInstance3D).material_override as StandardMaterial3D).emission_energy_multiplier = 0.1 + heat * 1.5 * flick
	_glow.position = at + Vector3(0, 5.0, 3.0)
	_glow.light_color = Color("ff8a30")
	_glow.light_energy = heat * 1.1


func _show(names: Array, s: float) -> void:
	for n in names:
		P[n].visible = true
		P[n].scale = Vector3.ONE * s


## The guest reaches in, takes the hero's cup or bowl from the crafter and has a sip.
func _serve(n: Node3D, fill: Node3D, plate: Node3D, home: Vector3, a: float, lift_y: float, r: float, guest_x: float) -> void:
	var up := _k(a + 0.25, a + 0.6, t)
	var over := _k(a + 0.6, a + 1.0, t)
	var sip := _k(a + 1.25, a + 1.6, t)
	var give := Vector3(guest_x - 4.2, 5.0, 2.6)
	var mine := Vector3(guest_x - 0.4, 6.2, 0.2)
	var at := home.lerp(Vector3(home.x + 2.0, 4.6, 3.2), up).lerp(give, over).lerp(mine, sip)
	if plate:
		_put(plate, at)
	_put(n, at + Vector3(0, lift_y, 0), Vector3(0, -0.6 if plate else 0.0, 0))
	_put(fill, at + Vector3(0, lift_y, 0))
	var low := Vector3(0, 0.55, 0)
	var held := 1.0 - _k(a + 1.02, a + 1.25, t)
	_grab("R", _k(a, a + 0.25, t) * held, null, at + low + Vector3(-r, 0.2, 0.3), Vector3(0.5, 1, 0), Vector3(0.5, 0, 1), true)
	_grab("L", _k(a, a + 0.25, t) * held, null, at + low + Vector3(r * 0.5, -0.1, -r * 0.6), Vector3(0, 1, 0), Vector3(-0.3, 0, 1), true)
	var took := _k(a + 0.72, a + 1.0, t)
	_grab("gL", took, null, at + low + Vector3(r, 0.2, 0.2), Vector3(-0.5, 1, 0), Vector3(-0.4, 0, 1), true)
	_grab("gR", _k(a + 0.95, a + 1.2, t), null, at + low + Vector3(-r, 0.2, 0.2), Vector3(0.5, 1, 0), Vector3(0.4, 0, 1), true)
	guest.look(at)
	guest.mood("joy" if t > a + 1.0 else "ok")


# ---------- tea ----------

func set_tea() -> void:
	_col = Color(str(info.get("col", "3e8fc0")))
	_show(["Stove", "StoveFire", "Kettle", "KettleLid"], KS)
	_call_guest()
	for k in 3:
		var fill := _liquid_in("cup", 1.2, _col, 0.14)
		_sets.append([_copy("Cup", 1.2), fill, _copy("Saucer", 0.84)])
		var w := _make_steam()
		w.amount = 14
		w.scale_amount_max = 0.6
		w.scale_amount_min = 0.4
		_wisps.append(w)
	var ids: Array = (info.get("need", {"blueleaf": 1}) as Dictionary).keys()
	_bits.append([_ingredient(ids[0]), ids[0]])


const CUPS := [Vector3(0.4, 0, 3.6), Vector3(5.6, 0, 3.6), Vector3(10.8, 0, 3.6)]

## 10 s: the leaves go in, the kettle sings, two hands on its handle for one good cup, two quick ones, and one is handed over.
func pose_tea() -> void:
	_shot(Vector3(0.4, 8.3, 0), 29.0, 20.5)
	_close_in(_k(7.6, 9.0, t), Vector3(4.4, 8.0, 0), 24.0, 19.5)
	var gx := lerpf(26.0, 10.4, _k(7.0, 7.7, t))
	_begin(_keys(t, [[0.0, -2.6], [2.8, -2.6], [3.4, -1.0], [5.2, -1.0], [6.4, 3.4], [7.0, 3.4], [7.5, -1.6]]), gx)
	var stove := Vector3(-8.0, 0, -0.6)
	_stove(stove, _k(0.1, 0.9, t) * (1.0 - 0.7 * _k(7.4, 8.0, t)))
	var kettle: Node3D = P["Kettle"]
	var tip := (P["KettleTip"] as Node3D).position
	var home := stove + Vector3(0, STOVE_TOP + 0.35, 0)
	var sing := _io(1.7, 1.95, 2.45, 2.65, t)
	# where the spout goes: the hero cup slowly, the other two in one quick pass, then home
	var pours := [[3.35, 5.1], [5.6, 6.1], [6.45, 6.95]]
	var spot := func(i: int) -> Vector3: return CUPS[i] + Vector3(-0.6, 5.2, 0)
	var goal: Vector3 = _keys(t, [[2.75, home + tip * KS], [3.2, spot.call(0)], [5.2, spot.call(0)], [5.55, spot.call(1)], [6.15, spot.call(1)], [6.42, spot.call(2)], [7.0, spot.call(2)], [7.4, home + tip * KS]])
	var tilt := 0.0
	var run := 0.0
	var into := 0
	for i in 3:
		var p: Array = pours[i]
		tilt += 0.62 * _io(p[0] - 0.12, p[0] + 0.16, p[1] - 0.08, p[1] + 0.14, t)
		var r := _io(p[0] + 0.05, p[0] + 0.2, p[1] - 0.14, p[1], t)
		if r > run:
			run = r
			into = i
	goal.y += 2.7 * _io(2.9, 3.15, 7.1, 7.35, t) * (1.0 - tilt / 0.62)   # upright, its belly has to clear the cups
	_tip(kettle, tip, goal, tilt)
	kettle.position.y += 0.0 if calm else sing * 0.06 * sin(t * 60.0)
	# hands: the left lifts the lid, the right drops the leaves in; then both take the handle
	var off := _io(0.45, 0.75, 1.2, 1.5, t)
	var lid: Node3D = P["KettleLid"]
	lid.transform = kettle.transform * Transform3D(Basis(Vector3(0, 0, 1), -0.5 * off), Vector3(3.4, 1.9, 0.6) * off)
	_grab("L", _io(0.22, 0.44, 1.5, 1.68, t), lid, Vector3(0, 6.5, 0), Vector3(0, 0.3, -1), Vector3(-0.4, -0.7, 0.4))
	var leaf: Node3D = _bits[0][0]
	var lk := _k(0.25, 0.85, t)
	var fall := _lin(0.92, 1.12, t)
	_put(leaf, Vector3(-3.4, 0, 3.6).lerp(home + Vector3(-0.3, 7.6, 0.4), lk) + Vector3(0, sin(lk * PI) - 4.6 * fall * fall, 0), Vector3(0, 0, 0.5 * lk), 1.0 - 0.4 * fall)
	leaf.visible = fall < 0.95
	_grab("R", _io(0.02, 0.24, 0.94, 1.2, t), null, leaf.position + Vector3(0, 0.6, -0.3), Vector3.UP, Vector3.BACK) if fall < 0.5 else _grab("R", 1.0 - _k(0.98, 1.25, t), null, home + Vector3(-0.3, 8.0, 0.1), Vector3.UP, Vector3.BACK)
	var hold := _io(2.35, 2.7, 7.42, 7.7, t)
	_grab("R", hold, kettle, Vector3(-1.25, 6.5, 0), Vector3(1, 0.25, 0), Vector3(0, -0.4, 1))
	_grab("L", hold, kettle, Vector3(1.25, 6.5, 0), Vector3(1, -0.25, 0), Vector3(0, -0.4, 1))
	# the cups fill as the stream comes in
	for i in 3:
		var p: Array = pours[i]
		var c: Array = _sets[i]
		var f := _lin(p[0] + 0.18, p[1] - 0.04, t)
		if i > 0 or t < 7.6:
			_put(c[2], CUPS[i])
			_put(c[0], CUPS[i] + Vector3(0, 0.36, 0), Vector3(0, -0.6, 0))
			_put(c[1], CUPS[i] + Vector3(0, 0.36, 0))
		if i == 0:
			_serve(c[0], c[1], c[2], CUPS[0], 7.6, 0.36, 2.9, gx)
		var base := (c[0] as Node3D).position.y
		_level(c[1], base + lerpf(0.55, 2.15, f) if f > 0.01 else -100.0)
		(_wisps[i] as CPUParticles3D).position = (c[0] as Node3D).position + Vector3(0, 3.0, 0)
		(_wisps[i] as CPUParticles3D).emitting = f > 0.7
		if i == into and run > 0.0:
			_pour(kettle.transform * tip, CUPS[i] + Vector3(0, 0.8 + 1.7 * f, 0), _col, run, 0.3)
	if run <= 0.01:
		_no_pour()
	_steam.position = home + tip * KS
	_steam.direction = Vector3(0.6, 1.0, 0).normalized()
	_steam.emitting = t > 0.9 and t < 2.7
	_steam.initial_velocity_min = 1.6 + sing * 6.0
	_steam.initial_velocity_max = 2.8 + sing * 8.0
	worker.look(goal if t > 2.5 and t < 7.4 else (home + Vector3(0, 4, 0) if t < 2.5 else (_sets[0][0] as Node3D).position + Vector3(2.0 * _k(8.2, 8.6, t), 3.0 * _k(8.2, 8.6, t), 0)))
	worker.lean(Vector3(_keys(t, [[0.0, -0.8], [2.7, -0.8], [3.3, 0.4], [7.0, 0.4], [7.5, 0.6]]), 0, 0.9 * _io(2.9, 3.4, 7.0, 7.4, t)))
	worker.mood("oh" if sing > 0.5 else ("joy" if t > 8.5 else "ok"))
	_sound("thud", 7.4)
	_sound("heal", 8.7)
	_finish()


# ---------- soup ----------

const BOWLS := [Vector3(0.6, 0, 3.8), Vector3(6.0, 0, 3.8), Vector3(11.4, 0, 3.8)]

func set_soup() -> void:
	_col = Color(str(info.get("col", "b8553a")))
	_show(["Stove", "StoveFire", "Pot"], KS)
	_call_guest()
	_soup = _mat(_col, 0.15)
	_soup.emission_enabled = true
	_soup.emission = _col * 0.12
	_pot_fill = _liquid_in("pot", KS, _col)
	_ladle = _tool("Ladle", 0.9)
	_ladle_fill = _tool("LadleFill", 0.9)
	(_ladle_fill as MeshInstance3D).material_override = _soup
	for k in 3:
		var fill := _liquid_in("bowl", 1.08, _col)
		var green := Node3D.new()   # chopped herbs that stay on the soup
		_vp.add_child(green)
		for j in 6:
			var g := MeshInstance3D.new()
			g.mesh = Worker._ball(0.26)
			g.material_override = _mat(Color("5fb04a") if j % 2 == 0 else Color("a9d86a"), 0.6)
			g.scale = Vector3(1.2, 0.35, 0.8)
			g.position = Vector3(cos(j * 2.4) * (0.3 + 0.19 * j), 0, sin(j * 2.4) * (0.3 + 0.17 * j))
			green.add_child(g)
		_sets.append([_copy("Bowl", 1.08), fill, green])
		var w := _make_steam()
		w.amount = 14
		_wisps.append(w)
	var ids: Array = (info.get("need", {"rootveg": 1}) as Dictionary).keys().filter(func(id): return id != "water")
	for i in mini(ids.size(), 2):
		_bits.append([_ingredient(ids[i]), ids[i]])


## The ladle with its cup at a point, tipped sideways by `roll`.
func _ladle_at(at: Vector3, roll: float, leanback := 0.18) -> void:
	var b := Basis(Vector3(0, 0, 1), -roll) * Basis(Vector3.RIGHT, -leanback) * Basis.from_scale(Vector3.ONE * 0.9)
	_ladle.transform = Transform3D(b, at - b * LADLE_CUP)
	_ladle_fill.transform = _ladle.transform


## 10 s: the recipe's vegetables go in, a good stir, then the ladle: two for the first bowl, one each for the others, herbs, served.
func pose_soup() -> void:
	_shot(Vector3(0.4, 8.6, 0), 29.0, 21.0)
	_close_in(_k(7.8, 9.2, t), Vector3(4.6, 8.0, 0), 24.0, 19.5)
	var gx := lerpf(26.0, 10.4, _k(7.1, 7.8, t))
	_begin(_keys(t, [[0.0, -2.4], [5.2, -2.4], [5.8, 0.4], [6.2, 0.4], [6.7, 3.0], [7.4, 3.0], [7.8, -1.0]]), gx)
	var stove := Vector3(-6.6, 0, -1.2)
	_stove(stove, _k(0.0, 0.5, t) * (1.0 - 0.6 * _k(6.8, 7.4, t)))
	var home := stove + Vector3(0, STOVE_TOP + 0.05, 0)
	_put(P["Pot"], home)
	var left := 1.0 - 0.45 * _lin(3.2, 6.9, t)
	_pot_level(_pot_fill, P["Pot"], 3.4 * left, Vector3.UP * 4.0, 0.0)
	var top := home.y + 3.4 * KS * left
	_soup.albedo_color = Color("9cc4d8").lerp(_col, _k(0.8, 2.6, t))
	((_pot_fill as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("col", _soup.albedo_color)
	for i in _bits.size():   # in goes what the recipe names
		var n: Node3D = _bits[i][0]
		var a := 0.1 + i * 0.5
		var go := _k(a + 0.2, a + 0.65, t)
		var fall := _lin(a + 0.68, a + 0.88, t)
		_put(n, Vector3(-3.3 - 0.5 * i, 0, 3.4 + 2.0 * i).lerp(home + Vector3(1.0, 7.2, 0.4), go) + Vector3(0, sin(go * PI) * 1.2 - 4.4 * fall * fall, 0), Vector3(0, 0, 0.8 * go), 1.0)
		n.visible = fall < 0.95
		_grab("L", _io(a, a + 0.2, a + 0.68, a + 0.9, t), null, Vector3(-3.3 - 0.5 * i, 0, 3.4 + 2.0 * i).lerp(home + Vector3(1.0, 7.2, 0.4), go) + Vector3(0, sin(go * PI) * 1.2 + 1.5, -0.4), Vector3.UP, Vector3.BACK)
	# the ladle: stirring, then dip, carry, tip, back
	var a2 := t * (3.0 if calm else 4.6)
	var in_pot := home + Vector3(0.0, 0, 0.2)
	var stir := Vector3(in_pot.x + cos(a2) * 1.7, maxf(top - 0.9, home.y + 1.3), in_pot.z + sin(a2) * 1.5)
	var trips := [[2.9, 0], [4.1, 0], [5.25, 1], [6.1, 2]]   # when a dip starts, and for which bowl
	var at := stir
	var roll := 0.0
	var full := 0.0
	var run := 0.0
	var into := 0
	for tr in trips:
		var a: float = tr[0]
		var fast := 1.0 if int(tr[1]) == 0 else 0.72
		var b: Vector3 = BOWLS[tr[1]] + Vector3(-1.5, 5.0, 0)
		var dip := Vector3(in_pot.x + 0.3, maxf(top - 1.5, home.y + 1.1), in_pot.z)
		if t > a and t < a + 1.16 * fast:
			var u := (t - a) / fast
			at = _keys(u, [[0.0, stir], [0.15, dip], [0.36, dip + Vector3(0, 4.6, 0)], [0.62, b], [0.95, b], [1.16, stir if tr == trips[-1] else Vector3(in_pot.x, top + 2.4, in_pot.z)]])
			roll = 1.25 * _io(0.6, 0.74, 0.92, 1.05, u)
			full = 1.0 - _lin(0.66, 0.92, u) if u > 0.12 else 0.0
			run = _io(0.66, 0.72, 0.88, 0.95, u)
			into = tr[1]
	_ladle_at(at, roll)
	_ladle_fill.visible = full > 0.05
	_grab("R", _k(0.0, 0.2, t) * (1.0 - _k(7.05, 7.3, t)), _ladle, Vector3(0, 1.4, 0), Vector3.UP, Vector3(0.5, 0, 1))
	_grab("L", _io(1.5, 1.8, 6.6, 6.9, t), P["Pot"], Vector3(4.75, 3.5, 0), Vector3(0, 0, 1), Vector3(-0.6, 0.4, 0.4))
	if run > 0.02:
		_pour(at + _ladle.basis * Vector3(1.2, 0.5, 0), BOWLS[into] + Vector3(0, 1.0, 0), _col, run, 0.34)
	else:
		_no_pour()
	# herbs over each bowl, from the left hand
	var gar := [6.95, 7.2, 7.4]
	var pinch: Vector3 = _keys(t, [[6.9, BOWLS[0] + Vector3(0, 5.2, 0)], [7.1, BOWLS[0] + Vector3(0, 5.2, 0)], [7.24, BOWLS[1] + Vector3(0, 5.0, 0)], [7.42, BOWLS[2] + Vector3(0, 5.0, 0)]])
	_grab("L", _io(6.7, 6.92, 7.56, 7.72, t), null, pinch + Vector3(0, 0.0 if calm else sin(t * 40.0) * 0.15, 0), Vector3(0, 0.5, -1), Vector3(0, -1, 0.3))
	var fills := [[3.6, 4.95], [5.7, 5.95], [6.55, 6.8]]
	for i in 3:
		var c: Array = _sets[i]
		var f := _lin(fills[i][0], fills[i][1], t) if i > 0 else 0.5 * _lin(3.58, 3.86, t) + 0.5 * _lin(4.78, 5.06, t)
		if i > 0 or t < 7.75:
			_put(c[0], BOWLS[i])
			_put(c[1], BOWLS[i])
		if i == 0:
			_serve(c[0], c[1], null, BOWLS[0], 7.75, 0.0, 2.9, gx)
		var pos := (c[0] as Node3D).position
		var y := lerpf(0.65, 1.72, f)
		_level(c[1], pos.y + y if f > 0.01 else -100.0)
		var g := _lin(gar[i], gar[i] + 0.3, t)
		(c[2] as Node3D).visible = g > 0.0
		(c[2] as Node3D).position = pos + Vector3(0, lerpf(4.4, 1.78, g * g), 0)
		(_wisps[i] as CPUParticles3D).position = pos + Vector3(0, 2.8, 0)
		(_wisps[i] as CPUParticles3D).emitting = f > 0.6
	_steam.position = home + Vector3(0, 3.9, 0)
	_steam.emitting = t > 1.0 and t < 9.0
	_bubbles.position = Vector3(home.x, top + 0.1, home.z)
	_bubbles.emitting = t > 0.8 and t < 6.8 and not calm
	worker.look(at if t < 6.8 else (pinch if t < 7.7 else (_sets[0][0] as Node3D).position + Vector3(2.0, 3.0, 0) * _k(8.4, 8.8, t)))
	worker.lean(Vector3(_keys(t, [[0.0, -0.6], [2.9, -0.6], [3.6, 0.5], [7.6, 0.6]]), 0, 0.8 * _io(0.2, 0.5, 7.4, 7.7, t)))
	worker.mood("joy" if t > 8.7 else ("work" if t > 1.4 and t < 2.9 else "ok"))
	_sound("crunch", 0.95)
	_sound("heal", 8.8)
	_finish()


# ---------- star candy ----------

func set_candy() -> void:
	_col = Color(str(info.get("col", "cfe4ff")))
	_show(["Stove", "StoveFire", "Pot"], KS)
	_col = _col.lerp(Color("5fa8f0"), 0.4)   # deep enough to show in the light
	_pot_fill = _liquid_in("pot", KS, _col)
	_gear["spoon"] = _tool("Spoon", 0.95)
	_gear["tray"] = _tool("StarTray", 0.86)
	for k in 3:
		var c := _tool("StarCandy", 0.9)
		c.material_override = _fill_mat(_col, 0.05)
		(c.material_override as ShaderMaterial).set_shader_parameter("rough", 0.05)
		_food.append(c)
	var ids: Array = (info.get("need", {"stardust": 1, "sugar": 1}) as Dictionary).keys()
	for i in mini(ids.size(), 2):
		_bits.append([_ingredient(ids[i]), ids[i]])


## 8 s: sugar and stardust are stirred to a syrup, poured into the dark star tray, set, and tipped out into the hand.
func pose_candy() -> void:
	_shot(Vector3(0.6, 8.2, 0), 28.5, 20.5)
	_close_in(_k(6.8, 7.7, t), Vector3(2.6, 7.4, 0), 23.0, 17.5)
	_begin(_keys(t, [[0.0, -2.2], [2.2, -2.2], [2.9, 0.4], [4.9, 0.4], [5.6, 1.6]]))
	var stove := Vector3(-8.0, 0, -0.8)
	_stove(stove, _k(0.0, 0.5, t) * (1.0 - 0.8 * _k(4.8, 5.4, t)))
	var pot: Node3D = P["Pot"]
	var rim := (P["PotRim"] as Node3D).position
	var home := stove + Vector3(0, STOVE_TOP + 0.05, 0)
	var tray: Node3D = _gear["tray"]
	var tray_at := Vector3(5.6, 0, 2.8)
	var stars: Array = []
	for i in 3:
		stars.append(tray_at + Vector3((i - 1) * 4.9 * 0.86, 0.36 * 0.86, 0))
	var starts := [2.75, 3.4, 4.05]
	var spot := func(i: int) -> Vector3: return stars[i] + Vector3(-0.9, 4.0, 0)
	var goal: Vector3 = _keys(t, [[2.25, home + rim * KS], [2.68, spot.call(0)], [3.2, spot.call(0)], [3.36, spot.call(1)], [3.85, spot.call(1)], [4.0, spot.call(2)], [4.55, spot.call(2)], [5.0, home + rim * KS]])
	var tilt := 0.0
	var run := 0.0
	var into := 0
	for i in 3:
		tilt = maxf(tilt, (0.72 + 0.08 * i) * _io(starts[i] - 0.18, starts[i] + 0.05, starts[i] + 0.42, starts[i] + 0.56, t))
		var r := _io(starts[i], starts[i] + 0.08, starts[i] + 0.38, starts[i] + 0.46, t)
		if r > run:
			run = r
			into = i
	goal.y += 1.9 * _io(2.35, 2.55, 4.65, 4.9, t) * (1.0 - clampf(tilt / 0.72, 0.0, 1.0))   # upright, it has to clear the tray
	_tip(pot, rim, goal, tilt)
	var level := 0.75 * (1.0 - 0.75 * _lin(2.75, 4.5, t))
	_pot_level(_pot_fill, pot, 0.6 + 2.9 * level, rim, tilt)
	((_pot_fill as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("col", Color("fbf6ea").lerp(_col, _k(0.8, 2.0, t)))
	for i in _bits.size():
		var n: Node3D = _bits[i][0]
		var a := 0.04 + i * 0.34
		var go := _k(a + 0.14, a + 0.46, t)
		var id: String = _bits[i][1]
		var bag := id in ["sugar", "salt", "flour"]
		var from := Vector3(-4.6 + i * 1.9, 0, 5.2)
		var p := from.lerp(home + Vector3(1.6, 7.4, 0.6), go) + Vector3(0, sin(go * PI), 0)
		var fall := _lin(a + 0.5, a + 0.66, t)
		if bag:   # tipped in, and the bag goes back
			p = p.lerp(from, _k(a + 0.74, a + 1.0, t))
			_put(n, p, Vector3(0, 0, 2.1 * _io(a + 0.38, a + 0.5, a + 0.68, a + 0.8, t)), 1.0)
		else:
			_put(n, p - Vector3(0, 4.4 * fall * fall, 0), Vector3(0.6 * go, 0, 0), 1.0)
			n.visible = fall < 0.95
		_grab("L", _io(a, a + 0.14, a + (0.98 if bag else 0.5), a + (1.12 if bag else 0.62), t), null, p + Vector3(0, 1.3, -0.5), Vector3.UP, Vector3.BACK)
	# stirring with the wooden spoon
	var spoon: Node3D = _gear["spoon"]
	var a2 := t * (3.0 if calm else 6.0)
	var inpot := Transform3D(Basis(Quaternion(Vector3.UP, Vector3(-cos(a2) * 0.22, 1, -0.3 - sin(a2) * 0.2).normalized())), Vector3.ZERO)
	inpot.origin = home + Vector3(cos(a2) * 1.6, 1.4, sin(a2) * 1.4) + inpot.basis * Vector3(0, 7.2, 0)
	var laid := Transform3D(Basis(Vector3(0, 0, 1), 1.5) * Basis(Vector3.UP, 0.4), Vector3(-9.0, 0.6, 4.9))
	var st := inpot.interpolate_with(laid, _k(1.95, 2.25, t))
	spoon.transform = Transform3D(st.basis * Basis.from_scale(Vector3.ONE * 0.95), st.origin)
	_grab("R", _k(0.0, 0.25, t) * (1.0 - _k(2.2, 2.32, t)), spoon, Vector3(0, 1.2, 0), Vector3.UP, Vector3(0.5, 0, 1))
	# both hands on the pot
	_grab("R", _io(2.24, 2.4, 5.0, 5.2, t), pot, Vector3(-4.75, 3.5, 0), Vector3(0, 0, 1), Vector3(0.7, 0.3, 0.4))
	_grab("L", _io(2.12, 2.36, 4.95, 5.15, t), pot, Vector3(0.6, 0.2, 3.5), Vector3(0, 0.2, 1), Vector3(-0.2, -0.9, 0.4), true)
	if run > 0.02:
		_pour(pot.transform * rim, stars[into] + Vector3(0, 0.3, 0), _col, run, 0.3)
	else:
		_no_pour()
	# the tray: filled, set, lifted by its left end so the candies slide into the open left hand
	var up := _io(5.6, 5.95, 6.75, 7.1, t)
	var tb := Basis(Vector3(0, 0, 1), -0.62 * up)
	var pivot := Vector3(3.2, 0, 1.6)
	tray.transform = Transform3D(tb * Basis.from_scale(Vector3.ONE * 0.86), tray_at.lerp(Vector3(1.4, 7.4, 1.6), up) if up > 0.0 else tray_at)
	_grab("R", _io(5.3, 5.58, 7.12, 7.3, t), tray, Vector3(-8.3, 1.0, 0), Vector3(0.3, 0, 1), Vector3(1, 0.2, 0))
	var palm: Vector3 = _keys(t, [[5.5, Vector3(9.4, 3.0, 2.6)], [6.9, Vector3(9.4, 3.2, 2.6)], [7.5, Vector3(4.6, 5.0, 4.6)]])
	_grab("L", _k(5.45, 5.85, t), null, palm, Vector3(-0.1, 1, 0.12), Vector3(-0.2, 0, 1), true)
	for i in 3:
		var c: MeshInstance3D = _food[i]
		var f := _lin(starts[i] + 0.1, starts[i] + 0.44, t)
		var a := 6.0 + (2 - i) * 0.2
		var slide := _k(a, a + 0.38, t)
		var seat := tray.transform * (Vector3((i - 1) * 4.9, 0.4, 0))
		var rest: Vector3 = palm + [Vector3(-1.1, 1.0, 0.5), Vector3(1.1, 1.0, 0.5), Vector3(0.0, 1.5, -0.7)][i]
		var edge := tray.transform * Vector3(8.4, 1.6, 0)
		var pos := seat.lerp(edge, minf(slide * 1.6, 1.0)).lerp(rest, _k(0.55, 1.0, slide)) if slide > 0.0 else seat
		var turned := Basis(Quaternion(tb.orthonormalized()).slerp(Quaternion(Basis.from_euler(Vector3(0.75, 0.5 - 0.5 * i, 0))), slide))
		c.transform = Transform3D(turned * Basis.from_scale(Vector3.ONE * 0.86), pos)
		_level(c, 1000.0 if f >= 1.0 else (seat.y + 0.85 * f if f > 0.01 else -100.0))
		(c.material_override as ShaderMaterial).set_shader_parameter("glow", 0.05 + 0.25 * _io(4.9, 5.2, 5.3, 5.8, t))
	if _hit(5.2):
		_spark(stars[1] + Vector3(0, 1, 0))
	if _hit(7.4):
		_spark(palm + Vector3(0, 1.5, 0))
	_steam.position = home + Vector3(0, 3.8, 0)
	_steam.emitting = t > 0.8 and t < 4.4
	worker.look(home + Vector3(0, 4, 0) if t < 2.2 else (goal if t < 5.0 else (tray.position if t < 5.9 else palm)))
	worker.lean(Vector3(0, 0, 0.8 * _io(0.2, 0.6, 5.0, 5.4, t)))
	worker.mood("joy" if t > 6.7 else ("work" if t > 1.0 and t < 2.0 else "ok"))
	_sound("click", 6.4)
	_sound("exp", 7.4)
	_finish()


# ---------- the grill ----------

## How each dish is cooked: [tool model, size, how many, raw, done, what the worker does, where the food's own middle is above its foot]
const GRILL := {
	"Spiced Jerky": ["Jerky", 0.92, 3, "c9564a", "6e2c1a", "flip"],
	"Honey Bread": ["Slice", 0.95, 3, "f3e2bb", "d9983f", "slice"],
	"Burnt Toast": ["Slice", 0.95, 3, "f3e2bb", "c98a3c", "slice"],
	"Mushroom Skewer": ["Skewer", 0.95, 3, "d86a50", "8f3d24", "turn"],
	"Crab Pie": ["Pie", 1.12, 1, "f0dfb8", "cf8b3e", "pan"],
	"Crab Cakes": ["Patty", 1.0, 3, "e2bf98", "a8602f", "flip"],
	"Roast Drake": ["Drumstick", 0.95, 2, "dfa184", "80441f", "turn"],
}
const G := 0.84              # the grate


func set_toast() -> void:
	_show(["Stove", "StoveFire"], KS)
	P["Stove"].scale = Vector3(KS * 1.12, KS, KS)
	var dish := str(info.get("dish", "Burnt Toast"))
	var row: Array = GRILL.get(dish, GRILL["Burnt Toast"])
	_gear["row"] = row
	_gear["burnt"] = dish == "Burnt Toast"
	_gear["grate"] = _tool("Grate", G)
	_gear["plate"] = _tool("Board" if row[5] == "slice" else "Platter", 0.8 if row[5] == "slice" else 0.86)
	if row[5] != "turn":
		_gear["spatula"] = _tool("Spatula", 0.95)
	if row[5] == "slice":
		_gear["loaf"] = _tool("Loaf", 0.95)
		_gear["knife"] = _tool("Knife", 1.0)
	for k in int(row[2]):
		var n := _tool(row[0], row[1])
		_cook.append(_own(n, "cook"))
		if row[0] == "Slice":
			_cook.append(_own(n, "crust"))
		_food.append(n)
		if dish == "Honey Bread":
			var h := _tool("HoneyDrizzle", 0.62)
			_bits.append(h)
	_wisps = [_make_steam(), _make_steam(true)]
	(_wisps[1] as CPUParticles3D).amount = 40


## The spatula with its blade flat at a point; the handle leans back to whoever stands behind the bench.
func _spat(at: Vector3, roll: float) -> void:
	var y := Vector3(0, 0.77, -0.64)
	var b := Basis(Vector3(0, 0, 1), roll) * Basis(Vector3.RIGHT, y, Vector3.RIGHT.cross(y)) * Basis.from_scale(Vector3.ONE * 0.95)
	(_gear["spatula"] as Node3D).transform = Transform3D(b, at - b * BLADE)


## 8 s. Flat things are flipped with the spatula, skewers and drumsticks are turned by hand, bread is sliced first,
## and burnt toast gets the face it deserves.
func pose_toast() -> void:
	_shot(Vector3(0.2, 8.2, 0), 28.0, 20.0)
	_close_in(_k(6.9, 7.7, t), Vector3(1.8, 7.2, 0), 23.0, 17.5)
	_begin(_keys(t, [[0.0, 0.0 if (_gear["row"] as Array)[5] != "slice" else 2.0], [1.5, 0.0 if (_gear["row"] as Array)[5] != "slice" else 2.0], [2.0, -2.2], [5.6, -2.2], [6.6, 0.6]]))
	var row: Array = _gear["row"]
	var how: String = row[5]
	var burnt: bool = _gear["burnt"]
	var n := int(row[2])
	var stove := Vector3(-5.6, 0, -0.2)
	_stove(stove, _k(0.0, 0.6, t) * (1.0 - 0.7 * _k(6.8, 7.3, t)))
	var grate: Node3D = _gear["grate"]
	_put(grate, stove + Vector3(0, STOVE_TOP + 0.25, 0))
	var deck := stove.y + STOVE_TOP + 0.25 + 0.6 * G
	var plate: Node3D = _gear["plate"]
	var lift := _k(7.15, 7.6, t)
	var plate_at := Vector3(6.8, 0, 2.6).lerp(Vector3(2.6, 4.3, 5.2), lift)
	_put(plate, plate_at, Vector3(0.5 * lift, 0, 0))
	# where each piece starts, cooks and ends up
	var brown := _k(1.9, 5.0, t)
	var black := _k(4.3, 5.3, t) if burnt else 0.0
	var worst := Vector3.ZERO
	var spat_at := Vector3(-10.6, 0.5, 4.6)
	var spat_roll := 0.0
	var spat_k := 0.0
	for i in n:
		var f: Node3D = _food[i]
		var s: float = row[1]
		var mid := (i - (n - 1) * 0.5)
		var on := stove + Vector3(mid * 3.05, deck - stove.y, 0.2)
		var flat := Vector3.ZERO
		if row[0] == "Jerky":
			flat = Vector3(0, PI / 2, 0)
		elif row[0] == "Skewer":
			on = stove + Vector3(-0.4, deck - stove.y + 0.85 * s, mid * 2.1)
		elif row[0] == "Drumstick":
			on = stove + Vector3(-0.1, deck - stove.y + 1.1 * s, mid * 3.0)
			flat = Vector3(0, PI, 0)
		var start := Vector3(5.2 + i * 2.6, 0.5, 2.6)
		var go := _k(0.35 + i * 0.35, 0.85 + i * 0.35, t)
		var set_side := "L" if i % 2 == 0 else "R"
		var served := Vector3(mid * 2.7, 0.75, 0.1)   # on the plate, in its own space
		if how == "slice":
			start = Vector3(9.35 - (n - 1 - i) * 0.72, 2.05, 2.4)
			go = _k(1.35, 1.95, t)
			served = Vector3((i - 1) * 3.0 - 0.4, 0.85, 0.2)
		elif row[0] == "Skewer":
			start = Vector3(6.6, 0.9 + 0.75, 1.4 + i * 1.5)
			served = Vector3(0, 1.4, mid * 2.3)
		elif row[0] == "Drumstick":
			start = Vector3(6.6, 1.7, 1.4 + i * 2.6)
			served = Vector3(mid * 0.8, 1.6, mid * 3.2)
		elif row[0] == "Pie":
			start = Vector3(6.8, 0.6, 2.6)
			served = Vector3(0, 0.4, 0)
		elif row[0] == "Patty":
			served = [Vector3(-2.0, 0.75, -1.2), Vector3(1.8, 0.75, -1.4), Vector3(0.1, 0.75, 1.9)][i]
		if n == 1:
			go = _k(0.5, 1.3, t)
		elif row[0] == "Skewer":
			go = _k(0.4, 1.2, t)   # all three by their sticks at once
		var pos := start.lerp(on, go) + Vector3(0, sin(go * PI) * 2.4, 0)
		var rot := flat
		if how == "slice":
			pos.y += 0.55 * i * sin(go * PI)
			pos.x += 0.35 * (i + 1) * _k(0.6 + (n - 1 - i) * 0.35, 0.8 + (n - 1 - i) * 0.35, t) * (1.0 - go)
		# turning: a flip on the spatula, or a roll between the fingers
		var fa := 3.0 + i * 0.36
		var flip := _k(fa + 0.18, fa + 0.55, t)
		if how in ["flip", "slice"]:
			pos.y += sin(flip * PI) * 2.0
			rot.z += flip * PI
			if flip > 0.0 and flip < 1.0:
				pos.y += 0.35 * sin(flip * PI)
		elif how == "turn":
			rot.x += (0.0 if calm else 0.12 * sin(t * 5.0)) + PI * (_k(2.7 + i * 0.4, 3.1 + i * 0.4, t) + _k(4.2 + i * 0.3, 4.55 + i * 0.3, t))
		else:
			rot.y += PI * 0.5 * _k(3.0, 3.8, t)
		var up_side := 0.45 * s if how in ["flip", "slice"] else 0.0
		if flip >= 0.5 and how in ["flip", "slice"]:
			pos.y += up_side * 1.5
		# serving
		var sa := 5.5 + i * 0.42 if n > 1 else 5.6
		var out := _k(sa + 0.14, sa + 0.52, t)
		var lean_to := Basis.from_euler(plate.rotation)
		var dest := plate.position + lean_to * served
		if how in ["flip", "slice"]:
			dest.y += up_side * 1.5
		if out >= 1.0:
			pos = dest
		else:
			pos = pos.lerp(dest, out) + Vector3(0, sin(out * PI) * 1.6, 0)
		_put(f, pos, rot, s)
		if out >= 1.0:
			f.basis = lean_to * f.basis
		elif how == "slice" and go < 1.0:   # the cut slice still stands as it did in the loaf, then lies down
			f.basis = Basis(Quaternion(Basis(Vector3.FORWARD, Vector3.RIGHT, Vector3.DOWN)).slerp(Quaternion.IDENTITY, go)) * Basis.from_scale(Vector3.ONE * s)
		if how == "turn" and out <= 0.0:
			worst = pos
		# hands and tool on this piece
		if how in ["flip", "slice", "pan"]:
			if how != "slice":
				_grab(set_side, _io(0.12 + i * 0.35, 0.33 + i * 0.35, (0.86 if n > 1 else 1.3) + i * 0.35, (1.06 if n > 1 else 1.5) + i * 0.35, t), null, pos + Vector3(0, 0.6, -1.5 * s - 0.6), Vector3(1, 0.3, 0), Vector3(0, -0.2, 1))
			var under := Vector3(0, -0.12, 0.0) + (Vector3(0, -up_side * 1.5, 0) if flip >= 0.5 and how != "pan" else Vector3.ZERO)
			for w in ([[fa, fa + 0.58]] if how != "pan" else []) + [[sa, sa + 0.55]]:
				if t > w[0] - 0.12 and t < w[1]:
					var serving: bool = w[0] == sa
					var lifted: Vector3 = pos + under
					if not serving:
						lifted.y = on.y - 0.1 + sin(minf(flip * 1.6, 1.0) * PI) * 1.7
					spat_at = (on + Vector3(0, 0.3, -2.4)).lerp(lifted, _k(w[0] - 0.12, w[0] + 0.14, t))
					spat_roll = 0.0 if serving else -0.7 * sin(minf(flip * 1.6, 1.0) * PI)
					spat_k = 1.0
		else:
			var end := f.transform * (Vector3(-3.7, 0, 0) if row[0] == "Skewer" else Vector3(2.5, 0, 0))
			if row[0] == "Skewer":
				if i == 1:
					_grab("L", _io(0.12, 0.38, 1.22, 1.45, t), null, f.transform * Vector3(3.7, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0))
			else:
				_grab(set_side, _io(0.12 + i * 0.35, 0.33 + i * 0.35, 0.86 + i * 0.35, 1.06 + i * 0.35, t), null, f.transform * Vector3(-1.0, 1.0, 0), Vector3(1, 0, 0), Vector3(0, -0.3, 1))
			for w in [[2.45 + i * 0.4, 3.12 + i * 0.4], [3.98 + i * 0.3, 4.58 + i * 0.3], [sa, sa + 0.55]]:
				_grab("R", _io(w[0], w[0] + 0.2, w[1], w[1] + 0.14, t), null, end, Vector3(1, 0, 0), Vector3(0, -0.3, 1))
	for m: StandardMaterial3D in _cook:
		var crust: bool = m.resource_name == "crust"
		m.albedo_color = (Color("b8762f").lerp(Color("8a4f1e"), brown) if crust else Color(row[3]).lerp(Color(row[4]), brown)).lerp(Color("2a1a12") if crust else Color("17100c"), black * 0.94)
	# the spatula: on the bench, in the hand from the first flip to the last piece served
	if _gear.has("spatula"):
		var first := 3.0 if how != "pan" else 5.6
		var last := 5.5 + (n - 1) * 0.42 + 0.55 if n > 1 else 6.2
		var have := _io(first - 0.45, first - 0.15, last + 0.1, last + 0.45, t)
		if spat_k == 0.0:
			spat_at = stove + Vector3(1.0, deck + 1.2, -1.6)
		var rest := Transform3D(Basis(Vector3(0, 0, 1), -1.45) * Basis.from_scale(Vector3.ONE * 0.95), Vector3(-12.2, 0.5, 4.2))
		_spat(spat_at, spat_roll)
		var sp: Node3D = _gear["spatula"]
		var want := sp.transform
		if spat_k == 0.0:
			sp.transform = Transform3D(rest.basis, rest.origin) if have <= 0.0 else rest.interpolate_with(want, have)
		_grab("R", _io(first - 0.65, first - 0.45, last + 0.42, last + 0.6, t), sp, Vector3(0, 0.6, 0), Vector3.UP, Vector3(0.2, 0, 1))
	if how == "slice":
		var loaf: Node3D = _gear["loaf"]
		var cuts := _lin(0.25, 1.3, t)
		var gone := minf(floorf(cuts * 3.001), 3.0) * 0.72
		loaf.transform = Transform3D(Basis.from_scale(Vector3(0.95 * (1.0 - gone / 6.6), 0.95, 0.95)), Vector3(6.6 - gone * 0.5, 0.62, 2.4).lerp(Vector3(10.6, 0.05, 0.0), _k(1.9, 2.4, t)))
		var chop := absf(cos(cuts * 3.0 * PI))   # up, down, three times
		var y := Vector3(0.12, -0.1, 1).normalized()
		var x := Vector3.DOWN
		x = (x - y * x.dot(y)).normalized()
		var kb := Basis(x, y, x.cross(y))
		var knife: Node3D = _gear["knife"]
		var at_loaf := Transform3D(kb, Vector3(9.7 - gone, 2.0 + 2.6 * chop, -1.4))
		var by := Transform3D(Basis(Vector3(0, 0, 1), -1.5) * Basis(Vector3.UP, 1.4), Vector3(12.4, 0.35, 4.6))
		knife.transform = by.interpolate_with(at_loaf, _io(0.0, 0.18, 1.32, 1.6, t))
		_grab("L", _io(0.0, 0.14, 1.5, 1.62, t), knife, Vector3.ZERO, Vector3.UP, Vector3.DOWN.cross(y))
		_grab("R", _io(0.02, 0.2, 1.26, 1.4, t), loaf, Vector3(-2.2, 2.6, -0.6), Vector3(1, 0, 0.2), Vector3(0, -0.8, 0.6), true)
		_grab("R", _io(1.34, 1.44, 1.95, 2.15, t), _food[1], Vector3(0, 0.4, -1.2), Vector3(1, 0, 0), Vector3(0, -0.2, 1))
		for i in _bits.size():   # honey runs over the finished slices
			var h: Node3D = _bits[i]
			var hk := _k(6.95 + i * 0.12, 7.2 + i * 0.12, t)
			h.visible = hk > 0.02
			h.transform = (_food[i] as Node3D).transform * Transform3D(Basis(Vector3.RIGHT, PI) * Basis(Vector3.UP, 0.5) * Basis.from_scale(Vector3(0.6 * hk, 0.62, 0.62)), Vector3(0, 1.12, 0))
	# smoke and sizzle
	var hot: Vector3 = stove + Vector3(0, deck + 0.8, 0)
	(_wisps[0] as CPUParticles3D).position = hot
	(_wisps[0] as CPUParticles3D).emitting = brown > 0.1 and t < 5.6 and black < 0.1
	(_wisps[1] as CPUParticles3D).position = hot if t < 6.4 else plate_at + Vector3(0, 1.4, 0)
	(_wisps[1] as CPUParticles3D).emitting = black > 0.15 and t < 7.6
	if burnt:   # oh no: a start back, hands up, then quickly off the grill
		var shock := _io(4.6, 4.8, 5.15, 5.35, t)
		worker.lean(Vector3(0.6, 0.5, -1.8) * shock)
		_grab("L", shock, null, Vector3(1.8, 10.0, -3.0), Vector3(0.2, 0.3, 1), Vector3(0, 1, 0), true)
		if shock > 0.0:
			var sp2: Node3D = _gear["spatula"]
			sp2.transform = sp2.transform.interpolate_with(Transform3D(Basis(Vector3(0, 0, 1), 0.5) * Basis.from_scale(Vector3.ONE * 0.95), Vector3(-7.6, 11.0, -3.4)), shock)
			_grab("R", 1.0, sp2, Vector3(0, 0.6, 0), Vector3.UP, Vector3(0.2, 0, 1))
	# the finished plate is lifted to you
	var half := 6.0 * plate.scale.x if how != "slice" else 6.7 * plate.scale.x
	_grab("R", _k(6.95, 7.2, t), null, plate_at + Vector3(-half, 0.3, -0.4), Vector3(0.3, 1, 0), Vector3(0.3, 0, 1), true)
	_grab("L", _k(6.9, 7.15, t), null, plate_at + Vector3(half, 0.3, -0.4), Vector3(-0.3, 1, 0), Vector3(-0.3, 0, 1), true)
	if _hit(7.6) and not burnt:
		_spark(plate_at + Vector3(0, 2.5, 0))
	if burnt:
		_sound("buzz", 4.6)
	else:
		_sound("exp", 7.5)
	worker.look(hot if t > 1.9 and t < 5.6 else plate_at + Vector3(0, 1, 0))
	worker.mood(("oh" if t > 4.5 else "ok") if burnt else ("joy" if t > 7.1 else "ok"))
	_finish()


# ---------- fruit ----------

func set_fruit() -> void:
	_gear["board"] = _tool("Board", 0.95)
	_gear["melon"] = _tool("Melon", 0.95)
	_gear["halves"] = [_tool("MelonHalf", 0.95), _tool("MelonHalf", 0.95)]
	_gear["knife"] = _tool("Knife", 1.1)
	_gear["pouch"] = _tool("Pouch", 1.0)
	_show(["Bowl"], 1.62)
	for k in 6:
		_food.append(_tool("MelonWedge", 0.92))
	for k in 5:
		_bits.append(_tool("Berry" if k % 2 == 0 else "Grape", 1.15))
	_particles(_sugar, 0.09, Color.WHITE, 30, 0.45)
	_sugar.direction = Vector3.DOWN
	_sugar.gravity = Vector3(0, -16, 0)


## 6 s: a whole melon on the board, cut in half, cut in wedges, arranged in one bowl, sugar over it, shown.
func pose_fruit() -> void:
	_shot(Vector3(0.2, 8.0, 0), 27.0, 20.0)
	_close_in(_k(4.8, 5.7, t), Vector3(1.2, 7.4, 0), 21.0, 17.0)
	_begin(_keys(t, [[0.0, -2.0], [2.2, -2.0], [3.0, 1.0]]))
	var board := Vector3(-4.4, 0, 2.2)
	var top := 0.7 * 0.95
	_put(_gear["board"], board)
	# the knife: one long cut, then two more
	var cuts := [0.55, 1.2, 1.55]
	var down := 0.0
	for a in cuts:
		down = maxf(down, _io(a - 0.22, a, a + 0.02, a + 0.24, t))
	var y := Vector3(0.05, -0.08, 1).normalized()
	var x := (Vector3.DOWN - y * Vector3.DOWN.dot(y)).normalized()
	var kx: float = _keys(t, [[0.8, 0.0], [1.0, -2.2], [1.3, -2.2], [1.45, 2.2]])
	var cut_t := Transform3D(Basis(x, y, x.cross(y)) * Basis.from_scale(Vector3.ONE * 1.1), board + Vector3(kx, lerpf(7.2, 2.1, down), -4.4))
	var lying := Transform3D(Basis(Vector3(0, 0, 1), -1.5) * Basis(Vector3.UP, 1.4) * Basis.from_scale(Vector3.ONE * 1.1), Vector3(-13.2, 0.4, 3.6))
	(_gear["knife"] as Node3D).transform = lying.interpolate_with(cut_t, _io(0.05, 0.3, 1.75, 2.0, t))
	_grab("R", _io(0.0, 0.14, 1.94, 2.06, t), _gear["knife"], Vector3.ZERO, Vector3.UP, Vector3.DOWN.cross(y))
	var melon: Node3D = _gear["melon"]
	_put(melon, board + Vector3(0, top, 0))
	melon.visible = t < cuts[0]
	var apart := _k(cuts[0], cuts[0] + 0.3, t)
	for i in 2:
		var h: Node3D = _gear["halves"][i]
		var sgn := -1.0 if i == 0 else 1.0
		h.visible = t >= cuts[0] and t < cuts[1 + i]
		# the halves fall open: the cut sides turn to you
		_put(h, board + Vector3(sgn * (0.1 + 2.3 * apart), top, 0), Vector3(0, (0.0 if i == 0 else PI) + (-1.1 if i == 0 else 1.1) * apart, 0))
	_grab("L", _io(0.0, 0.2, 1.6, 1.75, t), null, board + Vector3(lerpf(2.6, 4.0, apart), top + 3.6, -1.0), Vector3(1, 0.5, 0), Vector3(-0.3, -0.8, 0.5), true)
	# six wedges: on the board after the cuts, then two at a time into the bowl
	var bowl_at := Vector3(6.4, 0, 2.8).lerp(Vector3(1.6, 3.2, 5.2), _k(5.0, 5.5, t))
	_put(P["Bowl"], bowl_at)
	for k in 6:
		var w: Node3D = _food[k]
		var first := k < 3
		var born: float = cuts[1] if first else cuts[2]
		w.visible = t >= born
		var a := 2.1 + floorf(k / 2.0) * 0.55
		var spread := _k(born, born + 0.2, t)
		var from := board + Vector3((-2.3 if first else 2.3) + (k % 3 - 1) * 1.5 * spread, top, (0.4 - 0.5 * (k % 3)) * spread)
		var go := _k(a + 0.18, a + 0.52, t)
		var ang := -1.15 + k * 0.46
		var seat := bowl_at + Vector3(sin(ang) * 2.0, 1.4 + 0.35 * cos(ang), -1.3 + cos(ang) * 1.1)
		var pos := from.lerp(seat, go) + Vector3(0, sin(go * PI) * 2.6, 0)
		_put(w, pos, Vector3(-0.12, 0, 0).lerp(Vector3(-0.2, ang * 0.25, -ang * 0.42), go))
		_grab("R" if k % 2 == 0 else "L", _io(a, a + 0.18, a + 0.52, a + 0.64, t), null, pos + Vector3(-0.8 if k % 2 == 0 else 0.8, 1.6, -0.8), Vector3(0.4 if k % 2 == 0 else -0.4, 1, 0), Vector3(0, -0.2, 1))
	for k in 5:   # berries from the bench fill the front
		var b: Node3D = _bits[k]
		var go := _k(3.74, 4.12, t)   # one handful
		_put(b, Vector3(-0.6 + (k % 3) * 1.1, 0.66, 4.6 - 1.1 * floorf(k / 3.0)).lerp(bowl_at + Vector3(-1.9 + k * 0.95, 1.75 + 0.2 * (k % 2), 1.4 - 0.3 * absf(k - 2.0)), go) + Vector3(0, sin(go * PI) * 1.8, 0))
	_grab("R", _io(3.52, 3.72, 4.14, 4.32, t), null, ((_bits[0] as Node3D).position + (_bits[2] as Node3D).position) * 0.5 + Vector3(0, 1.5, -0.5), Vector3(0, 0.3, -1), Vector3(0, -1, 0.3))
	# sugar
	var pouch: Node3D = _gear["pouch"]
	var pk := _io(4.12, 4.4, 4.85, 5.1, t)
	_put(pouch, Vector3(11.6, 0, 2.4).lerp(Vector3(7.8, 7.6, 3.0), pk), Vector3(0, 0, 2.3 * _io(4.3, 4.48, 4.75, 4.9, t)))
	_grab("L", _io(3.9, 4.12, 5.08, 5.2, t), pouch, Vector3(0.9, 1.1, -0.9), Vector3.UP, Vector3(-0.4, 0, 1))
	_sugar.position = pouch.transform * Vector3(0, 2.5, 0)
	_sugar.emitting = t > 4.45 and t < 4.78
	# shown with both hands
	_grab("R", _k(4.8, 5.05, t), null, bowl_at + Vector3(-3.6, 1.2, -0.2), Vector3(0.7, 0.8, 0), Vector3(0.4, 0, 1), true)
	_grab("L", _k(5.12, 5.3, t), null, bowl_at + Vector3(3.6, 1.2, -0.2), Vector3(-0.7, 0.8, 0), Vector3(-0.4, 0, 1), true)
	if _hit(5.45):
		_spark(bowl_at + Vector3(0, 4, 0))
	for a in cuts:
		_sound("crunch", a)
	_sound("exp", 5.45)
	worker.look(board + Vector3(0, 3, 0) if t < 2.2 else bowl_at + Vector3(0, 3, 0))
	worker.lean(Vector3(0, 0, 0.9 * _io(0.2, 0.5, 4.8, 5.2, t)))
	worker.mood("joy" if t > 5.2 else ("work" if t < 1.9 and t > 0.3 else "ok"))
	_finish()
