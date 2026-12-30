extends RefCounted
## Streamer mode (discussion #13 and #31, built 2026-12-24): one switch, F8, hides what a viewer shouldn't see. Tabs get
## tree names (they stay the same while GRIND runs), quests lose their names, and paths, links, emails, messages and usage
## numbers go away. Usage, Comms and the info card are off while it's on. Battles, levels, dice and monsters stay.
## It works on copies of what's about to be drawn: saved data, layouts and reports never see a tree name.

const TREES := ["Alder", "Birch", "Cedar", "Cypress", "Elder", "Fir", "Hazel", "Juniper", "Laurel", "Linden", "Magnolia", "Maple", "Oak", "Olive", "Pine", "Rowan", "Sequoia", "Spruce", "Sycamore", "Willow", "Yew"]
static var on := false
static var _names := {}      # real tab name -> tree
static var _re: Array = []


static func tab(name: String) -> String:
	if not on or name == "":
		return name
	if not _names.has(name):
		var n := _names.size()
		_names[name] = TREES[n % TREES.size()] + ("" if n < TREES.size() else " %d" % (n / TREES.size() + 1))
	return _names[name]


## Free text that has to stay readable: known tab names, paths, links and emails taken out.
static func text(s: String) -> String:
	if not on:
		return s
	if _re.is_empty():
		for p in ["[\\w.+-]+@[\\w-]+\\.[\\w.]+", "https?://\\S+", "(?:[A-Za-z]:|~|\\.\\.?)[\\\\/][^\"'`\\n]*"]:
			_re.append(RegEx.create_from_string(p))
	for r in _re:
		s = (r as RegEx).sub(s, "…", true)
	var known := _names.keys()
	known.sort_custom(func(a, b): return a.length() > b.length())
	for n in known:
		s = s.replacen(n, _names[n])
	return s


## A tab's feed for a battle room, the map or mini mode.
## Only fields known to be safe are copied, so a new kind of text in the feed stays hidden by default. Battle rooms keep the
## real name for finding their place in your layout and draw the alias; everywhere else the name itself is replaced.
const SAFE := ["sessionId", "state", "size", "turn", "hp", "vitals", "openedAt", "updatedAt", "lastPromptAt", "lastTurnEndAt", "waitMs", "needsAt", "nofeed", "ai", "v", "slot"]


static func feed(t: Dictionary, room := false) -> Dictionary:
	if not on or t.is_empty():
		return t
	var o := {}
	for k in SAFE:
		if t.has(k):
			o[k] = t[k]
	o["alias"] = tab(str(t.get("name", "")))
	o["name"] = t.get("name", "") if room else o["alias"]
	o["events"] = (t.get("events", []) as Array).map(func(e):
		var c: Dictionary = e.duplicate()
		c["text"] = str(e.get("text", "")).get_slice(" ", 0).get_slice(":", 0) if str(e.get("kind", "")) in ["tool", "test", "hit"] else ""   # only which tool
		return c)
	o["summonsOut"] = (t.get("summonsOut", []) as Array).map(func(x): return {"ally": str(x.get("ally", "Ally")) if x is Dictionary else "Ally", "task": ""})
	return o


static func home(m: Dictionary) -> Dictionary:
	if not on:
		return m
	var o := m.duplicate()
	for k in ["credits", "early", "bounties"]:
		o[k] = []
	o["tiles"] = (m.get("tiles", []) as Array).filter(func(t): return not t.has("key"))   # the limits
	o["needs"] = (m.get("needs", []) as Array).filter(func(r): return r["act"][0] == "tab").map(func(r): return _row(r, tab(str(r["text"]))))
	o["running"] = (m.get("running", []) as Array).map(func(r): return _row(r, tab(str(r["text"])), str(r.get("line2", "")).get_slice("   ·", 0)))
	o["wins"] = (m.get("wins", []) as Array).map(func(r): return _row(r, tab(str(r["text"])), str(r.get("line2", "")).get_slice("  ·", 0)))
	o["quests"] = (m.get("quests", []) as Array).map(func(r): return _row(r, "Quest", str(r.get("line2", "")).get_slice("  ·  ", 0)))
	return o


static func _row(r: Dictionary, txt: String, line2 := "") -> Dictionary:
	var c := r.duplicate()
	c["text"] = txt
	c["line2"] = line2
	return c


static func board(m: Dictionary) -> Dictionary:
	if not on or not m.get("ok", false):
		return m
	var o := {"ok": true, "plate": 0, "answered": {}, "synced": "Streamer mode: names are hidden", "counts": m.get("counts", {})}
	var q := func(x: Dictionary) -> Dictionary:
		var c := x.duplicate()
		c["name"] = "Quest"
		c["desc"] = ""
		c["files"] = ""
		if c.has("tab"):
			c["tab"] = tab(str(x["tab"]))
		if c.has("fx"):
			c["fx"] = (x["fx"] as Array).map(func(f): return [f[0], ""])
		return c
	o["quests"] = (m.get("quests", []) as Array).map(q)
	o["cards"] = (m.get("cards", []) as Array).map(func(x):
		var c: Dictionary = x.duplicate()
		c["tab"] = tab(str(x["tab"]))
		c["next"] = ""
		c["wins"] = []
		c["quests"] = []
		return c)
	return o


## [places, hub] for the world map.
static func world(w: Array) -> Array:
	if not on:
		return w
	var place := func(p: Dictionary) -> Dictionary:
		var c := p.duplicate()
		c["name"] = tab(str(p.get("name", "")))
		c["tab"] = c["name"]
		c["next"] = ""
		c["report"] = ""
		c["quests"] = (p.get("quests", []) as Array).map(func(x): return [x[0], "Quest", x[2], x[3]])
		return c
	return [(w[0] as Array).map(place), place.call(w[1])]
