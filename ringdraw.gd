extends RefCounted
## The lot-map ring (lot-map by Aleksei Volodin, MIT, github.com/alexeyw/lot-map), drawn for one tab.
## Used small in each Battles room's corner and large on the Map page. It shows more as it grows:
##   radius under 40   dots only
##   40 to 89          station letters, counts, HP in the core
##   90 and up         station names, counts, hits, HP and the tab name in the core
## Core = HP (context left). Each call pulses out to its station in the hero's color and back (red on a hit).
## Spokes thicken with use this turn. Red dots count hits since your last message. Summons circle Agents.

const Cfg := preload("res://cfg.gd")
const STATIONS := ["You", "Files", "Shell", "Network", "Agents", "Skills"]
const ST_FILES := ["Read", "Grep", "Glob", "LS", "Edit", "Write", "MultiEdit", "NotebookEdit"]
const ST_NET := ["WebFetch", "WebSearch"]
const ST_SHELL := ["Bash", "PowerShell"]
const ST_SKILLS := ["Skill", "ToolSearch"]
const ST_AGENTS := ["Agent", "Task", "SendMessage", "ListAgents"]
const HERO_COL := {"stranger": Color("E8A04A"), "kite": Color("3399FF"), "abe": Color("3DDC84"), "mage": Color("B57BFF"), "summoner": Color("F2D25A"), "lead": Color(1, 1, 1, 0.95)}
const GOLD := Color("E8B84A")
const RED := Color("FF5A6A")
const PURPLE := Color("A770FF")


## Which station an event belongs to: 0 You, 1 Files, 2 Shell, 3 Network, 4 Agents, 5 Skills; -1 none.
static func station(ev: Dictionary) -> int:
	var k: String = ev.get("kind", "")
	if k == "prompt":
		return 0
	if k in ["summon", "return", "fell"]:
		return 4
	if not k in ["tool", "hit", "test"]:
		return -1
	if k == "test":
		return 2
	if ev.has("st"):
		return int(ev["st"])  # ChatGPT rooms say which station themselves
	var tool: String = str(ev.get("text", "")).get_slice(" ", 0)
	if tool in ST_FILES:
		return 1
	if tool in ST_SHELL:
		return 2
	if tool in ST_NET:
		return 3
	if tool in ST_AGENTS:
		return 4
	if tool in ST_SKILLS:
		return 5
	return 3  # MCP and other outside tools


static func hp_color(hp: float) -> Color:
	if hp <= 30.0:
		return RED
	if hp <= 50.0:
		return Color("F5D547")
	return Color("2EC4A0")


static func is_hit(ev: Dictionary) -> bool:
	var k: String = ev.get("kind", "")
	return k == "hit" or (k == "test" and ev.get("ok") == false)


static func draw(ci: CanvasItem, c: Vector2, R: float, d: Dictionary, now: float, t: float) -> void:
	var font: Font = Cfg.font()
	var events: Array = d.get("events", [])
	var turn: Dictionary = d.get("turn", {}) if d.get("turn") is Dictionary else {}
	var out: Array = d.get("summonsOut", [])
	var hp: float = clampf(float(d.get("hp", 100.0)), 0.0, 100.0)
	var mid := R >= 40.0
	var big := R >= 90.0
	var since := float(turn.get("startedAt", 0.0))
	var last_prompt := 0.0
	for ev in events:
		if ev.get("kind", "") == "prompt":
			last_prompt = maxf(last_prompt, float(ev.get("at", 0)))
	var counts := [0, 0, 0, 0, 0, 0]
	var reds := [0, 0, 0, 0, 0, 0]
	var colors := [GOLD, Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE]
	for ev in events:
		var at := float(ev.get("at", 0))
		var i := station(ev)
		if i < 0:
			continue
		if at >= since:
			counts[i] += 1
			if i > 0:
				colors[i] = HERO_COL.get(str(ev.get("by", "lead")), Color.WHITE)
		if at >= last_prompt and is_hit(ev):
			reds[i] += 1
	var sr := clampf(R * 0.17, 5.0, 28.0)
	var cr := clampf(R * 0.42, 13.0, 80.0)
	var lw := clampf(R * 0.1, 3.0, 9.0)
	var pos := []
	for i in STATIONS.size():
		var a := -PI / 2 + TAU * i / STATIONS.size()
		pos.append(c + Vector2(cos(a), sin(a)) * R)
	for i in STATIONS.size():
		var used: bool = counts[i] > 0
		var sc: Color = colors[i] if used else Color(1, 1, 1, 0.14)
		ci.draw_line(c, pos[i], sc * Color(1, 1, 1, 0.45 if used else 1.0), (1.0 + minf(2.5, counts[i] * 0.3)) * maxf(1.0, R / 60.0), true)
	# Core: HP
	ci.draw_circle(c, cr, Color(0.05, 0.06, 0.12))
	ci.draw_arc(c, cr, 0, TAU, 48, Color(1, 1, 1, 0.1), lw, true)
	ci.draw_arc(c, cr, -PI / 2, -PI / 2 + TAU * hp / 100.0, 48, hp_color(hp), lw, true)
	if big:
		ci.draw_string(font, c + Vector2(-cr, -2), "HP %d%%" % int(hp), HORIZONTAL_ALIGNMENT_CENTER, cr * 2, mini(Cfg.fs(R * 0.16), int(cr * 0.5)), Color.WHITE)
		ci.draw_string(font, c + Vector2(-cr, R * 0.16), str(d.get("name", "")), HORIZONTAL_ALIGNMENT_CENTER, cr * 2, mini(Cfg.fs(R * 0.09), int(cr * 0.26)), Color(1, 1, 1, Cfg.dim_alpha()))
	elif mid:
		ci.draw_string(font, c + Vector2(-cr, Cfg.fs(R * 0.12) * 0.35), "%d" % int(hp), HORIZONTAL_ALIGNMENT_CENTER, cr * 2, mini(Cfg.fs(R * 0.2), int(cr * 0.85)), Color.WHITE)
	# Stations
	for i in STATIONS.size():
		var p: Vector2 = pos[i]
		var used: bool = counts[i] > 0
		ci.draw_circle(p, sr, Color(0.09, 0.1, 0.17))
		ci.draw_arc(p, sr, 0, TAU, 24, colors[i] if used else Color(1, 1, 1, 0.3), maxf(1.5, sr * 0.15), true)
		if mid:
			var lc: Color = colors[i] if used else Color(1, 1, 1, Cfg.dim_alpha())
			ci.draw_string(font, p + Vector2(-sr, sr * 0.35), str(STATIONS[i]).left(1), HORIZONTAL_ALIGNMENT_CENTER, sr * 2, Cfg.fs(sr * 0.9), lc)
			var under := "%s %d" % [STATIONS[i], counts[i]] if big else ("%d" % counts[i] if used else "")
			if under != "":
				ci.draw_string(font, p + Vector2(-60, sr + Cfg.fs(R * 0.09) + 2), under, HORIZONTAL_ALIGNMENT_CENTER, 120, Cfg.fs(clampf(R * 0.1, 10, 18)), Color(1, 1, 1, 0.85))
		elif used:
			ci.draw_circle(p, sr * 0.4, colors[i])
		if reds[i] > 0:
			var rp := p + Vector2(sr * 0.8, -sr * 0.8)
			ci.draw_circle(rp, maxf(3.5, sr * 0.45), RED)
			if mid:
				ci.draw_string(font, rp + Vector2(-10, sr * 0.18), str(reds[i]), HORIZONTAL_ALIGNMENT_CENTER, 20, Cfg.fs(sr * 0.55), Color.WHITE)
	# Pulses: out to the station and back, red on the way back from a hit
	for ev in events:
		var age := (now - float(ev.get("at", 0))) / 1000.0
		if age > 0.9:
			continue
		var i := station(ev)
		if i < 0:
			continue
		var u := age / 0.45 if age < 0.45 else 1.0 - (age - 0.45) / 0.45
		var pc: Color = GOLD if i == 0 else HERO_COL.get(str(ev.get("by", "lead")), Color.WHITE)
		if is_hit(ev) and age >= 0.45:
			pc = RED
		ci.draw_circle(c.lerp(pos[i], u), maxf(2.5, R * 0.05), pc)
	for j in out.size():
		var a2 := t * 3.0 + TAU * j / maxf(1.0, out.size())
		ci.draw_circle(pos[4] + Vector2(cos(a2), sin(a2)) * (sr + 5.0), maxf(2.0, R * 0.04), PURPLE)
	# The answer: a wide ring leaves the core
	for i in range(events.size() - 1, -1, -1):
		var ev: Dictionary = events[i]
		if ev.get("kind", "") == "turn":
			var q := (now - float(ev.get("at", 0))) / 1200.0
			if q < 1.0:
				ci.draw_arc(c, cr + q * R * 1.2, 0, TAU, 48, GOLD * Color(1, 1, 1, 1.0 - q), maxf(2.0, R * 0.03), true)
			break
