extends RefCounted
## ChatGPT desktop chats as battle rooms. Read-only.
## The ChatGPT desktop app writes its Work/Codex chats to ~/.codex/sessions/<y>/<m>/<d>/rollout-*.jsonl while they
## run: task_started, every finished step, token counts, task_complete. This turns each recent chat into the same
## dictionary a Claude tab's feed gives (main.gd _load_tabs), so rooms, sounds, Radar, Home and mini all just work.
## Plain ChatGPT chats (no files, no commands) write nothing on this PC, so they can't show up.
## Only new bytes are read after the first look (some logs are 200 MB).

const LIST_MS := 5000.0          # how often the folders are listed for new or woken chats
const FIRST_BYTES := 3000000     # how far back the first look goes (then 12 and 42 MB when the turn started earlier than that)
const EVENTS := 30
const STALL_MS := 900000.0       # "working" with nothing written for 15 min (app closed mid-turn): treat as resting

var _files := {}                 # path -> {id, name, cwd, skip, off, ...state}
var _names := {}                 # chat id -> its title in the app
var _names_mt := -1
var _listed := -1.0e12
var _recent: Array = []
var _last_at := -1.0e12
var threaded := false            # main.gd turns this on: listing every log takes about 20 ms, too long for one frame
var logs: Array = []             # [modified (s), path] of every log, newest first
var _job := -1
var _job_out: Variant = null
var _last: Array = []


## Tabs for every ChatGPT chat that is working, or finished within keep_ms.
func tabs(codex_dir: String, now: float, keep_ms: float) -> Array:
	if absf(now - _last_at) < 700.0:
		return _last
	_last_at = now
	if now - _listed >= LIST_MS or now < _listed:
		_listed = now
		_look(codex_dir.path_join("sessions"))
		_load_names(codex_dir.path_join("session_index.jsonl"))
	if _job_out is Array:
		logs = _job_out
		_job_out = null
	var since := now - maxf(keep_ms, STALL_MS)
	_recent = logs.filter(func(x): return float(x[0]) * 1000.0 >= since).map(func(x): return x[1])
	var out: Array = []
	for path in _recent:
		var st := _state(path)
		if st.is_empty() or st["skip"]:
			continue
		_read_new(path, st)
		var t := _tab(st, now, keep_ms)
		if not t.is_empty():
			out.append(t)
	# Never an empty chair: the newest Work chat keeps its room for a week
	if out.is_empty():
		for x in logs.slice(0, 40):
			if now - float(x[0]) * 1000.0 > 7.0 * 86400000.0:
				break
			var st2 := _state(x[1])
			if st2.is_empty() or st2["skip"]:
				continue
			_read_new(x[1], st2)
			var t2 := _tab(st2, now, 8.0 * 86400000.0)
			if not t2.is_empty():
				out.append(t2)
				break
	_last = out
	return out


func _look(top: String) -> void:
	if not threaded:
		logs = _list(top)
		return
	if _job >= 0:
		if not WorkerThreadPool.is_task_completed(_job):
			return
		WorkerThreadPool.wait_for_task_completion(_job)
	_job = WorkerThreadPool.add_task(func(): set_deferred("_job_out", _list(top)))


func finish() -> void:
	if _job >= 0:
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1


static func _list(top: String) -> Array:
	var out: Array = []
	var stack: Array = [[top, 0]]
	while not stack.is_empty():
		var it: Array = stack.pop_back()
		var da := DirAccess.open(it[0])
		if da == null:
			continue
		if int(it[1]) < 3:
			for sub in da.get_directories():
				stack.append([str(it[0]).path_join(sub), int(it[1]) + 1])
		for fn in da.get_files():
			if fn.ends_with(".jsonl"):
				var p := str(it[0]).path_join(fn)
				out.append([FileAccess.get_modified_time(p), p])
	out.sort_custom(func(a, b): return a[0] > b[0])
	return out


## The app's chat titles: one line per rename, the last one wins.
func _load_names(path: String) -> void:
	var mt := FileAccess.get_modified_time(path)
	if mt == _names_mt:
		return
	_names_mt = mt
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	while not f.eof_reached():
		var line := f.get_line()
		if line.begins_with("{"):
			var j: Variant = JSON.parse_string(line)
			if j is Dictionary and str(j.get("thread_name", "")) != "":
				_names[str(j.get("id", ""))] = str(j["thread_name"])


## First look at a log: whose chat it is. ChatGPT's own helpers (Guardian reviews, sub-agents) are skipped.
func _state(path: String) -> Dictionary:
	if _files.has(path):
		return _files[path]
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var j: Variant = JSON.parse_string(f.get_line())
	var p: Variant = j.get("payload") if j is Dictionary else null
	if not (p is Dictionary):
		return {}  # its first line may still be half written: try again next time
	var skip: bool = not (p.get("source") is String) or p.get("parent_thread_id") != null
	_files[path] = {"id": str(p.get("id", "")), "cwd": str(p.get("cwd", "")).replace("\\", "/"), "skip": skip,
		"opened": _iso_ms(str(p.get("timestamp", ""))), "off": -1, "working": false, "turn": {}, "events": [],
		"summons": {}, "hp": -1.0, "ended": 0.0, "seen_at": 0.0, "you": "", "ai": "", "you_at": "", "ai_at": ""}
	return _files[path]


func _read_new(path: String, st: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var n := f.get_length()
	var off := int(st["off"])
	if off > n:
		off = -1  # rewritten: start over
	if off >= 0:
		if n > off:
			st["off"] = off + _feed(f, off, n - off, false, st)
		return
	for take in [mini(n, FIRST_BYTES), mini(n, FIRST_BYTES * 4), mini(n, FIRST_BYTES * 14)]:
		st["events"] = []
		st["turn"] = {}
		st["summons"] = {}
		st["working"] = false
		st["ended"] = 0.0
		st["off"] = n - take + _feed(f, n - take, take, take < n, st)
		if (st["turn"] as Dictionary).has("startedAt") or take >= n:
			break
	# Steps but no start and no end in view: a very long turn that is still going
	if not (st["turn"] as Dictionary).has("startedAt") and float(st["ended"]) == 0.0 and not (st["events"] as Array).is_empty():
		st["working"] = true
		st["turn"]["startedAt"] = float(st["events"][0]["at"])


## Reads whole lines only; returns how many bytes were used (a half-written last line waits for the next look).
func _feed(f: FileAccess, from: int, count: int, partial: bool, st: Dictionary) -> int:
	f.seek(from)
	var buf := f.get_buffer(count)
	var end := buf.rfind(10)
	if end < 0:
		return 0
	var start := buf.find(10) + 1 if partial else 0
	if start <= end:
		for line in buf.slice(start, end).get_string_from_utf8().split("\n", false):
			# Only event lines matter; the rest (replies' raw parts, tool output) can be huge
			if line.substr(0, 200).contains("\"type\":\"event_msg\""):
				var j: Variant = JSON.parse_string(line)
				if j is Dictionary and j.get("payload") is Dictionary:
					_event(st, j["payload"], str(j.get("timestamp", "")))
	return end + 1


func _event(st: Dictionary, p: Dictionary, stamp: String) -> void:
	var at := _iso_ms(stamp)
	st["seen_at"] = maxf(float(st["seen_at"]), at)
	match str(p.get("type", "")):
		"task_started":
			st["working"] = true
			st["turn"] = {"startedAt": at, "calls": 0, "hits": 0, "tests": 0, "summons": 0}
			st["tok0"] = st.get("tok", {})       # for the after-battle report: totals and limits as the turn began
			st["lim0"] = st.get("lim", {})
		"task_complete", "turn_aborted":
			var ok: bool = p["type"] == "task_complete"
			st["working"] = false
			st["ended"] = at
			st["summons"] = {}
			if ok and p.get("last_agent_message") is String:
				st["ai"] = p["last_agent_message"]
				st["ai_at"] = stamp
			_add(st, at, "turn", "Turn complete" if ok else "Turn stopped", "", ok)
		"token_count":
			var info: Variant = p.get("info")
			_usage(st, p)
			if info is Dictionary and info.get("last_token_usage") is Dictionary and info.get("model_context_window") != null:
				var win := float(info["model_context_window"])
				var used := float(info["last_token_usage"].get("total_tokens", 0))
				if win > 0.0 and used > 0.0:
					st["hp"] = clampf(100.0 - used / win * 100.0, 0.0, 100.0)
		"item_completed":
			if p.get("item") is Dictionary:
				_item(st, p["item"], at, stamp)


## Token totals and limits, for the after-battle report (2026-12-24).
func _usage(st: Dictionary, p: Dictionary) -> void:
	var info: Variant = p.get("info")
	if info is Dictionary and info.get("total_token_usage") is Dictionary:
		var u: Dictionary = info["total_token_usage"]
		var re := float(u.get("cached_input_tokens", 0))
		st["tok"] = {"in": float(u.get("input_tokens", 0)) - re, "re": re, "out": float(u.get("output_tokens", 0))}
		if (st.get("tok0", {}) as Dictionary).is_empty() and info.get("last_token_usage") is Dictionary:
			# No total seen before this turn: everything but this first step came earlier
			var l: Dictionary = info["last_token_usage"]
			var lre := float(l.get("cached_input_tokens", 0))
			st["tok0"] = {"in": st["tok"]["in"] - float(l.get("input_tokens", 0)) + lre, "re": re - lre, "out": st["tok"]["out"] - float(l.get("output_tokens", 0))}
	var rl: Variant = p.get("rate_limits")
	if rl is Dictionary:
		var lim := {}
		for w in ["primary", "secondary"]:
			var e: Variant = rl.get(w)
			if e is Dictionary and e.get("used_percent") != null:
				var k := "wk" if float(e.get("window_minutes", 0)) >= 1440.0 else "mp"
				lim[k] = clampf(100.0 - float(e["used_percent"]), 0.0, 100.0)
				lim[k + "Reset"] = Time.get_datetime_string_from_unix_time(int(e.get("resets_at", 0)))
		if not lim.is_empty():
			st["lim"] = lim
			if (st.get("lim0", {}) as Dictionary).is_empty():
				st["lim0"] = lim


func _item(st: Dictionary, it: Dictionary, at: float, stamp: String) -> void:
	# A background command can finish after the answer; it must not follow the victory
	if not st["working"] and float(st["ended"]) > 0.0 and str(it.get("type", "")) != "UserMessage":
		return
	var failed := str(it.get("status", "")) == "failed"
	match str(it.get("type", "")):
		"UserMessage":
			var said := ""
			for c in it.get("content", []):
				if c is Dictionary and c.get("text") is String:
					said += str(c["text"])
			said = said.strip_edges()
			if said != "":
				st["you"] = said
				st["you_at"] = stamp
				_add(st, at, "prompt", said)
		"CommandExecution":
			var cmd: Array = it.get("command", []) if it.get("command") is Array else []
			var text := str(cmd[-1]) if not cmd.is_empty() else ""
			var by := hero_for_command(text)
			if by == "abe":
				(st["turn"] as Dictionary)["tests"] = int(st["turn"].get("tests", 0)) + 1
				_step(st, at, "test", "Test: " + text, by, failed)
			else:
				_step(st, at, "tool", {"stranger": "Read: ", "kite": "Edit: "}.get(by, "Shell: ") + text, by, failed)
		"FileChange":
			var ch: Variant = it.get("changes")
			_step(st, at, "tool", "Edit " + (str(ch.keys()[0]).replace("\\", "/").get_file() if ch is Dictionary and not ch.is_empty() else "files"), "kite", failed)
		"ImageView":
			_step(st, at, "tool", "Look at " + str(it.get("path", "")).uri_decode().get_file(), "stranger", failed)
		"Extension":
			var img := str(it.get("kind", "")).begins_with("image")
			_step(st, at, "tool", "Draw an image" if img else "Search: " + str(it.get("query", "the web")), "kite" if img else "stranger", failed)
		"McpToolCall":
			var tool := str(it.get("tool", "tool"))
			var reads := RegEx.create_from_string("(?i)read|get|list|search|fetch|query|view|screenshot").search(tool) != null
			_step(st, at, "tool", tool, "stranger" if reads else "mage", failed)
		"CollabAgentToolCall":
			_step(st, at, "tool", "Helpers: " + str(it.get("tool", "")), "summoner", failed)
		"SubAgentActivity":
			var id := str(it.get("agent_thread_id", ""))
			var nm := str(it.get("agent_path", "")).get_file().replace("_", " ")
			if str(it.get("kind", "")) == "started":
				(st["summons"] as Dictionary)[id] = {"ally": "Wildcard", "task": nm, "startedAt": at}
				(st["turn"] as Dictionary)["summons"] = int(st["turn"].get("summons", 0)) + 1
				_add(st, at, "summon", "Wildcard: " + nm)
			elif str(it.get("kind", "")) == "completed" and (st["summons"] as Dictionary).erase(id):
				_add(st, at, "return", "Wildcard")
		"ContextCompaction":
			_add(st, at, "compact", "Context compacted")


## ChatGPT does nearly everything through the shell, so the command itself decides who swings: tests = healer,
## writing a file = attacker, only reading = ranger, anything else = mage.
static func hero_for_command(cmd: String) -> String:
	if RegEx.create_from_string("(?i)(^|[\\s\"'\\\\/&;|])(run_all|run_tests?|pytest|jest|vitest|gut|tests?(\\.cmd|\\.ps1|\\.bat|\\.sh)?)([\\s\"';&|]|$)|--selftest|npm (run )?test\\b").search(cmd):
		return "abe"
	if RegEx.create_from_string("(?i)\\b(Set-Content|Add-Content|Out-File|WriteAll\\w+|writeFile\\w*|apply_patch)\\b").search(cmd):
		return "kite"
	if RegEx.create_from_string("(?i)\\b(Get-Content|Select-String|Get-ChildItem|Get-Item|Test-Path|rg|grep|cat|git (status|log|diff|show))\\b").search(cmd) \
			and not RegEx.create_from_string("(?i)\\b(Move-Item|Copy-Item|Remove-Item|New-Item|Start-Process|node|python|git (add|commit|push|checkout))\\b").search(cmd):
		return "stranger"
	return "mage"


func _step(st: Dictionary, at: float, kind: String, text: String, by: String, failed: bool) -> void:
	var turn: Dictionary = st["turn"]
	turn["calls"] = int(turn.get("calls", 0)) + 1
	if not failed and by != "":   # the same weights Claude's moves have: read 1, shell 1, edit 2, agent 2, test 3
		var tb: Dictionary = turn.get("by", {})
		tb[by] = float(tb.get(by, 0.0)) + float({"kite": 2.0, "summoner": 2.0, "abe": 3.0}.get(by, 1.0))
		turn["by"] = tb
	if failed:
		turn["hits"] = int(turn.get("hits", 0)) + 1
	_add(st, at, "hit" if failed and kind != "test" else kind, text, by, not failed)
	# The lot-map ring's stations: 1 files, 2 shell, 3 network and outside tools, 4 agents
	var station := 3
	if text.begins_with("Shell: "):
		station = 2
	elif text.begins_with("Read: ") or text.begins_with("Edit") or text.begins_with("Look at "):
		station = 1
	elif by == "summoner":
		station = 4
	(st["events"] as Array)[-1]["st"] = station


func _add(st: Dictionary, at: float, kind: String, text: String, by := "", ok := true) -> void:
	var ev := {"at": at, "kind": kind, "text": _short(text)}
	if by != "":
		ev["by"] = by
	if kind in ["test", "turn"]:
		ev["ok"] = ok
	var evs: Array = st["events"]
	evs.append(ev)
	if evs.size() > EVENTS:
		evs.pop_front()


static func _short(s: String) -> String:
	var o := " ".join(s.left(300).split("\n", false)).replace("\t", " ").strip_edges()
	return o if o.length() <= 80 else o.left(79) + "…"


func _tab(st: Dictionary, now: float, keep_ms: float) -> Dictionary:
	var working: bool = st["working"] and now - float(st["seen_at"]) < STALL_MS
	var rested := now - (float(st["ended"]) if float(st["ended"]) > 0.0 and not st["working"] else float(st["seen_at"]))
	if not working and rested > keep_ms:
		return {}
	var t := {"ai": "chatgpt", "sessionId": "gpt-" + str(st["id"]), "cwd": st["cwd"], "needsAt": 0.0,
		"name": "ChatGPT: " + str(_names.get(st["id"], str(st["cwd"]).get_file())),
		"state": "working" if working else "waiting", "openedAt": st["opened"], "updatedAt": st["seen_at"],
		"turn": (st["turn"] as Dictionary).duplicate(), "events": (st["events"] as Array).duplicate(true),
		"summonsOut": (st["summons"] as Dictionary).values().duplicate(true),
		"exchange": {"ok": st["you"] != "", "you": st["you"], "aura": st["ai"], "you_at": st["you_at"], "aura_at": st["ai_at"]}}
	if st.has("tok") and not (st.get("tok0", {}) as Dictionary).is_empty():
		t["tokens"] = {}
		for k in ["in", "re", "out"]:
			t["tokens"][k] = maxf(0.0, float(st["tok"][k]) - float(st["tok0"][k]))
	if st.has("lim"):
		t["limits"] = st["lim"]
		t["limits0"] = st.get("lim0", {})
	if not working and float(st["ended"]) > 0.0:
		t["lastTurnEndAt"] = st["ended"]
	if float(st["hp"]) >= 0.0:
		t["hp"] = st["hp"]
	if not working:
		t["waitMs"] = maxf(0.0, rested)
	return t


static func _iso_ms(s: String) -> float:
	if s.length() < 19:
		return 0.0
	var frac := s.substr(19).trim_suffix("Z")
	return float(Time.get_unix_time_from_datetime_string(s.left(19))) * 1000.0 + (float("0" + frac) * 1000.0 if frac.begins_with(".") else 0.0)
