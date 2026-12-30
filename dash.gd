extends Control
## Movable panels for the drawn pages, Home and Usage .
## Panels sit on a 12-column grid and stack downward: each keeps a column, a width and a place in the order, and
## its height comes from what it shows. When one grows or shrinks, the ones under it slide, so panels never
## overlap and never leave holes.
##   Drag a panel's title to move it · pull any edge or the corner to resize, to the pixel (the panel next to it gives way) · double-click a title to fill the width
##   (again: back) · on list panels, drag the bottom edge to set the height (rows that don't fit become "+N more";
##   double-click that edge: back to automatic, 2026-12-24) · the padlock at a panel's top right locks it (no moving or resizing; Reset all skips it).
## Saved in settings.json as dash_<key>: {panel id: {x: column, w: columns, o: order, lock: bool, restore: [x, w],
## min: bool, h: height the user set (at text size 1.0; missing = as tall as its rows)}}.
## A page extends this script, sets dash_key and fills in _panel_ids(), _default_cols(), _grab_h(), _draw_panel()
## and _row_clicked().

const Cfg := preload("res://cfg.gd")
const Look := preload("res://skin.gd")
const COLS := 12
const MIN_COLS := 3
const GAP := 12.0
const NARROW := 560.0   # under this width every panel is full width, stacked in its order
const WIDE := 980.0     # from this width the default layouts use two columns
const EDGE := 7.0       # how close to a panel's right edge the resize grip reaches

signal layout_changed   # main.gd refreshes the Undo button

var dash_key := "dash"
var _h := {}            # panel id -> height it drew at last time
var _rects := {}        # panel id -> where it was drawn
var _rows: Array = []   # [Rect2, action]: clickable rows and buttons inside the panels
var _hover := -1
var _hover_panel := ""
var _press_id := ""
var _press_mode := ""   # "move" or "size"
var _press := Vector2.ZERO
var _drag := ""
var _drag_mode := ""
var _drag_off := Vector2.ZERO
var _drag_at := Vector2.ZERO
var _target := {}       # while dragging: what a drop would save for the dragged panel
var _nat := {}           # panel id -> the height its contents need
var _undo: Array = []
var _grip: Array = []    # the edge under the mouse: [panel, which]
var _nbs: Array = []     # panels sharing the pulled edge: they give or take the width
var _nb_target := {}
var _guides: Array = []  # lines shown while an edge lines up with another panel's
var _start := Rect2()    # the panel's rect when the pull began
var _cull := false      # this redraw is only for movement: skip panels far off screen (their heights are known)
var _range := Vector2(-1e9, 1e9)   # the part of the page the last redraw covered
var _want_h := 0.0      # the height the user set for the panel being drawn (0 = automatic)


# ---------- what a page fills in ----------

## The panels to show now, in their default order.
func _panel_ids() -> Array:
	return []


## Default column and width (Vector2i(x, w), in columns) for a panel; `wide` is true from WIDE px.
func _default_cols(_id: String, _wide: bool) -> Vector2i:
	return Vector2i(0, COLS)


## The narrowest a panel may be made, in columns.
func _min_cols(_id: String) -> int:
	return MIN_COLS


## Under NARROW px: the panel's span (Vector2i(x, w)). Default: full width. `x` is its saved column.
func _narrow_cols(_id: String, _x: int) -> Vector2i:
	return Vector2i(0, COLS)


## How far down from a panel's top it can be grabbed to move it (its title bar); -1 = anywhere on it.
func _grab_h(_id: String) -> float:
	return float(Cfg.fs(14)) + 22.0


## Draw one panel with its top-left at r.position and width r.size.x; return its bottom y.
func _draw_panel(_id: String, r: Rect2) -> float:
	return r.position.y


## Whether a panel can be minimized to its title bar. Off unless a page says so.
func _can_min(_id: String) -> bool:
	return false


## Whether the user can set this panel's height by its bottom edge (list panels drawn with _list_card).
func _can_h(id: String) -> bool:
	return _can_min(id)


## Whether a panel can also be made lower than its contents (it then shows less). Others only grow.
func _shrinks(_id: String) -> bool:
	return false


## What a minimized panel's bar says: [title, note].
func _min_label(id: String) -> Array:
	return [id.capitalize().to_upper(), ""]


## A row or button inside a panel was clicked.
func _row_clicked(_act: Array) -> void:
	pass


## Called at the start of every redraw (fonts, sprites, per-frame state).
func _before_draw() -> void:
	pass


## Panels that move by themselves; while one is on screen the page redraws for it (anim_tick).
func _animated(_id: String) -> bool:
	return false


# ---------- drawing only what's on screen (2026-12-24: the Guild page took 139 ms a frame) ----------

## The visible part of the page, top and bottom, in this view's own coordinates.
func _window() -> Vector2:
	var sc := get_parent() as ScrollContainer
	return Vector2(float(sc.scroll_vertical), float(sc.scroll_vertical) + sc.size.y) if sc else Vector2(-1e9, 1e9)


## A redraw for movement only: skipped when nothing that moves is on screen.
func anim_tick() -> void:
	var w := _window()
	for id in _rects:
		var r: Rect2 = _rects[id]
		if r.end.y > w.x and r.position.y < w.y and _animated(id) and not is_min(id):
			_cull = true
			queue_redraw()
			return


## Scrolled: only redraw when the page runs out of what was drawn (what's drawn already just slides).
func scrolled() -> void:
	var w := _window()
	if w.x < _range.x or w.y > _range.y:
		_cull = true
		queue_redraw()


# ---------- saved layout ----------

func _saved() -> Dictionary:
	var d: Variant = Cfg.data.get("dash_" + dash_key, {})
	return d if d is Dictionary else {}


## The height the user set for a panel, in px at the current text size (0 = automatic).
func set_h_of(id: String) -> float:
	if not _can_h(id):
		return 0.0
	if _drag == id and _target.has("h"):
		return float(_target["h"]) * Cfg.scale()
	var e: Variant = _saved().get(id)
	return float(e.get("h", 0.0)) * Cfg.scale() if e is Dictionary else 0.0


## Back to automatic height (double-click the bottom edge).
func auto_h(id: String) -> void:
	_push_undo()
	var ids := _panel_ids()
	var ents := _entries(ids, size.x)
	ents[id].erase("h")
	_save(ids, ents)


func is_min(id: String) -> bool:
	var e: Variant = _saved().get(id)
	return _can_min(id) and e is Dictionary and bool(e.get("min", false))


## Minimize or open one panel (the arrow box, a right-click on its title, or ↑ / ↓ over it). Allowed when locked:
## a lock keeps a panel's spot, not its size.
func set_min(id: String, on: bool) -> void:
	if not _can_min(id) or is_min(id) == on:
		return
	_push_undo()
	var ids := _panel_ids()
	var ents := _entries(ids, size.x)
	if not ents.has(id):
		return
	ents[id]["min"] = on
	_save(ids, ents)


## Minimize all / Expand all on the page bar.
func set_min_all(on: bool) -> void:
	_push_undo()
	var ids := _panel_ids()
	var ents := _entries(ids, size.x)
	for id in ids:
		if _can_min(id):
			ents[id]["min"] = on
	_save(ids, ents)


func is_locked(id: String) -> bool:
	var e: Variant = _saved().get(id)
	return e is Dictionary and bool(e.get("lock", false))


## Every listed panel's {x, w, o}: saved ones as saved, the rest from the defaults.
func _entries(ids: Array, W: float) -> Dictionary:
	var sv := _saved()
	var out := {}
	for i in ids.size():
		var id: String = ids[i]
		var e: Dictionary = (sv[id] as Dictionary).duplicate() if sv.get(id) is Dictionary else {}
		var dc := _default_cols(id, W >= WIDE)
		if not e.has("x"):
			e["x"] = dc.x
		if not e.has("w"):
			e["w"] = dc.y
		if not e.has("o"):
			e["o"] = float(i)
		e["id"] = id
		out[id] = e
	return out


## Column span of an entry at this width: [x, w].
func _span(e: Dictionary, W: float) -> Vector2:
	var id := str(e.get("id", ""))
	if W < NARROW:
		return Vector2(_narrow_cols(id, int(e["x"])))
	var w := clampf(float(e["w"]), _least(id, W), COLS)   # any width, not only whole columns (free sizing, 2026-12-24)
	return Vector2(clampf(float(e["x"]), 0.0, COLS - w), w)


## The narrowest a panel may get, in columns: 130 px or its _min_cols share, whichever is smaller.
func _least(id: String, W: float) -> float:
	return minf(float(_min_cols(id)), (130.0 * maxf(1.0, Cfg.scale() * 0.8) + GAP) / ((W + GAP) / COLS))


## Where each panel goes: in order, each one under the lowest panel already placed in any of its columns.
func _layout(ids: Array, ents: Dictionary, W: float) -> Dictionary:
	var order := ids.duplicate()
	order.sort_custom(func(a, b):
		var oa := float(ents[a]["o"])
		var ob := float(ents[b]["o"])
		return oa < ob if oa != ob else ids.find(a) < ids.find(b))
	var cw := (W + GAP) / COLS
	var placed := {}
	for id in order:
		var sp := _span(ents[id], W)
		var rx := sp.x * cw
		var rw := sp.y * cw - GAP
		var y := 0.0
		for k in placed:
			var pr: Rect2 = placed[k]
			if pr.position.x < rx + rw - 1.0 and rx < pr.end.x - 1.0:
				y = maxf(y, pr.end.y + GAP)
		placed[id] = Rect2(rx, y, rw, float(_h.get(id, 80.0)))
	return placed


func _push_undo() -> void:
	_undo.append(_saved().duplicate(true))
	if _undo.size() > 30:
		_undo.pop_front()


func can_undo() -> bool:
	return not _undo.is_empty()


func undo() -> void:
	if _undo.is_empty():
		return
	Cfg.data["dash_" + dash_key] = _undo.pop_back()
	_saved_changed()


## Save every shown panel's spot (so the others stay put when one moves), orders renumbered 0, 1, 2…
func _save(ids: Array, ents: Dictionary) -> void:
	var order := ids.duplicate()
	order.sort_custom(func(a, b): return float(ents[a]["o"]) < float(ents[b]["o"]))
	var sv := _saved().duplicate(true)
	for i in order.size():
		var id: String = order[i]
		var e: Dictionary = ents[id]
		e["o"] = float(i)
		e.erase("id")
		sv[id] = e
	Cfg.data["dash_" + dash_key] = sv
	_saved_changed()


func _saved_changed() -> void:
	Cfg.save_cfg()
	layout_changed.emit()
	queue_redraw()


func lock_all(on: bool) -> void:
	_push_undo()
	var ids := _panel_ids()
	var ents := _entries(ids, size.x)
	for id in ids:
		ents[id]["lock"] = on
	_save(ids, ents)


## Panels Reset all leaves alone even when unlocked (the Guild's other tabs).
func _reset_keeps(_id: String) -> bool:
	return false


## Reset all: unlocked panels go back to their default spots; locked ones keep theirs.
func reset_all() -> void:
	_push_undo()
	var keep := {}
	var sv := _saved()
	for id in sv:
		if str(id).begins_with("_") or _reset_keeps(str(id)) or (sv[id] is Dictionary and bool(sv[id].get("lock", false))):
			keep[id] = sv[id]
	Cfg.data["dash_" + dash_key] = keep
	_saved_changed()


## Tidy up: keeps your order and rough proportions, but closes the gaps. Panels standing side by side become a row that
## fills the width, and share one height. Locked panels stay as they are.
func tidy() -> void:
	_push_undo()
	var ids := _panel_ids()
	var ents := _entries(ids, size.x)
	var left := ids.filter(func(i): return _rects.has(i))
	left.sort_custom(func(a, b): return (_rects[a] as Rect2).position.y < (_rects[b] as Rect2).position.y if absf((_rects[a] as Rect2).position.y - (_rects[b] as Rect2).position.y) > 4.0 else (_rects[a] as Rect2).position.x < (_rects[b] as Rect2).position.x)
	var rows: Array = []
	while not left.is_empty():
		var first: Rect2 = _rects[left[0]]
		# A row: everything that starts before the first panel's middle and isn't above or below another of the row
		var row: Array = []
		for id in left:
			var q: Rect2 = _rects[id]
			var clear: bool = row.all(func(o): return q.position.x >= (_rects[o] as Rect2).end.x - 6.0 or q.end.x <= (_rects[o] as Rect2).position.x + 6.0)
			if q.position.y <= first.position.y + minf(first.size.y, 300.0) * 0.5 and clear:
				row.append(id)
		for id in row:
			left.erase(id)
		rows.append(row)
	# Cards left alone on a row share it with their neighbours instead of stretching across the whole window
	var packed: Array = []
	var even := {}
	for row in rows:
		var solo: bool = row.size() == 1 and _default_cols(row[0], true).y < COLS and not is_locked(row[0])
		if solo and not packed.is_empty():
			var last: Array = packed[-1]
			var tile: bool = str(row[0]).begins_with("tile_")
			var like: bool = last.all(func(i): return str(i).begins_with("tile_") == tile and _default_cols(i, true).y < COLS and not is_locked(i))
			if like and last.size() < (6 if tile else (3 if size.x >= 1600.0 else 2)) and size.x >= WIDE and (tile or last.size() == 1 or even.has(packed.size() - 1)):
				last.append(row[0])
				even[packed.size() - 1] = true
				continue
		packed.append(row)
	rows = packed
	var o := 0
	for ri in rows.size():
		var row: Array = rows[ri]
		if not even.has(ri):
			row.sort_custom(func(a, b): return (_rects[a] as Rect2).position.x < (_rects[b] as Rect2).position.x)
		var fixed: bool = row.any(func(i): return is_locked(i))
		var sum := 0.0
		for id in row:
			sum += (_rects[id] as Rect2).size.x
		var x := 0.0
		for id in row:
			ents[id]["o"] = float(o)
			o += 1
			if not fixed:
				var w := COLS * (_rects[id] as Rect2).size.x / maxf(1.0, sum) if not even.has(ri) else COLS / float(row.size())
				ents[id]["x"] = x
				ents[id]["w"] = w
				ents[id].erase("h")
				ents[id].erase("restore")
				x += w
	_save(ids, ents)
	for i in 4:   # the contents settle at their new widths first
		await get_tree().process_frame
	ents = _entries(ids, size.x)
	for row in rows:
		if row.size() < 2 or row.any(func(i): return is_locked(i) or is_min(i) or not _can_h(i)):
			continue
		var tall := 0.0
		for id in row:
			tall = maxf(tall, float(_h.get(id, 0.0)))
		for id in row:
			ents[id]["h"] = tall / Cfg.scale()
	_save(ids, ents)


func _toggle_lock(id: String) -> void:
	_push_undo()
	var ids := _panel_ids()
	var ents := _entries(ids, size.x)
	ents[id]["lock"] = not bool(ents[id].get("lock", false))
	_save(ids, ents)


## Double-click a title: fill the width; again: back to the old width and column.
func _fill(id: String) -> void:
	_push_undo()
	var ids := _panel_ids()
	var ents := _entries(ids, size.x)
	var e: Dictionary = ents[id]
	if e.get("restore") is Array and (e["restore"] as Array).size() == 2:
		e["x"] = float(e["restore"][0])
		e["w"] = float(e["restore"][1])
		e.erase("restore")
	else:
		e["restore"] = [float(e["x"]), float(e["w"])]
		e["x"] = 0
		e["w"] = COLS
	_save(ids, ents)


# ---------- drawing ----------

func _draw() -> void:
	_rows = []
	_before_draw()
	var W := size.x
	var ids := _panel_ids()
	var ents := _entries(ids, W)
	if _drag != "" and ents.has(_drag):
		for k in _target:
			ents[_drag][k] = _target[k]
		for nb in _nb_target:
			if ents.has(nb):
				for k in _nb_target[nb]:
					ents[nb][k] = _nb_target[nb][k]
	var lay := _layout(ids, ents, W)
	var bottom := 0.0
	var changed := false
	var win := _window()
	var margin := (win.y - win.x) * 0.6
	var cull := _cull and _drag == ""
	_cull = false
	_range = Vector2(win.x - margin, win.y + margin) if cull else Vector2(-1e9, 1e9)
	for id in lay:
		if id == _drag and _drag_mode == "move":
			continue
		var r: Rect2 = lay[id]
		if cull and _h.has(id) and (r.end.y < _range.x or r.position.y > _range.y):
			_rects[id] = r
			bottom = maxf(bottom, r.end.y)
			continue
		_want_h = 0.0 if is_min(id) else set_h_of(id)
		var end := _draw_min_bar(id, r) if is_min(id) else _draw_panel(id, Rect2(r.position, Vector2(r.size.x, 0.0)))
		if not is_min(id):
			if _want_h <= 0.0 or not _shrinks(id):
				_nat[id] = _bare if _bare > 0.0 and _want_h > 0.0 else end - r.position.y
			end = maxf(end, r.position.y + _want_h)
		_bare = 0.0
		var hh := end - r.position.y
		if absf(hh - float(_h.get(id, -1.0))) > 0.5:
			_h[id] = hh
			changed = true
		_rects[id] = Rect2(r.position, Vector2(r.size.x, hh))
		bottom = maxf(bottom, end)
		_draw_lock(id)
		_draw_min(id)
	if _drag != "" and _drag_mode == "move" and lay.has(_drag):
		# Where it will land, then the panel itself under the mouse
		var g: Rect2 = lay[_drag]
		g.size.y = float(_h.get(_drag, 80.0))
		var acc := Look.col("accent")
		draw_rect(g, Color(acc, 0.10), true)
		draw_rect(g, Color(acc, 0.7), false, 2.0)
		bottom = maxf(bottom, g.end.y)
		var fr := Rect2(_drag_at - _drag_off, g.size)
		draw_rect(Rect2(fr.position + Vector2(6, 8), fr.size), Color(0, 0, 0, 0.35), true)  # a shadow: it's lifted
		if is_min(_drag):
			_draw_min_bar(_drag, fr)
		else:
			_draw_panel(_drag, Rect2(fr.position, Vector2(fr.size.x, 0.0)))
	_want_h = 0.0
	if _drag != "" and _drag_mode != "move" and _rects.has(_drag):
		var sr: Rect2 = _rects[_drag]
		draw_rect(sr, Color(Look.col("accent"), 0.8), false, 2.0)
		_draw_grips(_drag, _drag_mode)
		for gl in _guides:
			draw_line(gl[0], gl[1], Color(Look.col("gold"), 0.8), 1.0)
	elif _drag == "" and _grip.size() == 2 and _rects.has(_grip[0]):
		_draw_grips(_grip[0], _grip[1])
	elif _drag == "" and _hover_panel != "" and _rects.has(_hover_panel) and not is_locked(_hover_panel):
		_draw_grips(_hover_panel, "")
	if changed:
		queue_redraw.call_deferred()  # heights changed: lay out again (a redraw asked for inside _draw is dropped)
	# Height only (a width here could feed back into the page width)
	if absf(custom_minimum_size.y - bottom) > 1.0:
		set_deferred("custom_minimum_size", Vector2(0.0, bottom))


## The handles you can pull: a bar on the right and bottom edges and a corner. Faint while the mouse is over the panel,
## bright on the one you'd grab.
func _draw_grips(id: String, on: String) -> void:
	var r: Rect2 = _rects[id]
	var acc := Look.col("accent").lightened(0.25)
	var faint := Color(1, 1, 1, 0.28)
	if size.x >= NARROW:
		var hl := minf(46.0, r.size.y * 0.5)
		draw_line(Vector2(r.end.x - 2.0, r.get_center().y - hl * 0.5), Vector2(r.end.x - 2.0, r.get_center().y + hl * 0.5), acc if on in ["r", "rb"] else faint, 4.0)
		if on in ["l", "lb"]:
			draw_line(Vector2(r.position.x + 2.0, r.get_center().y - hl * 0.5), Vector2(r.position.x + 2.0, r.get_center().y + hl * 0.5), acc, 4.0)
	if _can_h(id) and not is_min(id):
		var wl := minf(64.0, r.size.x * 0.4)
		draw_line(Vector2(r.get_center().x - wl * 0.5, r.end.y - 2.0), Vector2(r.get_center().x + wl * 0.5, r.end.y - 2.0), acc if on in ["b", "rb", "lb"] else faint, 4.0)
		if size.x >= NARROW:
			for k in 3:
				var d := 5.0 + 4.0 * k
				draw_line(Vector2(r.end.x - d, r.end.y - 3.0), Vector2(r.end.x - 3.0, r.end.y - d), acc if on == "rb" else faint, 1.5)


## Which panel edge the mouse would grab: [id, "r" | "l" | "b" | "rb" | "lb"] or []. The gap between two panels
## counts too, and there the panel on the left (or above) is the one that's pulled.
func _grip_at(p: Vector2) -> Array:
	var best: Array = []
	var best_d := 1e9
	for id in _rects:
		if is_locked(id) or not _rects.has(id):
			continue
		var r: Rect2 = _rects[id]
		if not r.grow(GAP * 0.6).has_point(p):
			continue
		var m := ""
		var dr := absf(p.x - r.end.x + 1.0)
		var dl := absf(p.x - r.position.x - 1.0)
		var db := absf(p.y - r.end.y + 1.0)
		var d := 1e9
		var wide := size.x >= NARROW
		var tall := _can_h(id) and not is_min(id)
		if wide and tall and p.x > r.end.x - 18.0 and p.y > r.end.y - 18.0:
			m = "rb"
			d = 0.0
		elif wide and dr <= 8.0:
			m = "r"
			d = dr
		elif tall and db <= 8.0:
			m = "b"
			d = db
		elif wide and dl <= 6.0 and r.position.x > 2.0:
			m = "l"
			d = dl + 4.0   # a panel on the left with its right edge here goes first
		if m != "" and d < best_d:
			best_d = d
			best = [id, m]
	return best


func _lock_rect(id: String) -> Rect2:
	var r: Rect2 = _rects.get(id, Rect2())
	return Rect2(r.end.x - 26.0, r.position.y + 6.0, 20.0, 20.0)


## A small padlock at the panel's top right: gold and shut when locked, faint and open while the mouse is over it.
func _draw_lock(id: String) -> void:
	var locked := is_locked(id)
	if not locked and _hover_panel != id:
		return
	var lr := _lock_rect(id)
	var c := Look.col("gold") if locked else Color(1, 1, 1, 0.45)
	var body := Rect2(lr.position + Vector2(4, 9), Vector2(12, 9))
	draw_rect(body, c, true)
	var sx := body.position.x + 6.0
	if locked:
		draw_arc(Vector2(sx, body.position.y), 4.0, PI, TAU, 10, c, 2.0)
	else:
		draw_arc(Vector2(sx + 5.0, body.position.y - 2.0), 4.0, PI, TAU, 10, c, 2.0)


func _min_rect(id: String) -> Rect2:
	var r: Rect2 = _rects.get(id, Rect2())
	return Rect2(r.end.x - 50.0, r.position.y + 6.0, 20.0, 20.0)


## The minimize button left of the padlock: a small box with an arrow (up = minimize, down = open). Shown while
## the mouse is over the panel, and always on a minimized one.
func _draw_min(id: String) -> void:
	if not _can_min(id):
		return
	var mn := is_min(id)
	if not mn and _hover_panel != id:
		return
	var b := _min_rect(id).grow(-2.0)
	var c := Look.col("accent") if mn else Color(1, 1, 1, 0.45)
	draw_rect(b, Color(c, 0.12), true)
	draw_rect(b, c, false, 1.5)
	var m := b.get_center()
	var k := 4.0
	var pts := PackedVector2Array([m + Vector2(-k, -k * 0.5), m + Vector2(0, k * 0.5), m + Vector2(k, -k * 0.5)]) if mn \
		else PackedVector2Array([m + Vector2(-k, k * 0.5), m + Vector2(0, -k * 0.5), m + Vector2(k, k * 0.5)])
	draw_polyline(pts, c, 2.0, true)


## A minimized panel: just its title bar, with what it holds in the note.
func _draw_min_bar(id: String, r: Rect2) -> float:
	var lab := _min_label(id)
	r.size.y = float(Cfg.fs(14)) + 22.0
	_card(r, str(lab[0]), str(lab[1]), Cfg.heading_font(), Cfg.font())
	return r.end.y


var _bare := 0.0         # the panel's height before it was stretched


func _card(r: Rect2, title: String, note: String, head: Font, font: Font) -> float:
	if _want_h > r.size.y:
		_bare = r.size.y
		r.size.y = _want_h   # made taller by hand: the frame grows with it
	Look.glow(self, r, Look.col("accent"))
	Look.panel(self, r, Color(Look.col("panel"), float(Look.shape("panel_alpha", 1.0))), Color(Look.col("border"), 0.7))
	var hf := Cfg.fs(14)
	Look.title(self, head, Vector2(r.position.x + 12, r.position.y + 10 + hf), title, HORIZONTAL_ALIGNMENT_LEFT, -1, hf, Look.col("gold"))
	if note != "":
		var tw := head.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, hf).x
		draw_string(font, Vector2(r.position.x + 24 + tw, r.position.y + 10 + hf), _fit(font, note, maxf(10.0, r.size.x - tw - 64), Cfg.fs(12)), HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(12), Color(1, 1, 1, 0.5))
	return r.position.y + hf + 22.0


## Wrapped text; returns the height it took.
func _wrap(font: Font, pos: Vector2, text: String, width: float, fsz: int, c: Color) -> float:
	var sz := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, fsz)
	draw_multiline_string(font, Vector2(pos.x, pos.y + font.get_ascent(fsz)), text, HORIZONTAL_ALIGNMENT_LEFT, width, fsz, -1, c)
	return sz.y


## A small clickable button drawn in a panel; returns its width.
func _chip(at: Vector2, text: String, act: Array, font: Font, fsz: int, c: Color) -> float:
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
	var r := Rect2(at, Vector2(tw + 16.0, float(fsz) + 10.0))
	var i := _add_row(r, act)
	draw_rect(r, Color(c, 0.22 if _hover == i else 0.10), true)
	draw_rect(r, Color(c, 0.75), false, 1.0)
	draw_string(font, Vector2(r.position.x + 8.0, r.position.y + 4.0 + font.get_ascent(fsz)), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, c)
	return r.size.x


func _row_bg(r: Rect2, i: int) -> void:
	if _hover == i:
		draw_rect(r, Color(1, 1, 1, 0.07), true)


func _add_row(r: Rect2, act: Array) -> int:
	_rows.append([r, act])
	return _rows.size() - 1


## A list card: rows of one or two lines; returns the card's bottom.
## Row keys: text, strong, color, lead, lead_color, dot, right, right_color, line2, line2_color, act.
func _list_card(r: Rect2, title: String, note: String, rows: Array, empty: String, font: Font, bold: Font, head: Font) -> float:
	var f1 := Cfg.fs(14)
	var f2 := Cfg.fs(12)
	var lh1 := float(f1) + 8.0
	var lh2 := float(f2) + 6.0
	var h := float(Cfg.fs(14)) + 32.0
	for row in rows:
		h += lh1 + (lh2 if str(row.get("line2", "")) != "" else 0.0) + 4.0
	if rows.is_empty():
		h += lh1
	var more := 0
	if _want_h > 0.0:
		# A height the user set: at least one row; rows that don't fit are counted in the last line
		var head_h := float(Cfg.fs(14)) + 32.0
		var target := maxf(_want_h, head_h + lh1 + lh2)
		if h > target:
			var used := head_h
			var fit := 0
			for row in rows:
				used += lh1 + (lh2 if str(row.get("line2", "")) != "" else 0.0) + 4.0
				if used > target - lh2:
					break
				fit += 1
			fit = maxi(fit, 1)
			more = rows.size() - fit
			rows = rows.slice(0, fit)
		h = target
	r.size.y = h
	var y := _card(r, title, note, head, font)
	if more > 0:
		draw_string(font, Vector2(r.position.x + 14, r.end.y - 10.0), "+%d more (drag the bottom edge down)" % more, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 28, f2, Color(1, 1, 1, 0.45))
	if rows.is_empty():
		draw_string(font, Vector2(r.position.x + 14, y + f1), empty, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 28, f2 + 1, Color(1, 1, 1, 0.45))
	for row in rows:
		var rh := lh1 + (lh2 if str(row.get("line2", "")) != "" else 0.0) + 4.0
		var rr := Rect2(r.position.x + 4, y - 2, r.size.x - 8, rh)
		if row.has("act"):
			_row_bg(rr, _add_row(rr, row["act"]))
		var x := r.position.x + 14.0
		var dot: Color = row.get("dot", Color(0, 0, 0, 0))
		if dot.a > 0.0:
			draw_rect(Rect2(x, y + f1 * 0.35, 8, 8), dot, true)
			x += 16.0
		var right := str(row.get("right", ""))
		var right_w := 0.0
		if right != "":
			right_w = font.get_string_size(right, HORIZONTAL_ALIGNMENT_LEFT, -1, f2).x
			draw_string(font, Vector2(r.end.x - 14 - right_w, y + f1), right, HORIZONTAL_ALIGNMENT_LEFT, -1, f2, row.get("right_color", Color(1, 1, 1, 0.55)))
		var lead := str(row.get("lead", ""))
		if lead != "":
			draw_string(bold, Vector2(x, y + f1), lead, HORIZONTAL_ALIGNMENT_LEFT, -1, f1, row.get("lead_color", Look.col("gold")))
			x += bold.get_string_size(lead, HORIZONTAL_ALIGNMENT_LEFT, -1, f1).x + 10.0
		var tf: Font = bold if row.get("strong", true) else font
		draw_string(tf, Vector2(x, y + f1), _fit(tf, str(row.get("text", "")), maxf(30.0, r.end.x - 24 - right_w - x), f1), HORIZONTAL_ALIGNMENT_LEFT, -1, f1, row.get("color", Color.WHITE))
		var l2 := str(row.get("line2", ""))
		if l2 != "":
			var lx := r.position.x + 14 + (16.0 if dot.a > 0.0 else 0.0)
			draw_string(font, Vector2(lx, y + lh1 + f2), _fit(font, l2, r.end.x - 14 - lx, f2), HORIZONTAL_ALIGNMENT_LEFT, -1, f2, row.get("line2_color", Color(1, 1, 1, 0.55)))
		y += rh
	return r.position.y + h


## Text cut to a width with "…" (never mid-glyph clipping).
static func _fit(font: Font, text: String, width: float, fsz: int) -> String:
	if width <= 0.0 or font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x <= width:
		return text
	var lo := 0
	var hi := text.length()
	while lo < hi:
		var mid := int((lo + hi + 1) / 2.0)
		if font.get_string_size(text.left(mid).strip_edges(false, true) + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x <= width:
			lo = mid
		else:
			hi = mid - 1
	return text.left(lo).strip_edges(false, true) + "…"


# ---------- mouse ----------

func _panel_at(p: Vector2) -> String:
	for id in _rects:
		if (_rects[id] as Rect2).has_point(p):
			return id
	return ""


func _row_at(p: Vector2) -> int:
	for i in _rows.size():
		if (_rows[i][0] as Rect2).has_point(p):
			return i
	return -1


func _in_grab(id: String, p: Vector2) -> bool:
	var r: Rect2 = _rects[id]
	var gh := _grab_h(id)
	return r.has_point(p) and (gh < 0.0 or p.y <= r.position.y + gh)


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion:
		var p: Vector2 = ev.position
		if _press_id != "" and _drag == "" and p.distance_to(_press) > 5.0:
			_drag = _press_id
			_drag_mode = _press_mode
			_drag_off = _press - (_rects[_drag] as Rect2).position
			_start = _rects[_drag]
			_nbs = _neighbours(_drag, _drag_mode)
		if _drag != "":
			_drag_at = p
			_update_target()
			queue_redraw()
			accept_event()
			return
		var hp := _panel_at(p)
		var hr := _row_at(p)
		var gr := _grip_at(p)
		if hp != "" and (_lock_rect(hp).has_point(p) or (_can_min(hp) and _min_rect(hp).has_point(p))):
			gr = []
		if hp != _hover_panel or hr != _hover or gr != _grip:
			_hover_panel = hp
			_hover = hr
			_grip = gr
			_cull = true
			queue_redraw()
		var cur := Control.CURSOR_ARROW
		if not gr.is_empty():
			cur = {"r": Control.CURSOR_HSIZE, "l": Control.CURSOR_HSIZE, "b": Control.CURSOR_VSIZE, "rb": Control.CURSOR_FDIAGSIZE}.get(gr[1], Control.CURSOR_HSIZE)
		elif hp != "":
			if _lock_rect(hp).has_point(p) or hr >= 0 or (_can_min(hp) and _min_rect(hp).has_point(p)):
				cur = Control.CURSOR_POINTING_HAND
			elif not is_locked(hp) and _in_grab(hp, p):
				cur = Control.CURSOR_MOVE
		mouse_default_cursor_shape = cur
	elif ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_RIGHT and ev.pressed:
		# Right-click a title: minimize or open that panel
		var pr: Vector2 = ev.position
		var rid := _panel_at(pr)
		if rid != "" and _can_min(rid) and _in_grab(rid, pr):
			set_min(rid, not is_min(rid))
			accept_event()
	elif ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		var p2: Vector2 = ev.position
		if ev.pressed:
			var id := _panel_at(p2)
			if id != "":
				if _lock_rect(id).has_point(p2):
					_toggle_lock(id)
					accept_event()
					return
				if _can_min(id) and _min_rect(id).has_point(p2) and (_hover_panel == id or is_min(id)):
					set_min(id, not is_min(id))
					accept_event()
					return
			var g := _grip_at(p2)
			if not g.is_empty():
				if ev.double_click:
					if "b" in g[1]:
						auto_h(g[0])
				else:
					_press_id = g[0]
					_press_mode = g[1]
					_press = p2
				accept_event()
				return
			if id != "":
				var ri := _row_at(p2)
				if ri >= 0:
					_row_clicked(_rows[ri][1])
					accept_event()
					return
				if not is_locked(id) and _in_grab(id, p2):
					if ev.double_click:
						_fill(id)
					else:
						_press_id = id
						_press_mode = "move"
						_press = p2
					accept_event()
		else:
			if _drag != "":
				_commit()
				accept_event()
			_press_id = ""
			_drag = ""
			_target = {}
			_nb_target = {}
			_guides = []
			queue_redraw()


## ↑ over a panel minimizes it, ↓ opens it (← and → still change pages).
func _unhandled_key_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey) or not ev.pressed or ev.echo or not is_visible_in_tree():
		return
	if _hover_panel == "" or not _can_min(_hover_panel):
		return
	if ev.keycode == KEY_UP or ev.keycode == KEY_DOWN:
		set_min(_hover_panel, ev.keycode == KEY_UP)
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _drag == "" and (_hover != -1 or _hover_panel != "" or not _grip.is_empty()):
		_grip = []
		_hover = -1
		_hover_panel = ""
		queue_redraw()


## A moving panel's left edge, pulled the last few pixels onto another panel's edge (or the page's) so rows come out tidy.
func _line_up(px: float, w: float) -> float:
	_guides = []
	for id in _rects:
		if id == _drag:
			continue
		var r: Rect2 = _rects[id]
		for t in [r.position.x, r.end.x + GAP, r.end.x - w, r.position.x - GAP - w]:
			if absf(px - t) <= 6.0:
				return t
	return px


## Panels whose near edge touches the edge being pulled, on the same rows: they give or take the width, so making one
## card wider doesn't push its neighbour underneath.
func _neighbours(id: String, mode: String) -> Array:
	var out: Array = []
	if not (mode.contains("r") or mode.contains("l")) or mode == "move":
		return out
	var r: Rect2 = _rects[id]
	for k in _rects:
		if k == id or is_locked(k):
			continue
		var o: Rect2 = _rects[k]
		if o.end.y <= r.position.y + 4.0 or o.position.y >= r.end.y - 4.0:
			continue
		if absf(o.position.x - r.end.x - GAP) <= 5.0 if mode.contains("r") else absf(o.end.x + GAP - r.position.x) <= 5.0:
			out.append(k)
	return out


## Free resizing: the pulled edge follows the mouse to the pixel; within 5 px of another panel's edge
## it lines up with it (a thin gold line shows that).
func _resize_target(ents: Dictionary, W: float, cw: float) -> void:
	_target = {}
	_nb_target = {}
	_guides = []
	var d := _drag_at - _press
	var least := _least(_drag, W) * cw - GAP
	if _drag_mode.contains("r"):
		var right := _start.end.x + d.x
		for k in _rects:
			var e: float = (_rects[k] as Rect2).end.x
			if k != _drag and not k in _nbs and absf(right - e) <= 5.0:
				right = e
				_guides.append([Vector2(e, minf((_rects[k] as Rect2).position.y, _start.position.y)), Vector2(e, maxf((_rects[k] as Rect2).end.y, _start.end.y))])
				break
		var most := W
		for nb in _nbs:
			var sp := _span(ents[nb], W)
			most = minf(most, (sp.x + sp.y) * cw - _least(nb, W) * cw - GAP)
		right = clampf(right, _start.position.x + least, maxf(_start.position.x + least, most))
		_target["x"] = _start.position.x / cw
		_target["w"] = (right - _start.position.x + GAP) / cw
		for nb in _nbs:
			var sp3 := _span(ents[nb], W)
			var nx := (right + GAP) / cw
			_nb_target[nb] = {"x": nx, "w": sp3.x + sp3.y - nx}
	elif _drag_mode.contains("l"):
		var lo := 0.0
		for nb in _nbs:
			lo = maxf(lo, (_span(ents[nb], W).x + _least(nb, W)) * cw)
		var left := clampf(_start.position.x + d.x, lo, _start.end.x - least)
		_target["x"] = left / cw
		_target["w"] = (_start.end.x + GAP - left) / cw
		for nb in _nbs:
			var sp4 := _span(ents[nb], W)
			_nb_target[nb] = {"w": left / cw - sp4.x}
	if _drag_mode.contains("b"):
		var bot := _start.end.y + d.y
		for k in _rects:
			var e2: float = (_rects[k] as Rect2).end.y
			var o: Rect2 = _rects[k]
			if k != _drag and absf(bot - e2) <= 5.0 and (o.end.x < _start.position.x or o.position.x > _start.end.x):
				bot = e2
				_guides.append([Vector2(minf(o.position.x, _start.position.x), e2), Vector2(maxf(o.end.x, _start.end.x), e2)])
				break
		_target["h"] = maxf(_least_h(_drag), bot - _start.position.y) / Cfg.scale()


## The lowest a panel may get, in px.
func _least_h(id: String) -> float:
	if not _shrinks(id):
		return float(_nat.get(id, 80.0))
	return float(Cfg.fs(14)) + 32.0 + float(Cfg.fs(14) + Cfg.fs(12)) + 14.0


## While dragging: the column and place in the order a drop would give (move), or the width (resize).
func _update_target() -> void:
	var W := size.x
	var cw := (W + GAP) / COLS
	var ids := _panel_ids()
	if not ids.has(_drag):
		return
	var ents := _entries(ids, W)
	var me: Dictionary = ents[_drag]
	if _drag_mode != "move":
		_resize_target(ents, W, cw)
		return
	var sp2 := _span(me, W)
	var x := sp2.x
	var free_x := W >= NARROW or sp2.y < COLS  # in a narrow window only small panels (tiles) change column
	if free_x:
		x = clampf(_line_up(_drag_at.x - _drag_off.x, _start.size.x) / cw, 0.0, COLS - sp2.y)
	var others := ids.filter(func(k): return k != _drag)
	var lay := _layout(others, ents, W)
	var top := _drag_at.y - _drag_off.y
	var above := -1e9
	var below := 1e9
	for k in lay:
		var ks := _span(ents[k], W)
		if ks.x < x + sp2.y - 0.05 and x < ks.x + ks.y - 0.05:
			var r: Rect2 = lay[k]
			var o := float(ents[k]["o"])
			if r.position.y + r.size.y * 0.5 < top + 20.0:
				above = maxf(above, o)
			else:
				below = minf(below, o)
	var o2 := 0.0
	if above > -1e8:
		o2 = above + 0.5
	elif below < 1e8:
		o2 = below - 0.5
	_target = {"x": x, "o": o2} if free_x else {"o": o2}


func _commit() -> void:
	_push_undo()
	var ids := _panel_ids()
	var ents := _entries(ids, size.x)
	if ents.has(_drag):
		for k in _target:
			ents[_drag][k] = _target[k]
		for nb in _nb_target:
			for k in _nb_target[nb]:
				ents[nb][k] = _nb_target[nb][k]
		if _target.has("w"):
			ents[_drag].erase("restore")
	_save(ids, ents)
