extends RefCounted
## GRIND's two parts, 2D and 3D: files beside GRIND.exe that the installer puts there or leaves out (2026-12-30).
## The program itself holds everything both need. packs.json (made by release/parts.py, inside the program) says which file each
## part is and what it must look like. No packs.json: nothing was split off (the project itself, or a build in one file).
## A part that is absent, cut off or from another version is never loaded; GRIND starts with what is left.

const Cfg := preload("res://cfg.gd")
const LIST := "res://packs.json"
const SAMPLE := {"2d": "res://town2d.gd", "3d": "res://realm/battle3d.gd"}
const AGAIN := "Run GRIND-Setup again"

static var _state := {}   # "2d" / "3d" -> "" (there) or "missing" / "damaged"


## Once, at the start, before anything asks for a room or the town.
static func load_parts() -> void:
	_state = {}
	var folder := OS.get_executable_path().get_base_dir()
	if not OS.has_feature("template") and OS.has_environment("GRIND_PARTS"):   # test aid; a built program never looks at it
		folder = OS.get_environment("GRIND_PARTS")
	if FileAccess.file_exists(LIST):
		var all: Variant = JSON.parse_string(FileAccess.get_file_as_string(LIST))
		for part in SAMPLE:
			var want: Variant = all.get(part) if all is Dictionary else null
			_state[part] = _load(folder, want) if want is Dictionary else "missing"
			if _state[part] == "" and not ResourceLoader.exists(SAMPLE[part]):
				_state[part] = "damaged"
	print("PARTS 2d=%s 3d=%s" % ["yes" if has("2d") else _state.get("2d", "missing"), "yes" if has("3d") else _state.get("3d", "missing")])


static func _load(folder: String, want: Dictionary) -> String:
	var path := folder.path_join(str(want.get("file", "")))
	if not FileAccess.file_exists(path):
		return "missing"
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() != int(want.get("size", -1)):
		return "damaged"
	f.close()
	if FileAccess.get_sha256(path) != str(want.get("sha256", "")):
		return "damaged"
	return "" if ProjectSettings.load_resource_pack(path, false) else "damaged"


static func has(part: String) -> bool:
	return _state.get(part, "") == "" and ResourceLoader.exists(SAMPLE[part])


## Why a part can't be used, in plain words, or "".
static func why(part: String) -> String:
	if has(part):
		return ""
	var n := part.to_upper()
	if _state.get(part, "missing") == "damaged":
		return "The %s part is damaged or from another version, so GRIND leaves it out. %s to repair it. Your saves stay." % [n, AGAIN]
	return "The %s part isn't installed. %s to add it. Your saves stay." % [n, AGAIN]


## What you get: your own choice where both parts are there, else the one that is. Your saved choice stays as it was.
static func battles_3d() -> bool:
	return has("3d") and (not has("2d") or str(Cfg.data.get("battle_view", "classic")) == "3d")


static func town_3d() -> bool:
	var mode := str(Cfg.data.get("town_view", "auto"))
	return has("3d") and (not has("2d") or mode == "3d" or (mode == "auto" and battles_3d()))


## The Settings page: what the box shows, whether a choice is closed, and the line under it.
static func shown(key: String, saved: Variant) -> Variant:
	if key == "battle_view" and not (has("2d") and has("3d")):
		return "3d" if battles_3d() else "classic"
	if key == "town_view" and saved != "auto" and not (has("2d") and has("3d")):
		return "3d" if town_3d() else "2d"
	return saved


static func closed(key: String, choice: Variant) -> bool:
	if key == "battle_view" or key == "town_view":
		if choice == "3d":
			return not has("3d")
		if choice == "classic" or choice == "2d":
			return not has("2d") and (has("3d") or key == "town_view")   # with neither part, 2D battles are what still works
	return false


static func note(key: String, usual: String) -> String:
	if key in ["battle_view", "town_view", "rooms3d"]:
		if not has("3d"):
			return why("3d")
		if not has("2d") and key != "rooms3d":
			return why("2d")
	return usual
