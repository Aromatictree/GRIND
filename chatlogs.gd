extends RefCounted
## Every chat on this PC, newest first (2026-12-24): Claude Code tabs (~/.claude/projects) and ChatGPT's Work/Codex chats
## (~/.codex/sessions). Read-only, and listed by a thread. Plain chats in the ChatGPT or Claude apps leave no log here.

const MOST := 80
var rows: Array = []      # {ai, name, at (s), size, path, you}
var busy := false
var _job := -1
var _done: Variant = null
var _seen := {}           # path -> [mtime, row]: only changed logs are read again


func refresh(claude: String, codex_logs: Array, codex_names: Dictionary, names: Dictionary) -> bool:
	if _done is Array:
		rows = _done
		_done = null
		busy = false
		return true
	if busy:
		return false
	finish()
	busy = true
	var logs := codex_logs.duplicate()
	var cn := codex_names.duplicate()
	var nm := names.duplicate()
	_job = WorkerThreadPool.add_task(func(): set_deferred("_done", _scan(claude, logs, cn, nm)))
	return false


func finish() -> void:
	if _job >= 0:
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1


func _scan(claude: String, logs: Array, cn: Dictionary, nm: Dictionary) -> Array:
	var all: Array = []
	var top := DirAccess.open(claude + "/projects")
	if top:
		for d in top.get_directories():
			for fn in DirAccess.get_files_at(claude + "/projects/" + d):
				if fn.ends_with(".jsonl"):
					var p := claude + "/projects/" + d + "/" + fn
					all.append([FileAccess.get_modified_time(p), p, "claude", d])
	for l in logs:
		all.append([l[0], l[1], "chatgpt", ""])
	all.sort_custom(func(a, b): return a[0] > b[0])
	var out: Array = []
	for a in all:
		if out.size() >= MOST:
			break
		if _seen.has(a[1]) and _seen[a[1]][0] == a[0]:
			if not (_seen[a[1]][1] as Dictionary).is_empty():
				out.append(_seen[a[1]][1])
			continue
		var row := _row(a, cn, nm)
		_seen[a[1]] = [a[0], row]
		if not row.is_empty():
			out.append(row)
	return out


func _row(a: Array, cn: Dictionary, nm: Dictionary) -> Dictionary:
	var f := FileAccess.open(a[1], FileAccess.READ)
	if f == null:
		return {}
	var size := f.get_length()
	var name := ""
	if a[2] == "claude":
		name = str(nm.get(str(a[3]).to_lower(), str(a[3]).get_slice("--", str(a[3]).get_slice_count("--") - 1).replace("-", " ")))
	else:
		var j: Variant = JSON.parse_string(f.get_line())
		var p: Variant = j.get("payload") if j is Dictionary else null
		if not (p is Dictionary) or not (p.get("source") is String) or p.get("parent_thread_id") != null:
			return {}   # ChatGPT's own helpers
		name = str(cn.get(str(p.get("id", "")), str(p.get("cwd", "")).replace("\\", "/").get_file()))
	var talk := read(a[1], a[2], 1, 400000)
	if not talk.any(func(m): return m["who"] == "you") and size > 400000:
		talk = read(a[1], a[2], 1)   # a long reply or pictures at the end: look further back
	var you := ""
	for m in talk:
		if m["who"] == "you":
			you = m["text"]
	if talk.is_empty() and size < 3000:
		return {}
	return {"ai": a[2], "name": name, "at": a[0], "size": size, "path": a[1], "you": " ".join(you.split("\n", false)).left(160)}


## The last `n` things you said in a chat with what came back: [{who, text, at}], oldest first.
static func read(path: String, ai: String, n: int, most := 6000000) -> Array:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return []
	var size := f.get_length()
	var take := mini(size, most)
	f.seek(size - take)
	var lines := f.get_buffer(take).get_string_from_utf8().split("\n", false)
	var out: Array = []
	var yours := 0
	for i in range(lines.size() - 1, 0 if take < size else -1, -1):
		var ln: String = lines[i]
		var m := _claude(ln) if ai == "claude" else _codex(ln)
		if m.is_empty():
			continue
		if m["who"] == ai and not out.is_empty() and out[-1]["who"] == ai:
			if out[-1]["text"].length() < 6000:
				out[-1]["text"] = m["text"] + "\n\n" + out[-1]["text"]   # one reply written in several parts
			continue
		if m["who"] == "you" and not out.is_empty() and out[-1]["who"] == "you" and out[-1]["text"] == m["text"]:
			continue
		out.append(m)
		if m["who"] == "you":
			yours += 1
			if yours >= n:
				break
	out.reverse()
	return out


static func _claude(ln: String) -> Dictionary:
	if not (ln.contains("\"type\":\"assistant\"") or ln.contains("\"type\":\"user\"")) or (ln.length() > 400000):
		return {}
	var e: Variant = JSON.parse_string(ln)
	if not (e is Dictionary) or e.get("isMeta", false) or e.get("isSidechain", false) or not (e.get("message") is Dictionary):
		return {}
	var org: Variant = e.get("origin")
	if e.has("pluginPrompt") or (org is Dictionary and str(org.get("kind", "user")) not in ["user", "human"]):
		return {}
	var c: Variant = e["message"].get("content")
	var t := ""
	if c is String:
		t = c
	elif c is Array:
		for p in c:
			if p is Dictionary and str(p.get("type", "")) == "text":
				t += str(p.get("text", "")) + "\n"
	t = t.strip_edges()
	var mine: bool = str(e.get("type", "")) == "user"
	if t == "" or (mine and (t.begins_with("<") or t.begins_with("[Request interrupted"))):
		return {}
	return {"who": "you" if mine else "claude", "text": t, "at": preload("res://battlelog.gd").iso_ms(str(e.get("timestamp", ""))) / 1000.0}


static func _codex(ln: String) -> Dictionary:
	if not ln.left(200).contains("\"type\":\"event_msg\"") or ln.length() > 400000:
		return {}
	var e: Variant = JSON.parse_string(ln)
	var p: Variant = e.get("payload") if e is Dictionary else null
	if not (p is Dictionary):
		return {}
	var at := Time.get_unix_time_from_datetime_string(str(e.get("timestamp", "")).left(19))
	if str(p.get("type")) == "task_complete" and p.get("last_agent_message") is String:
		return {"who": "chatgpt", "text": str(p["last_agent_message"]).strip_edges(), "at": at}
	if str(p.get("type")) == "item_completed" and p.get("item") is Dictionary and str(p["item"].get("type")) == "UserMessage":
		var t := ""
		for c in p["item"].get("content", []):
			if c is Dictionary and c.get("text") is String:
				t += str(c["text"])
		if t.strip_edges() != "":
			return {"who": "you", "text": t.strip_edges(), "at": at}
	return {}
