extends RefCounted
## The Tavern's news (Tavern A, decided 2026-12-10; built 2026-12-24): hand-offs between the AIs, read-only.
## Reads every "handoffs" folder of a shared ChatGPT workspace (~/Documents/ChatGPT/<project>/handoffs, or one folder
## set in Settings) and the Shared Brain's Bridge Log. A hand-off is a .md file whose first lines are --- id, title,
## status, from, to, user_approval --- . Nothing is ever written or sent.

const EVERY_MS := 15000.0
const STALE_MS := 14.0 * 86400000.0
var scrolls: Array = []    # {id, title, status, kind, from, to, at (ms), path, project, back}
var letters: Array = []    # hand-off notes without an id: {title, to, at, path, project}
var errands: Array = []    # Bridge Log rows, newest first: {date, who, task, result}
var found := false         # any source at all?
var _at := -1.0e12
var _cache := {}           # path -> [mtime, header]


func refresh(now: float, folder: String, bridge: String) -> void:
	if absf(now - _at) < EVERY_MS:
		return
	_at = now
	scrolls = []
	letters = []
	var tops: Array = []
	if folder != "":
		tops.append(folder.trim_suffix("/"))
	else:
		var base := preload("res://cfg.gd").documents() + "/ChatGPT"
		var d := DirAccess.open(base)
		if d:
			for sub in d.get_directories():
				tops.append(base + "/" + sub)
	found = false
	for top in tops:
		var hd: String = top if str(top).get_file() == "handoffs" else str(top) + "/handoffs"
		if DirAccess.dir_exists_absolute(hd):
			found = true
			_read_folder(hd, hd.get_base_dir().get_file())
	_read_bridge(bridge)
	scrolls.sort_custom(func(a, b): return a["at"] > b["at"])
	letters.sort_custom(func(a, b): return a["at"] > b["at"])


func _read_folder(hd: String, project: String) -> void:
	var reports := {}
	var briefs: Array = []
	var top := DirAccess.open(hd)
	if top == null:
		return
	for sub in top.get_directories():
		if sub == "archive":
			continue
		var da := DirAccess.open(hd + "/" + sub)
		if da == null:
			continue
		for fn in da.get_files():
			if not fn.ends_with(".md") or fn.begins_with("TEMPLATE"):
				continue
			var p := hd + "/" + sub + "/" + fn
			var at := float(FileAccess.get_modified_time(p)) * 1000.0
			var h := _header(p)
			if h.has("id") and h.has("status"):
				if h.has("completed") or fn.contains("_report"):
					reports[h["id"]] = {"at": at, "path": p, "status": h["status"]}
				else:
					h["at"] = at
					h["path"] = p
					briefs.append(h)
			else:
				letters.append({"title": fn.get_basename().replace("_", " ").replace("-", " "), "to": sub.trim_prefix("to-").capitalize().replace("Chatgpt", "ChatGPT"), "at": at, "path": p, "project": project})
	for h in briefs:
		var back: Dictionary = reports.get(h["id"], {})
		var at := maxf(float(h["at"]), float(back.get("at", 0.0)))
		var k := kind(str(back.get("status", h["status"])), str(h.get("user_approval", "")))
		if k == "archived":
			continue
		if k in ["seal", "road", "blocked"] and _at - at > STALE_MS:
			k = "note"   # quiet for two weeks: history, not something under way
		scrolls.append({"id": str(h["id"]), "title": str(h.get("title", h["id"])), "status": str(back.get("status", h["status"])), "kind": k,
			"from": _who(h.get("from", "?")), "to": _who(h.get("to", "?")), "at": at, "path": str(back.get("path", h["path"])), "project": project, "back": not back.is_empty(), "goal": str(h.get("_goal", ""))})


## What a status line means, by its first words: seal (your OK is needed), road (under way), blocked, back (finished),
## archived, or note (plans, reviews and research that ask for nothing).
static func kind(status: String, approval := "") -> String:
	var s := status.strip_edges().to_upper()
	if s.begins_with("DONE") or s.begins_with("BUILT"):
		return "back"
	if s.begins_with("DRAFT"):
		return "seal" if approval == "" else "road"
	if s.begins_with("WAITING ON USER") or s.begins_with("AWAITING USER"):
		return "seal"
	if s.begins_with("APPROVED") or s.begins_with("IN PROGRESS"):
		return "road"
	if s.begins_with("BLOCKED"):
		return "blocked"
	return "archived" if s.begins_with("ARCHIVED") else "note"


## "ChatGPT (Gameplay Discussion chat)" -> "ChatGPT"
static func _who(v: Variant) -> String:
	return str(v).get_slice(" (", 0).strip_edges()


## The --- block at the top of a hand-off, as {key: value}. {} when the file has none.
func _header(path: String) -> Dictionary:
	var mt := FileAccess.get_modified_time(path)
	if _cache.has(path) and _cache[path][0] == mt:
		return (_cache[path][1] as Dictionary).duplicate()
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var head := f.get_buffer(mini(f.get_length(), 6000)).get_string_from_utf8()
	var out := parse_header(head)
	if not out.is_empty():
		out["_goal"] = goal(head)
	_cache[path] = [mt, out]
	return out.duplicate()


## What the job is about, in its own words: the first plain paragraph after the header.
static func goal(text: String) -> String:
	var body := text.replace("\r", "").substr(maxi(0, text.replace("\r", "").find("\n---\n", 4) + 5))
	for para in body.split("\n\n", false):
		var out := ""
		for ln in para.split("\n", false):
			var t := ln.strip_edges()
			if t.begins_with("#") or t.begins_with("|") or t.begins_with(">") or t.begins_with("- ") or t.begins_with("<!--"):
				continue
			out += " " + t
		out = RegEx.create_from_string("\\[([^\\]]+)\\]\\([^)]*\\)").sub(out.replace("**", "").replace("`", ""), "$1", true).strip_edges()
		if out.length() > 30:
			return out if out.length() <= 240 else out.left(out.left(240).rfind(" ")) + "…"
	return ""


static func parse_header(text: String) -> Dictionary:
	var out := {}
	var lines := text.replace("\r", "").split("\n")
	if lines.is_empty() or lines[0].strip_edges() != "---":
		return out
	for i in range(1, mini(lines.size(), 40)):
		var ln: String = lines[i]
		if ln.strip_edges() == "---":
			return out
		var c := ln.find(":")
		if c > 0 and not ln.begins_with(" "):
			var v := ln.substr(c + 1).strip_edges()
			if v.begins_with("\""):
				var e := v.find("\"", 1)
				v = v.substr(1, e - 1) if e > 0 else v.substr(1)
			elif v.contains(" #"):
				v = v.left(v.find(" #")).strip_edges()   # a note after the value
			out[ln.left(c).strip_edges()] = v
	return {}   # the block never closed


func _read_bridge(path: String) -> void:
	errands = []
	var f := FileAccess.open(path, FileAccess.READ) if path != "" else null
	if f == null:
		return
	found = true
	errands = parse_bridge(f.get_as_text())


static func parse_bridge(text: String) -> Array:
	var out: Array = []
	for ln in text.replace("\r", "").split("\n"):
		if not ln.begins_with("| 20"):
			continue
		var c := ln.trim_prefix("|").trim_suffix("|").split(" | ")
		if c.size() >= 4:
			out.append({"date": c[0].strip_edges(), "who": c[1].strip_edges(), "task": c[2].strip_edges(), "result": " | ".join(c.slice(3)).strip_edges()})
	out.reverse()
	return out
