extends Control
## Three steps to start, followed by four optional preference pages.
## The feed installer is a separate user action. The main window handles consent and persistence.

signal finished(result: String)     # done, tour, demo, skip
signal connect_feed                        # "Connect it now": main.gd runs hooks/grind-feed.js install
signal live(key: String, value: Variant)   # try a look while the wizard is open
signal allow

const Cfg := preload("res://cfg.gd")
const Look := preload("res://skin.gd")
const Wordmark := preload("res://wordmark.gd")
const Packs := preload("res://packs.gd")

var info: Dictionary = {}    # from main.gd: claude (folder), claude_ok, feed_ok, hub_ok, codex_ok, first
var at := 0
var _card: PanelContainer
var _body: VBoxContainer
const STAGES := ["Welcome", "Privacy", "Connection", "Appearance", "Quests", "Pages", "Finish"]
const STEPS := 7
const START := 3              # steps before you can start; the rest is optional
const FACES := "res://sprites/tonzoffun/portraits/%s-portrait.png"
var _accepted := false
var _pending_access: Dictionary = {}
var _restore_key := ""
var _restore_value: Variant
var _scroller: ScrollContainer
var _heard: Label          # the connection test's answer, looked at once a second
var _heard_at := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	resized.connect(_place)


func start(about: Dictionary) -> void:
	info = about
	_accepted = not bool(info.get("first", false))
	_pending_access.clear()
	_restore_key = ""
	at = 0
	visible = true
	_show()


func close(how: String) -> void:
	if visible:
		visible = false
		finished.emit(how)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.62), true)


func _label(t: String, fs: int, col: Color, bold := false) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", Cfg.fs(fs))
	l.add_theme_color_override("font_color", col)
	if bold:
		l.add_theme_font_override("font", Cfg.bold_font())
	return l


func _button(t: String, cb: Callable, strong := false, on := false) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size.y = 36
	b.clip_text = false
	b.focus_mode = Control.FOCUS_ALL   # Tab and Shift+Tab walk through them, Space or Enter presses
	b.add_theme_font_size_override("font_size", Cfg.fs(13))
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = Look.col("text")
	ring.set_border_width_all(2)
	ring.set_corner_radius_all(mini(Look.radius(), 8))
	ring.set_expand_margin_all(2)
	b.add_theme_stylebox_override("focus", ring)
	if strong or on:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(Look.col("accent") if strong else Look.col("gold"), 0.45 if strong else 0.18)
		sb.border_color = Look.col("accent") if strong else Look.col("gold")
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(mini(Look.radius(), 8))
		sb.set_content_margin_all(9)
		for st in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(st, sb)
	b.pressed.connect(cb)
	return b


func _flow() -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 8)
	f.add_theme_constant_override("v_separation", 8)
	_body.add_child(f)
	return f


## One pick out of a few; the current one is outlined in gold.
func _pick(key: String, opts: Array) -> void:
	var f := _flow()
	for o in opts:
		var v: Variant = o[1]
		var selected := _same(_pending_access.get(key, Cfg.data.get(key)), v)
		var choice := _button(str(o[0]), func():
			_restore_key = key
			_restore_value = v
			if at == 1 and not _accepted:
				_pending_access[key] = v
			else:
				live.emit(key, v)
			_show(), false, selected)
		choice.toggle_mode = true
		choice.button_pressed = selected
		f.add_child(choice)
		if key == _restore_key and _same(_restore_value, v):
			_focus.call_deferred(choice.get_instance_id())


static func _same(a: Variant, b: Variant) -> bool:
	return is_equal_approx(float(a), float(b)) if (a is float or a is int) and (b is float or b is int) else typeof(a) == typeof(b) and a == b


func _check(good: bool, t: String) -> void:
	_body.add_child(_label(("✓  " if good else "–  ") + t, 13, Look.col("good") if good else Look.dim()))


func _show() -> void:
	_heard = null
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()
	_card = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(Look.col("panel").lerp(Color.BLACK, 0.12), 1.0)
	sb.border_color = Look.col("gold")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(Look.radius())
	sb.set_content_margin_all(16)
	_card.add_theme_stylebox_override("panel", sb)
	add_child(_card)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	_card.add_child(outer)
	var progress := HBoxContainer.new()
	progress.add_theme_constant_override("separation", 4)
	outer.add_child(progress)
	var part := 0 if at < START else START
	var many := START if at < START else STEPS - START
	for i in range(part, part + many):
		var bar := ColorRect.new()
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.custom_minimum_size.y = 4
		bar.color = Look.col("gold") if i <= at else Color(Look.dim(), 0.28)
		progress.add_child(bar)
	var heading := "Setup" if at < START else "Optional"
	var step_title := _label("%s    %d / %d    %s" % [heading, at - part + 1, many, STAGES[at]], 12, Look.col("gold"), true)
	step_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	step_title.clip_text = true
	outer.add_child(step_title)
	var sc := ScrollContainer.new()
	_scroller = sc
	sc.follow_focus = true
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(sc)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 12)
	sc.add_child(_body)
	var text := Look.col("text")
	var dim := Look.dim()
	match at:
		0:
			var low := size.y < 480.0 * Cfg.scale()   # a small window: what GRIND does comes before the decoration
			_body.add_child(Wordmark.new(36.0 if low else 62.0, true))
			if not low:
				_faces_row()
				_body.add_child(_label(str(info.get("meaning", "")), 13, Look.col("gold")))
			_body.add_child(_label("GRIND shows your AI coding chats as RPG battles, so you can see which are busy, finished or waiting for you.", 15, text))
			_body.add_child(_label("It follows Claude Code, and ChatGPT's Work and Codex chats. Watching uses no extra AI tokens. Questions and crew jobs you send from GRIND do use your allowance.", 13, text))
			_body.add_child(_label("The demo uses pretend chats, and reads and saves nothing. To set up your own afterwards, close it and open GRIND again." if not _accepted else "Go through your current settings. Changes count right away; your connection stays as it is.", 13, dim))
		1:
			_body.add_child(_label("What GRIND can read" if _accepted else "Allow access to local activity?", 21, Look.col("title"), true))
			_body.add_child(_label("GRIND reads what your Claude Code and Codex chats do, their project folders and their usage. Ordinary ChatGPT chats keep nothing on this PC, so they can't show up." if _accepted else "Nothing has been read yet. If you allow it, GRIND reads what your Claude Code and Codex chats do, their project folders and their usage. Ordinary ChatGPT chats keep nothing on this PC, so they can't show up.", 14, text))
			_body.add_child(_label("Claude Code folder: " + str(info.get("claude", "")), 12, dim))
			# Your two choices come before the small print: "Allow access" is always in view, so they should be too
			_body.add_child(_label("ChatGPT Work and Codex", 15, Look.col("gold"), true))
			_body.add_child(_label("Show these chats as battles?", 13, text))
			_pick("ai_rooms", [["Show them", true], ["Hide them", false]])
			_body.add_child(_label("Show how much of your ChatGPT limit is left? Codex goes online for this, about every five minutes.", 13, text))
			_pick("track_codex", [["Show limits", true], ["Off", false]])
			_body.add_child(_label("On this PC", 15, Look.col("gold"), true))
			_body.add_child(_label("If you connect Claude on the next page, each tab's folder, limits and last 30 activity categories are kept here (not raw prompts, commands or URLs), until that tab was quiet for 30 days. Quests, loot and battle history stay until you delete them.", 13, text))
			_body.add_child(_label("Online activity", 15, Look.col("gold"), true))
			_body.add_child(_label("Your chats never leave this PC by themselves. GRIND goes online for the ChatGPT limits above if you leave them on, and when you send a question, start a crew or look for updates online.", 13, text))
			_body.add_child(_label("Changing Claude Code's settings is a separate choice on the next page.", 13, dim))
		2:
			_body.add_child(_label("Connect your tabs", 21, Look.col("title"), true))
			var claude: bool = info.get("claude_ok", false)
			var node: bool = info.get("node_ok", false)
			_check(claude, "Claude Code found" if claude else "Claude Code not found. Open it once, or choose its folder later in Settings › Files & tools.")
			_check(node, "Node.js found" if node else "Node.js not found. Claude's moves, Comms and crews need this free program. Install it from nodejs.org, then close GRIND and open it again.")
			_check(info.get("codex_ok", false), "ChatGPT's Codex found" if info.get("codex_ok", false) else "ChatGPT's Codex not found. That's fine if you don't use it.")
			if not (claude and node):
				var again := _flow()
				again.add_child(_button("Check again", _recheck))
				if not node:
					again.add_child(_button("Open nodejs.org", func(): Cfg.open("https://nodejs.org")))
			_body.add_child(_label("See every Claude move", 15, Look.col("gold"), true))
			if info.get("can_connect", false) or info.get("feed_ok", false):
				var again2: bool = info.get("feed_ok", false)
				_body.add_child(_label("GRIND has recorded Claude moves here before. If the test below hears nothing, connect again." if again2 else "Optional. Without it your Claude chats are listed, but you don't see what they do in the fight.", 13, text))
				if str(info.get("feed_said", "")) == "" or not again2:
					_body.add_child(_label("GRIND first makes a backup of Claude Code's settings.json, then adds its own lines. Your status line keeps working. Disconnect Claude.cmd in GRIND's folder takes them out again.", 13, text if not again2 else dim))
				if info.get("can_connect", false):
					if claude and node:
						var fl := _flow()
						fl.add_child(_button("Connect again" if again2 else "Connect Claude", func():
							connect_feed.emit()
							if not info.get("feed_ok", false):   # it didn't work: leave the button, so you can try again
								info["can_connect"] = true
							_show()))
					else:
						_body.add_child(_label("You can connect as soon as %s here." % ("Claude Code and Node.js are" if not claude and not node else ("Claude Code is" if not claude else "Node.js is")), 13, dim))
			elif str(info.get("feed_said", "")) == "":
				_body.add_child(_label("Files are missing beside GRIND.exe. Close GRIND, unzip the whole folder, then open it from there.", 13, Look.col("gold")))
			if str(info.get("feed_said", "")) != "":
				_body.add_child(_label(str(info["feed_said"]), 13, Look.col("gold")))
			_body.add_child(_label("Does it work?", 15, Look.col("gold"), true))
			_body.add_child(_label("Open a new Claude Code tab and send it any message. (That uses a little of your Claude allowance.)", 13, text))
			_heard = _label("", 14, text, true)
			_body.add_child(_heard)
			_listen()
			_body.add_child(_label("Start GRIND now, or personalize it in four short pages. You can run this setup again from Settings › Files & tools.", 13, dim))
		4:
			_body.add_child(_label("Your quests", 21, Look.col("title"), true))
			if info.get("hub_ok", false):
				_body.add_child(_label("GRIND found your Hub board, so your quests, EXP and level come from there.", 14, text))
			else:
				_body.add_child(_label("GRIND keeps a quest list for you: type a quest on the Board page, press Start when you begin and Done when it's finished. Finished quests give EXP, and loot for the Guild.", 14, text))
			_body.add_child(_label("How fast should levels and loot come?", 15, Look.col("gold"), true))
			_pick("rules", [["Relaxed", "relaxed"], ["Normal", "normal"], ["Grindy", "grindy"]])
			_body.add_child(_label({"relaxed": "Levels need less EXP, and quests drop more molds and ready-made dice.", "grindy": "Levels need more EXP, and good drops are rare. For people who like the climb."}.get(str(Cfg.data.get("rules", "normal")), "The balance GRIND was built with."), 12, dim))
		3:
			_body.add_child(_label("How should it look?", 21, Look.col("title"), true))
			_body.add_child(_label("Text size", 15, Look.col("gold"), true))
			_pick("text_size", [["Small", 1.0], ["Normal", 1.2], ["Large", 1.4], ["Huge", 1.7], ["Giant", 2.0]])
			_body.add_child(_label("Movement", 15, Look.col("gold"), true))
			_pick("calm", [["Standard", false], ["Reduced motion", true]])
			_body.add_child(_label("Reduced motion stops moving backgrounds, shaking and page transitions. The heroes still move.", 13, dim))
			if Packs.has("2d") and Packs.has("3d"):   # with one part there is nothing to choose
				_body.add_child(_label("Battles", 15, Look.col("gold"), true))
				_pick("battle_view", [["2D pictures", "classic"], ["3D figures", "3d"]])
				_body.add_child(_label("Town", 15, Look.col("gold"), true))
				_pick("town_view", [["Same as battles", "auto"], ["2D shortcuts", "2d"], ["3D, walk around", "3d"]])
				_body.add_child(_label(_styles(), 13, dim))
			var art := [["Tonzoffun's heroes", "tonzoffun"]]
			if art.size() > 1:   # the public copy has one set: nothing to choose
				_body.add_child(_label("Who fights for you?", 15, Look.col("gold"), true))
				_pick("hero_art", art)
			_body.add_child(_label("Theme", 15, Look.col("gold"), true))
			_pick("theme", Look.list().map(func(t): return [str(t[1]), str(t[0])]))
		5:
			_body.add_child(_label("Which pages do you want?", 21, Look.col("title"), true))
			_body.add_child(_label("Home, Battles, Radar, Usage, Board and Settings are always there.", 13, dim))
			for p in [["guild_page", "Guild", "heroes, loot, crafting, a dice table and a bestiary"], ["tavern_page", "Comms", "talk to Claude and ChatGPT together, and see where every chat stands"], ["dock_on", "Windows on Comms", "your real Claude, ChatGPT and terminal windows inside GRIND"]]:
				if p[0] == "dock_on" and not bool(Cfg.data.get("tavern_page", true)):
					continue
				_body.add_child(_label("%s  ·  %s" % [p[1], p[2]], 14, text))
				_pick(p[0], [["Yes", true], ["No", false]])
		6:
			_body.add_child(_label("Ready to start", 21, Look.col("title"), true))
			_body.add_child(_label("What should the AIs call you? (optional)", 14, text))
			var le := LineEdit.new()
			le.max_length = 40
			le.text = str(Cfg.data.get("user_name", ""))
			le.placeholder_text = "Your name or nickname"
			le.add_theme_font_size_override("font_size", Cfg.fs(14))
			le.text_changed.connect(func(t: String): Cfg.data["user_name"] = t.strip_edges().left(40))
			_body.add_child(le)
			_body.add_child(_label("Sounds", 14, text))
			_pick("sound_on", [["On", true], ["Off", false]])
			_body.add_child(_label("Three things to know", 15, Look.col("gold"), true))
			_body.add_child(_label("•  Home says which chat needs you.\n•  HP is how much room a chat has left. MP is what is left of your 5-hour limit, WK of your weekly one.\n•  F8 hides names and messages before you share your screen.", 13, text))
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 8)
	outer.add_child(row)
	if at > 0:
		row.add_child(_button("Back", func(): _go(-1)))
	match at:
		0:
			row.add_child(_button("Set it up" if not _accepted else "Review setup", func(): _go(1), true))
			if not _accepted:
				row.add_child(_button("Try demo", func(): close("demo")))
			else:
				row.add_child(_button("Close", func(): close("skip")))
		1:
			if not _accepted:
				row.add_child(_button("Allow access", func():
					for key in _pending_access:
						Cfg.data[key] = _pending_access[key]
					_pending_access.clear()
					_accepted = true
					allow.emit()
					_go(1), true))
				row.add_child(_button("No, show the demo", func(): close("demo")))
			else:
				row.add_child(_button("Next", func(): _go(1), true))
		2:
			row.add_child(_button("Personalize", func(): _go(1)))
			row.add_child(_button("Start GRIND", func(): close("done"), true))
		6:
			row.add_child(_button("Start with a tour", func(): close("tour")))
			row.add_child(_button("Start GRIND", func(): close("done"), true))
		_:
			row.add_child(_button("Next", func(): _go(1), true))
			row.add_child(_button("Finish now", func(): close("done")))
	_place()
	if _restore_key != "":
		_restore_key = ""
		return
	for b in row.get_children():   # Enter does what the coloured button says
		if b is Button and b.has_theme_stylebox_override("normal"):
			_focus.call_deferred(b.get_instance_id())
			break


## Four of the heroes facing a monster: what you are about to see.
func _faces_row() -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for id in ["patch-knight", "ping", "rubber-duck", "voidcast", "", "spaghetti-hydra"]:
		if id == "":
			var vs := _label("VS", 15, Look.col("gold"), true)
			vs.autowrap_mode = TextServer.AUTOWRAP_OFF
			vs.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(vs)
			continue
		var img := Look.load_image(FACES % id)
		if img == null or img.is_empty():
			continue
		var t := TextureRect.new()
		t.texture = ImageTexture.create_from_image(img)
		t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		t.custom_minimum_size = Vector2(96, 96) if size.x > 640.0 else Vector2(48, 48)
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		row.add_child(t)
	_body.add_child(row)


## What the two picks add up to, in words.
func _styles() -> String:
	var b3 := Packs.battles_3d()
	var t3 := Packs.town_3d()
	return "You get %s battles and %s.%s" % ["3D" if b3 else "2D", "a 3D town to walk through" if t3 else "a 2D town square with shortcuts", " 3D uses more memory and graphics power. If it runs slowly, switch back in Settings." if b3 or t3 else ""]


## You installed or opened something meanwhile: look again. Only whether it is there.
func _recheck() -> void:
	var dir := str(info.get("claude", ""))
	info["claude_ok"] = DirAccess.dir_exists_absolute(dir)
	info["feed_ok"] = DirAccess.dir_exists_absolute(dir + "/hud/party-window/tabs")
	if not info.get("node_ok", false):
		info["node_ok"] = OS.execute("node", ["--version"], []) == 0
	_show()


## By number, not by button: the step can be gone again before this runs.
func _focus(id: int) -> void:
	var b := instance_from_id(id) as Button
	if b != null and b.is_inside_tree():
		b.grab_focus()
		if _scroller.is_ancestor_of(b):
			_scroller.ensure_control_visible(b)


## The test: has a Claude tab sent a move since you connected?
func _listen() -> void:
	if _heard == null or not is_instance_valid(_heard) or not (info.get("heard") is Callable):
		return
	var h: Dictionary = info["heard"].call()
	var ago := float(h.get("ago", -1.0))
	var good := ago >= 0.0 and ago < 120.0
	_heard.text = "✓  It works: a chat sent a move %d seconds ago." % int(ago) if good else ("…  Listening. Nothing heard in the last two minutes." if info.get("feed_ok", false) or not info.get("can_connect", false) else "…  Listening. Nothing yet: connect Claude first.")
	if good and not bool(h.get("limits", false)):
		_heard.text += " Its HP, MP and week numbers haven't come yet: they arrive with Claude's first reply. Still nothing after that? See \"Usage numbers\" in the README (a project can have a status line of its own)."
	_heard.add_theme_color_override("font_color", Look.col("good") if good else Look.dim())


func _process(d: float) -> void:
	if visible and at == 2:
		_heard_at += d
		if _heard_at >= 1.0:
			_heard_at = 0.0
			_listen()


func _go(d: int) -> void:
	at = clampi(at + d, 0, STEPS - 1)
	_show()


func _place() -> void:
	if _card == null or not is_instance_valid(_card):
		return
	var w := minf(size.x - 24.0, 560.0 * Cfg.scale())
	var h := minf(size.y - 24.0, (580.0 if at == START else 500.0) * Cfg.scale())
	_card.size = Vector2(w, h)
	_card.position = (size - Vector2(w, h)) * 0.5
	queue_redraw()


## The app's own keys wait while this is open. Tab, arrows, Enter and Space work on the buttons; Page Up and
## Page Down scroll; Esc goes a step back.
func _input(ev: InputEvent) -> void:
	if not visible or not ev is InputEventKey:
		return
	var typing := get_viewport().gui_get_focus_owner() is LineEdit
	if ev.is_action("ui_focus_next") or ev.is_action("ui_focus_prev") or (not typing and (ev.is_action("ui_accept") or ev.is_action("ui_left") or ev.is_action("ui_right") or ev.is_action("ui_up") or ev.is_action("ui_down"))):
		return   # the buttons take these themselves
	if ev.keycode == KEY_ESCAPE:
		if ev.pressed and not ev.echo:
			if at > 0:
				_go(-1)
			elif _accepted:   # run again from Settings: Esc on the first page leaves it
				close("skip")
	elif ev.keycode in [KEY_PAGEUP, KEY_PAGEDOWN]:   # the small print has no buttons to walk to
		if ev.pressed:
			_scroller.scroll_vertical += int(_scroller.size.y * 0.8) * (1 if ev.keycode == KEY_PAGEDOWN else -1)
	elif typing:
		return
	get_viewport().set_input_as_handled()
