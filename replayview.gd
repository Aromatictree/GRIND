extends Control
## Battle replay: a finished fight again, hours squeezed into seconds, played by the real battle room.
## Every arrow, blow and hit is a real step from that chat's file. "Clean view" hides the buttons, for recording a clip;
## in Streamer mode (F8) the steps show only the tool's name.

const Cfg := preload("res://cfg.gd")
const Look := preload("res://skin.gd")
const Room := preload("res://room.gd")
const Monsters := preload("res://monsters.gd")
const BattleLog := preload("res://battlelog.gd")
const Data := preload("res://replaydata.gd")
const SummonLine := preload("res://summonline.gd")
const Veil := preload("res://veil.gd")
const LONGEST := 45.0         # user 2026-12-25: 45 at most, shorter fights go faster
const COL := {"stranger": "E8A04A", "kite": "3399FF", "abe": "3DDC84", "mage": "B57BFF", "summoner": "F2D25A", "lead": "FFFFFF"}
const INTRO := 1.6
const OUTRO := 9.0

var report := {}
var fight := {}               # what replaydata.gd read
var times: Array = []         # the second each move plays at
var length := 45.0
var t := 0.0
var playing := true
var clean := false
var in_3d := false            # the same fight with 3D figures (realm/battle3d.gd); starts as Settings > Battle view says
var room: Control
var _next := 0
var _run := 0
var _events: Array = []
var _out: Array = []
var _job := -1
var _got: Variant = null
var _top: HFlowContainer
var _bar: Control
var _line: Control
var _line_box: ScrollContainer
var _msg := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_top = HFlowContainer.new()
	_top.add_theme_constant_override("h_separation", 8)
	_top.add_theme_constant_override("v_separation", 6)
	add_child(_top)
	_bar = Control.new()
	_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_bar.draw.connect(_draw_bar)
	_bar.gui_input.connect(func(ev: InputEvent):
		if (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) or (ev is InputEventMouseMotion and ev.button_mask & MOUSE_BUTTON_MASK_LEFT):
			seek(clampf(ev.position.x / maxf(1.0, _bar.size.x), 0.0, 1.0) * maxf(length, _over())))
	add_child(_bar)
	_line_box = ScrollContainer.new()
	_line_box.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_line_box)
	_line = SummonLine.new()
	_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_line_box.add_child(_line)
	resized.connect(_place)


func open(r: Dictionary, path: String) -> void:
	finish()
	report = r.duplicate(true)
	fight = {}
	times = []
	clean = false
	in_3d = preload("res://packs.gd").battles_3d()
	visible = true
	_msg = "Reading that fight…"
	if path == "":
		_msg = "That chat's file isn't on this PC any more, so this fight can't be replayed."
	else:
		var a := float(r["start"])
		var b := float(r["end"])
		_job = WorkerThreadPool.add_task(func(): set_deferred("_got", Data.read(path, a, b)))
	_buttons()
	_place()


## Tests and the thread both land here.
func ready_with(d: Dictionary) -> void:
	fight = d
	if (d["moves"] as Array).is_empty():
		_msg = "This fight had no steps to show: it was answered in one go." if d["ok"] else "That chat's file couldn't be read."
		queue_redraw()
		return
	_msg = ""
	length = secs_for(float(report["end"]) - float(report["start"]), (d["moves"] as Array).size())
	times = squeeze(d["moves"], length)
	_line.set_data(d)
	_place()
	seek(0.0)
	playing = true
	_buttons()


## How long a replay runs: a one-minute fight about 13 s, ten minutes 23, an hour or more 45. Few steps make it shorter still.
static func secs_for(ms: float, steps: int) -> float:
	return clampf(minf(8.0 + 37.0 * sqrt(minf(1.0, ms / 3600000.0)), 7.0 + steps * 1.3), 8.0, LONGEST)


## When each move plays. Long waits shrink most (square root), quick steps stay countable, and it all fits in `secs`.
static func squeeze(moves: Array, secs: float) -> Array:
	var gaps: Array = []
	var total := 0.0
	for i in moves.size():
		var g := sqrt(clampf((float(moves[i]["at"]) - float(moves[i - 1]["at"])) / 1000.0, 0.15, 900.0)) if i > 0 else 0.0
		gaps.append(g)
		total += g
	var room_s := maxf(1.0, secs - INTRO - 1.0)
	var out: Array = []
	var at := INTRO
	for g in gaps:
		at += minf(float(g) * room_s / maxf(0.001, total), 4.0)   # a two-step fight doesn't crawl
		out.append(at)
	return out


func _over() -> float:
	return (float(times[-1]) if not times.is_empty() else INTRO) + 0.9


## Jump to a moment: the room starts afresh with what had happened by then.
func seek(to: float) -> void:
	if times.is_empty():
		return
	t = clampf(to, 0.0, _over() + OUTRO)
	_run += 1
	if room and not (in_3d and "live" in room):   # the 3D room keeps its stage and starts the scene afresh by itself
		remove_child(room)
		room.queue_free()
		room = null
	if room == null:
		room = (load("res://realm/battle3d.gd") if in_3d else Room).new()
		room.mouse_filter = Control.MOUSE_FILTER_PASS if in_3d else Control.MOUSE_FILTER_IGNORE
		add_child(room)
		move_child(room, 0)
		if in_3d:
			room.live = true
	_events = []
	_out = []
	_next = 0
	var now := _now()
	_events.append({"at": now - t * 1000.0, "kind": "prompt", "by": "lead", "text": "replay:%d" % int(report["start"])})
	while _next < times.size() and float(times[_next]) <= t:
		_push(_next, now - (t - float(times[_next])) * 1000.0)
		_next += 1
	_place()
	_feed()


static func _now() -> float:
	return Time.get_unix_time_from_system() * 1000.0


## The step on show, for the line under the title.
func _step() -> String:
	if _next <= 0 or t >= _over():
		return "%d steps in %s" % [times.size(), SummonLine.span(float(report["end"]) - float(report["start"]))]
	var m: Dictionary = fight["moves"][_next - 1]
	var by: String = SummonLine.NAMES[SummonLine._who(m["helper"])] if m.has("helper") else str(Look.hero_name(m["by"]))
	return "%s into the fight  ·  %s: %s" % [SummonLine.span(real_at() - float(report["start"])), by, m["tool"] if Veil.on else m["text"]]


func _push(i: int, at: float) -> void:
	var m: Dictionary = (fight["moves"][i] as Dictionary).duplicate()
	m["at"] = at
	if Veil.on:
		m["text"] = str(m["tool"]) + (" failed" if m["kind"] == "hit" else "")
	_events.append(m)
	if _events.size() > 40:
		_events.pop_at(1)   # the prompt stays: it says who the monster is


## Real time inside the fight at this moment of the replay.
func real_at() -> float:
	if times.is_empty():
		return float(report.get("start", 0.0))
	var pa := 0.0
	var ra := float(report["start"])
	for i in times.size():
		if float(times[i]) > t:
			return lerpf(ra, float(fight["moves"][i]["at"]), clampf((t - pa) / maxf(0.001, float(times[i]) - pa), 0.0, 1.0))
		pa = float(times[i])
		ra = float(fight["moves"][i]["at"])
	return lerpf(ra, float(report["end"]), clampf((t - pa) / 0.9, 0.0, 1.0))


func _feed() -> void:
	var now := _now()
	var real := real_at()
	var done := t >= _over()
	var k := float(_next) / maxf(1.0, times.size())
	_out = []
	for h in fight["helpers"]:
		if float(h["start"]) <= real and float(h["end"]) > real:
			_out.append({"ally": h["ally"], "task": h["task"], "startedAt": now})
	var hp0 := BattleLog.num(report.get("hp0"), -1.0)
	var hp1 := BattleLog.num(report.get("hp1"), -1.0)
	var shown := _events.duplicate(true)
	if done:
		shown.append({"at": now - (t - _over()) * 1000.0, "kind": "turn", "by": "lead", "text": "Victory", "ok": true})
	var past: Array = fight["moves"].slice(0, _next)
	Monsters.fixed["replay:%d" % int(report["start"])] = str(report.get("monster", ""))
	room.fixed_hp = 0.0 if done else clampf(1.0 - k * 0.96, 0.04, 1.0)
	room.report = report
	room.set_data({"sessionId": "replay-%d" % _run, "name": Veil.tab(str(report["name"])) if Veil.on else str(report["name"]), "state": "waiting" if done else "working",
		"size": str(report.get("size", "solo")), "hp": lerpf(hp0, hp1, k) if hp0 >= 0.0 and hp1 >= 0.0 else 100.0, "needsAt": 0.0, "replay": true,
		"lastPromptAt": now - t * 1000.0, "lastTurnEndAt": now - (t - _over()) * 1000.0 if done else 0.0, "waitMs": 1.0e9 if t > _over() + 5.5 else 0.0,
		"summonsOut": _out if not done else [], "battle": {}, "events": shown,
		"turn": {"startedAt": now - (real - float(report["start"])), "calls": past.filter(func(m): return m["kind"] != "hit").size(), "hits": past.filter(func(m): return m["kind"] == "hit").size(),
			"tests": past.filter(func(m): return m["kind"] == "test").size(), "summons": past.filter(func(m): return m["kind"] == "summon").size()}})


var _since := 0.0


func _process(delta: float) -> void:
	if not visible:
		return
	if _got is Dictionary:
		var d: Dictionary = _got
		_got = null
		finish()
		ready_with(d)
	if times.is_empty() or room == null:
		return
	if playing:
		t = minf(t + delta, _over() + OUTRO)
		while _next < times.size() and float(times[_next]) <= t:
			_push(_next, _now())
			_next += 1
			_since = 1.0
		if t >= _over() + OUTRO:
			playing = false
			_buttons()
	_since += delta
	if _since > 0.1:
		_since = 0.0
		_feed()
	queue_redraw()
	_line.head = real_at()
	_line.queue_redraw()
	_bar.queue_redraw()


func finish() -> void:
	if _job >= 0:
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1


func close() -> void:
	visible = false
	playing = false
	if room:
		remove_child(room)
		room.queue_free()
		room = null
	times = []


func _button(text: String, tip: String, cb: Callable, on := false) -> void:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", Cfg.fs(13))
	if on:
		for c in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(c, Look.col("gold"))
	b.pressed.connect(cb)
	_top.add_child(b)


func toggle() -> void:
	if t >= _over() + OUTRO - 0.05:
		seek(0.0)
		playing = true
	else:
		playing = not playing
	_buttons()


## The same moment of the same fight in the other view.
func set_3d(on: bool) -> void:
	in_3d = on
	if not times.is_empty():
		seek(t)
	_buttons()


func set_clean(on: bool) -> void:
	clean = on
	_place()


func _buttons() -> void:
	for ch in _top.get_children():
		_top.remove_child(ch)
		ch.queue_free()
	_button("‹ Back", "Esc", close)
	if fight.is_empty() or times.is_empty():
		return
	_button("Pause" if playing else ("Watch again" if t >= _over() + OUTRO - 0.05 else "Play"), "Space", toggle)
	_button("Classic view" if in_3d else "3D view", "The same fight with the drawn heroes" if in_3d else "The same fight with 3D figures (an experiment). Drag with the right mouse button to look around, wheel to zoom, double right click to go back", set_3d.bind(not in_3d))
	_button("Clean view", "Hides everything but the fight, for recording. H or Esc brings the buttons back", set_clean.bind(true))


func _place() -> void:
	if _top == null:
		return
	var helpers: bool = not fight.is_empty() and not (fight["helpers"] as Array).is_empty() and not times.is_empty()
	_top.visible = not clean
	_bar.visible = not clean and not times.is_empty()
	_line_box.visible = not clean and helpers
	_top.position = Vector2(14, 12)
	_top.size = Vector2(maxf(60.0, size.x - 28.0), 0)
	var y := 12.0 + _top.get_combined_minimum_size().y + 40.0 + Cfg.fs(13) + Cfg.fs(12)
	var low := size.y - 12.0
	if _line_box.visible:
		var h := minf(_line.custom_minimum_size.y, size.y * 0.32)
		_line_box.position = Vector2(14, low - h)
		_line_box.size = Vector2(size.x - 28.0, h)
		low -= h + 8.0
	if _bar.visible:
		_bar.position = Vector2(14, low - 30.0)
		_bar.size = Vector2(size.x - 28.0, 30.0)
		low -= 38.0
	if room:
		var area := Rect2(0, 0, size.x, size.y) if clean else Rect2(14, y, size.x - 28.0, maxf(150.0, low - y))
		# The scene is drawn for boxes up to about 2.3 times as wide as they're high: keep it one scene, centred
		var w := minf(area.size.x, area.size.y * 1.9)
		room.position = area.position + Vector2((area.size.x - w) * 0.5, 0)
		room.size = Vector2(w, area.size.y)
		room.set_box(room.size)
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Look.col("bg").darkened(0.3), true)
	if clean:
		return
	var y := 12.0 + _top.get_combined_minimum_size().y + 12.0 + Cfg.fs(13)
	var who: String = Veil.tab(str(report.get("name", ""))) if Veil.on else str(report.get("name", ""))
	draw_string(Cfg.bold_font(), Vector2(14, y), "REPLAY  ·  %s  vs  %s" % [who, report.get("monster", "")], HORIZONTAL_ALIGNMENT_LEFT, size.x - 28.0, Cfg.fs(13), Look.col("gold"))
	if not times.is_empty():
		draw_string(Cfg.font(), Vector2(14, y + Cfg.fs(12) + 6.0), _step(), HORIZONTAL_ALIGNMENT_LEFT, size.x - 28.0, Cfg.fs(12), Look.dim())
	if _msg != "":
		draw_string(Cfg.font(), Vector2(20, size.y * 0.45), _msg, HORIZONTAL_ALIGNMENT_CENTER, size.x - 40.0, Cfg.fs(15), Look.col("text"))


func _draw_bar() -> void:
	if times.is_empty():
		return
	var w := _bar.size.x
	var whole := maxf(length, _over())
	_bar.draw_rect(Rect2(0, 10, w, 12), Color(1, 1, 1, 0.07), true)
	_bar.draw_rect(Rect2(0, 10, w * clampf(t / whole, 0.0, 1.0), 12), Color(Look.col("accent"), 0.35), true)
	for i in times.size():
		var m: Dictionary = fight["moves"][i]
		var hit: bool = m["kind"] == "hit" or m.get("ok", true) == false
		var x := w * float(times[i]) / whole
		_bar.draw_rect(Rect2(x - 1.0, 4.0 if hit else 10.0, 2.0, 24.0 if hit else 12.0), Look.col("bad") if hit else Color(str(COL.get(m["by"], "FFFFFF"))), true)
	_bar.draw_circle(Vector2(w * clampf(t / whole, 0.0, 1.0), 16), 7.0, Look.col("gold"))


func _input(ev: InputEvent) -> void:
	if not visible or not (ev is InputEventKey) or not ev.pressed or ev.keycode == KEY_F8:
		return
	match ev.keycode:
		KEY_ESCAPE:
			if clean:
				set_clean(false)
			else:
				close()
		KEY_H:
			set_clean(not clean)
		KEY_SPACE:
			if not times.is_empty():
				toggle()
	get_viewport().set_input_as_handled()
