class_name Dice3D
## Real 3D dice (d4, d6, d8, d10, d12, d20, and 100 = percentile) as physics bodies with numbers on them. Claude, 2026-12-04.
## var d := Dice3D.make(20, 1.0, Color.PURPLE)   ->  add_child(d), let it roll, then Dice3D.value(d)
## Opposite faces add up to n + 1 (a d10 shows 0 to 9). A d4 is read from the point on top.

static func points(n: int) -> PackedVector3Array:
	var p := PackedVector3Array()
	var g := (1.0 + sqrt(5.0)) / 2.0
	match n:
		4: p = [Vector3(1, 1, 1), Vector3(1, -1, -1), Vector3(-1, 1, -1), Vector3(-1, -1, 1)]
		6:
			for x in [-1, 1]: for y in [-1, 1]: for z in [-1, 1]: p.append(Vector3(x, y, z))
		8: p = [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]
		10:
			p = [Vector3(0, 1.1, 0), Vector3(0, -1.1, 0)]
			for i in 10: p.append(Vector3(cos(i * TAU / 10), 1.1 * 0.105573 * (1 if i % 2 else -1), sin(i * TAU / 10)))
		12:
			for x in [-1, 1]: for y in [-1, 1]: for z in [-1, 1]: p.append(Vector3(x, y, z))
			for a in [-1, 1]: for b in [-1, 1]: p.append_array([Vector3(0, a / g, b * g), Vector3(a / g, b * g, 0), Vector3(b * g, 0, a / g)])
		20:
			for a in [-1, 1]: for b in [-1, 1]: p.append_array([Vector3(0, a, b * g), Vector3(a, b * g, 0), Vector3(b * g, 0, a)])
	return p


## every flat side of the solid: [outward direction, its corners in order]
static func sides(p: PackedVector3Array) -> Array:
	var out := []
	for i in p.size(): for j in range(i + 1, p.size()): for k in range(j + 1, p.size()):
		var nrm := (p[j] - p[i]).cross(p[k] - p[i])
		if nrm.length() < 0.001: continue
		nrm = nrm.normalized()
		if nrm.dot(p[i]) < 0: nrm = -nrm
		var top := nrm.dot(p[i])
		var on := []
		var outside := false
		for q in p:
			if nrm.dot(q) > top + 0.001: outside = true
			elif nrm.dot(q) > top - 0.001: on.append(q)
		if outside or out.any(func(f): return f[0].dot(nrm) > 0.999): continue
		var mid := Vector3.ZERO
		for q in on: mid += q / on.size()
		var u: Vector3 = (on[0] - mid).normalized()
		var v := nrm.cross(u)
		on.sort_custom(func(a, b): return atan2((a - mid).dot(v), (a - mid).dot(u)) < atan2((b - mid).dot(v), (b - mid).dot(u)))
		out.append([nrm, on])
	return out


static func make(kind: int, radius := 1.0, color := Color("7a4fd0"), ink := Color("ffe9a8")) -> RigidBody3D:
	var n := 10 if kind == 100 else kind   # a percentile die is a d10 marked 00 to 90
	var p := points(n)
	var big := 0.0
	for q in p: big = maxf(big, q.length())
	for i in p.size(): p[i] *= radius / big
	var faces := sides(p)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f in faces:
		for i in range(1, f[1].size() - 1):
			for q in [f[1][0], f[1][i + 1], f[1][i]]:   # Godot draws clockwise triangles
				st.set_normal(f[0])
				st.add_vertex(q)
	var body := RigidBody3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.15
	m.clearcoat_enabled = true
	mi.material_override = m
	var cs := CollisionShape3D.new()
	var hull := ConvexPolygonShape3D.new()
	hull.points = p
	cs.shape = hull
	body.add_child(mi)
	body.add_child(cs)
	var outlines := []   # [center, normal, PackedVector3Array corners] per face: framed looks draw on these (2026-12-14)
	for f in faces:
		var c := Vector3.ZERO
		for q in f[1]: c += q / f[1].size()
		outlines.append([c, f[0], PackedVector3Array(f[1])])
	body.set_meta("outlines", outlines)
	var marks := []   # [direction, number]: the one pointing most upward is the result
	if n == 4:
		for i in 4: marks.append([p[i].normalized(), i + 1])
		for f in faces:
			var mid: Vector3 = (f[1][0] + f[1][1] + f[1][2]) / 3.0
			for q: Vector3 in f[1]: _label(body, str(p.find(q) + 1), mid.lerp(q, 0.45), f[0], (q - mid).normalized(), radius * 0.42, ink)
	else:
		var nr := {}
		var next := 1
		for i in faces.size():
			if nr.has(i): continue
			nr[i] = next if next % 2 else n + 1 - next
			for j in faces.size():
				if faces[j][0].dot(faces[i][0]) < -0.999: nr[j] = n + 1 - nr[i]
			next += 1
		for i in faces.size():
			var mid := Vector3.ZERO
			for q in faces[i][1]: mid += q / faces[i][1].size()
			var num: int = nr[i] % 10 if n == 10 else nr[i]
			marks.append([faces[i][0], num * 10 if kind == 100 else num])
			_label(body, ("%02d" % (num * 10)) if kind == 100 else str(num) + ("." if num in [6, 9] and n > 6 else ""), mid, faces[i][0], (faces[i][1][0] - mid).normalized(), radius * {6: 0.95, 8: 0.62, 10: 0.5, 12: 0.55, 20: 0.4}[n] * (0.8 if kind == 100 else 1.0), ink)
	body.set_meta("marks", marks)
	body.set_meta("sides", kind)
	body.continuous_cd = true
	return body


static func _label(body: Node3D, text: String, at: Vector3, nrm: Vector3, up: Vector3, size: float, ink: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 96
	l.outline_size = 0
	l.pixel_size = size / 96.0
	l.modulate = ink
	l.double_sided = false
	l.shaded = false
	body.add_child(l)
	l.transform = Transform3D(Basis(up.cross(nrm), up, nrm), at + nrm * 0.012)


static func value(body: RigidBody3D) -> int:
	var best := -2.0
	var out := 0
	for m in body.get_meta("marks"):
		var up: float = (body.global_basis * (m[0] as Vector3)).normalized().y
		if up > best:
			best = up
			out = m[1]
	return 10 if out == 0 and int(body.get_meta("sides")) == 10 else out   # a d10's 0 is a ten
