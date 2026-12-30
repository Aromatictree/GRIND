extends RefCounted
## A finished (or running) fight, read back from Claude's own chat file: every move with its time, and every helper with its
## job, start and end. Read-only, nothing is kept. Runs in a worker thread: some chats are 200 MB.

const BattleLog := preload("res://battlelog.gd")
const CHUNK := 8000000
const MAX_READ := 160000000


## {ok, moves: [{at, kind, text, by, ok}], helpers: [...], start, end}
static func read(path: String, start: float, end: float) -> Dictionary:
	var out := {"ok": false, "moves": [], "helpers": [], "start": start, "end": end}
	var f := FileAccess.open(path, FileAccess.READ) if path != "" else null
	if f == null:
		return out
	var calls := {}      # tool_use id -> [name, input]
	var agents := {}     # tool_use id of an Agent call -> true when it failed
	var off := _seek(f, start)
	var n := f.get_length()
	var spent := 0
	var over := false
	while off < n and not over and spent < MAX_READ:
		f.seek(off)
		var buf := f.get_buffer(mini(CHUNK, n - off))
		var cut := buf.rfind(10)
		if cut < 0:
			off += buf.size()   # one giant line (a pasted picture)
			spent += buf.size()
			continue
		for line in buf.slice(0, cut).get_string_from_utf8().split("\n", false):
			var head := line.left(160)
			if head.contains("\"type\":\"api-request") or not (line.contains("\"tool_use\"") or line.contains("\"tool_result\"")):
				continue
			var j: Variant = JSON.parse_string(line)
			if not (j is Dictionary) or not str(j.get("type", "")) in ["assistant", "user"] or not (j.get("message") is Dictionary) or not (j["message"].get("content") is Array):
				continue
			var at := BattleLog.iso_ms(str(j.get("timestamp", "")))
			if at < start - 500.0:
				continue
			if at > end + 500.0:
				over = true
				break
			for p in j["message"]["content"]:
				if p is Dictionary:
					_part(p, at, calls, agents, out["moves"])
		off += cut + 1
		spent += cut + 1
	out["helpers"] = helpers(path, start, end, agents, out["moves"])
	(out["moves"] as Array).sort_custom(func(x, y): return x["at"] < y["at"])
	out["ok"] = true
	return out


static func _part(p: Dictionary, at: float, calls: Dictionary, agents: Dictionary, moves: Array) -> void:
	if str(p.get("type")) == "tool_use":
		var nm := str(p.get("name", "?"))
		var inp: Dictionary = p["input"] if p.get("input") is Dictionary else {}
		calls[str(p.get("id", ""))] = [nm, inp]
		if nm in ["Agent", "Task"]:
			agents[str(p.get("id", ""))] = false
			moves.append({"at": at, "kind": "summon", "by": "summoner", "text": "%s: %s" % [inp.get("subagent_type", "Ally"), inp.get("description", "")], "ally": str(inp.get("subagent_type", "Ally")), "tool": nm})
		elif is_test(nm, inp):
			moves.append({"at": at, "kind": "test", "by": "abe", "text": say(nm, inp), "ok": true, "tool": nm, "id": str(p.get("id", ""))})
		else:
			moves.append({"at": at, "kind": "tool", "by": hero(nm), "text": say(nm, inp), "tool": nm})
	elif str(p.get("type")) == "tool_result" and p.get("is_error") == true:
		var id := str(p.get("tool_use_id", ""))
		if agents.has(id):
			agents[id] = true
		var c: Array = calls.get(id, ["A step", {}])
		for m in moves:
			if m.get("id", "") == id and id != "":
				m["ok"] = false   # that test run failed: the healer's spell fizzles
				return
		moves.append({"at": at, "kind": "hit", "by": hero(c[0]), "text": str(c[0]) + " failed", "tool": str(c[0])})


static func _helper_moves(buf: PackedByteArray, start: float, end: float, ally: String, moves: Array) -> void:
	var calls := {}
	var mine: Array = []
	for line in buf.get_string_from_utf8().split("\n", false):
		if not (line.contains("\"tool_use\"") or line.contains("\"tool_result\"")):
			continue
		var j: Variant = JSON.parse_string(line)
		if j is Dictionary and str(j.get("type", "")) in ["assistant", "user"] and j.get("message") is Dictionary and j["message"].get("content") is Array:
			var at := BattleLog.iso_ms(str(j.get("timestamp", "")))
			for p in j["message"]["content"]:
				if p is Dictionary and at <= end:
					_part(p, at, calls, {}, mine)
	for m in mine:
		if float(m["at"]) >= start:
			m["helper"] = ally
			moves.append(m)


## The jobs, as party-hud and grind-feed.js give them out.
static func hero(tool: String) -> String:
	if tool in ["Edit", "Write", "MultiEdit", "NotebookEdit"]:
		return "kite"
	if tool in ["Bash", "PowerShell"]:
		return "mage"
	if tool in ["SendMessage", "ListAgents", "TaskOutput", "TaskStop", "Agent", "Task"]:
		return "summoner"
	if tool in ["Read", "Grep", "Glob", "LS", "WebFetch", "WebSearch", "ToolSearch"] or (tool.begins_with("mcp__") and RegEx.create_from_string("(?i)read|get|list|search|fetch|query").search(tool) != null):
		return "stranger"
	return "lead"


static func is_test(tool: String, inp: Dictionary) -> bool:
	return tool in ["Bash", "PowerShell"] and RegEx.create_from_string("(?i)(^|[\\s\"'\\\\/&;|])(run_all\\w*|run_tests?|pytest|jest|vitest|gut|tests?(\\.cmd|\\.ps1|\\.bat|\\.sh)?)([\\s\"'\\\\/&;|.]|$)|\\bnpm (run )?test\\b").search(str(inp.get("command", ""))) != null


static func say(tool: String, inp: Dictionary) -> String:
	var t := tool.get_slice("__", tool.count("__")) if tool.begins_with("mcp__") else tool
	for k in ["file_path", "notebook_path", "path"]:
		if inp.has(k):
			return "%s %s" % [t, str(inp[k]).replace("\\", "/").get_file()]
	for k in ["description", "command", "pattern", "query", "url"]:
		if str(inp.get(k, "")) != "":
			return "%s: %s" % [t, " ".join(str(inp[k]).left(90).split("\n", false)).left(70)]
	return t


## Where to begin reading: halving in on the last spot that is still before the fight.
static func _seek(f: FileAccess, start: float) -> int:
	var lo := 0
	var hi := f.get_length()
	while hi - lo > 2000000:
		var mid := lo + (hi - lo) / 2
		f.seek(mid)
		var at := BattleLog._first_stamp(f.get_buffer(1500000).get_string_from_ascii())
		if at > 0.0 and at < start:
			lo = mid
		else:
			hi = mid
	if lo > 0:   # to the start of a line
		f.seek(lo)
		var b := f.get_buffer(1500000)
		var nl := b.find(10)
		lo += nl + 1 if nl >= 0 else b.size()
	return lo


## The helpers that were out during the fight, also ones sent earlier. `moves`: their steps are added to it.
## [{ally, task, start, end, calls, tokens, state: done|failed|working|stopped, depth}].
static func helpers(path: String, start: float, end: float, failed := {}, moves: Variant = null) -> Array:
	var out: Array = []
	var stack: Array = [path.trim_suffix(".jsonl") + "/subagents"]
	var now := Time.get_unix_time_from_system() * 1000.0
	while not stack.is_empty():
		var d: String = stack.pop_back()
		var da := DirAccess.open(d)
		if da == null:
			continue
		for sub in da.get_directories():
			stack.append(d + "/" + sub)
		for fn in da.get_files():
			if not fn.ends_with(".meta.json"):
				continue
			var log_path := d + "/" + fn.trim_suffix(".meta.json") + ".jsonl"
			var touched := float(FileAccess.get_modified_time(log_path)) * 1000.0
			if touched < start - 1000.0:
				continue
			var m: Variant = JSON.parse_string(FileAccess.get_file_as_string(d + "/" + fn))
			var f := FileAccess.open(log_path, FileAccess.READ)
			if not (m is Dictionary) or f == null:
				continue
			var a := BattleLog._first_stamp(f.get_buffer(mini(f.get_length(), 300000)).get_string_from_utf8())
			if a <= 0.0 or a > end + 500.0:
				continue
			var h := {"ally": str(m.get("agentType", "Ally")), "task": str(m.get("description", "")), "start": a, "end": maxf(a, touched), "depth": maxi(0, int(BattleLog.num(m.get("spawnDepth"), 1.0)) - 1), "calls": 0, "tokens": 0.0}
			f.seek(0)
			if f.get_length() < 30000000:
				var ids := {}
				var uses := {}
				var buf := f.get_buffer(f.get_length())
				BattleLog._count(buf, a, ids, uses)
				if moves is Array:
					_helper_moves(buf, start, end, str(h["ally"]), moves)
				h["calls"] = uses.keys().filter(func(k): return not str(k).begins_with("skill|")).size()
				var s := BattleLog._sum(ids)
				h["tokens"] = s[0] + s[2]
			var id := str(m.get("toolUseId", ""))
			h["state"] = "failed" if failed.get(id, false) else ("done" if m.get("finished") == true else ("working" if now - touched < 120000.0 else "stopped"))
			out.append(h)
	out.sort_custom(func(x, y): return x["start"] < y["start"])
	return out
