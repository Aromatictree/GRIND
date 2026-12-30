extends Control
## The Map page (A-12, page 6, user 2026-11-23): one tab's lot-map ring drawn large, with the
## feed of its newest calls underneath, lot-map style: ● running or just landed, · done, ✕ hit.
## main.gd picks the tab (Auto follows the busiest tab) and passes it in with set_data().

const Cfg := preload("res://cfg.gd")
const Look := preload("res://skin.gd")
const RingDraw := preload("res://ringdraw.gd")
const NAMES := {"stranger": "Ranger", "kite": "Attacker", "abe": "Healer", "lead": "Claude"}

var data: Dictionary = {}
var t := 0.0
var _since := 0.0


func set_data(d: Dictionary) -> void:
	if d.hash() != data.hash():
		queue_redraw()
	data = d


## Something is moving: a call on its way out or back, the ring of a finished answer, or summons circling Agents.
func _lively() -> bool:
	if not (data.get("summonsOut", []) as Array).is_empty():
		return true
	var now := Time.get_unix_time_from_system() * 1000.0
	return (data.get("events", []) as Array).any(func(e): return now - float(e.get("at", 0)) < 1300.0)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	t += delta
	_since += delta
	# 30 pictures a second while something moves; in between only the "12s" ages change
	if _since >= 0.5 or _since >= 0.031 and _lively():
		_since = 0.0
		queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	var font: Font = Cfg.font()
	var hfont: Font = Cfg.heading_font()
	var now := Time.get_unix_time_from_system() * 1000.0
	var dim := Color(1, 1, 1, Cfg.dim_alpha())
	draw_rect(Rect2(0, 0, w, h), Color(Look.col("panel"), 0.92), true)
	if data.is_empty():
		draw_string(font, Vector2(0, h * 0.4), "No tabs open.", HORIZONTAL_ALIGNMENT_CENTER, w, Cfg.fs(16), Look.col("text"))
		draw_multiline_string(font, Vector2(24, h * 0.4 + Cfg.fs(16) + 12.0), "Open a Claude Code tab and send it something. Every step it takes shows here live: files, commands, web pages, helpers.", HORIZONTAL_ALIGNMENT_CENTER, w - 48.0, Cfg.fs(13), -1, dim)
		return
	var rows := int(Cfg.data.get("feed_rows", 16))
	var row_h := float(Cfg.fs(15)) + 6.0
	# The map takes a little over half the page; the log shows as many rows as fit below it (up to the setting)
	# The map's share of the page depends on how many log rows sit under it ("None" = the map fills the page,
	# like alexeyw's lot-map). The ring was capped at 260 px; now it grows to 520.
	var share: float = {0: 0.97, 8: 0.74, 16: 0.6, 24: 0.5}.get(rows, 0.6)
	var map_h := maxf(280.0, h * share) if h > 330.0 else h   # a very low window: only the ring
	var R := clampf(minf(w * 0.5 - 56.0, map_h * 0.5 - 78.0), 60.0, 520.0)
	var c := Vector2(w * 0.5, 20.0 + map_h * 0.5)

	# Header: tab, fight size, numbers
	var working: bool = data.get("state", "") == "working"
	var turn: Dictionary = data.get("turn", {}) if data.get("turn") is Dictionary else {}
	draw_string(hfont, Vector2(14, 26), str(data.get("name", "?")), HORIZONTAL_ALIGNMENT_LEFT, w * 0.6, Cfg.fs(18), Look.col("title"))
	var info := "%s · %d calls · %d failed" % [str(data.get("size", "solo")).to_upper(), int(turn.get("calls", 0)), int(turn.get("hits", 0))] if working else "RESTING"
	draw_string(font, Vector2(w * 0.4, 26), info, HORIZONTAL_ALIGNMENT_RIGHT, w * 0.6 - 14, Cfg.fs(13), dim)

	var key := "HP: room left in this chat  ·  number: calls this turn  ·  red: failed"
	for short in ["HP: room left in this chat  ·  red: failed", "HP: room left in this chat", ""]:
		if font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(11)).x > w - 28.0:
			key = short
	if 20.0 + map_h * 0.5 - R * 1.2 > 34.0 + Cfg.fs(11):   # only where the ring leaves room for it
		draw_string(font, Vector2(14, 32 + Cfg.fs(11)), key, HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(11), dim)
	RingDraw.draw(self, c, R, data, now, t)

	# Feed
	# The feed starts a line below the lowest station label, so the ring never sits in the log
	var y := maxf(map_h + 24.0, c.y + R * 1.17 + float(Cfg.fs(15)) * 2.4 + row_h)
	draw_line(Vector2(14, y - row_h + 4), Vector2(w - 14, y - row_h + 4), Color(1, 1, 1, 0.1), 1.0)
	var line := _now_line(now)
	draw_string(font, Vector2(14, y), line, HORIZONTAL_ALIGNMENT_LEFT, w - 28, Cfg.fs(15), Color.WHITE)
	y += row_h + 4
	var events: Array = data.get("events", [])
	var shown := 0
	var col1 := 14.0 + float(Cfg.fs(15)) * 1.1
	var col2 := col1 + float(Cfg.fs(15)) * 6.0
	for i in range(events.size() - 1, -1, -1):
		if shown >= rows or y > h - 6.0:
			break
		var ev: Dictionary = events[i]
		var st := RingDraw.station(ev)
		var kind: String = ev.get("kind", "")
		if st < 0 and kind != "turn":
			continue
		var age := (now - float(ev.get("at", 0))) / 1000.0
		var bad := RingDraw.is_hit(ev)
		var by: String = str(ev.get("by", "lead"))
		var c2: Color = RingDraw.RED if bad else (RingDraw.GOLD if kind in ["prompt", "turn"] else RingDraw.HERO_COL.get(by, Color.WHITE))
		var mark := "✕" if bad else ("●" if age < 2.0 else "·")
		var station: String = "Answer" if kind == "turn" else str(RingDraw.STATIONS[st])
		var who := ""
		if kind in ["tool", "hit", "test"]:
			who = Look.hero_names().get(by, "Claude") + ": "
		draw_string(font, Vector2(14, y), mark, HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(15), c2)
		draw_string(font, Vector2(col1, y), station, HORIZONTAL_ALIGNMENT_LEFT, col2 - col1 - 6, Cfg.fs(15), c2 if age < 2.0 else dim)
		draw_string(font, Vector2(col2, y), who + str(ev.get("text", "")), HORIZONTAL_ALIGNMENT_LEFT, w - col2 - 90, Cfg.fs(15), Color(1, 1, 1, 0.9) if age < 2.0 else Color(1, 1, 1, 0.75))
		draw_string(font, Vector2(w - 86, y), _ago(age), HORIZONTAL_ALIGNMENT_RIGHT, 72, Cfg.fs(13), dim)
		y += row_h
		shown += 1
	if shown == 0:
		draw_string(font, Vector2(14, y), "No calls yet. They're listed here as this tab works.", HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(14), dim)


func _now_line(now: float) -> String:
	var events: Array = data.get("events", [])
	if data.get("state", "") != "working":
		return "Resting at camp. The map lights up when this tab gets to work."
	for i in range(events.size() - 1, -1, -1):
		var ev: Dictionary = events[i]
		var st := RingDraw.station(ev)
		if st >= 0:
			return "Now: %s · %s" % [RingDraw.STATIONS[st], str(ev.get("text", ""))]
	return "Fighting."


func _ago(s: float) -> String:
	if s < 60.0:
		return "%ds" % int(s)
	if s < 3600.0:
		return "%dm" % int(s / 60.0)
	return "%dh" % int(s / 3600.0)
