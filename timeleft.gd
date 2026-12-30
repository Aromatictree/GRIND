extends RefCounted
## The monster's HP as a rough time left: it falls over the time this tab's fights usually take. When a
## fight runs longer, the monster drinks an HP Potion, then casts Heal (twice at most), and after that a boss enrages.
## Pure numbers, worked out fresh each frame, so nothing is stored and every view agrees.

const ENDS := [1.0, 1.7, 2.6, 4.0]     # when each stretch runs out, in usual fight lengths
const TOPS := [1.0, 0.6, 0.5, 0.4]     # the HP it starts with (after the potion and the heals)
const FLOOR := 0.1
const NAMES := ["", "HP Potion", "Heal", "Heal"]
const MIN_MS := 20000.0


## {hp 0..1, stage 0..4 (4 = past every heal), left: ms or -1 when it's running long, since: ms since the last heal}
static func at(elapsed: float, usual: float) -> Dictionary:
	usual = maxf(usual, MIN_MS)
	var from := 0.0
	for k in ENDS.size():
		var end: float = ENDS[k] * usual
		if elapsed < end:
			var u := clampf((elapsed - from) / (end - from), 0.0, 1.0)
			return {"hp": lerpf(TOPS[k], FLOOR, u), "stage": k, "left": end - elapsed if k == 0 else -1.0, "since": elapsed - from}
		from = end
	return {"hp": FLOOR, "stage": ENDS.size(), "left": -1.0, "since": elapsed - from}


## The middle fight length out of the latest ones, or 0 when there are too few to say.
static func usual(lengths: Array) -> float:
	var a := lengths.filter(func(x): return float(x) >= 3000.0).slice(-15)
	if a.size() < 4:
		return 0.0
	a.sort()
	return float(a[int(a.size() / 2.0)])
