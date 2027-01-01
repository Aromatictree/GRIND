extends Control
## Mini mode (2026-11-28): the whole window shrinks to a small always-on-top window.
## Four styles. Getting around (redone 2026-12-24): M jumps between the full window
## and the last mini style; Tab or the arrow keys go to the next style; 1 to 4 pick one; Esc goes back to the full
## window. The small icons at the top do the same, and a right-click anywhere opens a menu:
##   LIST   one line per open tab: status light, name, what it's doing, HP.
##   SCENE  the busiest tab's battle room, live, with a chip per tab under it. The room follows the busiest
##          tab (fighting > needs you > most recent); click a chip to keep one tab on screen, click it again
##          to go back to following the busiest.
##   STRIP  one slim line that hugs the top or bottom edge of the screen (whichever is nearer; drag its left end
##          to move it): a segment per tab, MP and week at the right.
##   DOCK   a row of round tiles, one per tab: an HP ring with the state in the middle, the name under it.
## The ⤢ button or a double-click on the title line goes back to the full window; clicking a tab (a line, a
## tile, or the room) opens its info card, and closing the card comes back to this same mini style.
## Redraws 4 times a second only while something moves (a fight, or a tab that needs you).

signal restore
signal pick_style(st: String)
signal menu(at: Vector2)
signal open_tab(sid: String)

const Cfg := preload("res://cfg.gd")
const Look := preload("res://skin.gd")
const RoomScript := preload("res://room.gd")

const STYLES := ["list", "scene", "dock", "strip"]
const STRIP_H := 32.0
const STRIP_HEAD := 74.0
const STRIP_SEG := 190.0
const STRIP_TAIL := 218.0
const STYLE_NAMES := {"list": "List", "scene": "Scene", "dock": "Dock", "strip": "Strip"}
const STYLE_HELP := {"list": "one line per tab", "scene": "the busiest tab's fight, live", "dock": "round tiles", "strip": "a slim bar at the screen edge"}
const ROW := 28.0
const TOP := 34.0
const CHIP_H := 24.0
const TILE_W := 84.0
const TILE_H := 96.0
const DOCK_COLS := 6
const SCENE_W := 480.0
const CHIP_W := 74.0

var style := "list"
var _last_style := ""
var title := ""
var rows: Array = []   # tab dicts from main.gd: sessionId, name, state, hp, needsAt, waitMs, turn
var room: Control      # Scene style: one live battle room
var limits := {}       # Strip style: {mp, wk} percent left
var pinned_sid := ""   # Scene style: a tab the user picked; "" follows the busiest
var scene_sid := ""
var turn_sid := ""     # Scene style: whose turn it is while the parties take turns (Settings > Window); "" = the busiest
var _chips: Array = [] # [Rect2, sid] drawn last frame
var _t := 0.0
var _since := 0.0
var _hover := -1
var _near_btns := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process(false)
	room = RoomScript.new()
	room.visible = false
	room.set_process(false)
	add_child(room)
	room.inspect.connect(func(sid: String, _focus: String): open_tab.emit(sid))


## The window size that fits n tabs in a style.
static func size_for(st: String, n: int) -> Vector2i:
	match st:
		"scene":
			var lines := int(ceil(float(maxi(1, n)) / float(chips_per_line(SCENE_W))))
			return Vector2i(int(SCENE_W), int(TOP + 250.0 + lines * (CHIP_H + 4.0) + 10.0))
		"dock":
			var cols := mini(maxi(1, n), DOCK_COLS)
			var lines := int(ceil(float(maxi(1, n)) / float(cols)))
			return Vector2i(maxi(320, int(cols * TILE_W + 16.0)), int(TOP + lines * TILE_H + 8.0))
		"strip":
			return Vector2i(int(STRIP_HEAD + maxi(1, n) * STRIP_SEG + STRIP_TAIL), int(STRIP_H))
	return Vector2i(400, height_for(n))


## Where a strip of this size belongs: against the nearer of the top and bottom edges, inside the screen.
static func strip_spot(pos: Vector2i, sz: Vector2i, screen: Rect2i) -> Vector2i:
	var x := clampi(pos.x, screen.position.x, maxi(screen.position.x, screen.end.x - sz.x))
	var top := pos.y + sz.y * 0.5 < screen.get_center().y
	return Vector2i(x, screen.position.y if top else screen.end.y - sz.y)


func _seg_w() -> float:
	return (size.x - STRIP_HEAD - STRIP_TAIL) / float(maxi(1, rows.size()))


## Scene style: how many chips fit on one line.
static func chips_per_line(w: float) -> int:
	return maxi(1, int((w - 12.0 + 4.0) / (CHIP_W + 4.0)))


static func sid_of(t: Dictionary) -> String:
	return str(t.get("sessionId", t.get("name", "")))


## The List height that fits n lines.
static func height_for(n: int) -> int:
	return int(TOP + maxf(1.0, float(n)) * ROW + 12.0)


func set_rows(new_title: String, tabs: Array) -> void:
	title = new_title
	rows = tabs
	var moving := false
	for t in rows:
		if str(t.get("state", "")) == "working" or float(t.get("needsAt", 0.0)) > 0.0:
			moving = true
	set_process(moving and visible)
	_update_room()
	queue_redraw()


## Scene style: feed the room the tab to show and fit it between the title and the chips.
func _update_room() -> void:
	var show := style == "scene" and visible and not rows.is_empty()
	room.visible = show
	room.set_process(show)
	if not show:
		return
	var pick := _scene_tab()
	scene_sid = sid_of(pick)
	room.set_data(pick)
	_layout_room()


func _layout_room() -> void:
	room.custom_minimum_size = Vector2.ZERO
	room.position = Vector2(6, TOP)
	var lines := int(ceil(float(maxi(1, rows.size())) / float(chips_per_line(size.x))))
	room.size = Vector2(maxf(240.0, size.x - 12.0), maxf(170.0, size.y - TOP - lines * (CHIP_H + 4.0) - 10.0))


## The tab Scene shows: the pinned one while it's open, else the busiest.
func _scene_tab() -> Dictionary:
	var best: Dictionary = {}
	var best_score := -INF
	for t in rows:
		if pinned_sid != "" and sid_of(t) == pinned_sid:
			return t
	pinned_sid = ""  # the pinned tab closed
	for t in rows:
		if turn_sid != "" and sid_of(t) == turn_sid:
			return t
	turn_sid = ""
	for t in rows:
		var score := -float(t.get("waitMs", 0.0)) / 1000.0
		if str(t.get("state", "")) == "working":
			var calls := int((t.get("turn", {}) as Dictionary).get("calls", 0)) if t.get("turn") is Dictionary else 0
			score = 100000.0 + calls
		elif float(t.get("needsAt", 0.0)) > 0.0:
			score = 50000.0
		if score > best_score:
			best_score = score
			best = t
	return best


## The next party's turn: tabs at work or waiting for you, or all of them when none is. False when there is no other one.
func next_scene() -> bool:
	var on := rows.filter(func(t): return str(t.get("state", "")) == "working" or float(t.get("needsAt", 0.0)) > 0.0)
	if on.is_empty():
		on = rows
	var ids := on.map(func(t): return sid_of(t))
	if ids.is_empty() or (ids.size() == 1 and ids[0] == scene_sid):
		return false
	turn_sid = ids[(ids.find(scene_sid) + 1) % ids.size()]
	_update_room()
	queue_redraw()
	return true


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_MOUSE_EXIT:
			if _hover != -1:
				_hover = -1
				queue_redraw()
		NOTIFICATION_RESIZED:
			if room and room.visible:
				_layout_room()
		NOTIFICATION_VISIBILITY_CHANGED:
			if room:
				_update_room()


func _process(delta: float) -> void:
	_t += delta
	_since += delta
	if _since >= 0.25:
		_since = 0.0
		queue_redraw()


## Which tab is under the mouse: a line (List), a tile (Dock) or a chip (Scene); -1 for none.
func _item_at(p: Vector2) -> int:
	match style:
		"list":
			if p.y < TOP:
				return -1
			var i := int((p.y - TOP) / ROW)
			return i if i < rows.size() else -1
		"strip":
			var k := int(floorf((p.x - STRIP_HEAD) / _seg_w()))
			return k if p.x >= STRIP_HEAD and k < rows.size() else -1
		"dock":
			if p.y < TOP or p.x < 8.0:
				return -1
			var cols := mini(maxi(1, rows.size()), DOCK_COLS)
			var c := int((p.x - 8.0) / TILE_W)
			var r := int((p.y - TOP) / TILE_H)
			if c >= cols:
				return -1
			var i := r * cols + c
			return i if i < rows.size() else -1
		"scene":
			for k in _chips.size():
				if (_chips[k][0] as Rect2).has_point(p):
					return k
	return -1


func _restore_rect() -> Rect2:
	return Rect2(size.x - 27.0, 5.0, 22.0, 22.0) if style == "strip" else Rect2(size.x - 30.0, 6.0, 22.0, 22.0)


## The style icons left of the ⤢ button: [Rect2, style]. The strip has room for one, which opens the menu.
func _style_rects() -> Array:
	var rr := _restore_rect()
	if style == "strip":
		return [[Rect2(rr.position.x - 26.0, rr.position.y, 22, 22), "menu"]]
	var out: Array = []
	for i in STYLES.size():
		out.append([Rect2(rr.position.x - 25.0 * (STYLES.size() - i) - 3.0, rr.position.y, 22, 22), STYLES[i]])
	return out


func _style_at(p: Vector2) -> String:
	for b in _style_rects():
		if (b[0] as Rect2).has_point(p):
			return b[1]
	return ""


## Little pictures of each style.
func _draw_style_icon(r: Rect2, st: String) -> void:
	var on := st == style
	var hot := r.has_point(get_local_mouse_position())
	var c := Look.col("gold") if on else Color(Look.col("text"), 0.95 if hot else 0.6)
	draw_rect(r, Color(Look.col("accent"), 0.30 if on else (0.22 if hot else 0.08)), true)
	draw_rect(r, Color(Look.col("border"), 0.9 if on or hot else 0.5), false, 1.0)
	var p := r.position
	match st:
		"list", "menu":
			for k in 3:
				draw_line(p + Vector2(5, 7 + k * 4), p + Vector2(17, 7 + k * 4), c, 1.5)
		"scene":
			draw_rect(Rect2(p + Vector2(5, 6), Vector2(12, 8)), c, false, 1.5)
			draw_line(p + Vector2(5, 17), p + Vector2(17, 17), c, 1.5)
		"dock":
			for k in 3:
				draw_arc(p + Vector2(6 + k * 5, 11), 2.0, 0, TAU, 10, c, 1.3)
		"strip":
			draw_rect(Rect2(p + Vector2(4, 9), Vector2(14, 4)), c, true)


func _get_tooltip(at: Vector2) -> String:
	if _restore_rect().has_point(at):
		return "Back to the full window (M or Esc)"
	var st := _style_at(at)
	if st == "menu":
		return "Choose a style (or right-click anywhere; Tab goes to the next one)"
	if st != "":
		return "%s: %s (press %d)" % [STYLE_NAMES[st], STYLE_HELP[st], STYLES.find(st) + 1]
	return ""


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
		menu.emit(ev.position)
		accept_event()
		return
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and _style_at(ev.position) != "":
		var st := _style_at(ev.position)
		if st == "menu":
			menu.emit(ev.position)
		else:
			pick_style.emit(st)
		accept_event()
		return
	if ev is InputEventMouseMotion:
		var near: bool = ev.position.x > size.x - 140.0 and ev.position.y < TOP
		if near != _near_btns or near:
			_near_btns = near
			queue_redraw()
		var h := _item_at(ev.position)
		if h != _hover:
			_hover = h
			queue_redraw()
	elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		if _restore_rect().has_point(ev.position) or (ev.double_click and ev.position.y < TOP):
			restore.emit()
			return
		var i := _item_at(ev.position)
		if i >= 0:
			if style == "scene":
				var sid: String = str(_chips[i][1])
				pinned_sid = "" if pinned_sid == sid else sid
				_update_room()
				queue_redraw()
			else:
				open_tab.emit(str(rows[i].get("sessionId", "")))
		elif ev.position.y < TOP:
			get_window().start_drag()  # drag the window by its title line


# ---------- drawing ----------

## A tab's status: [light color, short text, state word]
func _status(t: Dictionary, now: float) -> Array:
	var needs := float(t.get("needsAt", 0.0))
	if needs > 0.0:
		var s := int((now - needs) / 1000.0)
		var c := Look.col("warn") if int(_t * 2.0) % 2 == 0 else Look.col("warn").darkened(0.2)
		return [c, "needs you %s" % _ago(s), "needs"]
	if str(t.get("state", "")) == "working":
		var calls := int((t.get("turn", {}) as Dictionary).get("calls", 0)) if t.get("turn") is Dictionary else 0
		return [Look.col("bad").lerp(Look.col("warn"), 0.5 + 0.5 * sin(_t * 6.0)), "fighting · %d calls" % calls if calls > 0 else "fighting", "working"]
	return [Look.col("good"), "resting %s" % _ago(int(float(t.get("waitMs", 0.0)) / 1000.0)), "rest"]


func _hp_col(hp: float) -> Color:
	return Look.col("bad") if hp <= 25.0 else (Look.col("warn") if hp <= 50.0 else Look.col("good"))


func _draw() -> void:
	var head: Font = Cfg.heading_font()
	var W := size.x
	Look.panel(self, Rect2(2, 2, W - 4, size.y - 4), Color(Look.col("panel"), 0.96), Look.col("border"))
	var tt := title
	if style == "scene" and scene_sid != "":
		for t in rows:
			if sid_of(t) == scene_sid:
				tt = "%s · %s" % [str(t.get("name", "?")), "picked" if pinned_sid != "" else "busiest"]
	if style != "strip":
		Look.title(self, head, Vector2(12, 8 + Cfg.fs(14)), tt, HORIZONTAL_ALIGNMENT_LEFT, W - 150.0, Cfg.fs(14), Look.col("gold"))
	for b in _style_rects():
		_draw_style_icon(b[0], b[1])
	# ⤢ back to the full window
	var rr := _restore_rect()
	draw_rect(rr, Color(Look.col("panel_alt"), 0.9), true)
	draw_rect(rr, Color(Look.col("border"), 0.9), false, 1.0)
	var c := rr.get_center()
	var wc := Look.col("text")
	draw_line(c + Vector2(-5, 5), c + Vector2(5, -5), wc, 1.5)
	draw_polyline(PackedVector2Array([c + Vector2(0, -5), c + Vector2(5, -5), c + Vector2(5, 0)]), wc, 1.5)
	draw_polyline(PackedVector2Array([c + Vector2(-5, 0), c + Vector2(-5, 5), c + Vector2(0, 5)]), wc, 1.5)
	if style == "strip":
		_draw_strip(Time.get_unix_time_from_system() * 1000.0)
		return
	if rows.is_empty():
		draw_string(Cfg.font(), Vector2(14, TOP + Cfg.fs(13) + 4), "No Claude tabs open", HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(13), Look.dim())
		return
	var now := Time.get_unix_time_from_system() * 1000.0
	match style:
		"scene":
			_draw_chips(now)
		"dock":
			_draw_dock(now)
		_:
			_draw_list(now)


## Strip style: level, then a segment per tab (light, name, state, an HP line underneath), then MP and week.
func _draw_strip(now: float) -> void:
	var font: Font = Cfg.font()
	var bold: Font = Cfg.bold_font()
	var fs := mini(Cfg.fs(12), 15)
	var small := mini(Cfg.fs(10), 13)
	var mid := size.y * 0.5
	draw_string(bold, Vector2(12, mid + fs * 0.36), _fit(bold, title.get_slice("  ", 1) if title.contains("  ") else "Party", fs, STRIP_HEAD - 16.0), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Look.col("gold"))
	var w := _seg_w()
	for i in rows.size():
		var t: Dictionary = rows[i]
		var r := Rect2(STRIP_HEAD + i * w, 3.0, w, size.y - 6.0)
		if i == _hover:
			draw_rect(r, Color(Look.col("accent"), 0.16), true)
		draw_line(r.position + Vector2(0, 4), r.position + Vector2(0, r.size.y - 4), Color(Look.col("border"), 0.7), 1.0)
		var st := _status(t, now)
		draw_circle(Vector2(r.position.x + 11.0, mid - 1.0), 4.0, st[0])
		var short := str(st[1]).replace("fighting · ", "").replace("needs you ", "! ").replace("resting ", "")
		var sw := font.get_string_size(short, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x
		draw_string(font, Vector2(r.end.x - sw - 8.0, mid + small * 0.34), short, HORIZONTAL_ALIGNMENT_LEFT, -1, small, st[0] if st[2] == "needs" else Look.dim())
		draw_string(bold, Vector2(r.position.x + 21.0, mid + fs * 0.34), _fit(bold, str(t.get("name", "?")), fs, w - sw - 36.0), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Look.col("text"))
		if t.has("hp"):
			var hp := clampf(float(t["hp"]), 0.0, 100.0)
			draw_rect(Rect2(r.position.x + 21.0, r.end.y - 3.0, (w - 29.0) * hp / 100.0, 2.0), Color(_hp_col(hp), 0.8), true)
	var x := size.x - STRIP_TAIL + 8.0
	draw_line(Vector2(x - 8.0, 7), Vector2(x - 8.0, size.y - 7), Color(Look.col("border"), 0.7), 1.0)
	for l in [["MP", "mp"], ["Wk", "wk"]]:
		var v := float(limits.get(l[1], -1.0))
		if v >= 0.0:
			draw_string(font, Vector2(x, mid + fs * 0.34), "%s %d%%" % [l[0], int(v)], HORIZONTAL_ALIGNMENT_LEFT, 74.0, fs, _hp_col(v))
			x += 74.0


const MINI_LABELS := {"q0": "Can I run the tests?", "q1": "Which database are we migrating?", "q2": "Should I run the tests?", "q3": "Can I run tests?", "q4": "Should I continue?", "q5": "Can I proceed?", "q6": "Should I proceed?", "q7": "Which option do you prefer?", "q8": "Which branch should I use?", "q9": "Which environment should I use?", "q10": "Which database should I use?", "q11": "Which version should I use?", "q12": "Do you want me to continue?", "q13": "Should I commit these changes?", "q14": "Can I commit these changes?", "q15": "Should I run the build?", "q16": "Should I apply these changes?", "q17": "Can I install dependencies?", "q18": "Do you want me to run the tests?", "q19": "Should I make a backup?", "permission": "Permission requested", "choice": "Choose an option", "tests": "Test decision", "database": "Database decision"}
static func question_status(base: String, code: String, hidden: bool, font: Font, fs: int, width: float) -> String:
	if hidden or not MINI_LABELS.has(code):
		return base
	var full := "needs you · " + str(MINI_LABELS[code])
	for label in [full + " · " + base.trim_prefix("needs you "), full]:
		if font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= width:
			return label
	return base


func _draw_list(now: float) -> void:
	var font: Font = Cfg.font()
	var bold: Font = Cfg.bold_font()
	var W := size.x
	var fs := Cfg.fs(13)
	var small := Cfg.fs(11)
	var hp_w := 40.0
	var hp_area := hp_w + 44.0
	for i in rows.size():
		var t: Dictionary = rows[i]
		var y := TOP + float(i) * ROW
		if i == _hover:
			draw_rect(Rect2(6, y, W - 12, ROW - 2), Color(Look.col("accent"), 0.14), true)
		elif i % 2 == 1:
			draw_rect(Rect2(6, y, W - 12, ROW - 2), Color(1, 1, 1, 0.03), true)
		var mid := y + ROW * 0.5 - 1.0
		var st := _status(t, now)
		var light: Color = st[0]
		var needs: bool = st[2] == "needs"
		draw_circle(Vector2(16, mid), 5.0, light)
		if needs:
			draw_string(bold, Vector2(13, mid + 4), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(10), Color.BLACK)
		var name_w := (W - 28.0 - hp_area - 8.0) * 0.48
		var status := str(st[1])
		if needs:
			var budget := W - hp_area - 44.0
			var label := question_status(status, str(t.get("questionCode", "")), preload("res://veil.gd").on, font, small, budget - 72.0)
			if label != status:
				name_w = minf(name_w, budget - font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x)
				status = label
		var stat_x := 28.0 + name_w + 8.0
		draw_string(bold, Vector2(28, mid + fs * 0.36), _fit(bold, str(t.get("name", "?")), fs, name_w), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Look.col("text"))
		draw_string(font, Vector2(stat_x, mid + small * 0.36), _fit(font, status, small, W - hp_area - 8.0 - stat_x), HORIZONTAL_ALIGNMENT_LEFT, -1, small, light if needs else Look.dim())
		if t.has("hp"):
			var hp := clampf(float(t["hp"]), 0.0, 100.0)
			var bx := W - hp_area - 2.0
			draw_rect(Rect2(bx, mid - 3, hp_w, 6), Color(0, 0, 0, 0.35), true)
			var hc := _hp_col(hp)
			draw_rect(Rect2(bx, mid - 3, hp_w * hp / 100.0, 6), hc, true)
			draw_string(font, Vector2(bx + hp_w + 4.0, mid + small * 0.36), "%d%%" % int(hp), HORIZONTAL_ALIGNMENT_RIGHT, 34.0, small, hc if hp <= 25.0 else Look.dim())


## Scene style: one chip per tab under the room. The shown tab is outlined; a picked one gets a pin dot.
func _draw_chips(now: float) -> void:
	_chips = []
	var font: Font = Cfg.font()
	var small := Cfg.fs(11)
	var n := rows.size()
	var per := chips_per_line(size.x)
	var lines := int(ceil(float(n) / float(per)))
	var w := (size.x - 12.0 - 4.0 * (per - 1)) / float(per)
	var y0 := size.y - lines * (CHIP_H + 4.0) - 6.0
	for i in n:
		var t: Dictionary = rows[i]
		var r := Rect2(6.0 + (i % per) * (w + 4.0), y0 + (i / per) * (CHIP_H + 4.0), w, CHIP_H)
		var sid := sid_of(t)
		_chips.append([r, sid])
		var st := _status(t, now)
		var on := sid == scene_sid
		draw_rect(r, Color(Look.col("accent"), 0.22 if i == _hover else (0.14 if on else 0.05)), true)
		draw_rect(r, Color(Look.col("gold") if on else Look.col("border"), 0.9 if on else 0.5), false, 1.0)
		draw_circle(Vector2(r.position.x + 10.0, r.get_center().y), 4.0, st[0])
		if on and pinned_sid != "":
			draw_circle(Vector2(r.end.x - 7.0, r.position.y + 6.0), 2.5, Look.col("gold"))
		draw_string(font, Vector2(r.position.x + 19.0, r.get_center().y + small * 0.36), _fit(font, str(t.get("name", "?")), small, w - 24.0), HORIZONTAL_ALIGNMENT_LEFT, -1, small, Look.col("text") if on else Look.dim())


## Dock style: round tiles. HP is the ring; the middle shows crossed blades (fighting), "!" (needs you) or "z".
func _draw_dock(now: float) -> void:
	var font: Font = Cfg.font()
	var bold: Font = Cfg.bold_font()
	var small := Cfg.fs(11)
	var cols := mini(maxi(1, rows.size()), DOCK_COLS)
	for i in rows.size():
		var t: Dictionary = rows[i]
		var r := Rect2(8.0 + (i % cols) * TILE_W, TOP + (i / cols) * TILE_H, TILE_W - 4.0, TILE_H - 6.0)
		if i == _hover:
			draw_rect(r, Color(Look.col("accent"), 0.14), true)
		var st := _status(t, now)
		var light: Color = st[0]
		var ctr := Vector2(r.get_center().x, r.position.y + 28.0)
		var rad := 20.0
		var hp := clampf(float(t.get("hp", 100.0)), 0.0, 100.0)
		draw_arc(ctr, rad, 0.0, TAU, 48, Color(0, 0, 0, 0.4), 5.0, true)
		draw_arc(ctr, rad, -PI / 2.0, -PI / 2.0 + TAU * hp / 100.0, 48, _hp_col(hp), 5.0, true)
		var core := Color(light, 0.25 + (0.15 * sin(_t * 6.0) if st[2] == "working" else 0.0))
		draw_circle(ctr, rad - 5.0, core)
		match st[2]:
			"working":
				var k := 7.0 + sin(_t * 8.0)
				draw_line(ctr + Vector2(-k, -k), ctr + Vector2(k, k), Look.col("text"), 2.0, true)
				draw_line(ctr + Vector2(k, -k), ctr + Vector2(-k, k), Look.col("text"), 2.0, true)
			"needs":
				var bob := -2.0 * absf(sin(_t * 4.0))
				draw_string(bold, ctr + Vector2(-4, 7 + bob), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(20), light)
			_:
				draw_string(font, ctr + Vector2(-4, 5), "z", HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(13), Look.dim())
		draw_string(bold, Vector2(r.position.x, r.position.y + 64.0), _fit(bold, str(t.get("name", "?")), small, r.size.x), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, small, Look.col("text"))
		var short := str(st[1]).replace("fighting · ", "").replace("needs you ", "! ").replace("resting ", "rest ")
		draw_string(font, Vector2(r.position.x, r.position.y + 64.0 + small + 3.0), _fit(font, short, Cfg.fs(10), r.size.x), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, Cfg.fs(10), light if st[2] == "needs" else Look.dim())


## Cuts text to fit a width, with "…" when it had to cut.
static func _fit(f: Font, text: String, fs: int, w: float) -> String:
	if f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= w:
		return text
	var t := text.left(maxi(1, int(w)))   # a letter is a pixel wide at least: a name of 100,000 letters froze the window and ate all memory (2026-12-28)
	while t.length() > 1 and f.get_string_size(t + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > w:
		t = t.left(t.length() - 1)
	return t.strip_edges() + "…"


static func _ago(s: int) -> String:
	if s < 60:
		return "%ds" % maxi(0, s)
	if s < 3600:
		return "%dm" % int(s / 60.0)
	return "%dh" % int(s / 3600.0)
