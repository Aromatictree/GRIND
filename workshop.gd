extends RefCounted
## The rules behind Quick Craft, the loot pack and party treats (2026-12-27), without anything drawn. Everything here only
## works things out: guildview.gd shows it, and spends once, when you confirm.

const SIZES := ["d4", "d6", "d8", "d10", "d12", "d20", "d%"]
const PREFS := {"disc": true, "uniq": false, "rare": true, "reserve": 0.0, "n": 3.0, "custom": false, "sort": "rarity", "folds": {}, "locks": {}, "fav": {}}
## Recycling spare molds (2026-12-28): the resin each one gives, and how many of a size always stay (fusing needs 3).
const MELT := {"d4": 1, "d6": 1}
const MELT_KEEP := 3


## The saved choices, each with the type it should have.
static func prefs(v: Variant) -> Dictionary:
	var out := PREFS.duplicate(true)
	if v is Dictionary:
		for k in out:
			if v.has(k) and (typeof(v[k]) == typeof(out[k]) or (v[k] is int and out[k] is float)):
				out[k] = v[k]
	for k in ["reserve", "n"]:
		out[k] = clampf(float(out[k]), 0.0, 99.0) if is_finite(float(out[k])) else 0.0
	return out


static func pair(mold: String, pig: String) -> String:
	return mold + "|" + pig


## What n more dice cost in resin at the very least, with these molds.
static func _least(molds: Dictionary, cost: Dictionary, n: int) -> int:
	var sum := 0
	for m in SIZES:   # cheapest first
		var k := mini(n, int(molds.get(m, 0)))
		sum += k * int(cost[m][0])
		n -= k
		if n <= 0:
			return sum
	return 1000000


## A batch: {items: [{mold, pig, fresh}], spend: {item: n}, why}. n = -1: everything that fits. Nothing is spent here.
## have: item counts. colours: [[id, is it rare]]. known: {pair: true} dice you've had. p: prefs(). It tries to reach n dice, so it
## won't spend all resin on one big die when you asked for five; it doesn't promise the largest batch there could be.
static func plan(have: Dictionary, colours: Array, cost: Dictionary, known: Dictionary, p: Dictionary, n: int, rng: RandomNumberGenerator) -> Dictionary:
	var locks: Dictionary = p["locks"]
	var molds := {}
	for m in SIZES:
		molds[m] = 0 if locks.has("mold_" + m) else maxi(0, int(have.get("mold_" + m, 0)))
	var resin := 0 if locks.has("resin") else maxi(0, int(have.get("resin", 0)) - int(p["reserve"]))
	var pigs := {}
	for c in colours:
		if not locks.has(c[0]) and not (p["rare"] and c[1]) and int(have.get(c[0], 0)) > 0:
			pigs[c[0]] = int(have[c[0]])
	var had := known.duplicate()
	var sizes := {}
	for k in known:
		sizes[str(k).get_slice("|", 0)] = true
	var out := {"items": [], "spend": {}, "why": ""}
	var total: int = molds.values().reduce(func(a, b): return a + b, 0)
	var goal := mini(n if n >= 0 else 60, total)
	while n >= 0 and goal > 1 and _least(molds, cost, goal) > resin:
		goal -= 1
	while (out["items"] as Array).size() < goal:
		var opts: Array = []
		for m in SIZES:
			if molds[m] <= 0 or int(cost[m][0]) > resin:
				continue
			for c in pigs:
				if pigs[c] >= int(cost[m][1]) and not (p["uniq"] and had.has(pair(m, c))):
					opts.append([m, c])
		if opts.is_empty():
			break
		var left: int = goal - (out["items"] as Array).size() - 1
		if n > 1 and left > 0:   # keep enough resin for the rest of the batch
			var ok := opts.filter(func(o):
				var rest := molds.duplicate()
				rest[o[0]] -= 1
				return _least(rest, cost, left) <= resin - int(cost[o[0]][0]))
			if not ok.is_empty():
				opts = ok
		if p["disc"]:
			var first := opts.filter(func(o): return not sizes.has(o[0])) if n == 1 else []
			if first.is_empty():
				first = opts.filter(func(o): return not had.has(pair(o[0], o[1])))
			if not first.is_empty():
				opts = first
		if n < 0:   # everything that fits: cheap ones first gives the most dice
			var low: int = opts.reduce(func(a, o): return mini(a, int(cost[o[0]][0])), 1000000)
			opts = opts.filter(func(o): return int(cost[o[0]][0]) == low)
		var o: Array = opts[rng.randi() % opts.size()]
		var c: Array = cost[o[0]]
		molds[o[0]] -= 1
		resin -= int(c[0])
		pigs[o[1]] -= int(c[1])
		for s in [["mold_" + o[0], 1], ["resin", int(c[0])], [o[1], int(c[1])]]:
			out["spend"][s[0]] = int(out["spend"].get(s[0], 0)) + s[1]
		(out["items"] as Array).append({"mold": o[0], "pig": o[1], "fresh": not had.has(pair(o[0], o[1]))})
		had[pair(o[0], o[1])] = true
		sizes[o[0]] = true
	if (out["items"] as Array).is_empty():
		if total == 0:
			out["why"] = "No molds to use. They drop from finished quests, and Custom Craft can pour a d6 mold from resin."
		elif resin <= 0:
			out["why"] = "No Dice Resin to spend%s. It drops from finished quests." % (" with the amount you keep back" if int(have.get("resin", 0)) > 0 else "")
		elif pigs.is_empty():
			out["why"] = "Every colour you have is rare or protected. Switch off Save rare colours, or unprotect one." if colours.any(func(c): return int(have.get(c[0], 0)) > 0) else "No colours yet. They drop from finished quests."
		else:
			out["why"] = "Nothing fits right now: too little resin or colour for the molds you have%s." % (", or you already have those dice" if p["uniq"] else "")
	return out


## Can this batch still be paid for, exactly as it was shown?
static func covers(have: Dictionary, spend: Dictionary) -> bool:
	for id in spend:
		if int(spend[id]) <= 0 or int(have.get(id, 0)) < int(spend[id]):
			return false
	return not spend.is_empty()


## Something for the party: a dish that's ready, else the plainest one you can cook. {i, ready, need} or {}.
static func treat(dishes: Array, made: Dictionary, have: Dictionary, locks: Dictionary, rank: Callable, allowed: Callable) -> Dictionary:
	for i in dishes.size():
		if int(made.get(dishes[i][0], 0)) > 0:
			return {"i": i, "ready": true, "need": {}}
	var best := {}
	var low := 1.0e9
	for i in dishes.size():
		var need: Dictionary = dishes[i][1]
		if str(dishes[i][4]) == "tea" or not allowed.call(dishes[i]) or need.keys().any(func(k): return locks.has(k)) or not covers(have, need):
			continue
		var worth := 0.0
		for k in need:   # rare things and your last ones count for more
			worth += float(need[k]) * (1.0 + 3.0 * float(rank.call(k))) + (2.0 if int(have[k]) == int(need[k]) else 0.0)
		if worth < low:
			low = worth
			best = {"i": i, "ready": false, "need": need}
	return best


static func quest_key(q: Dictionary) -> String:
	return "%s|%s|%s" % [q.get("tab", ""), q.get("id", ""), q.get("date", "")]


## What recycling would do: {molds: {size: how many melt}, resin: what they give, had: resin before, left: {size: how many stay},
## locked: [sizes you protected]}. Nothing is spent here.
static func melt(have: Dictionary, locks: Dictionary) -> Dictionary:
	var out := {"molds": {}, "resin": 0, "had": int(have.get("resin", 0)), "left": {}, "locked": []}
	for m in MELT:
		var n := int(have.get("mold_" + m, 0))
		var go := maxi(0, n - MELT_KEEP)
		if locks.has("mold_" + m):
			out["locked"].append(m)
			go = 0
		if go > 0:
			out["molds"][m] = go
		out["left"][m] = n - go
		out["resin"] += go * int(MELT[m])
	return out
