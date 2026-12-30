extends RefCounted
## Which file stands for which figure, item or place, and the few things the game must know about it (2026-12-29): realm/models.json, one
## entry per model. An entry only needs what differs. No entry, no list, or nonsense in it: the file with the usual name, as before.
## How to replace one: realm/REPLACING-ART.md.

const LIST := "res://realm/models.json"

static var _all: Variant = null   # key -> Dictionary


static func entry(key: String) -> Dictionary:
	if _all == null:
		var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(LIST)) if FileAccess.file_exists(LIST) else {}
		_all = got if got is Dictionary else {}
	var e: Variant = (_all as Dictionary).get(key, {})
	return e if e is Dictionary else {}


## Where the model is: a candidate on trial, the entry's own file, or `usual`.
static func file(key: String, usual: String) -> String:
	var on_trial := trial(key)
	if on_trial != "":
		return on_trial
	var f: Variant = entry(key).get("file", "")
	return f if f is String and f.begins_with("res://") and ResourceLoader.exists(f) else usual


static func num(key: String, what: String, usual: float) -> float:
	var v: Variant = entry(key).get(what, usual)
	return float(v) if (v is float or v is int) and is_finite(float(v)) else usual


static func names(key: String, what: String) -> Array:
	var v: Variant = entry(key).get(what, [])
	return v if v is Array else []


## Seconds until the blow of a move lands, when this model's differs from the usual (actor.gd LANDS).
static func lands(key: String, move: String, usual: float) -> float:
	var l: Variant = entry(key).get("lands", {})
	var v: Variant = (l as Dictionary).get(move, usual) if l is Dictionary else usual
	return clampf(float(v), 0.05, 5.0) if v is float or v is int else usual


static func trial(key: String) -> String:
	return ""


## How much room a model takes, in its parent's space. In its rest pose.
static func box(root: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for m in root.find_children("*", "MeshInstance3D", true, false) + ([root] if root is MeshInstance3D else []):
		var mi: MeshInstance3D = m
		if mi.mesh == null:
			continue
		var x := Transform3D.IDENTITY
		var n: Node = mi
		while n != root and n is Node3D:
			x = (n as Node3D).transform * x
			n = n.get_parent()
		var b: AABB = root.transform * x * mi.mesh.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out


## A packed model, or null when it isn't there or can't be read.
static func scene(path: String) -> PackedScene:
	var got: Variant = load(path) if ResourceLoader.exists(path) else null
	return got if got is PackedScene else null
