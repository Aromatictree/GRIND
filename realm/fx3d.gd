extends Node3D
## Shots, sparks and rings for the 3D battle (2026-12-28). Everything is a few plain shapes that glow, moved here by hand:
## no particle systems, nothing left behind. Each thing says when it has arrived through a callable.

const Actor := preload("res://realm/actor.gd")
const MOST := 90                # never more pieces than this at once, however wild the burst

static var _mats := {}
static var _shapes := {}

var _live: Array = []           # {node, t, len, move: Callable(u), end: Callable}


static func glow(c: Color, clear := false) -> StandardMaterial3D:
	var key := c.to_html() + str(clear)
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = c
		if clear:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.no_depth_test = false
		Actor.keep("glow" + str(clear), m)   # the list below is emptied now and then
		if _mats.size() > 200:
			_mats.clear()
		_mats[key] = m
	return _mats[key]


static func _behind(c: Color) -> StandardMaterial3D:
	var key := c.to_html() + "behind"
	if not _mats.has(key):
		var m: StandardMaterial3D = glow(c, true).duplicate()
		m.cull_mode = BaseMaterial3D.CULL_FRONT
		Actor.keep("behind", m)
		_mats[key] = m
	return _mats[key]


static func shape(kind: String) -> Mesh:
	if not _shapes.has(kind):
		var m: Mesh
		match kind:
			"ring":
				var tm := TorusMesh.new()
				tm.inner_radius = 0.9
				tm.outer_radius = 1.0
				tm.rings = 40
				tm.ring_segments = 4
				m = tm
			"ball":
				var sm := SphereMesh.new()
				sm.radius = 0.5
				sm.height = 1.0
				sm.radial_segments = 16
				sm.rings = 8
				m = sm
			_:
				m = BoxMesh.new()
		_shapes[kind] = m
	return _shapes[kind]


func _put(kind: String, c: Color, at: Vector3, size: Vector3, secs: float, move: Callable, end := Callable()) -> Node3D:
	if _live.size() >= MOST:
		if end.is_valid():
			end.call()
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = shape(kind)
	mi.material_override = glow(c)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at
	mi.scale = size
	return _run(mi, secs, move, end)


func _run(n: Node3D, secs: float, move: Callable, end := Callable()) -> Node3D:
	add_child(n)
	_live.append({"node": n, "t": 0.0, "len": maxf(0.01, secs), "move": move, "end": end})
	return n


func _process(delta: float) -> void:
	var i := 0
	while i < _live.size():
		var x: Dictionary = _live[i]
		x["t"] += delta
		var u: float = minf(1.0, float(x["t"]) / float(x["len"]))
		(x["move"] as Callable).call(x["node"], u)
		if u >= 1.0:
			_live.remove_at(i)
			(x["node"] as Node).queue_free()
			var e: Callable = x["end"]
			if e.is_valid():
				e.call()
		else:
			i += 1


func clear() -> void:
	for x in _live:
		(x["node"] as Node).queue_free()
	_live = []


func busy() -> int:
	return _live.size()


## An arrow or a bolt from a to b; `hit` is called when it lands.
func shot(kind: String, a: Vector3, b: Vector3, c: Color, secs: float, hit := Callable()) -> void:
	var n := Node3D.new()
	var pack := Actor.scene(Actor.Models.file("item_arrow", "res://realm/items/arrow.glb")) if kind == "arrow" else null
	if pack:
		var arrow: Node3D = pack.instantiate()
		arrow.scale = Vector3(2.6, 1.7, 2.6)   # thick enough to follow at game size
		arrow.rotation.x = -PI * 0.5   # its +Y runs along the flight
		n.add_child(arrow)
	else:
		var core := MeshInstance3D.new()
		core.mesh = shape("box" if kind == "arrow" else "ball")
		core.material_override = glow(c.lightened(0.45))
		core.scale = Vector3(0.07, 0.07, 0.8) if kind == "arrow" else Vector3.ONE * 0.46
		core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(core)
	var tail := MeshInstance3D.new()
	tail.mesh = shape("box")
	tail.material_override = glow(Color(c.lightened(0.3), 0.7), true)
	tail.scale = Vector3(0.1, 0.1, 1.7) if kind == "arrow" else Vector3(0.24, 0.24, 0.9)
	tail.position.z = 1.1
	tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(tail)
	n.position = a
	var arc := 0.35 if kind == "arrow" else 0.0
	if a.distance_to(b) > 0.05 and absf((b - a).normalized().y) < 0.99:
		n.basis = Basis.looking_at(b - a, Vector3.UP)   # -Z ahead
	elif a.distance_to(b) > 0.05:
		n.basis = Basis.looking_at(b - a, Vector3.RIGHT)
	_run(n, secs, func(m: Node3D, u: float): m.position = a.lerp(b, u) + Vector3(0, sin(u * PI) * arc, 0), hit)


## Sparks flying off a blow.
func sparks(at: Vector3, c: Color, n := 7, wide := 1.0) -> void:
	for i in n:
		var d := Vector3(randf_range(-1, 1), randf_range(0.2, 1.3), randf_range(-0.7, 0.9)).normalized() * randf_range(0.6, 1.3) * wide
		var s := randf_range(0.07, 0.14)
		_put("box", c.lightened(randf_range(0.0, 0.6)), at, Vector3.ONE * s, randf_range(0.25, 0.45),
			func(m: Node3D, u: float):
				m.position = at + d * (1.0 - pow(1.0 - u, 2.0)) - Vector3(0, u * u * 0.6, 0)
				m.scale = Vector3.ONE * maxf(0.01, s * (1.0 - u)))
	_put("ball", Color("fff6d8"), at, Vector3.ONE * 0.3, 0.07, func(m: Node3D, u: float): m.scale = Vector3.ONE * (0.3 + u * 0.3) * wide)


## The point where something connects: a star of light that faces you and is gone at once, and sparks. This is what the
## freeze of a blow holds still.
func star(at: Vector3, c: Color, wide := 1.0, secs := 0.13) -> void:
	var lens := get_viewport().get_camera_3d()
	if lens == null or _live.size() >= MOST:
		return
	var n := Node3D.new()
	for i in 4:
		var ray := MeshInstance3D.new()
		ray.mesh = shape("box")
		ray.material_override = glow(Color.WHITE if i % 2 else c)
		ray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ray.scale = Vector3(1.5 if i % 2 else 1.05, 0.13, 0.05) * wide
		ray.rotation.z = PI * 0.25 * i + 0.35
		n.add_child(ray)
	var back := lens.global_transform.basis
	n.basis = back
	n.position = at + back.z * 0.7   # in front of both of them
	_run(n, secs, func(m: Node3D, u: float): m.basis = back.scaled(Vector3.ONE * maxf(0.05, 1.0 - u * u)))


## Light standing round somebody who is healed: only its far side is drawn, so it shines behind them and the face stays clear.
func column(at: Vector3, c: Color, tall := 2.0, secs := 0.75) -> void:
	for i in 3:
		var r := 0.62 - 0.14 * i
		var m := _put("ball", c, at + Vector3(0, tall * 0.5, 0), Vector3(r * 2.0, 0.1, r * 2.0), secs, func(n: Node3D, u: float):
			n.scale = Vector3(r * 2.0 * (1.0 - 0.3 * u), tall * sin(minf(1.0, u * 1.25) * PI) + 0.02, r * 2.0 * (1.0 - 0.3 * u)))
		if m:
			(m as MeshInstance3D).material_override = _behind(Color(c, 0.3))


## A ring on the ground, growing (a spell, a landing) or closing (a gate).
func ring(at: Vector3, c: Color, r: float, secs := 0.6, closing := false) -> void:
	_put("ring", c, at + Vector3(0, 0.06, 0), Vector3(0.1, 0.5, 0.1), secs,
		func(m: Node3D, u: float):
			var k := maxf(0.02, r * (1.0 - u if closing else 1.0 - pow(1.0 - u, 2.0)))
			m.scale = Vector3(k, 0.7 * (1.0 - u) + 0.05, k))


## Healing: little plus signs climbing round somebody.
func pluses(at: Vector3, c: Color, n := 6) -> void:
	for i in n:
		var a := TAU * i / n
		for bar in [Vector3(0.36, 0.12, 0.1), Vector3(0.12, 0.36, 0.1)]:
			var from := at + Vector3(cos(a) * 0.55, 0.2 + 0.12 * (i % 3), sin(a) * 0.55)
			var s: Vector3 = bar
			_put("box", c.lightened(0.25), from, s, 0.8 + 0.08 * (i % 3), func(m: Node3D, u: float):
				m.position = from + Vector3(0, u * 1.3, 0)
				m.scale = s * maxf(0.02, 1.0 - u * u))


## A body falling apart into blocks that are drawn up and away.
func shatter(at: Vector3, tall: float, c: Color, n := 26) -> void:
	for i in n:
		var from := at + Vector3(randf_range(-0.45, 0.45) * tall * 0.7, randf_range(0.1, 0.95) * tall, randf_range(-0.3, 0.3) * tall * 0.6)
		var to := from + Vector3(randf_range(-0.8, 0.8), randf_range(0.8, 2.2), randf_range(-0.5, 0.5))
		var s := randf_range(0.09, 0.2)
		var cc := c.lightened(randf_range(0.0, 0.5)) if i % 3 else Color("fff2b0")
		_put("box", cc, from, Vector3.ONE * s, randf_range(0.6, 1.1), func(m: Node3D, u: float):
			m.position = from.lerp(to, u * u)
			m.rotation = Vector3(u * 5.0, u * 4.0, 0)
			m.scale = Vector3.ONE * maxf(0.01, s * (1.0 - u)))
