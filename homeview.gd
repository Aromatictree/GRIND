extends "res://dash.gd"
## Page 1, Home (rebuilt 2026-11-23; movable panels 2026-12-02): a dashboard instead of a page of text.
##   Banner         Claude's level and EXP bar, the party idling on the right.
##   Tiles          tabs open, fighting, waiting on you, MP left, week left. Each tile is its own panel (move,
##                  resize, lock it alone); "Join tiles" on the page bar makes them one bar again.
##   Reset credits  its own box, right above Needs you, while any are noted.
##                  The limit tiles count down to their reset; click that line for "It reset!" (2026-12-24, merged card).
##   Needs you      tabs stuck on a question or permission first, then tabs waiting on your reply.
##   In battle      tabs fighting now: fight size, the monster (named after the task), calls and time, summons.
##   Top quests     from the Hub board.      Recent victories  replies that finished in the last 2 hours.
## Every panel can be moved, resized and locked (dash.gd). Rows are clickable: a tab opens its info card on
## page 2, a quest opens the Board page, a credit opens the Usage page.
## main.gd builds the model (it owns the data helpers); this script only lays out, draws and handles clicks.

signal open_tab(session_id: String)
signal open_page(page: String)
## A click on the EARLY RESET card: it stays until clicked.
signal dismiss_early(at: float)
## A click on a limit tile's reset line: main.gd offers "It reset!".
signal ai_reset(key: String)
signal dismiss_haul

var GOLD: Color:
	get:
		return Look.col("gold")
var TEAL: Color:
	get:
		return Look.col("teal")
var CARD: Color:
	get:
		return Look.col("panel")
const THREE := 1600.0   # from this width the default layout uses three columns
const FW := 96
const FH := 104

var model: Dictionary = {}
var _tex := {}
var _t := 0.0
var _since := 0.0
var _last_level := 0
var _lvl_at := -99.0     # when the last level-up happened (pass 2: a burst on the level bar)
const LVL_S := 2.6
var _font: Font
var _bold: Font
var _head: Font


func _ready() -> void:
	dash_key = "home"
	mouse_filter = Control.MOUSE_FILTER_PASS
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_load_sprites()
	add_child(_mark)
	_mark.visible = false
	_party.paint = _draw_heroes
	_party.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_party)
	_keys.spots = func() -> Array: return _rows
	_keys.press = _row_clicked
	add_child(_keys)


var _party := preload("res://pagelive.gd").new()   # the heroes: the only thing here that always moves
var _keys := preload("res://pagekeys.gd").new()
var _hero_at := []       # [first hero's left edge, feet, scale], as the banner last drew them
var _mark := preload("res://wordmark.gd").new()   # the name, until there is a level to show
var _tex_ver := -1


func _load_sprites() -> void:
	if _tex_ver == Look.version:
		return
	_tex_ver = Look.version
	for k in Look.SLOTS:
		var img := Look.sprite(k)
		_tex[k] = ImageTexture.create_from_image(img) if img else null


func set_model(m: Dictionary) -> void:
	var lv := int((m.get("level", {}) as Dictionary).get("level", 0)) if m.get("level") is Dictionary else 0
	if _last_level > 0 and lv > _last_level:
		level_up_now()
	if lv > 0:
		_last_level = lv
	if m.hash() != model.hash():
		model = m
		queue_redraw()


func _process(delta: float) -> void:
	# The party idles at 6 frames a second on its own layer; the page itself is drawn again only when something changed
	if not is_visible_in_tree():
		return
	_t += delta
	_since += delta
	var party := _t - _lvl_at < LVL_S + 0.2
	if _since >= (0.0 if party else 0.16):
		_since = 0.0
		if party or (not bool(Cfg.data.get("calm", false)) and "rainbow" in [str(Cfg.data.get("level_color", "")), str(Cfg.data.get("tile_color", ""))]):
			queue_redraw()
		elif _party.visible:
			_party.queue_redraw()


## A color setting: "" = the theme's, "rainbow" = slowly shifting hues (phase spreads tiles apart), else a hex.
func pick_color(key: String, fallback: Color, phase := 0.0) -> Color:
	var v := str(Cfg.data.get(key, ""))
	if v == "rainbow":
		return Color.from_hsv(fmod((0.0 if bool(Cfg.data.get("calm", false)) else _t * 0.06) + phase, 1.0), 0.6, 1.0)
	if v != "" and Color.html_is_valid(v):
		return Color.html(v)
	return fallback


# ---------- dash.gd: the panels ----------

func _panel_ids() -> Array:
	var ids := ["banner"]
	if tiles_joined():
		ids.append("tiles")
	else:
		for t in model.get("tiles", []):
			ids.append("tile_" + str(t.get("id", "")))
	if not (model.get("credits", []) as Array).is_empty():
		ids.append("credits")
	if not (model.get("early", []) as Array).is_empty():
		ids.append("early")
	for k in ["haul", "bounties"]:
		if not (model.get(k, []) as Array).is_empty():
			ids.append(k)
	ids.append_array(["needs", "running", "quests", "wins"])
	return ids


func _default_cols(id: String, wide: bool) -> Vector2i:
	if id.begins_with("tile_"):
		return tile_cols(_tile_index(id), (model.get("tiles", []) as Array).size(), 6 if wide else 3)
	if not wide or id in ["banner", "tiles"]:
		return Vector2i(0, COLS)
	if size.x >= THREE:
		# A very wide window: three columns, so cards aren't half empty
		match id:
			"needs", "running":
				return Vector2i(0, 4)
			"quests", "wins":
				return Vector2i(4, 4)
		return Vector2i(8, 4)
	if id in ["quests", "wins"]:
		return Vector2i(7, 5)
	return Vector2i(0, 7)


## Tile i of n, at most `per` to a row: the rows share the tiles evenly and every row fills the width, so there is
## never a hole (8 tiles = 4 + 4, 7 = 4 + 3). Rows hold 1, 2, 3, 4 or 6 tiles, the ways 12 columns divide.
static func tile_cols(i: int, n: int, per: int) -> Vector2i:
	n = maxi(n, 1)
	i = clampi(i, 0, n - 1)
	var rows: Array = []
	var left := n
	for r in range(ceili(float(n) / per), 0, -1):
		var in_row := ceili(float(left) / r)
		rows.append_array([3, 2] if in_row == 5 else [in_row])
		left -= in_row
	for in_row in rows:
		if i < in_row:
			var w := int(COLS / float(in_row))
			return Vector2i(i * w, w)
		i -= in_row
	return Vector2i(0, COLS)


func _can_min(_id: String) -> bool:
	return true


func _can_h(_id: String) -> bool:
	return true   # every card


func _shrinks(_id: String) -> bool:
	return true


func _least_h(id: String) -> float:
	if id == "banner":
		return float(Cfg.fs(26) + Cfg.fs(13)) + 52.0
	if id == "tiles" or id.begins_with("tile_"):
		return float(Cfg.fs(18) + Cfg.fs(12)) + 22.0
	return super._least_h(id)


## A minimized card still tells you the one thing you'd open it for.
func _min_label(id: String) -> Array:
	var count := func(k: String) -> int: return (model.get(k, []) as Array).size()
	match id:
		"banner":
			var lv: Dictionary = model.get("level", {})
			return ["CLAUDE  Lv %d" % int(lv.get("level", 0)), "%s / %s EXP" % [_commas(int(lv.get("into", 0))), _commas(int(lv.get("need", 0)))]]
		"tiles":
			var bits: Array = []
			for t in model.get("tiles", []):
				bits.append("%s %s" % [t.get("value", ""), t.get("label", "")])
			return ["NUMBERS", " · ".join(bits)]
		"needs":
			return ["NEEDS YOU", "%d waiting" % count.call("needs")]
		"running":
			return ["IN BATTLE", "%d fighting" % count.call("running")]
		"quests":
			var q: Array = model.get("quests", [])
			return ["TOP QUESTS", "%s %s" % [q[0].get("lead", ""), q[0].get("text", "")] if not q.is_empty() else ""]
		"wins":
			return ["RECENT VICTORIES", "%d in the last 2 hours" % count.call("wins")]
		"haul":
			return ["BACK FROM FORAGING", str((model["haul"] as Array)[0].get("text", "")) if count.call("haul") > 0 else ""]
		"bounties":
			return ["SPARE MP BOUNTIES", str(model.get("bounty_note", ""))]
		"early":
			return ["EARLY RESET!", "%d" % count.call("early")]
		"credits":
			return ["RESET CREDITS", str(model.get("credits_note", ""))]
	if id.begins_with("tile_"):
		var i := _tile_index(id)
		if i >= 0:
			var t: Dictionary = model["tiles"][i]
			return [str(t.get("value", "")), str(t.get("label", ""))]
	return super._min_label(id)


func _min_cols(id: String) -> int:
	return 2 if id.begins_with("tile_") else MIN_COLS


## A narrow window: tiles sit three to a row (column 0, 4 or 8, nearest to where they were put).
func _narrow_cols(id: String, x: int) -> Vector2i:
	if id.begins_with("tile_"):
		return Vector2i(clampi(roundi(x / 4.0) * 4, 0, 8), 4)
	return Vector2i(0, COLS)


func _grab_h(id: String) -> float:
	if id in ["banner", "tiles"] or id.begins_with("tile_"):
		return -1.0  # nothing to click in these: grab them anywhere
	return float(Cfg.fs(14)) + 22.0


func _before_draw() -> void:
	_load_sprites()
	_party.visible = false   # the banner shows it again, if it is drawn
	_mark.visible = false
	_font = Cfg.font()
	_bold = Cfg.bold_font()
	_head = Cfg.heading_font()


func _draw_panel(id: String, r: Rect2) -> float:
	match id:
		"banner":
			return _draw_banner(r, _font, _head)
		"tiles":
			return _draw_tiles(r, _font, _head)
		_ when id.begins_with("tile_"):
			var tiles: Array = model.get("tiles", [])
			var i := _tile_index(id)
			if i < 0:
				return r.position.y
			var th := _tile_h(tiles) if _want_h <= 0.0 else maxf(_least_h(id), _want_h)
			_draw_tile(tiles[i], Rect2(r.position, Vector2(r.size.x, th)), i, tiles.size(), _font, _head)
			return r.position.y + th
		"early":
			return _list_card(r, "EARLY RESET!", "click to dismiss", model.get("early", []), "", _font, _bold, _head)
		"haul":
			return _list_card(r, "BACK FROM FORAGING", "click to put it away", model.get("haul", []), "", _font, _bold, _head)
		"bounties":
			return _list_card(r, "SPARE MP BOUNTIES", str(model.get("bounty_note", "")), model.get("bounties", []), "", _font, _bold, _head)
		"credits":
			return _list_card(r, "RESET CREDITS", model.get("credits_note", ""), model.get("credits", []), "", _font, _bold, _head)
		"needs":
			return _list_card(r, "NEEDS YOU", model.get("needs_note", ""), model.get("needs", []), "Nothing right now. A tab that asks you something or has finished shows up here.", _font, _bold, _head)
		"running":
			return _list_card(r, "IN BATTLE", "", model.get("running", []), "Quiet. Send a message in Claude Code and its fight shows up here.", _font, _bold, _head)
		"quests":
			var qs: Array = model.get("quests", [])
			if qs.is_empty():
				qs = [{"text": "No quests yet. Click here to add your first one.", "strong": false, "color": Look.dim(), "act": ["page", "board"]}]
			return _list_card(r, "TOP QUESTS", model.get("board_note", ""), qs, "", _font, _bold, _head)
		"wins":
			return _list_card(r, "RECENT VICTORIES", "last 2 hours", model.get("wins", []), "None in the last 2 hours. Each reply that finishes is a win.", _font, _bold, _head)
	return r.position.y


func _row_clicked(act: Array) -> void:
	if act[0] == "ai_reset":
		ai_reset.emit(str(act[1]))
		return
	if act[0] == "dismiss_haul":
		dismiss_haul.emit()
		return
	if act[0] == "dismiss_early":
		dismiss_early.emit(float(act[1]))
		return
	if act[0] == "tab":
		open_tab.emit(act[1])
	elif act[0] == "updates":
		open_page.emit("updates")
	else:
		open_page.emit(act[1])


# ---------- the number tiles: one bar, or a panel each ----------

## Joined = one bar that moves as one piece. Kept in the page's layout (so Undo covers it and Reset all keeps it).
func tiles_joined() -> bool:
	return bool(_saved().get("_join", false))


func join_tiles(on: bool) -> void:
	if on == tiles_joined():
		return
	_push_undo()
	var ids := _panel_ids()
	var ents := _entries(ids, size.x)
	var sv := _saved().duplicate(true)
	if on:
		# The bar takes the place of the highest tile
		var o := 1e9
		for id in ids:
			if str(id).begins_with("tile_"):
				o = minf(o, float(ents[id]["o"]))
		var bar: Dictionary = sv.get("tiles", {}) if sv.get("tiles") is Dictionary else {}
		if o < 1e8:
			bar["o"] = o
		sv["tiles"] = bar
	elif ents.has("tiles"):
		# The tiles take the bar's place, in their usual order
		var bo := float(ents["tiles"]["o"])
		var n := 0
		for t in model.get("tiles", []):
			var tid := "tile_" + str(t.get("id", ""))
			var e: Dictionary = sv.get(tid, {}) if sv.get(tid) is Dictionary else {}
			if not bool(e.get("lock", false)):
				e["o"] = bo + 0.01 * n
			sv[tid] = e
			n += 1
	sv["_join"] = on
	Cfg.data["dash_" + dash_key] = sv
	_saved_changed()


## Tiles with no saved spot yet start where the bar is (or was), in their usual order, so a layout saved before
## the tiles were split never scatters them between the other panels.
func _entries(ids: Array, W: float) -> Dictionary:
	var out: Dictionary = super._entries(ids, W)
	var sv := _saved()
	var base := -1.0
	if sv.get("tiles") is Dictionary and (sv["tiles"] as Dictionary).has("o"):
		base = float(sv["tiles"]["o"])
	elif sv.get("banner") is Dictionary and (sv["banner"] as Dictionary).has("o"):
		base = float(sv["banner"]["o"]) + 0.5
	if base < 0.0:
		return out
	var n := 0
	for id in ids:
		if str(id).begins_with("tile_"):
			var e: Variant = sv.get(id)
			if not (e is Dictionary and (e as Dictionary).has("o")):
				out[id]["o"] = base + 0.01 * n
			n += 1
	return out


func _tile_index(id: String) -> int:
	var tiles: Array = model.get("tiles", [])
	for i in tiles.size():
		if "tile_" + str(tiles[i].get("id", "")) == id:
			return i
	return -1


## Every tile is the same height (room for a reset line if any tile has one), joined or not.
func _tile_h(tiles: Array) -> float:
	var has_sub := false
	for t0 in tiles:
		if str(t0.get("sub", "")) != "":
			has_sub = true
	var two := tiles.any(func(t): return str(t.get("sub2", "")) != "")
	return float(Cfg.fs(26) + Cfg.fs(12)) + 38.0 + (float(Cfg.fs(11)) + 8.0 if has_sub else 0.0) + (float(Cfg.fs(11)) + 5.0 if two else 0.0)


# ---------- drawing ----------

func _draw_banner(r: Rect2, font: Font, head: Font) -> float:
	var lv: Dictionary = model.get("level", {})
	var bh := maxf(120.0, float(Cfg.fs(14)) * 7.0) if _want_h <= 0.0 else maxf(_least_h("banner"), _want_h)
	r.size.y = bh
	var lc := pick_color("level_color", GOLD)
	Look.panel(self, r, Look.col("panel_alt"), Color(Look.col("border"), 0.7))
	draw_rect(Rect2(r.position + Vector2(Look.radius(), 0), Vector2(r.size.x - 2.0 * Look.radius(), 3)), lc * Color(1, 1, 1, 0.6), true)
	var x := r.position.x + 18.0
	var fsz := Cfg.fs(26)
	var y := r.position.y + 16.0 + fsz
	# The party gets at most 40% of the banner; it shrinks to fit so it never covers the level text
	var s := minf((bh - 20.0) / FH, r.size.x * (0.5 if r.size.x > 620.0 else 0.42) / (FW * (0.95 * (Look.SLOTS.size() - 1) + 1.0)))
	var sprite_w := FW * s * (0.95 * (Look.SLOTS.size() - 1) + 1.0)
	var text_w := r.size.x - sprite_w - 48.0
	_mark.visible = false
	if int(lv.get("level", 0)) > 0:
		var lv_text := "CLAUDE  Lv %d%s" % [int(lv["level"]), "  " + "★".repeat(mini(5, int(lv["stars"]))) + " " + str(lv["title"]) if int(lv.get("stars", 0)) > 0 else ""]
		while fsz > 10 and head.get_string_size(lv_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x > text_w:
			fsz -= 1   # shrink rather than cut: "Lv 46" once showed as "Lv 4" (2026-12-24)
		Look.title(self, head, Vector2(x, y), lv_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, lc)
		var bar_w := minf(560.0, text_w)
		var by := y + 14.0
		var frac := clampf(float(lv.get("into", 0)) / maxf(1.0, float(lv.get("need", 1))), 0.0, 1.0)
		draw_rect(Rect2(x, by, bar_w, 14), Color(1, 1, 1, 0.08), true)
		draw_rect(Rect2(x, by, bar_w * frac, 14), lc, true)
		draw_rect(Rect2(x, by, bar_w, 14), Color(1, 1, 1, 0.15), false, 1.0)
		var sf := Cfg.fs(13)
		var line := "%s / %s EXP to Lv %d" % [_commas(int(lv.get("into", 0))), _commas(int(lv.get("need", 0))), int(lv["level"]) + 1]
		var whole := line + "   ·   Total %s EXP" % _commas(int(lv.get("total", 0)))
		if font.get_string_size(whole, HORIZONTAL_ALIGNMENT_LEFT, -1, sf).x <= text_w:   # the total only where it fits whole
			line = whole
		draw_string(font, Vector2(x, by + 18 + sf), _fit(font, line, text_w, sf),
			HORIZONTAL_ALIGNMENT_LEFT, -1, sf, Color(1, 1, 1, 0.65))
		_draw_level_up(Vector2(x, y - fsz * 0.4), Rect2(x, by, bar_w, 14), head, fsz)
	else:
		var mh := clampf(bh - 74.0 - Cfg.fs(13), 30.0, 64.0)
		_mark.px = mh
		_mark.position = Vector2(x, r.position.y + 10.0)
		_mark.size = Vector2(maxf(60.0, text_w), mh * 1.25)
		_mark.visible = true
		y = _mark.position.y + mh * 1.25
		draw_string(font, Vector2(x, y + 14 + Cfg.fs(13)), "Open a Claude tab and the party will follow its work.", HORIZONTAL_ALIGNMENT_LEFT, text_w, Cfg.fs(13), Color(1, 1, 1, 0.65))
	var tag: String = model.get("banner_tag", "")
	if tag == "" and int(lv.get("level", 0)) > 0 and (model.get("tiles", []) as Array).any(func(t): return str(t.get("id", "")) == "open" and str(t.get("value", "")) == "0"):
		tag = "Open a Claude tab to begin."
	if tag != "":
		var tf := Cfg.fs(13)
		while tf > int(Cfg.fs(13) * 0.75) and font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, tf).x > text_w:
			tf -= 1
		draw_string(font, Vector2(x, r.end.y - 12), _fit(font, tag, text_w, tf), HORIZONTAL_ALIGNMENT_LEFT, -1, tf, TEAL)
	# The party, idling
	_hero_at = [r.end.x - 18.0 - sprite_w, r.end.y - 6.0, s]
	if _drag == "":
		_party.visible = true
		_party.queue_redraw()
	else:
		_draw_heroes(self)   # while a card is being dragged everything keeps its order on one layer
	return r.end.y


func _draw_heroes(ci: CanvasItem) -> void:
	if _hero_at.is_empty():
		return
	var sx: float = _hero_at[0]
	var foot: float = _hero_at[1]
	var s: float = _hero_at[2]
	var i := 0
	for k in Look.SLOTS:
		var tex: Texture2D = _tex.get(k)
		if tex:
			var frame := (int(_t * 6.0 * Cfg.pace()) + i * 2) % 6
			ci.draw_texture_rect_region(tex, Rect2(Vector2(sx + i * FW * s * 0.95, foot - FH * s), Vector2(FW, FH) * s), Rect2(frame * FW, 0, FW, FH))
		i += 1


## Level up (pass 2): gold rays burst from the level, the bar flashes white, and "LEVEL UP!" rises.
func level_up_now() -> void:
	_lvl_at = _t
	set_process(true)


func _draw_level_up(at: Vector2, bar: Rect2, head: Font, fsz: int) -> void:
	var k := (_t - _lvl_at) / LVL_S
	if k < 0.0 or k > 1.0:
		return
	var c := at + Vector2(fsz * 3.2, 0)
	var burst := 1.0 - pow(1.0 - minf(k * 3.0, 1.0), 3.0)
	var a := clampf((1.0 - k) * 1.6, 0.0, 1.0)
	for i in 16:
		var ang := TAU * i / 16.0 + _t * 0.6
		var r0 := 10.0 + 18.0 * burst
		var r1 := r0 + (26.0 + 22.0 * float(i % 2)) * burst
		draw_line(c + Vector2(cos(ang), sin(ang)) * r0, c + Vector2(cos(ang), sin(ang)) * r1, GOLD * Color(1, 1, 1, a * 0.8), 2.0, true)
	draw_arc(c, 8.0 + 70.0 * burst, 0.0, TAU, 40, Color(1, 1, 1, a * 0.5 * (1.0 - burst)), 3.0, true)
	if k < 0.35:
		draw_rect(bar, Color(1, 1, 1, (0.35 - k) / 0.35 * 0.8), true)
	var rise := 14.0 * minf(k * 4.0, 1.0)
	Look.title(self, head, Vector2(bar.position.x + bar.size.x * 0.5 - 120.0, bar.position.y - 8.0 - rise), "LEVEL UP!", HORIZONTAL_ALIGNMENT_CENTER, 240.0, int(fsz * 0.8), Color(1.0, 0.95, 0.6, a))


func _draw_tiles(r: Rect2, font: Font, head: Font) -> float:
	var tiles: Array = model.get("tiles", [])
	if tiles.is_empty():
		return r.position.y + 1.0
	var gap := 10.0
	var minw := 150.0 * Cfg.scale()
	var per := clampi(int((r.size.x + gap) / (minw + gap)), 1, tiles.size())
	var tw := (r.size.x - gap * (per - 1)) / per
	var rn := ceili(float(tiles.size()) / per)
	var th := _tile_h(tiles) if _want_h <= 0.0 else maxf(_least_h("tiles"), (_want_h - gap * (rn - 1)) / rn)
	for i in tiles.size():
		var tr := Rect2(r.position.x + (i % per) * (tw + gap), r.position.y + floori(float(i) / per) * (th + gap), tw, th)
		_draw_tile(tiles[i], tr, i, tiles.size(), font, head)
	var rows := ceili(float(tiles.size()) / per)
	return r.position.y + rows * (th + gap) - gap


func _draw_tile(t: Dictionary, tr: Rect2, i: int, n: int, font: Font, head: Font) -> void:
	# The number grows and shrinks with the tile; the small print goes first when it's low
	var natural := _tile_h(model.get("tiles", []))
	var big := int(clampf(float(Cfg.fs(26)) * minf(tr.size.y / natural, tr.size.x / 150.0), Cfg.fs(16), Cfg.fs(64)))
	var small := Cfg.fs(12)
	var tw := tr.size.x
	var th := tr.size.y
	var c: Color = t.get("color", Color.WHITE)
	if not bool(t.get("alert", false)):
		c = pick_color("tile_color", c, float(i) / maxf(1.0, n))  # a warning keeps its own color
	Look.panel(self, tr, Color(CARD, float(Look.shape("panel_alpha", 1.0))), Color(Look.col("border"), 0.6))
	draw_rect(Rect2(tr.position + Vector2(0, Look.radius()), Vector2(4, th - 2.0 * Look.radius())), c, true)
	Look.title(self, head, Vector2(tr.position.x + 16, tr.position.y + 10 + big), str(t.get("value", "")), HORIZONTAL_ALIGNMENT_LEFT, tw - 24, big, c)
	var sub := str(t.get("sub", ""))
	var sf := Cfg.fs(11)
	if sub.contains(" (") and font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, sf).x > tw - 24.0:
		sub = sub.get_slice(" (", 0)   # no room for the clock time: "resets in 1h 59m" says enough
	var sub_y := 22.0 + big + small + sf
	var room: bool = sub != "" and sub_y + 12.0 <= th
	var key := str(t.get("key", ""))
	# A low tile has no line for the reset, so it goes after the name
	var label := str(t.get("label", "")) + ("  ·  " + sub if sub != "" and not room else "")
	var line_r := Rect2(tr.position.x + 10, tr.position.y + (sub_y - sf - 2.0 if room else 14.0 + big), tw - 16.0, float(sf) + 8.0)
	var hot := false
	if key != "" and sub != "" and (_drag == "" or _drag_mode != "move"):
		hot = _hover == _add_row(line_r, ["ai_reset", key])
	if hot:
		draw_rect(line_r, Color(1, 1, 1, 0.08), true)
	draw_string(font, Vector2(tr.position.x + 16, tr.position.y + 18 + big + small), _fit(font, label, tw - 24, small), HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color(1, 1, 1, 0.7))
	if room:
		draw_string(font, Vector2(tr.position.x + 16, tr.position.y + sub_y), _fit(font, sub, tw - 24, sf), HORIZONTAL_ALIGNMENT_LEFT, -1, sf, Color(1, 1, 1, 0.9 if hot else 0.55))
		if str(t.get("sub2", "")) != "" and sub_y + sf + 17.0 <= th:
			draw_string(font, Vector2(tr.position.x + 16, tr.position.y + sub_y + sf + 5.0), _fit(font, str(t["sub2"]), tw - 24, sf), HORIZONTAL_ALIGNMENT_LEFT, -1, sf, Color(1, 1, 1, 0.4))
	var frac := float(t.get("frac", -1.0))
	if frac >= 0.0:
		var bw := tw - 32.0
		draw_rect(Rect2(tr.position.x + 16, tr.end.y - 10, bw, 4), Color(1, 1, 1, 0.08), true)
		draw_rect(Rect2(tr.position.x + 16, tr.end.y - 10, bw * clampf(frac, 0.0, 1.0), 4), c, true)


static func _commas(n: int) -> String:
	var t := str(n)
	var out := ""
	while t.length() > 3:
		out = "," + t.right(3) + out
		t = t.left(t.length() - 3)
	return t + out
