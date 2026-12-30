extends HBoxContainer
## Comms > Windows . On the left, every Claude, ChatGPT and terminal window that's open, counted; click one and its real window
## is laid over the space beside the list, with everything it can do. The one before waits right behind GRIND, so
## flipping back is instant. Leave the page, go mini or close GRIND and they all go back where they were.
## dock/appdock.exe does the moving. It only moves windows: nothing is read from them or typed into them.

const Cfg := preload("res://cfg.gd")
const Look := preload("res://skin.gd")
const GROUPS := [["claude", "CLAUDE"], ["chatgpt", "CHATGPT"], ["terminal", "TERMINALS"], ["browser", "BROWSERS"], ["game", "GAMES"], ["other", "OTHER"]]
const MAIN := ["claude", "chatgpt", "terminal"]
const NAMES := {"claude": "Claude", "chatgpt": "ChatGPT"}
const LIST_S := 1.5

var on := false               # Comms is showing this view
var covered: Callable         # main.gd: is something of GRIND's (a card, a menu) lying over the page?
var ai_col: Callable          # commsview.gd: an AI's colour
var read_only := false
var state := "idle"           # idle, asking, docked, pick, loose, refused, opening, broken, away
var wins: Array = []          # [{h, pid, group, title}] in a steady order: a window keeps its place while it's open
var cur := ""                 # the handle of the one on show (or wanted)
var small := ""
var _io: FileAccess
var _pid := 0
var _buf := ""
var _incoming: Array = []
var _sent := Rect2i()
var _cov := false
var _wait := 0.0
var _ask := 0.0
var _opening := ""            # the app being started
var _open_until := 0.0
var _seen := false            # a list has arrived since the view opened
var _rail_key := 0
var _rail: VBoxContainer
var _rail_box: ScrollContainer
var _space: Control
var _msg: Label
var _go: Button


func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 10)
	_rail_box = preload("res://smoothscroll.gd").new()
	_rail_box.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_rail_box)
	_rail = VBoxContainer.new()
	_rail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rail.add_theme_constant_override("separation", 4)
	_rail_box.add_child(_rail)
	_space = Control.new()
	_space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_space)
	var mid := VBoxContainer.new()
	mid.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	mid.grow_horizontal = Control.GROW_DIRECTION_BOTH
	mid.grow_vertical = Control.GROW_DIRECTION_BOTH
	mid.add_theme_constant_override("separation", 12)
	_space.add_child(mid)
	_msg = Label.new()
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mid.add_child(_msg)
	_go = Button.new()
	_go.text = "Bring it back in"
	_go.focus_mode = Control.FOCUS_NONE
	_go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_go.pressed.connect(func(): pick(cur))
	mid.add_child(_go)
	resized.connect(_size_rail)
	restyle()


## Text sizes and colours again (theme or text size changed).
func restyle() -> void:
	if _msg == null:
		return
	_msg.add_theme_font_size_override("font_size", Cfg.fs(14))
	_msg.add_theme_color_override("font_color", Look.col("text"))
	_rail_key = 0
	_size_rail()
	_fill()
	_words()


func _narrow() -> bool:
	return size.x < 760.0


func _size_rail() -> void:
	var w := 68.0 * maxf(1.0, Cfg.scale()) if _narrow() else minf(210.0 * Cfg.scale(), size.x * 0.3)
	_rail_box.custom_minimum_size.x = w
	_msg.custom_minimum_size.x = clampf(size.x - w - 60.0, 160.0, 420.0)
	_fill()


static func exe() -> String:
	var t := OS.get_environment("GRIND_DOCK_EXE")   # tests try a new build beside the live one
	if OS.has_feature("template"):   # an exported GRIND keeps the helper in a folder beside GRIND.exe
		return OS.get_executable_path().get_base_dir().path_join("dock/appdock.exe")
	return ProjectSettings.globalize_path("res://dock/" + (t if t != "" else "appdock.exe"))


func show_view(yes: bool) -> void:
	on = yes


func _set_state(s: String) -> void:
	state = s
	_words()


func _win(h: String) -> Dictionary:
	for x in wins:
		if x["h"] == h:
			return x
	return {}


func _words() -> void:
	if _msg == null:
		return
	var n := _short(_win(cur))
	if n == "":
		n = "That window"
	_msg.text = {"pick": "Pick a window on the left.\nIt opens here, with everything it can do, and goes back to its old spot when you leave this page.", "loose": "You moved \"%s\" out of GRIND, so it's staying where you put it." % n,
		"refused": "Windows won't let GRIND move \"%s\". That happens when it runs as administrator." % n, "opening": "Opening %s…" % NAMES.get(_opening, "it"),
		"broken": "This copy of GRIND can't place other windows. (dock/appdock.exe is missing or didn't start.)", "asking": "Bringing it in…"}.get(state, "")
	_go.visible = state == "loose"


# ---------- the sidebar ----------

## "Diagonal water rendering regression - Claude" -> "Diagonal water rendering regression"
## Your own name for a window ("Shop art" instead of a second "ChatGPT"). Kept by window while it's open; after it
## was closed, the same title gets its name back when only one window carries it.
func _named(x: Dictionary) -> String:
	var list: Array = Cfg.data.get("dock_names", []) if Cfg.data.get("dock_names") is Array else []
	for n in list:
		if n is Dictionary and str(n.get("h", "")) == str(x["h"]) and str(n.get("group", "")) == str(x["group"]):
			return str(n.get("name", ""))
	if wins.filter(func(w): return w["title"] == x["title"] and w["group"] == x["group"]).size() == 1:
		for n in list:
			if n is Dictionary and str(n.get("title", "")) == str(x["title"]) and str(n.get("group", "")) == str(x["group"]) and _win(str(n.get("h", ""))).is_empty():
				return str(n.get("name", ""))
	return ""


func rename(h: String, name: String) -> void:
	var x := _win(h)
	if x.is_empty():
		return
	name = name.strip_edges().left(40)
	var list: Array = (Cfg.data.get("dock_names", []) as Array).filter(func(n): return n is Dictionary and str(n.get("h", "")) != h and not (str(n.get("title", "")) == str(x["title"]) and _win(str(n.get("h", ""))).is_empty()))
	if name != "":
		list.append({"h": h, "group": x["group"], "title": x["title"], "name": name})
	Cfg.data["dock_names"] = list.slice(-60)
	Cfg.save_cfg()
	_editing = ""
	_rail_key = 0
	_fill()


var _editing := ""


func _edit(h: String) -> void:
	_editing = h
	_rail_key = 0
	_fill()


## A sidebar row: the window's button and a small pencil, or the box to type its new name in.
func _row(x: Dictionary, c: Color) -> Control:
	var nm := _named(x)
	if _editing == x["h"]:
		var le := LineEdit.new()
		le.text = nm if nm != "" else _short(x)
		le.placeholder_text = "Empty = its own title"
		le.select_all_on_focus = true
		le.add_theme_font_size_override("font_size", Cfg.fs(13))
		le.text_submitted.connect(func(t: String): rename(x["h"], t))
		le.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
				le.accept_event()
				_edit(""))
		le.focus_exited.connect(func(): if _editing == x["h"]: rename.call_deferred(x["h"], le.text if le.text != _short(x) else ""))
		le.ready.connect(func(): le.grab_focus())
		return le
	var b := _item(x, c, nm if nm != "" else _short(x))
	b.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
			_edit.call_deferred(x["h"]))
	if nm != "":
		b.tooltip_text = "%s\n(its own title: %s)" % [nm, x["title"]]
	b.tooltip_text += "\nRight-click to rename"
	if _narrow():
		return b
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(b)
	var e := _small("✎", "Rename it here (only in GRIND)")
	e.pressed.connect(_edit.bind(x["h"]))
	row.add_child(e)
	return row


static func _short(x: Dictionary) -> String:
	var t := str(x.get("title", ""))
	for tail in [" - Claude", " - ChatGPT", " - Google Chrome", " — Mozilla Firefox", " (DEBUG)"]:
		if t.length() > tail.length():
			t = t.trim_suffix(tail)
	return t


func _group_color(g: String) -> Color:
	return ai_col.call(g) if g in NAMES and ai_col.is_valid() else {"terminal": Look.col("good"), "browser": Color("C08BFF"), "game": Look.col("gold")}.get(g, Look.dim())


func _shown() -> Array:
	var all: bool = Cfg.data.get("dock_all", false)
	return GROUPS.filter(func(g): return all or _tracked(g[0]))


## Settings > Pages > Comms page says which kinds the sidebar follows.
static func _tracked(g: String) -> bool:
	return bool(Cfg.data.get("dock_" + g, g in MAIN))


func _fill() -> void:
	if _rail == null:
		return
	var narrow := _narrow()
	var key := [wins, cur, state == "docked", narrow, GROUPS.map(func(g): return _tracked(g[0])), Cfg.data.get("dock_all", false), Cfg.data.get("ai_claude", ""), Cfg.data.get("ai_chatgpt", ""), Cfg.scale()].hash()
	if key == _rail_key:
		return
	_rail_key = key
	for ch in _rail.get_children():
		_rail.remove_child(ch)
		ch.queue_free()
	for g in _shown():
		var mine := wins.filter(func(x): return x["group"] == g[0])
		if mine.is_empty() and not (g[0] in NAMES and _tracked(g[0])):
			continue
		var c := _group_color(g[0])
		var h := Label.new()
		h.text = "%s %d" % [{"claude": "Claude", "chatgpt": "GPT", "terminal": "CMD", "browser": "Web", "game": "Games"}.get(g[0], "Other"), mine.size()] if narrow else "%s  ·  %d" % [g[1], mine.size()]
		h.tooltip_text = "%s: %d open" % [str(g[1]).capitalize(), mine.size()]
		h.mouse_filter = Control.MOUSE_FILTER_PASS
		h.add_theme_font_override("font", Cfg.bold_font())
		h.add_theme_font_size_override("font_size", Cfg.fs(12))
		h.add_theme_color_override("font_color", c.lightened(0.15))
		_rail.add_child(h)
		for x in mine:
			_rail.add_child(_row(x, c))
		if mine.is_empty():
			var ob := _small("Open" if narrow else "Open %s" % NAMES[g[0]], "Starts the app and shows it here")
			ob.pressed.connect(_open_app.bind(g[0]))
			_rail.add_child(ob)
	var others := wins.filter(func(x): return not _tracked(x["group"])).size()
	var all: bool = Cfg.data.get("dock_all", false)
	if others > 0:
		var tb := _small(("−" if all else "+%d" % others) if narrow else ("Only the ones I follow" if all else "+ %d other windows" % others), "Everything else that's open. Choose which kinds always show in Settings > Pages > Comms page.")
		tb.pressed.connect(func():
			Cfg.data["dock_all"] = not all
			Cfg.save_cfg()
			_fill())
		_rail.add_child(tb)
	if state == "docked":
		var bb := _small("↩" if narrow else "Put them all back", "Every window goes back to where it was")
		bb.pressed.connect(func():
			_send("undock")
			cur = ""
			_set_state("pick")
			_fill())
		_rail.add_child(bb)


func _small(t: String, tip: String) -> Button:
	var b := Button.new()
	b.text = t
	b.tooltip_text = tip
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", Cfg.fs(11))
	return b


func _item(x: Dictionary, c: Color, text: String) -> Button:
	var b := Button.new()
	var here: bool = x["h"] == cur and state == "docked"
	b.text = text
	b.tooltip_text = str(x["title"])
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", Cfg.fs(11 if _narrow() else 13))
	for st in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(c, 0.38 if here else (0.22 if st == "hover" else 0.09))
		sb.border_color = Color(c, 1.0 if here else 0.45)
		sb.border_width_left = 5
		sb.set_corner_radius_all(mini(Look.radius(), 8))
		sb.set_content_margin_all(8)
		b.add_theme_stylebox_override(st, sb)
	b.pressed.connect(func(): pick(x["h"]))
	return b


## The next or previous window in the sidebar (up and down arrows while GRIND has the keyboard).
func flip(d: int) -> void:
	var list: Array = []
	for g in _shown():
		list.append_array(wins.filter(func(x): return x["group"] == g[0]))
	if list.is_empty():
		return
	var i := -1
	for k in list.size():
		if list[k]["h"] == cur:
			i = k
	pick(list[posmod(i + d, list.size()) if i >= 0 else 0]["h"])


func pick(h: String) -> void:
	if h == "" or (h == cur and state == "docked"):
		return
	cur = h
	small = ""
	var x := _win(h)
	if not x.is_empty():
		Cfg.data["dock_last"] = [x["h"], x["group"]]
		_save_soon = 2.0
	_set_state("asking")
	_wait = 0.0
	_fill()


var _save_soon := 0.0


func _open_app(g: String) -> void:
	if read_only:
		return
	# Found by its Start menu name, so it works wherever Windows installed it
	Cfg.launch("powershell.exe", ["-NoProfile", "-WindowStyle", "Hidden", "-Command",
		"$a = Get-StartApps | Where-Object { $_.Name -eq '%s' } | Select-Object -First 1; if ($a) { Start-Process ('shell:AppsFolder\\' + $a.AppID) }" % NAMES[g]], false)
	_opening = g
	_open_until = Time.get_ticks_msec() / 1000.0 + 30.0
	_set_state("opening")


# ---------- the helper ----------

func _start() -> bool:
	if _io != null and OS.is_process_running(_pid):
		return true
	_io = null
	if read_only and OS.get_environment("GRIND_DOCK") == "" or DisplayServer.get_name() == "headless" or not FileAccess.file_exists(exe()):
		return false
	var d := OS.execute_with_pipe(exe(), [str(DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE, get_window().get_window_id()))], false)
	if d.is_empty():
		return false
	_io = d["stdio"]
	_pid = int(d["pid"])
	_buf = ""
	return true


func _send(line: String) -> void:
	if _io != null and OS.is_process_running(_pid):
		_io.store_string(line + "\n")
		_io.flush()


func _spot() -> Rect2i:
	var r := _space.get_global_rect()   # GRIND isn't stretched, so its own pixels are the window's
	return Rect2i(r.position, r.size)


func _process(delta: float) -> void:
	if _save_soon > 0.0:
		_save_soon -= delta
		if _save_soon <= 0.0:
			Cfg.save_cfg()
	_listen()
	if not (on and is_visible_in_tree()):
		if not state in ["away", "idle"]:
			_send("undock")
			_set_state("away")
		return
	if state in ["away", "idle"]:
		_seen = false
		_ask = 0.0
		_wait = 0.35   # let the page finish opening first
		_set_state("asking" if _start() else "broken")
	if state == "broken":
		return
	_ask -= delta
	if _ask <= 0.0:
		_ask = LIST_S
		if not _start():
			_set_state("broken")
			return
		_send("list")
	if state == "asking" and _seen:
		_wait -= delta
		if _wait <= 0.0:
			_dock()
	if state == "docked":
		var r := _spot()
		if r != _sent:
			_sent = r
			small = ""
			_send("rect %d %d %d %d" % [r.position.x, r.position.y, r.size.x, r.size.y])
		var c: bool = covered.is_valid() and covered.call()
		if c != _cov:
			_cov = c
			_send("cover %d" % int(c))


func _dock() -> void:
	if cur == "" or _win(cur).is_empty():
		cur = _last_used()
	if cur == "":
		_set_state("pick")
		return
	var r := _spot()
	_sent = r
	_cov = false
	_wait = 1.0e9   # asked once; the answer changes the state
	_send("dock hwnd:%s %d %d %d %d" % [cur, r.position.x, r.position.y, r.size.x, r.size.y])


## Comms wants a kind of window next (an order was just copied): the one whose title names that tab, else the first of
## its kind. A terminal's title is only the tab you see in it, so it can't always be found by name.
func ask_for(group: String, title: String) -> void:
	_want = [group, title.to_lower()]
	if _seen and is_visible_in_tree():
		_take_want()


var _want: Array = []


func _take_want() -> void:
	var best := ""
	for x in wins:
		if x["group"] == _want[0] and (best == "" or str(x["title"]).to_lower().contains(_want[1])):
			best = x["h"]
			if str(x["title"]).to_lower().contains(_want[1]):
				break
	_want = []
	if best != "":
		pick(best)


## What to show when the view opens: the window you had here last, else one of the same kind, else a Claude or ChatGPT one.
func _last_used() -> String:
	var l: Variant = Cfg.data.get("dock_last", [])
	var want: Array = l if l is Array and l.size() == 2 else ["", ""]
	if not _win(str(want[0])).is_empty():
		return str(want[0])
	for g in [str(want[1]), "claude", "chatgpt"]:
		for x in wins:
			if x["group"] == g:
				return x["h"]
	return ""


func _listen() -> void:
	if _io == null:
		return
	var n := _io.get_length()
	if n > 0:
		_buf += _io.get_buffer(n).get_string_from_utf8()
	while _buf.contains("\n"):
		var line := _buf.get_slice("\n", 0).strip_edges()
		_buf = _buf.substr(_buf.find("\n") + 1)
		heard(line)
	if state == "docked" and not OS.is_process_running(_pid):
		_set_state("broken")


func heard(line: String) -> void:
	var a := line.split(" ")
	match a[0]:
		"win":
			if a.size() == 5:
				_incoming.append({"h": a[1], "pid": a[2], "group": a[3], "title": Marshalls.base64_to_utf8(a[4])})
			return
		"end":
			_listed(_incoming)
			_incoming = []
			return
	if state in ["away", "idle"]:
		return
	match a[0]:
		"docked":
			if a.size() > 1 and a[1] == cur:
				_set_state("docked")
		"front":
			cur = a[1]
			_set_state("docked")
		"refused":
			_set_state("refused")
		"none":
			cur = ""
			_set_state("pick")
		"gone":
			if a[1] == cur:
				cur = ""
				_set_state("pick")
		"loose":
			if a[1] == cur:
				_set_state("loose")
		"small":
			small = "%s × %s" % [a[1], a[2]]
	_fill()


func _listed(now: Array) -> void:
	var only := OS.get_environment("GRIND_DOCK")   # tests: these process ids and nothing else
	if only != "":
		now = now.filter(func(x): return x["pid"] in only.split(","))
	var next: Array = []
	for old in wins:   # keep the order they were first seen in
		for x in now:
			if x["h"] == old["h"]:
				next.append(x)
	for x in now:
		if _win(x["h"]).is_empty():
			next.append(x)
	wins = next
	_seen = true
	if not _want.is_empty() and state != "opening":
		_take_want()
	if state == "opening":
		for x in wins:
			if x["group"] == _opening:
				pick(x["h"])
				_wait = 0.5
				break
		if state == "opening" and Time.get_ticks_msec() / 1000.0 > _open_until:
			_set_state("pick")
	elif state == "pick" and cur != "":
		cur = ""
	_fill()


func _unhandled_key_input(ev: InputEvent) -> void:
	if on and is_visible_in_tree() and ev is InputEventKey and ev.pressed and ev.keycode in [KEY_UP, KEY_DOWN]:
		flip(-1 if ev.keycode == KEY_UP else 1)
		get_viewport().set_input_as_handled()


## Called by main.gd when GRIND closes (not on leaving the tree: a theme change rebuilds the page around this).
func finish() -> void:
	if _save_soon > 0.0:
		Cfg.save_cfg()
	_send("quit")   # it puts the windows back; closing the pipe does the same if this never arrives
	_io = null
