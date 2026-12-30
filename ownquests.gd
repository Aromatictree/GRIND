extends RefCounted
## GRIND's own quest list, for anyone without a Hub board (decided 2026-12-09; built 2026-12-24). It is kept in the same
## shape as the Hub's board file, so Top quests, the Board, bounties, the world map, loot and levels all just work.

static var PATH: String:
	get: return preload("res://cfg.gd").at("user://quests.json")
const TAB := "My quests"
const SIZES := [["Small", 50], ["Medium", 100], ["Big", 250], ["Epic", 500]]


## What the demo shows on the Board, Home and in the Guild. Nobody's real quests.
const DEMO := {"tabs": {"My quests": {"next": "", "wins": ["Fixed the save bug", "New title screen"], "main": [
	{"id": "Q-7", "name": "Finish the web shop's checkout", "exp": "250", "status": "ACTIVE", "waiting": ""}, {"id": "Q-8", "name": "Game jam entry", "exp": "500", "status": "ACTIVE", "waiting": ""},
	{"id": "Q-9", "name": "Sort ten years of photos", "exp": "100", "status": "QUEUED", "waiting": ""}, {"id": "Q-10", "name": "Rewrite the campaign notes", "exp": "100", "status": "QUEUED", "waiting": ""}, {"id": "Q-11", "name": "Learn how shaders work", "exp": "250", "status": "QUEUED", "waiting": ""}]}},
	"completed": [{"tab": "My quests", "id": "Q-1", "name": "Fix the save bug", "exp": 100, "date": "2026-12-02"}, {"tab": "My quests", "id": "Q-2", "name": "New title screen", "exp": 250, "date": "2026-12-06"}, {"tab": "My quests", "id": "Q-3", "name": "Clean up the old scripts", "exp": 100, "date": "2026-12-11"},
		{"tab": "My quests", "id": "Q-4", "name": "Music for level one", "exp": 250, "date": "2026-12-15"}, {"tab": "My quests", "id": "Q-5", "name": "Homework helper", "exp": 100, "date": "2026-12-19"}], "next_id": 12, "syncedAt": 0}


static func read() -> Dictionary:
	if preload("res://cfg.gd").demo:
		return DEMO.duplicate(true)
	var v: Variant = preload("res://savefile.gd").read(PATH)
	var d: Dictionary = preload("res://shape.gd").file(v, preload("res://shape.gd").BOARD)
	if not (d.get("tabs") is Dictionary) or not (d["tabs"].get(TAB) is Dictionary):
		d["tabs"] = {TAB: {"main": [], "next": "", "wins": []}}
	if not (d.get("completed") is Array):
		d["completed"] = []
	var top := 0   # never hand out a number twice, also when the counter in the file was lost
	for q in d["tabs"][TAB].get("main", []) + d["completed"]:
		if str(q.get("id", "")).begins_with("Q-"):
			top = maxi(top, str(q["id"]).substr(2).to_int())
	for q in d["tabs"][TAB].get("main", []):   # a damaged file can miss parts of a quest: the rest of it still counts
		for part in [["name", "?"], ["exp", "0"], ["status", "QUEUED"], ["waiting", ""]]:
			if not q.has(part[0]):
				q[part[0]] = part[1]
	d["next_id"] = maxi(int(d.get("next_id", 1)), top + 1)
	return d


static func write(d: Dictionary, now: float) -> bool:
	d["syncedAt"] = now
	d["tabs"][TAB]["at"] = now
	return preload("res://savefile.gd").write(PATH, JSON.stringify(d, "  "))


static func open_list(d: Dictionary) -> Array:
	return d["tabs"][TAB]["main"]


static func add(d: Dictionary, name: String, exp: int) -> bool:
	name = " ".join(name.split("\n", false)).strip_edges().left(120)
	if name == "":
		return false
	open_list(d).append({"id": "Q-%d" % int(d["next_id"]), "name": name, "exp": str(exp), "status": "QUEUED", "waiting": ""})
	d["next_id"] = int(d["next_id"]) + 1
	return true


static func find(d: Dictionary, id: String) -> Dictionary:
	for q in open_list(d):
		if str(q.get("id")) == id:
			return q
	return {}


static func toggle(d: Dictionary, id: String) -> void:
	var q := find(d, id)
	if not q.is_empty():
		q["status"] = "QUEUED" if str(q["status"]) == "ACTIVE" else "ACTIVE"


## Finished: its EXP counts toward the level and it rolls loot like any cleared quest.
static func finish(d: Dictionary, id: String, date: String) -> bool:
	var q := find(d, id)
	if q.is_empty():
		return false
	open_list(d).erase(q)
	(d["completed"] as Array).append({"id": id, "name": q["name"], "exp": q["exp"], "tab": TAB, "date": date})
	return true


static func remove(d: Dictionary, id: String) -> void:
	open_list(d).erase(find(d, id))


static func total_exp(d: Dictionary) -> int:
	var n := 0
	for q in d["completed"]:
		n += str(q.get("exp", "0")).get_slice(" ", 0).to_int()
	return n
