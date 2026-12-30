extends "res://dash.gd"
## Board page.

signal open_tab_named(tab: String)
signal legend_toggled(show: bool)
signal plate_opened   # "Clear my plate": the quests waiting on you, one at a time (plateview.gd)

## id: [name, kind, color, when, cure]. Order = the cause-effect priority from the savepoint skill.
const EFFECTS := {
	"poison": ["Poison", "cause", "8BE04E", "Half-finished work could be lost (temp files, uncommitted or untested edits, no backup).", "Test it, commit it, move it somewhere safe or back it up. Top priority."],
	"stop": ["Stop", "cause", "8FA3C7", "Blocked by a date, a person, a purchase or another quest.", "The named thing happens. Aging is frozen until then."],
	"databug": ["Data Bug", "cause", "2EC4A0", "Something is broken or unknown and needs research or debugging first.", "Claude researches or debugs and reports back."],
	"blind": ["Blind", "cause", "9AA0A6", "Missing a fact only you have (a score, where a file is, a preference).", "You supply it."],
	"confuse": ["Confuse", "cause", "FF77C8", "Needs your decision.", "You answer the question (Gate in suggests a default)."],
	"sleep": ["Sleep", "cause", "6FA8FF", "Built and waiting for you to test or look.", "You test it; anything it turns up gets fixed."],
	"silence": ["Silence", "cause", "B0B7C3", "Only your hands can do it (cables, logins, purchases, in-game steps).", "You do the listed steps."],
	"stone": ["Stone", "cause", "B08A5A", "Too big to start.", "Split it into chunks (then it gets Regen)."],
	"doom": ["Doom", "debuff", "A770FF", "Mattered to you, untouched 2+ weeks. No EXP is lost.", "Any real progress. Gate in offers a 15-minute step back in."],
	"haste": ["Haste", "buff", "FFD23F", "New or newly active quest: a 5-day window.", "+25% EXP if cleared by the date."],
	"regen": ["Regen", "buff", "3DDC84", "A big quest split into chunks.", "Each chunk pays 50 EXP; the final clear pays the rest."],
	"datadrain": ["Data Siphon", "buff", "6BFFFF", "Clearing it frees other quests that wait on it.", "+50 EXP for each quest it frees."],
}
const CAUSES := ["poison", "stop", "databug", "blind", "confuse", "sleep", "silence", "stone"]
## The old lane list; main.gd still fills model["lanes"] from it (kept for the text fallback).
const LANES := [
	["YOUR ANSWER", ["confuse", "blind"], "Decisions and facts only you can give"],
	["YOUR TEST", ["sleep"], "Built; waiting for you to try it"],
	["YOUR HANDS", ["silence"], "Steps only you can do"],
	["CLAUDE CAN RESEARCH", ["databug"], "Ask any tab to start on these"],
	["BLOCKED", ["stop"], "Waiting on a date, a person or another quest"],
	["TOO BIG", ["stone"], "Needs a first chunk"],
]
## Layout A's lanes: [id, title, main blockers, note, colour key, column group (0 you, 1 Claude, 2 waiting)].
## "_moving" = active with no blocker; "_next" = queued with no blocker (a quest with only Doom lands here too).
const MOVE_LANES := [
	["answer", "YOUR ANSWER", ["confuse", "blind"], "decisions and facts only you can give", "confuse", 0],
	["test", "YOUR TEST", ["sleep"], "built; waiting for you to try it", "sleep", 0],
	["hands", "YOUR HANDS", ["silence"], "steps only you can do", "silence", 0],
	["research", "CLAUDE CAN RESEARCH", ["databug"], "ask any tab to start on these", "databug", 1],
	["moving", "MOVING NOW", ["_moving"], "started, not stuck", "_teal", 1],
	["blocked", "BLOCKED", ["stop"], "waiting on a date, a person or another quest", "stop", 2],
	["big", "TOO BIG", ["stone"], "needs a first chunk", "stone", 2],
	["next", "UP NEXT", ["_next"], "waiting for you to start", "_dim", 2],
]
const SHOW := 4        # quest cards shown in a lane before "Show all"
const TAB_SHOW := 6    # quest rows shown on a tab card before "+N more"

var model: Dictionary = {}
var _filter := ""      # a tile's filter: "", active, poison, doom, you, databug
var _open := {}        # lane or tab card id -> showing all its quests
var _tips: Array = []  # [Rect2, text]: what the mouse over an effect chip, dot or tile explains
var _font: Font
var _bold: Font
var _head: Font


func _ready() -> void:
	dash_key = "board"
	mouse_filter = Control.MOUSE_FILTER_PASS
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_keys.spots = func() -> Array: return _rows
	_keys.press = _row_clicked
	add_child(_keys)


var _keys := preload("res://pagekeys.gd").new()


## GRIND's own quest list (ownquests.gd) instead of a Hub board: one list, whose buttons sit above this page.
func _own() -> bool:
	return (model.get("cards", []) as Array).all(func(c): return str(c.get("tab", "")) == "My quests")


## A row that opens a quest's tab. Your own list belongs to no tab, so there it's just text (-2 is never the hovered row).
func _tab_row(r: Rect2, tab: String) -> int:
	return -2 if _own() else _add_row(r, ["tab", tab])


func set_model(m: Dictionary) -> void:
	if m.hash() != model.hash():
		model = m
		queue_redraw()


func layout_mode() -> String:
	var v := str(Cfg.data.get("board_layout", "both"))
	return v if v in ["both", "move", "tabs"] else "both"


# ---------- dash.gd: the panels ----------

func _panel_ids() -> Array:
	if model.is_empty() or not model.get("ok", false):
		return ["empty"]
	var ids := ["header"]
	if bool(Cfg.data.get("board_legend", true)) and (model.get("quests", []) as Array).any(func(q): return not (q.get("fx", []) as Array).is_empty()):   # only when a quest has something to explain
		ids.append("legend")
	if not _plain():
		ids.append("cure")
	var lm := layout_mode()
	if _own() and _quests().is_empty():
		return ids + ["start"]
	if lm != "tabs":
		for ln in MOVE_LANES:
			if not _plain() or not _lane_quests(str(ln[0])).is_empty():
				ids.append("lane:" + str(ln[0]))
	if lm == "both" and _own():
		return ids   # the lanes already show every quest: a card with the same ones again helps nobody
	if lm != "move":
		if not _own():
			ids.append("tabs_head")
		for c in model.get("cards", []):
			ids.append("tab:" + str(c.get("tab", "")))
	return ids


## A simple list, where no quest is stuck on anything: the lanes and warnings that would all say "none" stay away.
func _plain() -> bool:
	return not (model.get("quests", []) as Array).any(func(q): return not (q.get("fx", []) as Array).is_empty())


func _default_cols(id: String, wide: bool) -> Vector2i:
	if id.begins_with("lane:"):
		if _plain():   # only the lanes in use, side by side
			var used: Array = MOVE_LANES.map(func(l): return str(l[0])).filter(func(l): return not _lane_quests(l).is_empty())
			var n := clampi(used.size(), 1, 3 if wide else 2)
			return Vector2i((maxi(0, used.find(id.substr(5))) % n) * int(12.0 / n), int(12.0 / n))
		var g := _lane_group(id.substr(5))
		return Vector2i(g * 4, 4) if wide else Vector2i(0 if g == 0 else 6, 6)
	if id.begins_with("tab:"):
		var i := _tab_index(id)
		return Vector2i((i % 3) * 4, 4) if wide else Vector2i((i % 2) * 6, 6)
	return Vector2i(0, COLS)


func _can_min(id: String) -> bool:
	return id not in ["empty", "start"]


func _shrinks(id: String) -> bool:
	return id.begins_with("lane:")


func _min_label(id: String) -> Array:
	var qs := _quests()
	if id == "header":
		var act := qs.filter(func(q): return bool(q.get("active", false))).size()
		return ["QUEST BOARD", "%d open · %d active · minimized" % [qs.size(), act]]
	if id == "legend":
		return ["STATUS EFFECTS", "minimized · ↓ or the arrow box opens it"]
	if id == "cure":
		var p := qs.filter(func(q): return _has(q, "poison")).size()
		var d := qs.filter(func(q): return _has(q, "doom")).size()
		return ["CURE FIRST", "%d poison · %d doom · minimized" % [p, d]]
	if id == "tabs_head":
		return ["TABS", "minimized"]
	if id.begins_with("lane:"):
		var lid := id.substr(5)
		for ln in MOVE_LANES:
			if str(ln[0]) == lid:
				return [str(ln[1]), "%d · minimized" % _lane_quests(lid).size()]
	if id.begins_with("tab:"):
		var tab := id.substr(4)
		var n := qs.filter(func(q): return str(q.get("tab", "")) == tab).size()
		return [tab.to_upper(), "%d open · minimized" % n]
	return super._min_label(id)


func _before_draw() -> void:
	_tips = []
	_font = Cfg.font()
	_bold = Cfg.bold_font()
	_head = Cfg.heading_font()


func _draw_panel(id: String, r: Rect2) -> float:
	if id == "empty":
		return _note_card(r, "QUEST BOARD", ["The board file couldn't be read. Pick another one, or none to use GRIND's own quest list, in Settings › Data."])
	if id == "start":
		return _note_card(r, "START HERE", ["1.  Type something you want to get done in the box above, pick how big it is, and press Add quest.", "2.  Press Start when you begin and Done when it's finished.", "Finished quests give EXP for your level and drop loot for the Workshop (Guild page). Bigger quests give more."])
	if id == "header":
		return _draw_header(r)
	if id == "legend":
		return _draw_legend(r)
	if id == "cure":
		return _draw_cure(r)
	if id == "tabs_head":
		r.size.y = float(Cfg.fs(14)) + 22.0
		return _card(r, "TABS", "one card per tab · press Open battle to see a tab at work", _head, _font)
	if id.begins_with("lane:"):
		return _draw_lane(r, id.substr(5))
	if id.begins_with("tab:"):
		return _draw_tab(r, id.substr(4))
	return r.position.y


func _note_card(r: Rect2, title: String, lines: Array) -> float:
	var f := Cfg.fs(13)
	r.size.y = float(Cfg.fs(14)) + 32.0
	for t in lines:
		r.size.y += _font.get_multiline_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 28.0, f).y + 6.0
	var y := _card(r, title, "", _head, _font)
	for t in lines:
		y += _wrap(_font, Vector2(r.position.x + 14.0, y), t, r.size.x - 28.0, f, Look.col("text")) + 6.0
	return r.end.y


func _row_clicked(act: Array) -> void:
	match str(act[0]):
		"tab":
			open_tab_named.emit(str(act[1]))
		"legend":
			legend_toggled.emit(not bool(Cfg.data.get("board_legend", true)))
		"plate":
			plate_opened.emit()
		"filter":
			_filter = "" if _filter == str(act[1]) else str(act[1])
			queue_redraw()
		"more":
			_open[str(act[1])] = not bool(_open.get(str(act[1]), false))
			queue_redraw()


func _get_tooltip(at_position: Vector2) -> String:
	for t in _tips:
		if (t[0] as Rect2).has_point(at_position):
			return str(t[1])
	return ""


# ---------- the quests ----------

## A quest's main blocker: its first cause effect in priority order, or "".
static func main_cause(q: Dictionary) -> String:
	var have := {}
	for f in q.get("fx", []):
		have[str(f[0])] = true
	for c in CAUSES:
		if have.has(c):
			return c
	return ""


## The lane a quest sits in for layout A ("" = none: Poison, shown in the Cure first band only).
static func lane_of(q: Dictionary) -> String:
	var c := main_cause(q)
	if c == "poison":
		return ""
	if c == "":
		return "moving" if bool(q.get("active", false)) else "next"
	for ln in MOVE_LANES:
		if c in (ln[2] as Array):
			return str(ln[0])
	return ""


static func _has(q: Dictionary, eid: String) -> bool:
	for f in q.get("fx", []):
		if str(f[0]) == eid:
			return true
	return false


func _reason(q: Dictionary) -> String:
	var c := main_cause(q)
	for f in q.get("fx", []):
		if str(f[0]) == c and str(f[1]) != "":
			return str(f[1])
	if c == "" and bool(q.get("active", false)):
		return "No blocker: being worked on"
	return ""


func _passes(q: Dictionary) -> bool:
	match _filter:
		"":
			return true
		"active":
			return bool(q.get("active", false))
		"you":
			return lane_of(q) in ["answer", "test", "hands"]
	return _has(q, _filter)


static func _by_weight(a: Dictionary, b: Dictionary) -> bool:
	if bool(a.get("active", false)) != bool(b.get("active", false)):
		return bool(a.get("active", false))
	return int(a.get("exp", 0)) > int(b.get("exp", 0))


func _quests() -> Array:
	return model.get("quests", [])


func _lane_group(lid: String) -> int:
	for ln in MOVE_LANES:
		if str(ln[0]) == lid:
			return int(ln[5])
	return 0


func _tab_index(id: String) -> int:
	var cards: Array = model.get("cards", [])
	for i in cards.size():
		if "tab:" + str(cards[i].get("tab", "")) == id:
			return i
	return 0


func _fx_color(key: String) -> Color:
	if key == "_teal":
		return Look.col("teal")
	if key == "_dim" or key == "":
		return Color(Look.col("text"), 0.55)
	return Color(str(EFFECTS.get(key, ["", "", "B0B7C3"])[2]))


func _fx_tip(eid: String) -> String:
	var e: Array = EFFECTS.get(eid, [])
	if e.is_empty():
		return ""
	return "%s: %s\nCure: %s" % [e[0], e[3], e[4]]


## Text broken into at most max_lines lines; the last one ends in "…" when the text runs on.
func _lines(font: Font, text: String, fsz: int, width: float, max_lines: int) -> Array:
	var out: Array = []
	var line := ""
	var words := text.split(" ", false)
	var i := 0
	while i < words.size():
		var trial: String = words[i] if line == "" else line + " " + words[i]
		if font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x > width and line != "":
			out.append(_fit(font, line, width, fsz))
			line = ""
			if out.size() >= max_lines:
				break
			continue
		line = trial
		i += 1
	if out.size() < max_lines and line != "":
		out.append(_fit(font, line, width, fsz))
	elif i < words.size() and not out.is_empty():
		out[out.size() - 1] = _fit(font, str(out[out.size() - 1]) + " " + " ".join(words.slice(i)), width, fsz)
	return out


## A row of small tags that wraps: items are [text, colour, style ("tag", "pill", "chip"), tooltip, action].
## Draws when `paint` is true; returns the height used.
func _flow(items: Array, x0: float, y0: float, maxw: float, paint: bool) -> float:
	var f3 := Cfg.fs(11)
	var h := _font.get_height(f3) + 4.0
	var x := x0
	var y := y0
	for it in items:
		var t := str(it[0])
		var tf: Font = _bold if str(it[2]) == "pill" else _font
		var w := tf.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, f3).x + (20.0 if str(it[2]) == "chip" else 12.0)
		if x > x0 and x + w > x0 + maxw:
			x = x0
			y += h + 4.0
		if paint:
			var r := Rect2(x, y, w, h)
			var c: Color = it[1]
			match str(it[2]):
				"pill":
					draw_rect(r, c, true)
					draw_string(_bold, Vector2(r.position.x + 6, r.position.y + 2 + _bold.get_ascent(f3)), t, HORIZONTAL_ALIGNMENT_LEFT, -1, f3, Look.col("bg"))
				"chip":
					draw_rect(r, Color(c, 0.12), true)
					draw_rect(r, Color(c, 0.6), false, 1.0)
					draw_circle(Vector2(r.position.x + 8, r.position.y + h * 0.5), 3.5, c)
					draw_string(_font, Vector2(r.position.x + 15, r.position.y + 2 + _font.get_ascent(f3)), t, HORIZONTAL_ALIGNMENT_LEFT, -1, f3, c.lerp(Color.WHITE, 0.25))
				_:
					draw_rect(r, Color(1, 1, 1, 0.07), true)
					draw_string(_font, Vector2(r.position.x + 6, r.position.y + 2 + _font.get_ascent(f3)), t, HORIZONTAL_ALIGNMENT_LEFT, -1, f3, c)
			if str(it[3]) != "":
				_tips.append([r, str(it[3])])
			if it.size() > 4 and it[4] is Array:
				_add_row(r, it[4])
		x += w + 5.0
	return y - y0 + h


# ---------- header, legend, cure first ----------

func _tiles() -> Array:
	var qs := _quests()
	var n_act := 0
	var n_poison := 0
	var n_doom := 0
	var n_you := 0
	var n_bug := 0
	for q in qs:
		if bool(q.get("active", false)):
			n_act += 1
		if _has(q, "poison"):
			n_poison += 1
		if _has(q, "doom"):
			n_doom += 1
		if lane_of(q) in ["answer", "test", "hands"]:
			n_you += 1
		if lane_of(q) == "research":
			n_bug += 1
	var all := [
		["", qs.size(), "open quests" if _own() else "open main quests", Look.col("text"), "All your open quests. Click a tile to filter the board; click it again to clear."],
		["active", n_act, "active", Look.col("teal"), "Quests you have started." if _own() else "Quests marked ACTIVE (at most 3 per tab)."],
		["poison", n_poison, "poison: cure first", Look.col("bad") if n_poison > 0 else Look.dim(), _fx_tip("poison")],
		["doom", n_doom, "doom: 2+ weeks", _fx_color("doom"), _fx_tip("doom")],
		["you", n_you, "waiting on you", _fx_color("confuse"), "Quests whose next move is yours: an answer, a test or your hands."],
		["databug", n_bug, "for Claude to do", _fx_color("databug"), _fx_tip("databug")],
	]
	# Nothing waits on anything: four zeros say nothing. The filter you picked keeps its tile, so it can be cleared.
	return all if n_poison + n_doom + n_you + n_bug > 0 or not _filter in ["", "active"] else all.slice(0, 2)


func _draw_header(r: Rect2) -> float:
	var tiles := _tiles()
	var hf := Cfg.fs(22)
	var said := _filter != "" or str(model.get("synced", "")) != ""
	var top := float(hf) + (float(Cfg.fs(13)) + 30.0 if said else 24.0)   # no line under the title: no gap either
	var tile_h := float(Cfg.fs(22) + Cfg.fs(12)) + 24.0
	var per := clampi(int(r.size.x / 150.0), 2, 6)
	var rows := ceili(float(tiles.size()) / per)
	r.size.y = top + rows * (tile_h + 8.0) + 8.0
	Look.glow(self, r, Look.col("accent"))
	Look.panel(self, r, Color(Look.col("panel"), float(Look.shape("panel_alpha", 1.0))), Color(Look.col("border"), 0.7))
	Look.title(self, _head, Vector2(r.position.x + 14, r.position.y + 10 + hf), "QUEST BOARD", HORIZONTAL_ALIGNMENT_LEFT, -1, hf, Look.col("title"))
	var lbl := "Hide legend" if bool(Cfg.data.get("board_legend", true)) else "Show legend"
	var lw := _font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(12)).x + 16.0
	var n_plate := int(model.get("plate", 0))
	var pl := "Clear my plate · %d" % n_plate
	var pw := _bold.get_string_size(pl, HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(13)).x + 16.0
	var title_w := _head.get_string_size("QUEST BOARD", HORIZONTAL_ALIGNMENT_LEFT, -1, hf).x + 40.0
	if _plain():
		lw = 0.0   # nothing to explain
	elif title_w + lw + pw + 60.0 < r.size.x or n_plate == 0:
		_chip(Vector2(r.end.x - lw - 34, r.position.y + 12), lbl, ["legend"], _font, Cfg.fs(12), Look.col("accent"))
	else:
		lw = 0.0   # no room for both in a narrow window: the legend also has its own switch in Settings
	if n_plate > 0:
		_chip(Vector2(r.end.x - lw - pw - 44, r.position.y + 11), pl, ["plate"], _bold, Cfg.fs(13), Look.col("good"))
	var sub := str(model.get("synced", ""))
	if _filter != "":
		for t in tiles:
			if str(t[0]) == _filter:
				sub = "Showing: %s · click the tile again to show everything" % str(t[2])
	draw_string(_font, Vector2(r.position.x + 14, r.position.y + 18 + hf + Cfg.fs(13)), _fit(_font, sub, r.size.x - 28, Cfg.fs(13)), HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(13), Look.col("teal") if _filter != "" else Look.dim())
	var tw := (r.size.x - 28.0 - 8.0 * (per - 1)) / per
	for k in tiles.size():
		var t: Array = tiles[k]
		var tr := Rect2(r.position.x + 14 + (k % per) * (tw + 8.0), r.position.y + top + floori(float(k) / per) * (tile_h + 8.0), tw, tile_h)
		var i := _add_row(tr, ["filter", str(t[0])])
		_tips.append([tr, str(t[4])])
		var c: Color = t[3]
		var on := _filter != "" and _filter == str(t[0])
		draw_rect(tr, Color(Look.col("panel_alt"), 0.95 if (on or _hover == i) else 0.7), true)
		if on:
			draw_rect(tr, Color(c, 0.9), false, 2.0)
		draw_rect(Rect2(tr.position, Vector2(4, tr.size.y)), c, true)
		var ix := tr.position.x + 12.0
		var icon := str(t[0]) if EFFECTS.has(str(t[0])) else ("confuse" if str(t[0]) == "you" else "")
		if icon != "":
			_icon(icon, Vector2(ix + 9, tr.position.y + 8 + Cfg.fs(22) * 0.55), 9.0)
			ix += 26.0
		Look.title(self, _head, Vector2(ix, tr.position.y + 8 + Cfg.fs(22)), str(t[1]), HORIZONTAL_ALIGNMENT_LEFT, tw - 20, Cfg.fs(22), c)
		draw_string(_font, Vector2(tr.position.x + 12, tr.position.y + 14 + Cfg.fs(22) + Cfg.fs(12)), _fit(_font, str(t[2]), tw - 20, Cfg.fs(12)), HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(12), Color(Look.col("text"), 0.8))
	return r.end.y


## The legend: one row per effect, grouped as causes, buffs and the debuff. Two columns on wide panels.
func _draw_legend(r: Rect2) -> float:
	var counts := {}
	for q in _quests():
		for f in q.get("fx", []):
			counts[str(f[0])] = int(counts.get(str(f[0]), 0)) + 1
	var fsz := Cfg.fs(13)
	var small := Cfg.fs(12)
	var two := r.size.x >= 760.0
	var cw := (r.size.x - 28.0 - 12.0) / 2.0 if two else r.size.x - 28.0
	var row_h := float(fsz + small * 2) + 20.0
	var keys := EFFECTS.keys()
	var n_rows := ceili(float(keys.size()) / (2 if two else 1))
	r.size.y = float(Cfg.fs(14)) + 26.0 + n_rows * row_h + 10.0
	var top := _card(r, "STATUS EFFECTS", "why a quest isn't moving, and what clears it · number = quests with it now", _head, _font)
	for k in keys.size():
		var id: String = keys[k]
		var e: Array = EFFECTS[id]
		var col_i := floori(float(k) / n_rows) if two else 0
		var row_i := (k % n_rows) if two else k
		var p := Vector2(r.position.x + 14 + col_i * (cw + 12.0), top + row_i * row_h)
		if row_i % 2 == 0:
			draw_rect(Rect2(p - Vector2(4, 2), Vector2(cw + 8, row_h - 2)), Color(Look.col("panel_alt"), 0.45), true)
		_icon(id, p + Vector2(14, 16), 12.0)
		var c := Color(str(e[2]))
		var n := int(counts.get(id, 0))
		draw_string(_bold, p + Vector2(36, 4 + fsz), str(e[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, c)
		var nw := _bold.get_string_size(str(e[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
		var kind_t: String = {"cause": "blocker", "buff": "bonus", "debuff": "warning"}[str(e[1])]
		draw_string(_font, p + Vector2(44 + nw, 4 + fsz), kind_t, HORIZONTAL_ALIGNMENT_LEFT, -1, small, Look.dim())
		if n > 0:
			var badge := str(n)
			var bwid := _font.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x + 12.0
			var brr := Rect2(p.x + cw - bwid - 4, p.y + 3, bwid, float(small) + 6.0)
			Look.panel(self, brr, Color(c, 0.85), Color(c, 0.0), 0.0)
			draw_string(_bold, brr.position + Vector2(6, 2 + small), badge, HORIZONTAL_ALIGNMENT_LEFT, -1, small, Look.col("bg"))
		draw_string(_font, p + Vector2(36, 8 + fsz + small), _fit(_font, str(e[3]), cw - 44, small), HORIZONTAL_ALIGNMENT_LEFT, -1, small, Look.col("text"))
		draw_string(_font, p + Vector2(36, 11 + fsz + small * 2), _fit(_font, "Cure: " + str(e[4]), cw - 44, small), HORIZONTAL_ALIGNMENT_LEFT, -1, small, Look.dim())
	return r.end.y


## Cure first: Poison and Doom as two rows of compact tags (ID, name, tab, weeks); a tag opens its tab.
func _draw_cure(r: Rect2) -> float:
	var poison: Array = []
	var doom: Array = []
	for q in _quests():
		if _has(q, "poison"):
			poison.append(q)
		if _has(q, "doom"):
			doom.append(q)
	doom.sort_custom(_by_weight)
	var f1 := Cfg.fs(13)
	var lab_w := maxf(_head.get_string_size("CURE FIRST", HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(13)).x, _head.get_string_size("DOOM · 99", HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(13)).x) + 22.0
	var narrow := r.size.x < 560.0
	var x0 := r.position.x + 14.0 + (0.0 if narrow else lab_w)
	var maxw := r.end.x - 14.0 - x0
	var groups := [["CURE FIRST", "poison", poison, "Nothing at risk."], ["DOOM · %d" % doom.size(), "doom", doom, "No quest has Doom."]]
	# Measure, then draw
	var h := 12.0
	for pass_i in 2:
		var paint := pass_i == 1
		if paint:
			r.size.y = h
			var c1 := _fx_color("poison")
			var c2 := _fx_color("doom")
			Look.panel(self, r, Color(Look.col("panel"), float(Look.shape("panel_alpha", 1.0))), Color(c2.lerp(c1, 0.3), 0.75))
			draw_rect(Rect2(r.position + Vector2(Look.radius(), 0), Vector2(r.size.x - 2.0 * Look.radius(), 3)), Color(c2, 0.7), true)
		var y := r.position.y + 12.0
		for g in groups:
			var c := _fx_color(str(g[1]))
			if narrow:
				if paint:
					Look.title(self, _head, Vector2(r.position.x + 14, y + Cfg.fs(13)), str(g[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(13), c)
				y += float(Cfg.fs(13)) + 8.0
			elif paint:
				Look.title(self, _head, Vector2(r.position.x + 14, y + Cfg.fs(13) + 1), str(g[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(13), c)
			var items: Array = []
			for q in g[2]:
				var wk := int(q.get("wk", 0))
				items.append(["%s  %s · %s%s" % [q["id"], q["name"], q["tab"], (" · %d wk" % wk) if wk > 0 else ""], Color(Look.col("text"), 0.92), "tag", _reason_tip(q), ["tab", str(q["tab"])]])
				if str(g[1]) == "poison" and _reason(q) != "":
					items.append([_reason(q), c, "chip", _fx_tip("poison")])
			if items.is_empty():
				if paint:
					draw_string(_font, Vector2(x0, y + f1), str(g[3]), HORIZONTAL_ALIGNMENT_LEFT, -1, f1, Look.dim())
				y += float(f1) + 10.0
			else:
				y += _flow(items, x0, y, maxw, paint) + 10.0
		h = y - r.position.y + 2.0
	return r.end.y


func _reason_tip(q: Dictionary) -> String:
	var parts: Array = []
	for f in q.get("fx", []):
		var e: Array = EFFECTS.get(str(f[0]), [])
		if not e.is_empty():
			parts.append(str(e[0]) + (": " + str(f[1]) if str(f[1]) != "" else ""))
	return "%s %s (%s, %d EXP)\n%s\nClick: open this tab's battle, if it's open." % [q["id"], q["name"], q["tab"], int(q.get("exp", 0)), "\n".join(parts)]


# ---------- layout A: a lane ----------

func _lane_quests(lid: String) -> Array:
	var out: Array = []
	for q in _quests():
		if lane_of(q) == lid and _passes(q):
			out.append(q)
	out.sort_custom(_by_weight)
	return out


func _draw_lane(r: Rect2, lid: String) -> float:
	var ln: Array = []
	for l0 in MOVE_LANES:
		if str(l0[0]) == lid:
			ln = l0
	if ln.is_empty():
		return r.position.y
	var qs := _lane_quests(lid)
	var all := bool(_open.get(lid, false))
	var shown := qs if all or qs.size() <= SHOW else qs.slice(0, SHOW)
	var inner := r.size.x - 24.0
	var h := float(Cfg.fs(14)) + 32.0
	if _want_h > 0.0:   # a height you set decides how many cards fit
		all = false
		shown = []
		var room := _want_h - h - float(Cfg.fs(12)) - 16.0
		for q in qs:
			room -= _quest_card(q, Vector2.ZERO, inner, lid, false) + 6.0
			if room < 0.0 and not shown.is_empty():
				break
			shown.append(q)
	for q in shown:
		h += _quest_card(q, Vector2.ZERO, inner, lid, false) + 6.0
	if qs.is_empty():
		h += float(Cfg.fs(13)) + 8.0
	if qs.size() > shown.size() or all:
		h += float(Cfg.fs(12)) + 16.0
	r.size.y = h
	var c := _fx_color(str(ln[4]))
	var y := _card(r, str(ln[1]), "%d · %s" % [qs.size(), str(ln[3])], _head, _font)
	draw_rect(Rect2(r.position + Vector2(Look.radius(), 0), Vector2(r.size.x - 2.0 * Look.radius(), 3)), Color(c, 0.8), true)
	if qs.is_empty():
		draw_string(_font, Vector2(r.position.x + 14, y + Cfg.fs(13)), "None right now." if _filter == "" else "None with this filter.", HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(13), Look.dim())
	for q in shown:
		y += _quest_card(q, Vector2(r.position.x + 12, y), inner, lid, true) + 6.0
	if qs.size() > shown.size() or all:
		_chip(Vector2(r.position.x + 12, y + 2), "Show fewer" if all else "Show all %d" % qs.size(), ["more", lid], _font, Cfg.fs(12), Look.col("accent"))
	return r.end.y


## One quest card: ID, name (2 lines at most), EXP; the reason (2 lines); then tab, ACTIVE, other effects and age.
## Returns its height; draws only when `paint` is true.
func _quest_card(q: Dictionary, at: Vector2, w: float, lid: String, paint: bool) -> float:
	var f1 := Cfg.fs(14)
	var f2 := Cfg.fs(12)
	var pad := 10.0
	var id := str(q.get("id", "?"))
	var idw := _bold.get_string_size(id, HORIZONTAL_ALIGNMENT_LEFT, -1, f1).x
	var exp_t := "%d EXP" % int(q.get("exp", 0))
	var ew := _font.get_string_size(exp_t, HORIZONTAL_ALIGNMENT_LEFT, -1, f2).x + 12.0
	# A narrow lane has no room for the EXP box beside the name: it joins the tags below (it used to cover the name)
	var beside := w - pad * 2 - idw - ew - 16.0 >= 120.0 * Cfg.scale()
	var name_lines := _lines(_bold, str(q.get("name", "?")), f1, maxf(40.0, w - pad * 2 - idw - (ew if beside else 0.0) - 16.0), 2)
	var why := "" if lid == "moving" else _reason(q)
	var why_lines := _lines(_font, why, f2, w - pad * 2 - 4.0, 2) if why != "" else []
	var cause := main_cause(q)
	var items: Array = [] if _own() else [[str(q.get("tab", "")), Color(Look.col("text"), 0.75), "tag", "Tab: " + str(q.get("tab", ""))]]
	if not beside:
		items.append([exp_t, Look.col("gold"), "tag", ""])
	if bool(q.get("active", false)):
		items.append(["ACTIVE", Look.col("teal"), "pill", "You pressed Start on this one." if _own() else "Marked ACTIVE on its tab's quest board."])
	for f in q.get("fx", []):
		var eid := str(f[0])
		if eid == cause or not EFFECTS.has(eid):
			continue
		items.append([str(EFFECTS[eid][0]), _fx_color(eid), "chip", _fx_tip(eid) + ("\n" + str(f[1]) if str(f[1]) != "" else "")])
	var said: Dictionary = model.get("answered", {})
	var qkey := "%s|%s" % [q.get("tab", ""), q.get("id", "")]
	if said.has(qkey):
		items.append(["answered", Look.col("good"), "chip", "You answered: %s\nIt waits in that tab's inbox until its next Gate in." % said[qkey]])
	var spent: Variant = (model.get("cost", {}) as Dictionary).get(id)
	if spent is Array:   # tokens per quest
		items.append([("" if spent[2] else "~") + preload("res://battlelog.gd").tok(spent[0]) + " tokens", Look.dim(), "tag", "Used on this quest so far, over %s of AI work.%s" % [preload("res://summonline.gd").span(spent[1]), "" if spent[2] else "\nA guess: you didn't name the quest in those chats, so the tab's top quest got it."]])
	if int(q.get("wk", 0)) > 0:
		items.append(["%d wk untouched" % int(q.get("wk", 0)), Look.dim(), "tag", "Weeks since this quest last moved."])
	var lh1 := float(f1) + 6.0
	var lh2 := float(f2) + 4.0
	var h := pad + name_lines.size() * lh1 + why_lines.size() * lh2 + (4.0 + _flow(items, 0.0, 0.0, w - pad * 2, false) if not items.is_empty() else 0.0) + pad
	if not paint:
		return h
	var r := Rect2(at, Vector2(w, h))
	var ri := _tab_row(Rect2(r.position, Vector2(w, pad + name_lines.size() * lh1 + why_lines.size() * lh2)), str(q.get("tab", "")))
	var c := _fx_color(cause) if cause != "" else (Look.col("teal") if bool(q.get("active", false)) else Color(Look.col("text"), 0.35))
	draw_rect(r, Color(Look.col("panel_alt"), 0.95 if _hover == ri else 0.75), true)
	draw_rect(r, Color(Look.col("border"), 0.5), false, 1.0)
	draw_rect(Rect2(r.position, Vector2(4, h)), c, true)
	if cause != "":
		_tips.append([Rect2(r.position, Vector2(10, h)), _fx_tip(cause)])
	var x := r.position.x + pad + 2.0
	var y := r.position.y + pad
	draw_string(_bold, Vector2(x, y + _bold.get_ascent(f1)), id, HORIZONTAL_ALIGNMENT_LEFT, -1, f1, Look.col("gold"))
	for li in name_lines.size():
		draw_string(_bold, Vector2(x + idw + 8, y + li * lh1 + _bold.get_ascent(f1)), str(name_lines[li]), HORIZONTAL_ALIGNMENT_LEFT, -1, f1, Look.col("text"))
	var er := Rect2(r.end.x - pad - ew, y + 1, ew, _font.get_height(f2) + 4.0)
	if beside:
		draw_rect(er, Color(Look.col("gold"), 0.6), false, 1.0)
		draw_string(_font, Vector2(er.position.x + 6, er.position.y + 2 + _font.get_ascent(f2)), exp_t, HORIZONTAL_ALIGNMENT_LEFT, -1, f2, Look.col("gold"))
	y += name_lines.size() * lh1
	var wc := c.lerp(Color.WHITE, 0.55) if cause != "" else Color(Look.col("text"), 0.8)
	for li in why_lines.size():
		draw_string(_font, Vector2(x, y + li * lh2 + _font.get_ascent(f2)), str(why_lines[li]), HORIZONTAL_ALIGNMENT_LEFT, -1, f2, wc)
	y += why_lines.size() * lh2 + 4.0
	_flow(items, x, y, w - pad * 2, true)
	return h


# ---------- layout B: a tab card ----------

func _card_for(tab: String) -> Dictionary:
	for c in model.get("cards", []):
		if str(c.get("tab", "")) == tab:
			return c
	return {}


func _draw_tab(r: Rect2, tab: String) -> float:
	var card := _card_for(tab)
	var qs: Array = []
	var n_all := 0
	var n_act := 0
	for q in _quests():
		if str(q.get("tab", "")) == tab:
			n_all += 1
			if bool(q.get("active", false)):
				n_act += 1
			if _passes(q):
				qs.append(q)
	qs.sort_custom(_by_weight)
	var key := "tab:" + tab
	var all := bool(_open.get(key, false))
	var shown := qs if all or qs.size() <= TAB_SHOW else qs.slice(0, TAB_SHOW)
	var f1 := Cfg.fs(13)
	var f2 := Cfg.fs(12)
	var hf := Cfg.fs(15)
	var nxt := str(card.get("next", ""))
	var inner := r.size.x - 28.0
	var next_lines := _lines(_font, nxt, f2, inner - 44.0, 2) if nxt != "" else []
	var wins: Array = card.get("wins", [])
	var row_h := float(f1) + 8.0
	var h := 12.0 + float(hf) + 8.0 + float(f2) + 10.0 + next_lines.size() * (float(f2) + 4.0) + (6.0 if not next_lines.is_empty() else 0.0)
	for q in shown:
		h += row_h + (float(f2) + 4.0 if _reason(q) != "" else 0.0)
	if qs.is_empty():
		h += row_h
	if qs.size() > TAB_SHOW:
		h += float(f2) + 16.0
	if not wins.is_empty():
		h += float(f2) + 8.0 + wins.size() * (float(f2) + 5.0)
	h += 8.0
	r.size.y = h
	var border := Look.col("bad") if card.get("poison", false) else (Look.col("gold") if n_act > 0 else Look.col("border"))
	Look.glow(self, r, Look.col("accent"))
	Look.panel(self, r, Color(Look.col("panel"), float(Look.shape("panel_alpha", 1.0))), Color(border, 0.6))
	var x := r.position.x + 14.0
	var y := r.position.y + 12.0
	var open := bool(card.get("open", false))
	var ow := 0.0
	if open:
		ow = _font.get_string_size("Open battle", HORIZONTAL_ALIGNMENT_LEFT, -1, f2).x + 16.0
		_chip(Vector2(r.end.x - 36 - ow, y - 3), "Open battle", ["tab", tab], _font, f2, Look.col("good"))
	Look.title(self, _head, Vector2(x, y + hf), _fit(_head, tab, inner - ow - 30, hf), HORIZONTAL_ALIGNMENT_LEFT, -1, hf, Look.col("gold"))
	y += hf + 8.0
	var meta := "%d open · %d active" % [n_all, n_act]
	if str(card.get("when", "")) != "":
		meta += " · " + str(card["when"])
	draw_string(_font, Vector2(x, y + f2), _fit(_font, meta, inner, f2), HORIZONTAL_ALIGNMENT_LEFT, -1, f2, Look.dim())
	y += float(f2) + 10.0
	if not next_lines.is_empty():
		draw_string(_bold, Vector2(x, y + f2), "Next", HORIZONTAL_ALIGNMENT_LEFT, -1, f2, Look.col("teal"))
		for li in next_lines.size():
			draw_string(_font, Vector2(x + 44, y + f2 + li * (f2 + 4)), str(next_lines[li]), HORIZONTAL_ALIGNMENT_LEFT, -1, f2, Look.col("text"))
		y += next_lines.size() * (float(f2) + 4.0) + 6.0
	if qs.is_empty():
		draw_string(_font, Vector2(x, y + f1), "No open quests." if _filter == "" else "None with this filter.", HORIZONTAL_ALIGNMENT_LEFT, -1, f1, Look.dim())
		y += row_h
	for q in shown:
		var why := _reason(q)
		var rh := row_h + (float(f2) + 4.0 if why != "" else 0.0)
		var rr := Rect2(r.position.x + 4, y - 2, r.size.x - 8, rh)
		_row_bg(rr, _tab_row(rr, tab))
		var cause := main_cause(q)
		var dc := _fx_color(cause) if cause != "" else (Look.col("teal") if bool(q.get("active", false)) else Color(Look.col("text"), 0.3))
		var dp := Vector2(x + 4, y + f1 * 0.6)
		draw_circle(dp, 4.5, dc)
		_tips.append([Rect2(dp - Vector2(8, 8), Vector2(16, 16)), _fx_tip(cause) if cause != "" else ("Active, nothing blocking" if bool(q.get("active", false)) else "Queued, nothing blocking")])
		var id := str(q.get("id", "?"))
		var idw := _bold.get_string_size(id, HORIZONTAL_ALIGNMENT_LEFT, -1, f1).x
		draw_string(_bold, Vector2(x + 16, y + f1), id, HORIZONTAL_ALIGNMENT_LEFT, -1, f1, Look.col("gold"))
		var et := str(int(q.get("exp", 0)))
		var etw := _font.get_string_size(et, HORIZONTAL_ALIGNMENT_LEFT, -1, f2).x
		draw_string(_font, Vector2(r.end.x - 14 - etw, y + f1), et, HORIZONTAL_ALIGNMENT_LEFT, -1, f2, Look.col("gold"))
		var nx := x + 24 + idw
		var tail := ""
		if bool(q.get("active", false)):
			tail = "ACTIVE"
		var tw := _bold.get_string_size(tail, HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(10)).x + (10.0 if tail != "" else 0.0)
		var nm := _fit(_font, str(q.get("name", "?")), r.end.x - 24 - etw - nx - tw, f1)
		draw_string(_font, Vector2(nx, y + f1), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, f1, Look.col("text"))
		if tail != "":
			var px := nx + _font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, f1).x + 8.0
			var pr := Rect2(px, y + f1 - _bold.get_ascent(Cfg.fs(10)) - 2.0, tw, _bold.get_height(Cfg.fs(10)) + 4.0)
			draw_rect(pr, Look.col("teal"), true)
			draw_string(_bold, Vector2(pr.position.x + 5, pr.position.y + 2 + _bold.get_ascent(Cfg.fs(10))), tail, HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(10), Look.col("bg"))
		if why != "":
			draw_string(_font, Vector2(nx, y + f1 + 4 + f2), _fit(_font, why, r.end.x - 14 - nx, f2), HORIZONTAL_ALIGNMENT_LEFT, -1, f2, dc.lerp(Color.WHITE, 0.45) if cause != "" else Color(Look.col("text"), 0.7))
		y += rh
	if qs.size() > TAB_SHOW:
		_chip(Vector2(x, y + 4), "Show fewer" if all else "+%d more" % (qs.size() - TAB_SHOW), ["more", key], _font, f2, Look.col("accent"))
		y += float(f2) + 16.0
	if not wins.is_empty():
		draw_string(_bold, Vector2(x, y + f2 + 2), "Finished lately" if _own() else "Quick knock-outs", HORIZONTAL_ALIGNMENT_LEFT, -1, f2, Look.col("good"))
		y += float(f2) + 8.0
		for wn in wins:
			draw_circle(Vector2(x + 4, y + f2 * 0.6), 2.0, Look.col("good"))
			draw_string(_font, Vector2(x + 12, y + f2), _fit(_font, str(wn), inner - 12, f2), HORIZONTAL_ALIGNMENT_LEFT, -1, f2, Look.col("text"))
			y += float(f2) + 5.0
	return r.end.y


## Small drawn icons for each effect (no emoji: the window's fonts don't have them).
func _icon(id: String, c: Vector2, s: float) -> void:
	var e: Array = EFFECTS.get(id, ["", "", "B0B7C3"])
	var col := Color(str(e[2]))
	draw_circle(c, s, Color(col, 0.18))
	draw_arc(c, s, 0.0, TAU, 24, Color(col, 0.8), 1.2, true)
	if Look.icon(self, "icons/" + ("data-bug" if id == "databug" else id), c, s * 2.0):
		return
	var k := s * 0.55
	var dark := Look.col("bg")
	match id:
		"poison":
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -k * 1.3), c + Vector2(k * 0.75, k * 0.1), c + Vector2(-k * 0.75, k * 0.1)]), col)
			draw_circle(c + Vector2(0, k * 0.25), k * 0.78, col)
		"doom":
			draw_circle(c + Vector2(0, -k * 0.15), k, col)
			draw_rect(Rect2(c + Vector2(-k * 0.55, k * 0.5), Vector2(k * 1.1, k * 0.5)), col, true)
			draw_circle(c + Vector2(-k * 0.38, -k * 0.2), k * 0.26, dark)
			draw_circle(c + Vector2(k * 0.38, -k * 0.2), k * 0.26, dark)
		"stop":
			draw_arc(c, k, 0.0, TAU, 20, col, 1.5, true)
			draw_line(c, c + Vector2(0, -k * 0.75), col, 1.5)
			draw_line(c, c + Vector2(k * 0.55, 0), col, 1.5)
		"databug":
			draw_circle(c + Vector2(0, k * 0.15), k * 0.6, col)
			draw_circle(c + Vector2(0, -k * 0.6), k * 0.35, col)
			for sgn in [-1.0, 1.0]:
				draw_line(c + Vector2(sgn * k * 0.5, 0), c + Vector2(sgn * k * 1.1, -k * 0.4), col, 1.0)
				draw_line(c + Vector2(sgn * k * 0.5, k * 0.4), c + Vector2(sgn * k * 1.1, k * 0.8), col, 1.0)
		"confuse":
			var pts := PackedVector2Array()
			for i in 16:
				var t := float(i) / 15.0
				pts.append(c + Vector2(cos(t * TAU * 1.6), sin(t * TAU * 1.6)) * k * (0.15 + t))
			draw_polyline(pts, col, 1.5, true)
		"blind":
			for i in 3:
				var yy := c.y + (i - 1) * k * 0.6
				draw_line(Vector2(c.x - k, yy), Vector2(c.x + k, yy), col, 1.5)
		"sleep":
			var zs := PackedVector2Array([c + Vector2(-k * 0.6, -k * 0.6), c + Vector2(k * 0.6, -k * 0.6), c + Vector2(-k * 0.6, k * 0.6), c + Vector2(k * 0.6, k * 0.6)])
			draw_polyline(zs, col, 1.6)
		"silence":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-k * 0.9, -k * 0.3), c + Vector2(-k * 0.4, -k * 0.3), c + Vector2(k * 0.2, -k * 0.85), c + Vector2(k * 0.2, k * 0.85), c + Vector2(-k * 0.4, k * 0.3), c + Vector2(-k * 0.9, k * 0.3)]), col)
			draw_line(c + Vector2(-k, k), c + Vector2(k, -k), Look.col("bad"), 1.6)
		"stone":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-k, k * 0.6), c + Vector2(-k * 0.6, -k * 0.5), c + Vector2(0, -k * 0.8), c + Vector2(k * 0.8, -k * 0.3), c + Vector2(k, k * 0.6)]), col)
		"haste":
			draw_colored_polygon(PackedVector2Array([c + Vector2(k * 0.2, -k * 1.1), c + Vector2(-k * 0.6, k * 0.15), c + Vector2(-k * 0.05, k * 0.15), c + Vector2(-k * 0.3, k * 1.1), c + Vector2(k * 0.6, -k * 0.2), c + Vector2(k * 0.05, -k * 0.2)]), col)
		"regen":
			draw_rect(Rect2(c - Vector2(k * 0.25, k * 0.9), Vector2(k * 0.5, k * 1.8)), col, true)
			draw_rect(Rect2(c - Vector2(k * 0.9, k * 0.25), Vector2(k * 1.8, k * 0.5)), col, true)
		"datadrain":
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -k * 1.1), c + Vector2(k * 0.25, -k * 0.25), c + Vector2(k * 1.1, 0), c + Vector2(k * 0.25, k * 0.25),
				c + Vector2(0, k * 1.1), c + Vector2(-k * 0.25, k * 0.25), c + Vector2(-k * 1.1, 0), c + Vector2(-k * 0.25, -k * 0.25)]), col)
		_:
			draw_circle(c, k * 0.5, col)
