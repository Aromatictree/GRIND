extends RefCounted
## Where you can walk in the 3D town (2026-12-28), without anything drawn. The square is flat: a rectangle without its corner at
## the forge (realm/world/WORLD.md, realm/art/world/town.py). Everything answers with a point that is inside, whatever it is asked.

const LEFT := -6.4
const RIGHT := 5.6
const BACK := -3.4
const FRONT := 3.7
const EPS := 0.001            # points are stored less exactly than these numbers
const CORNER := Vector2(4.6, -2.2)     # nothing beyond this x behind this z: the forge stands there
const START := Vector3(-0.2, 0, 1.6)   # when the model has no empties, or none that make sense
const SPOTS := {"guild": Vector3(-3.9, 0, -3.2), "kitchen": Vector3(3.5, 0, -3.1), "forge": Vector3(5.35, 0, -1.55), "gate": Vector3(-6.2, 0, 0.1), "start": START}


static func inside(p: Vector3) -> bool:
	return p.is_finite() and p.x >= LEFT - EPS and p.x <= RIGHT + EPS and p.z >= BACK - EPS and p.z <= FRONT + EPS and not (p.x > CORNER.x + EPS and p.z < CORNER.y - EPS)


## The nearest point you can stand on.
static func near(p: Vector3) -> Vector3:
	if not p.is_finite():
		return START
	var q := Vector3(clampf(p.x, LEFT, RIGHT), 0, clampf(p.z, BACK, FRONT))
	if q.x > CORNER.x and q.z < CORNER.y:
		if q.x - CORNER.x < CORNER.y - q.z:
			q.x = CORNER.x
		else:
			q.z = CORNER.y
	return q


## The way from a to b: the points to walk to one after the other. Only the forge's corner ever stands between two of them.
static func path(a: Vector3, b: Vector3) -> Array:
	var from := near(a)
	var to := near(b)
	if _cuts(from, to):
		return [Vector3(CORNER.x, 0, CORNER.y), to]
	return [to]


static func _cuts(a: Vector3, b: Vector3) -> bool:
	# Both sides of the corner's side line: then ask on which side of the corner the line passes
	if (a.x > CORNER.x) == (b.x > CORNER.x):
		return false
	var u := (CORNER.x - a.x) / (b.x - a.x)
	return lerpf(a.z, b.z, u) < CORNER.y - 0.001


## The model's own empties when they make sense, else the ones above. "anvil" is where sparks fly, it isn't walked to.
static func spots(town: Node) -> Dictionary:
	var out := SPOTS.duplicate()
	out["anvil"] = Vector3(6.64, 0.95, -2.43)
	if town == null:
		return out
	for k in out.keys():
		var n := town.find_child("spot_" + k, true, false)
		if n is Node3D:
			var p: Vector3 = (n as Node3D).position
			if k == "anvil":
				if p.is_finite() and p.length() < 20.0:
					out[k] = Vector3(p.x, 0.95, p.z)
			elif p.is_finite() and near(p).distance_to(p) < 0.6:
				out[k] = near(p)
	return out
