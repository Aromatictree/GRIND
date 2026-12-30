extends RefCounted
## After-battle reports. When a tab finishes a reply, this keeps what
## it cost: tokens (exact, from the chat's own log), MP and Weekly used, and HP (chat room) before and after.
## MP and Weekly are shared by every open chat. When others ran up a cost during the same battle, this battle gets its
## share of the drop, split by each chat's own running cost (vitals.costUsd), and the report names who it was shared with.
## Read-only towards the AIs' files. Its own file is user://battles.json: finished reports plus the fights still open,
## so closing GRIND mid-fight loses nothing.

const TimeLeft := preload("res://timeleft.gd")
static var PATH: String:
	get: return preload("res://cfg.gd").at("user://battles.json")
const KEEP := 1200                  # a busy week is about 300 (the 7-day chart needs them all)
const SETTLE_MS := 6000.0            # limits arrive a few seconds after the reply; wait for them
const READ_CAP := 12000000           # most bytes read in one look, so the window never stutters
const BACK_CAP := 42000000           # how far back a fight already under way is searched for its start

var reports: Array = []              # newest last
var live := {}                       # session id -> the fight under way
var tools := {}                      # tool name -> {exp, uses}: Claude's own tools level up
var beasts := {}                     # monster id -> {n, first (ms), last, best (most calls), boss name}: the Bestiary
var skills := {}                     # skill name -> times used
var since := 0.0                     # when tools and beasts started counting
var loaded := false
var read_only := false
var version := 0                     # goes up with each new report
var _tried := {}                     # finished fights already looked at (sid|end), so a miss isn't retried


func load_file() -> void:
	loaded = true
	var v: Variant = preload("res://savefile.gd").read(PATH)
	if v is Dictionary:
		v = preload("res://shape.gd").file(v, preload("res://shape.gd").BATTLES)
		for sid in v.get("live", {}):   # [cost then, cost now, tab name]
			var c: Dictionary = v["live"][sid]["costs"]
			for id in c.keys():
				if c[id].size() != 3 or not (c[id][0] is float and c[id][1] is float):
					c.erase(id)
		reports = (v.get("reports", []) if v.get("reports") is Array else []).filter(func(r): return num(r.get("calls")) > 0.0 or fresh(r) >= 1.0)
		tools = v.get("tools", {}) if v.get("tools") is Dictionary else {}
		beasts = v.get("beasts", {}) if v.get("beasts") is Dictionary else {}
		since = num(v.get("since"))
		skills = v.get("skills", {}) if v.get("skills") is Dictionary else {}
		live = v.get("live", {}) if v.get("live") is Dictionary else {}
		for sid in live:
			live[sid].erase("uses")
			live[sid].erase("ids")   # token counts are read again from the start
			live[sid]["off"] = -1


func save_file() -> void:
	if read_only:
		return
	var slim := {}
	for sid in live:
		var b: Dictionary = (live[sid] as Dictionary).duplicate()
		b.erase("ids")
		b.erase("uses")
		slim[sid] = b
	preload("res://savefile.gd").write(PATH, JSON.stringify({"reports": reports, "live": slim, "tools": tools, "beasts": beasts, "skills": skills, "since": since}))


## Whose work a fight was, for the totals: the tab, or the Crew (each crew has a name of its own).
static func who(r: Dictionary) -> String:
	return "Crew" if str(r.get("ai", "")) == "crew" else str(r.get("name", "?"))


## What each quest and each project cost: {quests: {id: [tokens, ms, named]}, projects: {name: [tokens, ms]}, since}.
## Quests are counted from 2026-12-25 on; projects go back as far as the reports do. Time is the AIs' working time, not yours.
func costs(after := 0.0) -> Dictionary:
	var q := {}
	var p := {}
	for r in reports:
		if num(r.get("end")) < after:
			continue
		var ms := maxf(0.0, num(r.get("end")) - num(r.get("start")))
		var tk := fresh(r) + num(r.get("help"))
		var id := str(r.get("quest", ""))
		if id != "":
			var e: Array = q.get(id, [0.0, 0.0, false])
			q[id] = [e[0] + tk, e[1] + ms, e[2] or bool(r.get("named", false))]
		var pn := str(r.get("proj", "")) if str(r.get("proj", "")) != "" else who(r)
		var f: Array = p.get(pn, [0.0, 0.0])
		p[pn] = [f[0] + tk, f[1] + ms]
	return {"quests": q, "projects": p}


static func num(x: Variant, d := 0.0) -> float:
	return float(x) if x is float or x is int else d


## EXP per use, by weight: changing or proving something is worth more than looking . The first 10 uses in a battle pay full, the next 20 half, the rest a fifth.
const TOOL_EXP := {"Edit": 2.0, "MultiEdit": 2.0, "Write": 2.0, "NotebookEdit": 2.0, "Agent": 5.0, "Task": 5.0, "Skill": 3.0}


static func tool_exp(name: String, n: int) -> float:
	var full := mini(n, 10)
	var half := clampi(n - 10, 0, 20)
	var rest := maxi(0, n - 30)
	return float(TOOL_EXP.get(name, 1.0)) * (full + half * 0.5 + rest * 0.2)


## "mcp__blender__look" -> "blender": an outside tool set levels as one.
static func tool_name(raw: String) -> String:
	if raw.begins_with("mcp__"):
		var p := raw.trim_prefix("mcp__").split("__")
		return str(p[0]).replace("plugin_", "").replace("_", " ").replace("-", " ").capitalize()
	return raw


## Called on every refresh. find_chat(tab) gives a tab's chat log path, name_of(tab) its monster ({name, art})
func observe(tabs: Array, now: float, find_chat: Callable, name_of: Callable) -> void:
	if not loaded:
		load_file()
	var changed := false
	var vit := _vitals(tabs)
	var backfilled := false
	var here := {}
	for t in tabs:
		var sid := str(t.get("sessionId", ""))
		var turn: Dictionary = t.get("turn", {}) if t.get("turn") is Dictionary else {}
		var start := num(turn.get("startedAt"))
		if sid == "" or bool(t.get("nofeed", false)):
			continue
		here[sid] = true
		if t.get("state") == "working" and start > 0.0:
			if not live.has(sid) or num(live[sid].get("start")) != start:
				# A new message while the last fight was still settling: close that one first
				if live.has(sid) and num(live[sid].get("end")) > 0.0:
					_finish(sid, now)
				live[sid] = _open(t, start, now, vit)
				changed = true
			_follow(live[sid], t, tabs, find_chat, name_of)
			live[sid].erase("end")
		elif live.has(sid):
			var b: Dictionary = live[sid]
			if num(b.get("end")) <= 0.0:
				var e := num(t.get("lastTurnEndAt"))
				b["end"] = e if e >= num(b["start"]) else now - num(t.get("waitMs"))
				b["quiet"] = now
			_follow(b, t, tabs, find_chat, name_of)
			_vit_end(b, t, vit)
			if now - num(b.get("quiet"), now) >= SETTLE_MS and not bool(b.get("behind", false)):
				_finish(sid, now)
				changed = true
		elif not backfilled and not t.has("ai") and start > 0.0 and num(t.get("lastTurnEndAt")) >= start:
			# Finished while GRIND was closed: tokens can still be read, MP and Weekly can't. One per refresh.
			var key := "%s|%d" % [sid, int(start)]
			if not _tried.has(key):
				_tried[key] = true
				if not _known(sid, start):
					backfilled = true
					var o := _open(t, start, now, {})
					o["late"] = true
					o["end"] = num(t["lastTurnEndAt"])
					_follow(o, t, [], find_chat, name_of)
					o["hp0"] = -1.0
					live[sid] = o
					o["quiet"] = now - SETTLE_MS
	for sid in live.keys():
		if not here.has(sid):   # its tab closed: keep what was seen
			var gone: Dictionary = live[sid]
			if not gone.has("gone"):
				gone["gone"] = now
			elif now - num(gone["gone"]) > 20000.0:
				if num(gone.get("end")) <= 0.0:
					gone["end"] = num(gone.get("seen"), now)
				_finish(sid, now)
				changed = true
		else:
			live[sid].erase("gone")
	if changed:
		save_file()


func _known(sid: String, start: float) -> bool:
	for r in reports:
		if str(r.get("sid")) == sid and absf(num(r.get("start")) - start) < 1000.0:
			return true
	return false


## The newest account-wide limits any tab has reported.
func _vitals(tabs: Array) -> Dictionary:
	var best := {}
	var at := -1.0
	for t in tabs:
		var v: Variant = t.get("vitals")
		if v is Dictionary and v.get("mp") != null and num(t.get("updatedAt")) > at:
			at = num(t.get("updatedAt"))
			best = v
	return best


func _open(t: Dictionary, start: float, now: float, vit: Dictionary) -> Dictionary:
	var b := {"start": start, "off": -1, "in": 0.0, "re": 0.0, "out": 0.0, "help": 0.0, "costs": {}, "hp0": num(t.get("hp"), -1.0),
		"on_time": now - start < 20000.0}
	if t.has("ai"):
		var u: Variant = t.get("limits0")
		if u is Dictionary:
			vit = u
	b["v0"] = _pick(vit, now)
	return b


## The limits as {mp, mpReset, wk, wkReset}; a reading from a window that has since reset means it was full.
static func _pick(v: Dictionary, now: float) -> Dictionary:
	var o := {}
	for k in ["mp", "wk"]:
		if v.get(k) == null:
			continue
		var reset := str(v.get(k + "Reset", ""))
		o[k] = num(v[k])
		o[k + "Reset"] = reset
		if reset.length() >= 19 and reset.contains("T"):
			var ms := float(Time.get_unix_time_from_datetime_string(reset.left(19))) * 1000.0
			if ms > 0.0 and ms <= now:
				o[k] = 100.0
				o[k + "Reset"] = ""
	return o


func _follow(b: Dictionary, t: Dictionary, tabs: Array, find_chat: Callable, name_of: Callable) -> void:
	b["name"] = str(t.get("name", "?"))
	b["ai"] = str(t.get("ai", "claude"))
	b["seen"] = num(t.get("updatedAt"))
	b["hp1"] = num(t.get("hp"), -1.0)
	var turn: Dictionary = t.get("turn", {})
	if not turn.is_empty() and num(turn.get("startedAt")) == num(b["start"]):
		for k in ["calls", "hits", "tests", "summons"]:
			b[k] = int(num(turn.get(k)))
		b["size"] = str(t.get("size", "solo"))
		if turn.get("by") is Dictionary:
			b["by"] = (turn["by"] as Dictionary).duplicate()   # ChatGPT's moves as hero EXP
		var foe: Variant = name_of.call(t)
		b["monster"] = str(foe.get("name", "")) if foe is Dictionary else str(foe)
		b["art"] = str(foe.get("art", "")) if foe is Dictionary else ""
		if foe is Dictionary:   # which quest this fight was for, and whether you named it (else it's the tab's top quest)
			b["quest"] = str(foe.get("quest", ""))
			b["named"] = bool(foe.get("named", false))
			b["proj"] = str(foe.get("proj", ""))
	# Every chat's running cost since this battle began (its own included), to split MP and Weekly fairly
	var costs: Dictionary = b["costs"]
	for o in tabs:
		var v: Variant = o.get("vitals")
		if v is Dictionary and v.get("costUsd") != null:
			var c := num(v["costUsd"])
			var id := str(o.get("sessionId", ""))
			if not costs.has(id):
				costs[id] = [c, c, str(o.get("name", "?"))]
			else:
				if c < num(costs[id][1]):
					costs[id][0] = num(costs[id][0]) - (num(costs[id][1]) - c)   # /clear started its count over
				costs[id][1] = c
	if t.has("ai"):
		var u: Variant = t.get("tokens")
		if u is Dictionary:
			b["in"] = num(u.get("in"))
			b["re"] = num(u.get("re"))
			b["out"] = num(u.get("out"))
	else:
		_read_tokens(b, str(find_chat.call(t)))


func _vit_end(b: Dictionary, t: Dictionary, vit: Dictionary) -> void:
	if str(t.get("ai", "")) == "chatgpt":
		vit = t["limits"] if t.get("limits") is Dictionary else {}
	b["v1"] = vit.duplicate()


# ---------- tokens ----------

func _read_tokens(b: Dictionary, path: String) -> void:
	if path == "":
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var n := f.get_length()
	if not b.has("ids"):
		b["ids"] = {}
		b["off"] = -1
	if not b.has("uses"):
		b["uses"] = {}
	if int(b["off"]) < 0 or int(b["off"]) > n:
		b["ids"] = {}
		b["uses"] = {}
		b["off"] = _find_start(f, n, num(b["start"]))
	var off := int(b["off"])
	b["path"] = path
	if n > off:
		f.seek(off)
		var buf := f.get_buffer(mini(n - off, READ_CAP))
		var end := buf.rfind(10)
		if end >= 0:
			_count(buf.slice(0, end), num(b["start"]), b["ids"], b["uses"])
			b["off"] = off + end + 1
		elif buf.size() >= READ_CAP:
			b["off"] = off + buf.size()   # one giant line (a pasted picture): skip over it
	b["behind"] = n - int(b["off"]) > READ_CAP
	var s := _sum(b["ids"])
	b["in"] = s[0]
	b["re"] = s[1]
	b["out"] = s[2]


## Where in the log this fight begins: steps back until a chunk starts before it.
func _find_start(f: FileAccess, n: int, start: float) -> int:
	var take := mini(n, 1000000)
	while true:
		f.seek(n - take)
		var head := f.get_buffer(mini(take, 400000)).get_string_from_utf8()
		var at := _first_stamp(head)
		if take >= n or (at > 0.0 and at < start) or take >= BACK_CAP:
			return n - take
		take = mini(n, take * 3)
	return 0


static func _first_stamp(s: String) -> float:
	var i := s.find("\"timestamp\":\"20")
	return iso_ms(s.substr(i + 13, 24)) if i >= 0 else 0.0


static func iso_ms(s: String) -> float:
	if s.length() < 19 or int(s.substr(5, 2)) not in range(1, 13) or int(s.substr(8, 2)) not in range(1, 32):
		return 0.0
	if s.length() < 19:
		return 0.0
	return float(Time.get_unix_time_from_datetime_string(s.left(19))) * 1000.0 + float(s.substr(20, 3).to_int() if s.length() >= 23 and s[19] == "." else 0)


## A reply is logged once per part with the same id, so counts are kept per id (the last one is the full count).
static func _count(buf: PackedByteArray, start: float, ids: Dictionary, uses: Dictionary) -> void:
	for line in buf.get_string_from_utf8().split("\n", false):
		if not line.begins_with("{") or not line.contains("\"output_tokens\"") or not line.contains("\"type\":\"assistant\""):
			continue
		var j: Variant = JSON.parse_string(line)
		if not (j is Dictionary) or not (j.get("message") is Dictionary):
			continue
		if iso_ms(str(j.get("timestamp", ""))) < start - 500.0:
			continue
		if j["message"].get("content") is Array:
			for part in j["message"]["content"]:
				if part is Dictionary and str(part.get("type")) == "tool_use":
					uses[str(part.get("id", ""))] = str(part.get("name", "?"))
					if str(part.get("name")) == "Skill" and part.get("input") is Dictionary:
						uses["skill|" + str(part.get("id", ""))] = "skill:" + str(part["input"].get("skill", "?"))
		var u: Variant = j["message"].get("usage")
		if u is Dictionary:
			ids[str(j["message"].get("id", j.get("uuid", "")))] = [num(u.get("input_tokens")) + num(u.get("cache_creation_input_tokens")),
				num(u.get("cache_read_input_tokens")), num(u.get("output_tokens"))]


static func _sum(ids: Dictionary) -> Array:
	var s := [0.0, 0.0, 0.0]
	for k in ids:
		for i in 3:
			s[i] += num(ids[k][i])
	return s


## Summoned helpers keep their own logs in <chat>/subagents/.
func _helpers(path: String, start: float, uses: Dictionary) -> Array:
	var ids := {}
	var stack: Array = [path.trim_suffix(".jsonl") + "/subagents"]
	var budget := BACK_CAP
	while not stack.is_empty():
		var d: String = stack.pop_back()
		var da := DirAccess.open(d)
		if da == null:
			continue
		for sub in da.get_directories():
			stack.append(d + "/" + sub)
		for fn in da.get_files():
			var p := d + "/" + fn
			if fn.ends_with(".jsonl") and float(FileAccess.get_modified_time(p)) * 1000.0 >= start - 1000.0:
				var f := FileAccess.open(p, FileAccess.READ)
				if f and f.get_length() <= budget:
					budget -= f.get_length()
					_count(f.get_buffer(f.get_length()), start, ids, uses)
	return _sum(ids)


# ---------- the report ----------

func _finish(sid: String, now: float) -> void:
	var b: Dictionary = live[sid]
	live.erase(sid)
	var r := {"sid": sid, "name": str(b.get("name", "?")), "ai": str(b.get("ai", "claude")), "start": num(b["start"]), "end": num(b.get("end"), now),
		"monster": str(b.get("monster", "")), "size": str(b.get("size", "solo")), "in": num(b["in"]), "re": num(b["re"]), "out": num(b["out"]),
		"hp0": num(b.get("hp0"), -1.0), "hp1": num(b.get("hp1"), -1.0), "mp": -1.0, "wk": -1.0}
	for k in ["calls", "hits", "tests", "summons"]:
		r[k] = int(num(b.get(k)))
	if b.has("path") and int(r["summons"]) > 0:
		var hs := _helpers(str(b["path"]), num(b["start"]), b["uses"])
		r["help"] = hs[0] + hs[2]
	if b.has("by"):
		r["by"] = b["by"]
	for k in ["quest", "named", "proj"]:
		if b.has(k) and str(b[k]) != "" and str(b[k]) != "false":
			r[k] = b[k]
	if bool(b.get("late", false)):
		r["note"] = "GRIND was closed"
	elif not bool(b.get("on_time", true)):
		r["note"] = "GRIND opened mid-fight"
	else:
		var sh := share(sid, b["costs"])
		if r["ai"] == "chatgpt":
			sh = {"part": 1.0, "with": []}
		r["with"] = sh["with"]
		var v1 := b["v1"] as Dictionary if b.get("v1") is Dictionary else {}
		for k in ["mp", "wk"]:
			r[k] = used(b["v0"], v1, k, sh["part"])
			if r[k] == -2.0:
				r[k] = -1.0
				r["note"] = "the limit reset mid-fight"
		if v1.get("mp") != null:
			r["mp_left"] = num(v1["mp"])
	if since <= 0.0:
		since = now
	var per := {}
	for id in (b.get("uses", {}) as Dictionary):
		if str(id).begins_with("skill|"):   # which of our own skills it was (the Armory's counts)
			var sk := str(b["uses"][id]).trim_prefix("skill:")
			skills[sk] = num(skills.get(sk)) + 1.0
			continue
		var tn := tool_name(str(b["uses"][id]))
		per[tn] = int(per.get(tn, 0)) + 1
	for tn in per:
		var e: Dictionary = tools.get(tn, {"exp": 0.0, "uses": 0.0})
		tools[tn] = {"exp": num(e.get("exp")) + tool_exp(tn, per[tn]), "uses": num(e.get("uses")) + per[tn]}
	var art := str(b.get("art", ""))
	if art != "":
		var bs: Dictionary = beasts.get(art, {"n": 0.0, "first": num(r["end"]), "best": 0.0, "name": ""})
		bs["n"] = num(bs.get("n")) + 1.0
		bs["last"] = num(r["end"])
		if num(r["calls"]) >= num(bs.get("best")):
			bs["best"] = num(r["calls"])
			bs["name"] = r["monster"]
		beasts[art] = bs
	if num(r["calls"]) == 0.0 and fresh(r) < 1.0:
		version += 1
		return   # nothing happened (a message sent and cancelled)
	r["usual"] = usual_tokens(str(r["name"]))
	reports.append(r)
	if reports.size() > KEEP:
		reports = reports.slice(reports.size() - KEEP)
	version += 1


## This chat's part of everything spent while it fought: {part 0..1, with: names of the others}.
static func share(sid: String, costs: Dictionary) -> Dictionary:
	var mine := 0.0
	var all := 0.0
	var names: Array = []
	for id in costs:
		var d := maxf(0.0, num(costs[id][1]) - num(costs[id][0]))
		all += d
		if id == sid:
			mine = d
		elif d > 0.005:
			names.append(str(costs[id][2]))
	if names.is_empty():
		return {"part": 1.0, "with": []}
	return {"part": mine / all if all > 0.0 else 1.0, "with": names}


## Percent points used: -1 unknown, -2 when that window reset during the fight.
static func used(v0: Dictionary, v1: Dictionary, k: String, part: float) -> float:
	if v0.get(k) == null or v1.get(k) == null:
		return -1.0
	var r0 := str(v0.get(k + "Reset", ""))
	var r1 := str(v1.get(k + "Reset", ""))
	if r0 != "" and r1 != "" and r0 != r1:
		return -2.0
	var d := num(v0[k]) - num(v1[k])
	return -2.0 if d < -1.0 else maxf(0.0, d) * part


# ---------- reading them ----------

func last_for(sid: String) -> Dictionary:
	for i in range(reports.size() - 1, -1, -1):
		if str(reports[i].get("sid")) == sid:
			return reports[i]
	return {}


## How long this tab's fights usually take, in ms (0 = not enough fights yet). `past` holds older lengths by tab name.
var past := {}
var _usual := {}


func usual_ms(name: String) -> float:
	var key := "%s|%d" % [name, version]
	if not _usual.has(key):
		if _usual.size() > 60:
			_usual.clear()
		var a: Array = (past.get(name, []) as Array).duplicate()
		for r in reports:
			if str(r.get("name")) == name:
				a.append(num(r.get("end")) - num(r.get("start")))
		_usual[key] = TimeLeft.usual(a)
	return _usual[key]


## The middle token cost of this tab's last 15 fights, 0 when there are fewer than 4.
func usual_tokens(name: String) -> float:
	var a: Array = []
	for r in reports.slice(-120):
		if str(r.get("name")) == name and fresh(r) > 0.0:
			a.append(fresh(r))
	a = a.slice(-15)
	if a.size() < 4:
		return 0.0
	a.sort()
	return float(a[int(a.size() / 2.0)])


## "about 2× its usual", "about half its usual", or "" when it's nothing special.
static func versus(r: Dictionary) -> String:
	var u := num(r.get("usual"))
	if u <= 0.0:
		return ""
	var k := fresh(r) / u
	if k >= 1.7:
		return "about %s× this tab's usual" % (str(roundi(k)) if k >= 3.0 else str(snappedf(k, 0.5)).trim_suffix(".0"))
	return "about half this tab's usual or less" if k <= 0.55 else ""


## Tokens so far in the fight under way: new ones read plus written.
func live_tokens(sid: String) -> float:
	return num(live[sid]["in"]) + num(live[sid]["out"]) if live.has(sid) else 0.0


static func fresh(r: Dictionary) -> float:
	return num(r.get("in")) + num(r.get("out")) + num(r.get("help"))


static func many(n: int, word: String) -> String:
	return "%d %s%s" % [n, word, "" if n == 1 else "s"]


static func tok(n: float) -> String:
	if n >= 999500.0:
		return "%.1fM" % (n / 1000000.0)
	return "%dk" % roundi(n / 1000.0) if n >= 1000.0 else str(int(n))


static func pct(v: float) -> String:
	if v < 0.0:
		return "?"
	return "<1%" if v < 0.75 else "%d%%" % roundi(v)


static func _about(v: float, mark: String) -> String:
	return pct(v) if v < 0.75 else mark + pct(v)


## A grade for the fight, for fun. The letter is fair: it starts at A and moves with errors, tests and
## cost against this tab's usual. The remark is about whatever moved it most, and the same fight always gets the same one.
const QUIPS := {
	"cheap": ["Paid in exposure.", "Used a coupon.", "The wallet didn't even wake up.", "Swept the dungeon, kept the change."],
	"costly": ["The potion budget would like a word.", "Won the fight, lost the treasury.", "Brought a siege engine to a door.", "Somewhere, a coin purse is weeping."],
	"hits": ["Found every trap. With their face.", "The floor won a few rounds.", "Technically, the monster hit its fist on us.", "Tactical falling down."],
	"tested": ["Checked the chest for teeth first.", "Poked it with a stick. Twice.", "Brought receipts.", "Measured twice, stabbed once."],
	"tired": ["Limped out looking heroic.", "Needs a campfire and a long sit.", "Walked in at full health, crawled out taller."],
	"quick": ["Blink and you missed it.", "Barely drew a sword.", "The monster was still doing its intro.", "A strongly worded letter."],
	"plain": ["Clean work. Suspiciously clean.", "The bards will need to embellish this one.", "By the book. The book was fine.", "Nobody cried. Much.", "Solid. Like a door."],
}


static func grade(r: Dictionary) -> Array:
	var score := 86.0
	var why := {"plain": 0.0}
	var u := num(r.get("usual"))
	if u > 0.0:
		var k := fresh(r) / u
		if k <= 0.55:
			score += 8.0
			why["cheap"] = 8.0
		elif k >= 1.7:
			var d := 20.0 if k >= 3.0 else 10.0
			score -= d
			why["costly"] = d
	var hurt := minf(27.0, 5.0 * num(r.get("hits")))
	score -= hurt
	why["hits"] = hurt
	if num(r.get("tests")) > 0.0:
		score += 6.0
		why["tested"] = 6.0
	if num(r.get("hp0"), -1.0) >= 0.0 and num(r.get("hp1"), -1.0) >= 0.0 and num(r["hp0"]) - num(r["hp1"]) >= 25.0:
		score -= 5.0
		why["tired"] = 5.0
	if num(r.get("calls")) <= 1.0:
		why["quick"] = 1.0
	var top := "plain"
	for k2 in why:
		if why[k2] > why[top]:
			top = k2
	var letter := "S" if score >= 96.0 else ("A" if score >= 84.0 else ("B" if score >= 72.0 else ("C" if score >= 58.0 else "D")))
	var pool: Array = QUIPS[top]
	return [letter, pool[int(num(r.get("start")) / 1000.0) % pool.size()]]


## About how many tokens one percent of MP buys, from fights that measured it; 0 until three of them have.
func tokens_per_mp() -> float:
	var key := "mp|%d" % version
	if not _usual.has(key):
		var a: Array = []
		for r in reports.slice(-200):
			if str(r.get("ai", "claude")) == "claude" and num(r.get("mp"), -1.0) >= 3.0:
				a.append(fresh(r) / num(r["mp"]))
		a.sort()
		_usual[key] = float(a[int(a.size() / 2.0)]) if a.size() >= 3 else 0.0
	return _usual[key]


## What replying to a chat costs before it even starts: {tokens, left (minutes until it goes cold, 0 = cold already)},
## or {} when Claude Code hasn't said. `pc` is the tab's cache file.
static func reheat(pc: Dictionary, now: float) -> Dictionary:
	if num(pc.get("recacheIfCold")) <= 0.0 or num(pc.get("expiresAt")) <= 0.0:
		return {}
	var left := maxf(0.0, (num(pc["expiresAt"]) * 1000.0 - now) / 60000.0)
	return {"tokens": num(pc["recacheIfCold"]), "left": 0.0 if pc.get("warm") == false else left}


## The report as rows: [label, value, colour key]. Used by the room, the info card and the Usage page.
static func rows(r: Dictionary, graded := false) -> Array:
	var out: Array = []
	if graded:
		var g := grade(r)
		out.append(["Grade", "%s   %s" % [g[0], g[1]], "gold"])
	out.append_array([["Tokens", tok(fresh(r)), "gold"],
		["", "%s read · %s written" % [tok(num(r.get("in"))), tok(num(r.get("out")))], "dim"]])
	if versus(r) != "":
		out.append(["", versus(r), "dim"])
	if num(r.get("help")) > 0.0:
		out.append(["", tok(num(r["help"])) + " by summons", "dim"])
	if num(r.get("re")) > 0.0:
		out.append(["Re-read", tok(num(r["re"])) + " from cache", "dim"])
	var others: Array = r.get("with", []) if r.get("with") is Array else []
	var approx := "≈ " if not others.is_empty() else ""   # an estimate: split by each chat's own cost
	if num(r.get("mp"), -1.0) >= 0.0:
		out.append(["MP used", _about(num(r["mp"]), approx), "text"])
	# What it means for you (2026-12-25): fights this size that still fit in what MP was left
	if num(r.get("mp"), -1.0) >= 0.5 and num(r.get("mp_left"), -1.0) >= 0.0:
		var more := int(num(r["mp_left"]) / num(r["mp"]))
		out.append(["", "MP left after it: %d%%, about %s more like this" % [int(num(r["mp_left"])), str(more) if more > 0 else "no"], "dim"])
	if num(r.get("wk"), -1.0) >= 0.0:
		out.append(["Week used", _about(num(r["wk"]), approx), "text"])
	if num(r.get("hp0"), -1.0) >= 0.0 and num(r.get("hp1"), -1.0) >= 0.0:
		out.append(["HP", "%d%% → %d%%" % [int(num(r["hp0"])), int(num(r["hp1"]))], "text"])
	if not others.is_empty():
		out.append(["", "shared with " + ", ".join(others), "dim"])
	elif str(r.get("note", "")) != "":
		out.append(["", "MP and week unknown: " + str(r["note"]), "dim"])
	return out


## One line for lists.
static func line(r: Dictionary) -> String:
	var s := tok(fresh(r)) + " tokens"
	var ap := "≈" if r.get("with") is Array and not (r["with"] as Array).is_empty() else ""
	if num(r.get("mp"), -1.0) >= 0.0:
		s += " · MP " + _about(num(r["mp"]), ap)
	if num(r.get("wk"), -1.0) >= 0.0:
		s += " · week " + _about(num(r["wk"]), ap)
	return s
