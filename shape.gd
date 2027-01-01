extends RefCounted
## Makes sure what was read from a file has the types the code expects (2026-12-24, from the break-it test: one wrong
## value in one file could stop a whole page). A value of the wrong type is dropped, so the usual defaults apply; the rest
## of the file still counts. The patterns below are examples: 0.0 a number, "" text, true a switch, [x] a list of x,
## {"*": x} any key holding x, null anything. A key ending in "!" is always there afterwards.

const N := 0.0
const TURN := {"startedAt": N, "calls": N, "hits": N, "tests": N, "summons": N, "size": "", "by": {"*": N}}
const TAB := {"name!": "?", "cwd": "", "state": "", "size": "", "sessionId": "", "updatedAt": N, "lastPromptAt": N, "lastTurnEndAt": N, "turn!": TURN,
	"vitals": {"hp": N, "mp": N, "wk": N, "costUsd": N, "mpReset": "", "wkReset": ""}, "summonsOut": [], "events": [{"kind!": "", "by": "", "text": "", "at!": N, "ok": true}], "battle": {"*": N}}
const SESSION := {"pid": N, "sessionId!": "", "cwd": "", "kind": "", "entrypoint": "", "status": "", "startedAt": N, "statusUpdatedAt": N}
const CACHE := {"warm": true, "expiresAt": N, "recacheIfCold": N, "hitRatio": N, "ttl": "", "misses": N, "at": N}
const BOARD := {"tabs!": {"*": {"at": N, "summary": "", "next": "", "waiting": "", "dates": "", "wins": [""],
	"main": [{"id!": "?", "name!": "?", "desc": "", "exp": "", "status": "", "waiting": "", "since": "", "files": ""}]}},
	"completed": [{"tab": "", "id": "", "name": "", "exp": null, "date": ""}], "syncedAt": N, "next_id": N}
const RESETS := {"log": [{"kind!": "", "at!": N, "used": N, "how": "", "seen_at": N, "first_use": N}], "credits": [{"id!": "", "kind!": "", "expires": ""}], "manual": {"*": N}, "early_seen": [N], "early_from": N,
	"mp_reset": N, "wk_reset": N, "gpt_mp_reset": N, "gpt_wk_reset": N, "mp_last": N, "wk_last": N, "gpt_mp_last": N, "gpt_wk_last": N}
const ROSTER := {"exp!": {"*": N}, "seen!": {"*": {"*": N}}, "since!": ""}
const SAMPLES := [{"at!": N, "mp!": N, "reset": ""}]
const REPORT := {"sid!": "", "name!": "?", "ai": "", "start!": N, "end!": N, "monster": "", "size": "", "in": N, "re": N, "out": N, "help": N, "hp0": N, "hp1": N, "mp": N, "wk": N, "mp_left": N,
	"calls": N, "hits": N, "tests": N, "summons": N, "usual": N, "with": [""], "note": "", "by": {"*": N}}
const LIVE := {"start!": N, "end": N, "in!": N, "re!": N, "out!": N, "help": N, "off": N, "costs!": {"*": []}, "v0!": {}, "v1": {}, "hp0": N, "hp1": N, "name": "", "ai": "", "size": "", "monster": "", "art": "",
	"seen": N, "quiet": N, "gone": N, "late": true, "on_time": true, "behind": true, "path": "", "by": {"*": N}, "calls": N, "hits": N, "tests": N, "summons": N}
const BATTLES := {"reports": [REPORT], "live": {"*": LIVE}, "tools": {"*": {"exp!": N, "uses!": N}}, "beasts": {"*": {"n!": N, "first": N, "last": N, "best": N, "name": ""}}, "skills": {"*": N}, "since": N}
const GUILD := {"spent": {"*": N}, "got": {"*": N}, "made": {"*": N}, "dice": [{"mold!": "", "pig!": "bone", "charged": true}], "potions": N, "tea": N, "meal": {"what": "", "until": N},
	"haul": {"items": [""], "hours": N}, "tower": N, "felt": N, "unlocked": [N], "log": {}, "views": {}, "camp_popout": true}
const COMMS := {"chat": [{"who!": "you", "text": "", "at": N, "wait": true, "out": "", "error": "", "tok": N}], "to": {"*": true}}
const PLATE := {"answers": {"*": {"text": "", "sum": "", "at": N, "file": "", "line": "", "name": "", "tab": ""}}, "talk": {"*": [{"who!": "you", "text": "", "at": N, "wait": true, "out": "", "error": ""}]}, "later": {"*": {"sum": "", "until": N}}}
const REVIEW := {"mine": [{"it!": "", "at": N}], "done": {"*": N}, "kept": [{"it!": "", "at": N, "tab": "", "ai": "", "cwd": "", "sec": [""]}], "aside": [""]}
const PANEL := {"x": N, "w": N, "o": N, "h": N, "lock": true, "min": true, "restore": [N]}
const ROOM := {"r": [N], "restore": [N], "lock": true}


static func ok(v: Variant, like: Variant) -> bool:
	if like == null:
		return true
	if like is bool:
		return v is bool
	if like is float or like is int:
		return (v is float or v is int) and is_finite(float(v))
	if like is String:
		return v is String
	return typeof(v) == typeof(like)


## v made to match the example; null when it can't be.
static func fit(v: Variant, like: Variant) -> Variant:
	if like is String and (v is float or v is int) and is_finite(float(v)):
		return str(v)   # "exp": 250 is as good as "250"
	if not ok(v, like):
		return null
	if like is Array and not (like as Array).is_empty():
		var out: Array = []
		for x in v:
			var y: Variant = fit(x, like[0])
			if y != null:
				out.append(y)
		return out
	if like is Dictionary and not (like as Dictionary).is_empty():
		var d := {}
		var any: Variant = like.get("*")
		for k in v:
			var ex: Variant = like[k] if like.has(k) else like.get(str(k) + "!", any)
			var y2: Variant = v[k] if ex == null else fit(v[k], ex)
			if y2 != null:
				d[k] = y2
		for k in like:
			if str(k).ends_with("!") and not d.has(str(k).trim_suffix("!")):
				d[str(k).trim_suffix("!")] = like[k].duplicate(true) if like[k] is Array else ({} if like[k] is Dictionary else like[k])
		return d
	return v


## fit() for a whole file: never null.
static func file(v: Variant, like: Variant) -> Variant:
	var o: Variant = fit(v, like)
	if o == null:
		o = fit([] if like is Array else {}, like)
	return o
