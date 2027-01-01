extends "res://dash.gd"
## Page 4, Usage.

signal act(meta: String)

var model: Dictionary = {}
var _font: Font
var _bold: Font
var _head: Font


func _ready() -> void:
	dash_key = "usage"
	mouse_filter = Control.MOUSE_FILTER_PASS
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_keys.spots = func() -> Array: return _rows.filter(func(x): return x[1][0] != "none")
	_keys.press = _row_clicked
	add_child(_keys)


var _keys := preload("res://pagekeys.gd").new()


func set_model(m: Dictionary) -> void:
	if m.hash() != model.hash():
		model = m
		queue_redraw()


func _panel_ids() -> Array:
	if model.get("empty", true):
		return ["waiting", "credits", "log"]
	var ids := ["chart", "do", "wk"]
	for x in model.get("ais", []):
		ids.append(x["id"])
	if model.has("battles"):
		ids.append_array(["tabs", "days", "spent", "battles"])
	return ids + ["cache", "credits", "log"]


func _can_min(_id: String) -> bool:
	return true


func _shrinks(id: String) -> bool:
	return id in ["battles", "chart", "tabs", "days", "spent"]


func _min_label(id: String) -> Array:
	if not _ai(id).is_empty():
		return [_ai(id)["title"], "%d%% left" % int(_ai(id)["d"]["pct"])]
	match id:
		"chart":
			return ["MP", "%d%% left · %s" % [int(float((model.get("mp", {}) as Dictionary).get("pct", 0.0))), str((model.get("pace", {}) as Dictionary).get("line", ""))]]
		"tabs":
			return ["WHO USED IT", ""]
		"spent":
			return ["WHAT IT WENT TO", ""]
		"days":
			return ["THE WEEK BY TAB", _costliest()]
		"mp", "wk":
			var d: Dictionary = model.get(id, {})
			return ["MP" if id == "mp" else "WEEK", "%d%% left" % int(float(d.get("pct", 0.0)))]
		"pace":
			return ["PACE", str((model.get("pace", {}) as Dictionary).get("line", ""))]
		"battles":
			return ["BATTLE REPORTS", str((model.get("battles", {}) as Dictionary).get("note", ""))]
		"credits":
			return ["RESET CREDITS", str((model.get("credits", {}) as Dictionary).get("note", ""))]
		"cache":
			return ["CACHE", ""]
		"do":
			var l: Array = model.get("do", [])
			return ["DO THIS", str(l[0][0]) if not l.is_empty() else ""]
		"log":
			return ["RESET LOG", ""]
	return super._min_label(id)


func _default_cols(id: String, wide: bool) -> Vector2i:
	if not wide:
		return Vector2i(0, COLS)
	return {"chart": Vector2i(0, 7), "do": Vector2i(7, 5), "wk": Vector2i(7, 5), "gpt_mp": Vector2i(7, 5), "gpt_wk": Vector2i(7, 5), "tabs": Vector2i(0, 5), "days": Vector2i(5, 7), "spent": Vector2i(0, 5),
		"battles": Vector2i(5, 7), "cache": Vector2i(0, 5), "credits": Vector2i(5, 7), "log": Vector2i(5, 7)}.get(id, Vector2i(0, COLS))


func _before_draw() -> void:
	_font = Cfg.font()
	_bold = Cfg.bold_font()
	_head = Cfg.heading_font()


var tabs_week := false
var _sure := ""   # the reset-credit button that waits for a second press


func _row_clicked(a: Array) -> void:
	if a[0] == "none":
		return
	if a[0] == "spent":
		spent_by = a[1]
		queue_redraw()
		return
	if a[0] == "sure":   # the first press on "remove" or "I used it": the button asks, the second one does it
		_sure = str(a[1])
		queue_redraw()
		return
	_sure = ""
	if a[0] == "span":
		tabs_week = a[1] == "week"
		queue_redraw()
		return
	act.emit(str(a[1]))


func _draw_panel(id: String, r: Rect2) -> float:
	var other := _ai(id)
	if not other.is_empty():
		return _draw_limit(r, other["title"], other["note"], other["d"], other["week"])
	match id:
		"waiting":
			return _text_card(r, "LIMITS", "", [["This page shows how much of your Claude allowance is left, how fast it's going and which tab used it.", Look.col("text")], ["No numbers yet. They arrive with the next message any Claude Code tab gets answered. Still nothing after that? Open Settings and connect Claude again, or see \"Usage numbers\" in the README.", Look.dim()]])
		"chart":
			return _draw_chart(r)
		"tabs":
			return _draw_tabs(r)
		"spent":
			return _draw_spent(r)
		"days":
			return _draw_days(r)
		"mp":
			return _draw_limit(r, "MP", "5-hour limit", model.get("mp", {}), false)
		"wk":
			return _draw_limit(r, "WEEK", "weekly limit", model.get("wk", {}), true)
		"credits":
			return _draw_credits(r)
		"cache":
			return _draw_cache(r)
		"do":
			return _text_card(r, "DO THIS", "", model.get("do", []), true)
		"battles":
			var bt: Dictionary = model.get("battles", {})
			return _list_card(r, "BATTLE REPORTS", str(bt.get("note", "")), bt.get("rows", []), "No finished battles yet. Each reply adds one when it ends.", _font, _bold, _head)
		"log":
			return _draw_log(r)
	return r.position.y


## A card of wrapped lines: [[text, color], ...]; bullets puts a dot before each.
func _text_card(r: Rect2, title: String, note: String, lines: Array, bullets := false) -> float:
	var f := Cfg.fs(13)
	var inner := r.size.x - 28.0 - (16.0 if bullets else 0.0)
	var h := float(Cfg.fs(14)) + 30.0
	for ln in lines:
		h += _font.get_multiline_string_size(str(ln[0]), HORIZONTAL_ALIGNMENT_LEFT, inner, f).y + 6.0
	r.size.y = h
	var y := _card(r, title, note, _head, _font)
	for ln in lines:
		var c: Color = ln[1]
		var x := r.position.x + 14.0
		if bullets:
			draw_rect(Rect2(x, y + f * 0.45, 6, 6), c, true)
			x += 16.0
		y += _wrap(_font, Vector2(x, y), str(ln[0]), inner, f, Color.WHITE if bullets else c) + 6.0
	return r.position.y + h


# ---------- the MP graph (2026-12-24) ----------

## This 5-hour window: what's been used, where it's heading at the current pace, your reserve, and each fight as a dot
## in its tab's colour (hover one for what it cost).
func _draw_chart(r: Rect2) -> float:
	var c: Dictionary = model.get("chart", {})
	var p: Dictionary = model.get("pace", {})
	var mp: Dictionary = model.get("mp", {})
	var f := Cfg.fs(13)
	var small := Cfg.fs(11)
	var big := Cfg.fs(34)
	r.size.y = _want_h if _want_h > 0.0 else float(Cfg.fs(14)) + 32.0 + big + 300.0
	var y := _card(r, "MP", "Claude's 5-hour limit", _head, _font)
	var x := r.position.x + 14.0
	var pct := "%d%%" % int(float(mp.get("pct", 0.0)))
	Look.title(self, _head, Vector2(x, y + big * 0.86), pct, HORIZONTAL_ALIGNMENT_LEFT, -1, big, mp.get("color", Color.WHITE))
	var tx := x + _head.get_string_size(pct, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x + 16.0
	var said := str(p.get("line", "")).trim_prefix("MP: ")
	if said != "":
		said = said.left(1).to_upper() + said.substr(1)
	for shorter in [", before the reset.", "About "]:   # too long for this width: leave out the least needed words before cutting
		if _bold.get_string_size(said, HORIZONTAL_ALIGNMENT_LEFT, -1, f).x > r.end.x - tx - 14.0:
			said = said.trim_suffix(shorter) if shorter.begins_with(",") else said.trim_prefix(shorter)
	if _bold.get_string_size(said, HORIZONTAL_ALIGNMENT_LEFT, -1, f).x > r.end.x - tx - 14.0 and said.contains(". Hits"):
		said = said.substr(said.find(". Hits") + 2)
	draw_string(_bold, Vector2(tx, y + big * 0.42), _fit(_bold, said, r.end.x - tx - 14.0, f), HORIZONTAL_ALIGNMENT_LEFT, -1, f, p.get("line_color", Color.WHITE))
	var ln: Array = mp.get("lines", [])
	draw_string(_font, Vector2(tx, y + big * 0.42 + f + 6.0), _fit(_font, str(ln[0][0]) if not ln.is_empty() else "", r.end.x - tx - 14.0, small), HORIZONTAL_ALIGNMENT_LEFT, -1, small, Look.dim())
	y += big + 14.0
	var lab := 38.0
	var g := Rect2(x + lab, y, r.size.x - 28.0 - lab, maxf(60.0, r.end.y - y - small - 20.0))
	draw_rect(g, Color(0, 0, 0, 0.18), true)
	for v: float in [0.0, 25.0, 50.0, 75.0, 100.0]:
		var gy := g.end.y - g.size.y * v / 100.0
		draw_line(Vector2(g.position.x, gy), Vector2(g.end.x, gy), Color(1, 1, 1, 0.07), 1.0)
		draw_string(_font, Vector2(x, gy + small * 0.35), "%d%%" % v, HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color(1, 1, 1, 0.4))
	if c.is_empty():
		draw_string(_font, g.position + Vector2(12, 24), "The window is fresh: this fills in with your next message.", HORIZONTAL_ALIGNMENT_LEFT, g.size.x - 20.0, f, Look.dim())
		return r.end.y
	var t0: float = c["from"]
	var span: float = float(c["to"]) - t0
	var at := func(t: float, v: float) -> Vector2: return Vector2(g.position.x + g.size.x * clampf((t - t0) / span, 0.0, 1.0), g.end.y - g.size.y * clampf(v, 0.0, 100.0) / 100.0)
	for h in range(1, 5):   # an hour each
		var hx: float = at.call(t0 + h * 3600000.0, 0.0).x
		draw_line(Vector2(hx, g.position.y), Vector2(hx, g.end.y), Color(1, 1, 1, 0.05), 1.0)
	var col: Color = mp.get("color", Color.WHITE)
	var ry: float = at.call(t0, c["reserve"]).y
	draw_rect(Rect2(g.position.x, ry, g.size.x, g.end.y - ry), Color(Look.col("bad"), 0.10), true)
	draw_dashed_line(Vector2(g.position.x, ry), Vector2(g.end.x, ry), Color(Look.col("bad"), 0.7), 1.0, 6.0)
	draw_string(_font, Vector2(g.position.x + 6.0, ry - 4.0), "your reserve", HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color(Look.col("bad").lightened(0.3), 0.8))
	var pts := PackedVector2Array()
	for s in c["pts"]:
		pts.append(at.call(float(s[0]), float(s[1])))
	var here: Vector2 = at.call(float(c["now"]), float(c["mp"]))
	pts.append(here)
	for i in pts.size() - 1:
		if pts[i + 1].x - pts[i].x > 0.5:
			draw_colored_polygon(PackedVector2Array([pts[i], pts[i + 1], Vector2(pts[i + 1].x, g.end.y), Vector2(pts[i].x, g.end.y)]), Color(col, 0.16))
	if pts.size() > 1:
		draw_polyline(pts, col, 2.5, true)
	var rate := float(c["rate"])
	if rate >= 0.0:   # where it's heading
		var hrs := (float(c["to"]) - float(c["now"])) / 3600000.0
		var left := float(c["mp"]) - rate * hrs
		var tip: Vector2 = at.call(float(c["to"]), left) if left >= 0.0 else at.call(float(c["now"]) + float(c["mp"]) / rate * 3600000.0, 0.0)
		draw_dashed_line(here, tip, Color(p.get("line_color", Color.WHITE), 0.9), 2.0, 7.0)
		if left >= 0.0:
			var up := minf(tip.y - 8.0, float(at.call(float(c["to"]), 10.0).y) - 18.0)   # clear of the reserve's line and words
			draw_string(_font, Vector2(tip.x - 96.0, up), "~%d%% left" % int(left), HORIZONTAL_ALIGNMENT_RIGHT, 92.0, small, p.get("line_color", Color.WHITE))
	for ft in c["fights"]:
		var fx: float = at.call(float(ft[0]), 0.0).x
		var fp := Vector2(fx, g.end.y - 8.0)
		var i2 := _add_row(Rect2(fp - Vector2(7, 7), Vector2(14, 14)), ["none", ""])
		draw_circle(fp, 6.0 if _hover == i2 else 4.5, tab_color(str(ft[1])))
		if _hover == i2:
			var tip_t := "%s · %s" % [ft[1], ft[2]]
			var tw := _font.get_string_size(tip_t, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x + 16.0
			var tr := Rect2(clampf(fx - tw * 0.5, g.position.x, g.end.x - tw), fp.y - small - 26.0, tw, small + 12.0)
			draw_rect(tr, Color(Look.col("bg"), 0.95), true)
			draw_rect(tr, Look.col("accent"), false, 1.0)
			draw_string(_font, tr.position + Vector2(8, small + 4.0), tip_t, HORIZONTAL_ALIGNMENT_LEFT, -1, small, Look.col("text"))
	draw_circle(here, 5.0, Color.WHITE)
	draw_string(_font, Vector2(g.position.x, g.end.y + small + 6.0), "window opened", HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color(1, 1, 1, 0.45))
	draw_string(_font, Vector2(g.end.x - 200.0, g.end.y + small + 6.0), str(p.get("end", "")), HORIZONTAL_ALIGNMENT_RIGHT, 200.0, small, Color(1, 1, 1, 0.45))
	if here.x > g.position.x + 110.0 and here.x < g.end.x - 210.0:
		draw_string(_font, Vector2(here.x - 40.0, g.end.y + small + 6.0), "now", HORIZONTAL_ALIGNMENT_CENTER, 80.0, small, Color.WHITE)
	return r.end.y


## Every tab gets its own colour, far from the ones already given out, and keeps it while GRIND runs.
static var _hues := {}


static func tab_color(name: String) -> Color:
	if not _hues.has(name):
		_hues[name] = fposmod(0.08 + _hues.size() * 0.38197, 1.0)
	return Color.from_hsv(_hues[name], 0.55 if _hues.size() < 9 else 0.4, 0.95)


## Which tab used the tokens, today or this week.
func _draw_tabs(r: Rect2) -> float:
	var b: Dictionary = model.get("battles", {})
	var by: Dictionary = b.get("by_week" if tabs_week else "by_day", {})
	var names := by.keys()
	names.sort_custom(func(m, n): return by[m][0] > by[n][0])
	var f := Cfg.fs(13)
	var small := Cfg.fs(11)
	var row := float(f) + 26.0
	var top := float(Cfg.fs(14)) + 32.0 + float(small) + 18.0
	if _want_h > 0.0:
		names = names.slice(0, maxi(1, int((_want_h - top - 6.0) / row)))
	r.size.y = maxf(top + row * maxi(1, names.size()) + 8.0, _want_h)
	var sum := 0.0
	for k in by:
		sum += float(by[k][0])
	var y := _card(r, "WHO USED IT", "%s tokens" % preload("res://battlelog.gd").tok(sum), _head, _font)
	var x := r.position.x + 14.0
	var w := _chip(Vector2(x, y), "Today", ["span", "day"], _font, small, Look.col("gold") if not tabs_week else Look.dim())
	_chip(Vector2(x + w + 8.0, y), "Last 7 days", ["span", "week"], _font, small, Look.col("gold") if tabs_week else Look.dim())
	y += float(small) + 20.0
	if names.is_empty():
		draw_string(_font, Vector2(x, y + f), "No battle finished in the last 7 days." if tabs_week else "No battle finished yet today.", HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 28.0, f, Look.dim())
	for k in names:
		var v: float = by[k][0]
		var c := tab_color(k)
		var right := "%s · %d%%" % [preload("res://battlelog.gd").tok(v), roundi(100.0 * v / maxf(1.0, sum))]
		var rw := _font.get_string_size(right, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x
		draw_circle(Vector2(x + 5.0, y + f * 0.6), 4.5, c)
		draw_string(_bold, Vector2(x + 16.0, y + f), _fit(_bold, k, r.size.x - 60.0 - rw, f), HORIZONTAL_ALIGNMENT_LEFT, -1, f, Look.col("text"))
		draw_string(_font, Vector2(r.end.x - 14.0 - rw, y + f), right, HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color(1, 1, 1, 0.75))
		var br := Rect2(x, y + f + 6.0, r.size.x - 28.0, 9)
		draw_rect(br, Color(1, 1, 1, 0.06), true)
		draw_rect(Rect2(br.position, Vector2(br.size.x * v / maxf(1.0, float(by[names[0]][0])), 9)), c, true)
		y += row
	return r.end.y


var spent_by := "quests"


## Tokens per quest, or hours per project, for the span picked on Who used it.
func _draw_spent(r: Rect2) -> float:
	var B := preload("res://battlelog.gd")
	var b: Dictionary = model.get("battles", {})
	var by_q := spent_by == "quests"
	var by: Dictionary = (b.get("costs_week" if tabs_week else "costs", {}) as Dictionary).get(spent_by, {})
	var k_of := 0 if by_q else 1
	var ids := by.keys().filter(func(k): return by[k][k_of] > 0.0)
	ids.sort_custom(func(m, n): return by[m][k_of] > by[n][k_of])
	var f := Cfg.fs(13)
	var small := Cfg.fs(11)
	var row := float(f) + 26.0
	var top := float(Cfg.fs(14)) + 32.0 + float(small) + 18.0
	ids = ids.slice(0, maxi(1, int((_want_h - top - 6.0) / row)) if _want_h > 0.0 else 8)
	r.size.y = maxf(top + row * maxi(1, ids.size()) + 8.0, _want_h)
	var y := _card(r, "WHAT IT WENT TO", "last 7 days" if tabs_week else "so far", _head, _font)
	var x := r.position.x + 14.0
	var w := _chip(Vector2(x, y), "Tokens per quest", ["spent", "quests"], _font, small, Look.col("gold") if by_q else Look.dim())
	_chip(Vector2(x + w + 8.0, y), "Hours per project", ["spent", "projects"], _font, small, Look.col("gold") if not by_q else Look.dim())
	y += float(small) + 20.0
	if ids.is_empty():
		draw_string(_font, Vector2(x, y + f), "Nothing yet: it counts from the next finished battle.", HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 28.0, f, Look.dim())
	for k in ids:
		var e: Array = by[k]
		var c := tab_color(k)
		var right := ("" if not by_q or e[2] else "~") + B.tok(e[0]) + " tokens" if by_q else "%.1f h of AI work" % (e[1] / 3600000.0)
		var rw := _font.get_string_size(right, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x
		draw_circle(Vector2(x + 5.0, y + f * 0.6), 4.5, c)
		draw_string(_bold, Vector2(x + 16.0, y + f), _fit(_bold, ("%s  %s" % [k, (b.get("quest_names", {}) as Dictionary).get(k, "")]).strip_edges(), r.size.x - 60.0 - rw, f), HORIZONTAL_ALIGNMENT_LEFT, -1, f, Look.col("text"))
		draw_string(_font, Vector2(r.end.x - 14.0 - rw, y + f), right, HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color(1, 1, 1, 0.75))
		var br := Rect2(x, y + f + 6.0, r.size.x - 28.0, 9)
		draw_rect(br, Color(1, 1, 1, 0.06), true)
		draw_rect(Rect2(br.position, Vector2(br.size.x * e[k_of] / maxf(1.0, float(by[ids[0]][k_of])), 9)), c, true)
		y += row
	return r.end.y


## "costliest: Party & Claude, 1.2M tokens (43%)"
func _costliest() -> String:
	var by: Dictionary = (model.get("battles", {}) as Dictionary).get("by_week", {})
	var sum := 0.0
	var top := ""
	for k in by:
		sum += float(by[k][0])
		if top == "" or float(by[k][0]) > float(by[top][0]):
			top = k
	return "" if top == "" else "costliest: %s, %s tokens (%d%%)" % [top, preload("res://battlelog.gd").tok(by[top][0]), roundi(100.0 * float(by[top][0]) / maxf(1.0, sum))]


## The last 7 days, a bar a day, stacked by tab in the same colours as Who used it. Hover a piece.
func _draw_days(r: Rect2) -> float:
	var b: Dictionary = model.get("battles", {})
	var days: Array = b.get("days", [])
	var Bl := preload("res://battlelog.gd")
	var small := Cfg.fs(11)
	r.size.y = _want_h if _want_h > 0.0 else float(Cfg.fs(14)) + 32.0 + 230.0
	var y := _card(r, "THE WEEK BY TAB", _costliest(), _head, _font)
	var g := Rect2(r.position.x + 14.0, y + small + 8.0, r.size.x - 28.0, maxf(30.0, r.end.y - y - small * 2.0 - 30.0))
	var most := 1.0
	for d in days:
		most = maxf(most, (d["by"] as Dictionary).values().reduce(func(p, q): return p + q, 0.0))
	var week: Dictionary = b.get("by_week", {})
	var order := week.keys()
	order.sort_custom(func(m, n): return float(week[m][0]) > float(week[n][0]))
	var step := g.size.x / maxf(1.0, days.size())
	var tip := []
	draw_line(Vector2(g.position.x, g.end.y), Vector2(g.end.x, g.end.y), Color(1, 1, 1, 0.15), 1.0)
	for i in days.size():
		var by: Dictionary = days[i]["by"]
		var bw := minf(step * 0.62, 90.0)
		var x := g.position.x + step * (i + 0.5) - bw * 0.5
		var top := g.end.y
		var sum := 0.0
		for k in order:
			if not by.has(k):
				continue
			var h := g.size.y * float(by[k]) / most
			sum += float(by[k])
			top -= h
			var pr := Rect2(x, top, bw, maxf(1.0, h - 1.0))
			var hi := _add_row(pr, ["none", ""])
			draw_rect(pr, tab_color(k).lightened(0.2) if _hover == hi else Color(tab_color(k), 0.85), true)
			if _hover == hi:
				tip = [pr, "%s · %s tokens" % [k, Bl.tok(by[k])]]
		draw_string(_font, Vector2(x - 30.0, g.end.y + small + 6.0), str(days[i]["label"]), HORIZONTAL_ALIGNMENT_CENTER, bw + 60.0, small, Look.col("gold") if i == days.size() - 1 else Look.dim())
		if sum > 0.0:
			draw_string(_font, Vector2(x - 30.0, top - 5.0), Bl.tok(sum), HORIZONTAL_ALIGNMENT_CENTER, bw + 60.0, small, Color(1, 1, 1, 0.8))
	if str(b.get("since", "")) != "":
		draw_string(_font, g.position + Vector2(4.0, small), "GRIND started counting %s" % b["since"], HORIZONTAL_ALIGNMENT_LEFT, g.size.x * 0.7, small, Look.dim())
	if not tip.is_empty():
		var tw := _font.get_string_size(tip[1], HORIZONTAL_ALIGNMENT_LEFT, -1, small).x + 16.0
		var tr := Rect2(clampf((tip[0] as Rect2).get_center().x - tw * 0.5, g.position.x, g.end.x - tw), maxf(g.position.y, (tip[0] as Rect2).position.y - small - 16.0), tw, small + 12.0)
		draw_rect(tr, Color(Look.col("bg"), 0.95), true)
		draw_rect(tr, Look.col("accent"), false, 1.0)
		draw_string(_font, tr.position + Vector2(8, small + 4.0), tip[1], HORIZONTAL_ALIGNMENT_LEFT, -1, small, Look.col("text"))
	return r.end.y


## ChatGPT's two limits, small.
## The other AIs' limits (main.gd _ai_limits), by panel id.
func _ai(id: String) -> Dictionary:
	for x in model.get("ais", []):
		if x["id"] == id:
			return x
	return {}


# ---------- MP and Week ----------

func _draw_limit(r: Rect2, title: String, note: String, d: Dictionary, week: bool) -> float:
	var big := Cfg.fs(30)
	var f := Cfg.fs(12)
	var bar_h := 18.0
	var lines: Array = d.get("lines", [])
	r.size.y = float(Cfg.fs(14)) + 30.0 + float(big) + 14.0 + bar_h + 10.0 + (float(f) + 6.0) * lines.size() + 4.0
	var y := _card(r, title, note, _head, _font)
	var pct := float(d.get("pct", 0.0))
	var c: Color = d.get("color", Color.WHITE)
	Look.title(self, _head, Vector2(r.position.x + 14, y + big), "%d%%" % int(pct), HORIZONTAL_ALIGNMENT_LEFT, -1, big, c)
	var lw := _head.get_string_size("%d%%" % int(pct), HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
	draw_string(_font, Vector2(r.position.x + 24 + lw, y + big), "left", HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(13), Color(1, 1, 1, 0.6))
	y += float(big) + 14.0
	var br := Rect2(r.position.x + 14, y, r.size.x - 28.0, bar_h)
	draw_rect(br, Color(1, 1, 1, 0.07), true)
	if week:
		# Seven day blocks: the fill shows what's left, the gaps mark the days
		var gap := 3.0
		var bw := (br.size.x - gap * 6.0) / 7.0
		var left_w := br.size.x * clampf(pct / 100.0, 0.0, 1.0)
		for i in 7:
			var dx := br.position.x + i * (bw + gap)
			var fill := clampf(left_w - (dx - br.position.x), 0.0, bw)
			draw_rect(Rect2(dx, br.position.y, bw, bar_h), Color(1, 1, 1, 0.06), true)
			if fill > 0.0:
				draw_rect(Rect2(dx, br.position.y, fill, bar_h), Color(c, 0.85), true)
		var even := float(d.get("even", -1.0))
		if even >= 0.0:
			var ex := br.position.x + br.size.x * clampf(even / 100.0, 0.0, 1.0)
			draw_line(Vector2(ex, br.position.y - 4), Vector2(ex, br.end.y + 4), Color.WHITE, 2.0)
	else:
		draw_rect(Rect2(br.position, Vector2(br.size.x * clampf(pct / 100.0, 0.0, 1.0), bar_h)), Color(c, 0.85), true)
		draw_rect(br, Color(1, 1, 1, 0.18), false, 1.0)
	# Reserve and warning marks
	for m in [[float(d.get("reserve", 0.0)), Look.col("bad")], [float(d.get("warn", 0.0)), Look.col("warn")]]:
		if float(m[0]) > 0.0:
			var mx := br.position.x + br.size.x * float(m[0]) / 100.0
			draw_line(Vector2(mx, br.position.y), Vector2(mx, br.end.y), Color(m[1], 0.9), 2.0)
	y = br.end.y + 10.0
	for ln in lines:
		draw_string(_font, Vector2(r.position.x + 14, y + f), _fit(_font, str(ln[0]), r.size.x - 28.0, f), HORIZONTAL_ALIGNMENT_LEFT, -1, f, ln[1])
		y += float(f) + 6.0
	return r.position.y + r.size.y


# ---------- reset credits ----------

func _draw_credits(r: Rect2) -> float:
	var cr: Dictionary = model.get("credits", {})
	var groups: Array = cr.get("groups", [])
	var lines: Array = cr.get("lines", [])
	var f := Cfg.fs(13)
	var cf := Cfg.fs(12)
	var row_h := float(cf) + 16.0
	var inner := r.size.x - 28.0
	var none := "None noted. If claude.ai > Settings > Usage lists any under Limit resets, press Add a credit to note them here."
	var h := float(Cfg.fs(14)) + 30.0 + (row_h * groups.size() if not groups.is_empty() else _font.get_multiline_string_size(none, HORIZONTAL_ALIGNMENT_LEFT, inner, f).y + 6.0) + 6.0
	for ln in lines:
		h += _font.get_multiline_string_size(str(ln[0]), HORIZONTAL_ALIGNMENT_LEFT, inner, f).y + 6.0
	h += row_h + 4.0
	r.size.y = h
	var y := _card(r, "RESET CREDITS", str(cr.get("note", "")), _head, _font)
	var dimc := Look.dim()
	if groups.is_empty():
		y += _wrap(_font, Vector2(r.position.x + 14, y), none, inner, f, dimc) + 6.0
	for g in groups:
		# Buttons on the right, the credit and its expiry on the left
		var bx := r.end.x - 14.0
		var rm := "credit_remove:" + str(g["id"])
		var rm_t := "Remove it?" if _sure == rm else "Remove"
		var rm_w := _font.get_string_size(rm_t, HORIZONTAL_ALIGNMENT_LEFT, -1, cf).x + 16.0
		bx -= rm_w
		_chip(Vector2(bx, y), rm_t, ["meta" if _sure == rm else "sure", rm], _font, cf, Look.col("bad").lightened(0.2) if _sure == rm else dimc)
		var us := "credit_used:" + str(g["id"])
		var used := "Yes, I used it" if _sure == us else str(g.get("used_label", "I used it"))
		var uw := _font.get_string_size(used, HORIZONTAL_ALIGNMENT_LEFT, -1, cf).x + 16.0
		bx -= uw + 8.0
		_chip(Vector2(bx, y), used, ["meta" if _sure == us else "sure", us], _font, cf, Look.col("gold"))
		var lab := str(g.get("label", ""))
		draw_string(_bold, Vector2(r.position.x + 14, y + 4 + f), lab, HORIZONTAL_ALIGNMENT_LEFT, -1, f, Color.WHITE)
		var lx := r.position.x + 24.0 + _bold.get_string_size(lab, HORIZONTAL_ALIGNMENT_LEFT, -1, f).x
		draw_string(_font, Vector2(lx, y + 4 + f), _fit(_font, str(g.get("exp", "")), bx - lx - 8.0, cf), HORIZONTAL_ALIGNMENT_LEFT, -1, cf, dimc)
		y += row_h
	y += 6.0
	for ln in lines:
		y += _wrap(_font, Vector2(r.position.x + 14, y), str(ln[0]), inner, f, ln[1]) + 6.0
	var x := r.position.x + 14.0
	x += _chip(Vector2(x, y), "Open Claude usage", ["meta", "open_usage"], _font, cf, Look.col("accent")) + 8.0
	_chip(Vector2(x, y), "Add a credit" if groups.is_empty() else "Add more", ["meta", "settings"], _font, cf, Look.col("accent"))
	return r.position.y + h


# ---------- cache and the reset log ----------

func _draw_cache(r: Rect2) -> float:
	var cm: Dictionary = model.get("cache", {})
	var rows: Array = cm.get("rows", [])
	var f := Cfg.fs(13)
	var lh := float(f) + 8.0
	var inner := r.size.x - 28.0
	var foot := str(cm.get("foot", ""))
	var foot_h := _font.get_multiline_string_size(foot, HORIZONTAL_ALIGNMENT_LEFT, inner, Cfg.fs(12)).y + 6.0 if foot != "" else 0.0
	r.size.y = float(Cfg.fs(14)) + 30.0 + lh * maxi(rows.size(), 1) + foot_h + 4.0
	var y := _card(r, "CACHE", str(cm.get("how", "")), _head, _font)
	if rows.is_empty():
		draw_string(_font, Vector2(r.position.x + 14, y + f), "No Claude tabs open. Each open tab shows here how long its next message stays cheap.", HORIZONTAL_ALIGNMENT_LEFT, -1, f, Look.dim())
		y += lh
	var col_w := _font.get_string_size("10m left  ", HORIZONTAL_ALIGNMENT_LEFT, -1, f).x + 16.0
	for row in rows:
		var c: Color = row.get("color", Color.WHITE)
		draw_circle(Vector2(r.position.x + 18, y + f * 0.6), 4.0, c)
		draw_string(_font, Vector2(r.position.x + 30, y + f), str(row.get("left", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, f, c)
		var nx := r.position.x + 30.0 + col_w
		var nm := str(row.get("name", ""))
		draw_string(_font, Vector2(nx, y + f), _fit(_font, nm, r.end.x - 14 - nx, f), HORIZONTAL_ALIGNMENT_LEFT, -1, f, Color.WHITE)
		var ex := str(row.get("extra", ""))
		if ex != "":
			var ew := _font.get_string_size(nm + "  ", HORIZONTAL_ALIGNMENT_LEFT, -1, f).x
			draw_string(_font, Vector2(nx + ew, y + f), _fit(_font, ex, r.end.x - 14 - nx - ew, Cfg.fs(12)), HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(12), Look.dim())
		y += lh
	if foot != "":
		_wrap(_font, Vector2(r.position.x + 14, y + 2), foot, inner, Cfg.fs(12), Look.dim())
	return r.position.y + r.size.y


func _draw_log(r: Rect2) -> float:
	var rows: Array = model.get("log", [])
	var f := Cfg.fs(13)
	var lh := float(f) + 8.0
	if rows.is_empty():
		return _text_card(r, "RESET LOG", "", [["Nothing yet. Each time your 5-hour or weekly limit refills it's written down here, with how much you had used.", Look.dim()]])
	r.size.y = float(Cfg.fs(14)) + 30.0 + lh * rows.size() + 4.0 + lh + 8.0
	var y := _card(r, "RESET LOG", "", _head, _font)
	var label := "Full history"
	var width := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, f).x
	_chip(Vector2(r.end.x - width - 34.0, y), label, ["meta", "history_all"], _font, f, Look.col("gold"))
	y += lh + 8.0
	var tw := _font.get_string_size("Wed 12:00 PM   ", HORIZONTAL_ALIGNMENT_LEFT, -1, f).x
	for row in rows:
		draw_string(_font, Vector2(r.position.x + 14, y + f), str(row.get("when", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, f, Look.dim())
		var x := r.position.x + 14.0 + tw
		var what := str(row.get("what", ""))
		draw_string(_font, Vector2(x, y + f), _fit(_font, what, r.end.x - 14 - x, f), HORIZONTAL_ALIGNMENT_LEFT, -1, f, row.get("color", Color.WHITE))
		var used := str(row.get("used", ""))
		if used != "":
			var ww := _font.get_string_size(what + "   ", HORIZONTAL_ALIGNMENT_LEFT, -1, f).x
			draw_string(_font, Vector2(x + ww, y + f), _fit(_font, used, r.end.x - 14 - x - ww, Cfg.fs(12)), HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(12), Look.dim())
		y += lh
	return r.position.y + r.size.y
