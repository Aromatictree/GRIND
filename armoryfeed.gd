extends RefCounted
## The Armory: every skill, mod and script
## found on this PC, read from their own files, plus anything you add by hand. Read-only towards those files.

static var MINE: String:
	get: return preload("res://cfg.gd").at("user://armory.json")
const KINDS := [["skill", "Skills", "type /name in a Claude tab"], ["mod", "Mods", "change how Claude itself looks and acts"], ["script", "Scripts", "run by themselves or by a shortcut"], ["game", "Game mods", "change a game"], ["gpt", "ChatGPT skills", "used by ChatGPT"], ["mine", "Added by you", ""]]
var items: Array = []      # {kind, name, about, path}
var _at := -1.0e12


func refresh(now: float, claude: String, codex: String, game_dirs: Array = []) -> bool:
	if absf(now - _at) < 60000.0:
		return false
	_at = now
	var was := items.hash()
	items = []
	_skills(claude + "/skills", "skill")
	var docs := preload("res://cfg.gd").documents() + "/ChatGPT"
	var dd: DirAccess = null
	if codex != "":   # "" = ChatGPT is switched off: nothing of it is read
		_skills(codex + "/skills", "gpt")
		dd = DirAccess.open(docs)
	if dd:
		for p in dd.get_directories():
			_skills(docs + "/" + p + "/skills", "gpt")
	var md := DirAccess.open(claude + "/mods")
	if md:
		for m in md.get_directories():
			var pj := claude + "/mods/" + m + "/.claude-plugin/plugin.json"
			var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(pj)) if FileAccess.file_exists(pj) else null
			if j is Dictionary:
				items.append({"kind": "mod", "name": str(j.get("name", m)), "about": tidy(str(j.get("description", ""))), "path": pj})
	var sd := DirAccess.open(claude + "/hud")
	if sd:
		for fn in sd.get_files():
			if fn.get_extension() in ["js", "ps1", "py"]:
				var f := FileAccess.open(claude + "/hud/" + fn, FileAccess.READ)
				if f:
					items.append({"kind": "script", "name": fn.get_basename(), "about": comment(f.get_buffer(mini(f.get_length(), 1500)).get_string_from_utf8()), "path": claude + "/hud/" + fn})
	for gd in game_dirs:
		_game_mods(str(gd))
	for x in mine():
		items.append({"kind": "mine", "name": str(x.get("name", "?")), "about": str(x.get("about", "")), "path": str(x.get("path", ""))})
	return items.hash() != was


## Mods for other games: each folder in dir is one; its read-me (or info.json) says what it does.
func _game_mods(dir: String) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	for m in d.get_directories():
		if m.begins_with(".") or m.to_lower() in ["delete me", "backup", "backups"] or items.any(func(i): return i["path"].begins_with(dir + "/" + m)):
			continue
		var about := ""
		var path := dir + "/" + m
		for fn in DirAccess.get_files_at(path):
			if fn.to_lower() in ["readme.md", "readme.txt"]:
				path = dir + "/" + m + "/" + fn
				for ln in FileAccess.get_file_as_string(path).left(3000).replace("\r", "").split("\n"):
					var t := ln.strip_edges()
					if t != "" and not t.begins_with("#") and not t.begins_with("!") and not t.begins_with("---"):
						about = tidy(t.replace("**", "").replace("`", ""))
						break
				break
		items.append({"kind": "game", "name": m, "about": about if about != "" else "A game mod. Add a README.md to say what it does", "path": path})


func _skills(dir: String, kind: String) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	for s in d.get_directories():
		var p := dir + "/" + s + "/SKILL.md"
		if FileAccess.file_exists(p):
			var f := FileAccess.open(p, FileAccess.READ)
			var head := f.get_buffer(mini(f.get_length(), 4000)).get_string_from_utf8()
			items.append({"kind": kind, "name": s, "about": tidy(_field(head, "description")), "path": p})


static func _field(head: String, key: String) -> String:
	var i := head.find("\n" + key + ":")
	if i < 0:
		return ""
	var v := head.substr(i + key.length() + 2)
	return v.left(v.find("\n")).strip_edges().trim_prefix("\"").trim_suffix("\"") if v.contains("\n") else v.strip_edges()


## The first real comment of a script, joined over its lines.
static func comment(text: String) -> String:
	var out := ""
	for ln in text.replace("\r", "").split("\n"):
		var t := ln.strip_edges()
		if t.begins_with("#!") or (t == "" and out == ""):
			continue
		if t.begins_with("//") or t.begins_with("#") or t.begins_with("*") or t.begins_with("/*"):
			out += " " + t.lstrip("/#* ").trim_suffix("*/")
		elif out != "":
			break
		elif not t.begins_with("'use strict'"):
			break
	return tidy(out)


## The first sentence, without dates in brackets or "Use when…".
static func tidy(s: String) -> String:
	s = RegEx.create_from_string("\\s*\\((A-\\d+|\\d{4}-\\d\\d-\\d\\d|[^)]*20\\d\\d-\\d\\d-\\d\\d[^)]*)\\)").sub(s, "", true)
	s = " ".join(s.split(" ", false))
	var cut := s.length()
	for stop in [". ", " Use when", " Use this"]:
		var i := s.find(stop)
		if i > 12:
			cut = mini(cut, i)
	return s.left(cut).strip_edges().trim_suffix(".").left(170)


static func mine() -> Array:
	var j: Variant = preload("res://savefile.gd").read(MINE)
	return (j as Array).filter(func(x): return x is Dictionary) if j is Array else []


func add(name: String, about: String, path: String) -> void:
	var a := mine()
	a.append({"name": name.strip_edges().left(60), "about": about.strip_edges().left(200), "path": path.strip_edges().replace("\\", "/")})
	_keep(a)


func remove(name: String) -> void:
	_keep(mine().filter(func(x): return str(x.get("name")) != name))


func _keep(a: Array) -> void:
	preload("res://savefile.gd").write(MINE, JSON.stringify(a, "  "))
	_at = -1.0e12
