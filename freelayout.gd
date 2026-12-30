extends RefCounted
## Where rooms go in the Battles page's Free layout.

const COLS := 12


## Column lines for snapping: a room starts on one and ends a gap before another, so neighbours line up by themselves.
static func col_w(W: float, gap: float) -> float:
	return (W + gap) / COLS


## How many rooms side by side fill this window best (rooms read best about 1.6x wider than tall).
static func best_cols(n: int, W: float, H: float, least: Vector2, gap: float) -> int:
	var best := 1
	var score := -1.0
	for c in range(1, maxi(1, n) + 1):
		var w := (W + gap) / c - gap
		if c > 1 and w < least.x:
			break
		var s := minf(w / 1.6, maxf(least.y, (H + gap) / ceili(float(n) / c) - gap))
		if s > score:
			score = s
			best = c
	return best


## Reset: equal rows that fill the window; a shorter last row is stretched to the full width. Locked rooms stay, the rest
## fill in around them.
static func tidy(names: Array, W: float, H: float, least: Vector2, gap: float, fixed := {}) -> Dictionary:
	var out := {}
	if names.is_empty():
		return fixed.duplicate()
	var c := best_cols(names.size() + fixed.size(), W, H, least, gap)
	var rows := ceili(float(names.size() + fixed.size()) / c)
	var h := clampf((H + gap) / rows - gap, least.y, maxf(least.y, W / c / 1.2))
	var w := (W + gap) / c - gap
	if fixed.is_empty():
		for i in names.size():
			var row := i / c
			var here := mini(c, names.size() - row * c)
			var rw := (W + gap) / here - gap
			out[names[i]] = Rect2((i % c) * (rw + gap), row * (h + gap), rw, h)
		return out
	out = fixed.duplicate()
	for n in names:
		out[n] = hole(out.values(), Vector2(w, h), W, gap)
	return out


## The first free spot for a room this big, reading left to right, top to bottom.
static func hole(taken: Array, size: Vector2, W: float, gap: float) -> Rect2:
	size.x = minf(size.x, W)
	var ys: Array = [0.0]
	var xs: Array = [0.0]
	for t in taken:
		ys.append((t as Rect2).end.y + gap)
		xs.append((t as Rect2).end.x + gap)
	ys.sort()
	xs.sort()
	for y in ys:
		for x in xs:
			if x + size.x > W + 0.5:
				break
			var r := Rect2(x, y, size.x, size.y)
			if not hits(r, taken):
				return r
	return Rect2(0.0, ys[-1], size.x, size.y)


static func hits(r: Rect2, taken: Array) -> bool:
	for t in taken:
		if r.grow(-0.5).intersects(t):
			return true
	return false


## Every unlocked room rises until it touches something, so no holes are left. first = the room just dropped: it wins its spot.
static func rise(rects: Dictionary, locks: Dictionary, gap: float, first := "") -> Dictionary:
	var out := _rise(rects, locks, gap, first)
	for i in 12:   # rising can change who is above whom, so again until nothing moves
		var more := _rise(out, locks, gap, "")
		if more == out:
			break
		out = more
	return out


static func _rise(rects: Dictionary, locks: Dictionary, gap: float, first: String) -> Dictionary:
	var out := {}
	for n in rects:
		if locks.get(n, false):
			out[n] = rects[n]
	var names := rects.keys().filter(func(n): return not out.has(n))
	names.sort_custom(func(a, b):
		var ra: Rect2 = rects[a]
		var rb: Rect2 = rects[b]
		if absf(ra.position.y - rb.position.y) > 1.0:
			return ra.position.y < rb.position.y
		if a == first or b == first:
			return a == first
		return ra.position.x < rb.position.x if ra.position.x != rb.position.x else str(a) < str(b))
	for n in names:
		out[n] = settle(rects[n], out.values(), 0.0, gap)
	return out


## r moved down from y until it's clear of everything taken.
static func settle(r: Rect2, taken: Array, y: float, gap: float) -> Rect2:
	r.position.y = y
	for i in taken.size() + 1:
		var low := -1.0
		for t in taken:
			if r.grow(-0.5).intersects(t):
				low = maxf(low, (t as Rect2).end.y + gap)
		if low < 0.0:
			break
		r.position.y = low
	return r


## A room was dropped at r. On top of another room (its middle inside it): the two trade places. Otherwise it takes that
## spot and the ones it covers move down. fall = false leaves everything else where it is (Snap: off).
static func drop(nm: String, r: Rect2, before: Dictionary, locks: Dictionary, W: float, gap: float, fall := true) -> Dictionary:
	r.size.x = minf(r.size.x, W)
	r.position = Vector2(clampf(r.position.x, 0.0, W - r.size.x), maxf(0.0, r.position.y))
	var out := before.duplicate()
	var was: Rect2 = before.get(nm, r)
	if r.size.is_equal_approx(was.size):
		for k in before:
			if k != nm and not locks.get(k, false) and (before[k] as Rect2).has_point(r.get_center()):
				out[nm] = before[k]
				out[k] = was
				return rise(out, locks, gap) if fall else out
	var fixed: Array = []
	for k in before:
		if k != nm and locks.get(k, false):
			fixed.append(before[k])
	r = settle(r, fixed, r.position.y, gap)
	out[nm] = r
	if fall:
		return rise(out, locks, gap, nm)
	# Snap off: only the rooms it covers make way
	var done: Array = fixed + [r]
	var rest := before.keys().filter(func(k): return k != nm and not locks.get(k, false))
	rest.sort_custom(func(a, b): return (before[a] as Rect2).position.y < (before[b] as Rect2).position.y)
	for k in rest:
		out[k] = settle(before[k], done, (before[k] as Rect2).position.y, gap)
		done.append(out[k])
	return out
