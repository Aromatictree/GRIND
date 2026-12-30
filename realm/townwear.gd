extends RefCounted
## Which outfits there are and which are open yet (2026-12-28). PROPOSAL: the user hasn't approved the numbers.
## No new currency and nothing to buy: it reads two things GRIND counts already, Claude's level and your finished quests. Looks only.

const Actor := preload("res://realm/actor.gd")
const Wardrobe := preload("res://realm/wardrobe.gd")
## The Guild Master's clothes: [id, name, Claude level, finished quests]; either number opens it. The last line is the same as the
## first Workshop token's (level 10 or 25 quests).
const MASTER := [["", "Plain clothes", 0, 0], ["guild-coat", "Guild Coat", 0, 0], ["forge-apron", "Forge Apron", 5, 10], ["road-cloak", "Road Cloak", 10, 25]]

static var _lists := {}


## The clothes of one character: [id, name, level, quests]. Heroes wear what they were drawn in, unless their model brings more.
static func list(who: String) -> Array:
	if who == "master":
		return MASTER
	if _lists.has(who):
		return _lists[who]
	var out: Array = [["", "As drawn", 0, 0]]
	var pack := Actor.scene(Actor.Models.file("hero_" + who, "res://realm/actors/hero_%s.glb" % who))
	if pack:
		var s := pack.get_state()
		for i in s.get_node_count():
			var n := str(s.get_node_name(i))
			if n.begins_with("outfit_"):
				var id := n.trim_prefix("outfit_")
				out.append([id, id.replace("-", " ").capitalize(), [5, 10][mini(1, out.size() - 1)], [10, 25][mini(1, out.size() - 1)]])
	_lists[who] = out
	return out


## What it wears: the saved choice, or "" when that doesn't exist (any more).
static func worn(who: String) -> String:
	var w := Wardrobe.outfit(who)
	return w if list(who).any(func(o): return o[0] == w) else ""


static func open(o: Array, level: int, quests: int) -> bool:
	return level >= int(o[2]) or quests >= int(o[3])


static func how(o: Array) -> String:
	return "opens at Claude level %d or %d finished quests" % [o[2], o[3]]
