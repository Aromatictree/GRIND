extends Control
## Party Window (A-12). Pages: Home (level, running now, for you, top quests), Battles (one room per open
## Claude tab, all of them, scrolling), Usage (MP/weekly bars, reset countdowns, pace, per-tab cache timers,
## "do this" pick), Board (Hub-style top, tab cards, lanes), Party (roster, loot shelf). Flip with 1-5, Tab or arrows.
## Reads ~/.claude/sessions/<pid>.json (which tabs are open) and ~/.claude/hud/party-window/tabs/<sessionId>.json
## (each tab's feed, written by the party-hud mod) once a second.
## Options after "--": --demo (6 busy fake rooms, the GPU check), --page=home|battles|usage,
## --log=<file> --seconds=<n> (write a perf report after n seconds and quit).

const POLL_S := 1.0
const RoomScript := preload("res://room.gd")
const MapView := preload("res://mapview.gd")
const HomeView := preload("res://homeview.gd")
const UsageView := preload("res://usageview.gd")
const Veil := preload("res://veil.gd")
const Shape := preload("res://shape.gd")
const PlateView := preload("res://plateview.gd")
const BoardView := preload("res://boardview.gd")
const GuildView := preload("res://guildview.gd")
const WorldView := preload("res://worldview.gd")
const TabCard := preload("res://tabcard.gd")
const SmoothScroll := preload("res://smoothscroll.gd")
const OwnQuests := preload("res://ownquests.gd")
const CommsView := preload("res://commsview.gd")
const CodecCard := preload("res://codeccard.gd")
const MailCard := preload("res://mailcard.gd")
const Cfg := preload("res://cfg.gd")
const Monsters := preload("res://monsters.gd")
const DrawEngine := preload("res://engine.gd")
const Packs := preload("res://packs.gd")   # the 2D and 3D parts
const Look := preload("res://skin.gd")
const BattleLog := preload("res://battlelog.gd")
const LookBG := preload("res://skinbg.gd")
const LookFX := preload("res://skinfx.gd")
const MiniView := preload("res://miniview.gd")
## Page order is a setting (drag a page button onto another to swap them); Map sits after Battles by default.
var PAGES: Array = ["home", "battles", "map", "usage", "board", "party", "tavern", "settings"]
## Roster (A-10 Full roster, part 1): each hero levels from battle EXP the mod counts per tab (read 1, edit 2,
## test 3, summon back 10), summed here across tabs and restarts. Same curve as Claude: 100 + 25(L-1) per level.
static var ROSTER_PATH: String:
	get: return Cfg.at("user://roster.json")
const HEROES := [
	["stranger", "Ranger", "E8A04A", "reads and searches"],
	["kite", "Attacker", "3399FF", "file edits"],
	["abe", "Healer", "3DDC84", "test runs and worker summons"],
	["mage", "Mage", "B57BFF", "shell commands"],
	["summoner", "Summoner", "F2D25A", "agent calls"],
]
## Loot: each cleared quest rolls once; bigger quests roll better (design preview). Deterministic per quest.
const LOOT := ["Health Potion", "Crab Pie", "Coin pouch"]
const LOOT_RARE := "Gold d20"
## Status effects in a quest's Waiting cell (savepoint skill legend). Base characters only: some icons carry an
## invisible variation selector. Shown as colored words, since emoji glyphs are slow or missing in Godot's font.
const EFFECTS := [
	["☠", "Poison", "D2283C"], ["💀", "Doom", "A770FF"], ["🌀", "Confuse", "F5D547"], ["🌫", "Blind", "F5D547"],
	["💤", "Sleep", "3399FF"], ["🔇", "Silence", "F5D547"], ["⏱", "Stop", "8a8f9c"], ["🐛", "Data Bug", "2EC4A0"],
	["🪨", "Stone", "8a8f9c"], ["⚡", "Haste", "E8B84A"],
]
var GOLD: String:
	get:
		return Look.hexc("gold")
var TEAL: String:
	get:
		return Look.hexc("teal")
var DIMC := "8a8f9c"
const SIZE_HEX := {"solo": "2EC4A0", "party": "3399FF", "boss": "D2283C"}
## Hub board state (hub-sync.js); re-read every 30 s.
var BOARD_STATE := ""

## Usage page. All of these are estimates or the owner\'s rules, not numbers Claude Code reports:
## the prompt cache lives about 60 min after a tab's last reply (this setup's 1-hour cache); the reserves are the
## heads-up points in CLAUDE.md (MP 10%, weekly 20%).
var CACHE_TTL_MIN := 60.0
const CACHE_WARN_MIN := 15.0
var MP_RESERVE := 10.0
var WK_RESERVE := 20.0
const PACE_WINDOW_MIN := 90.0
static var SAMPLES_PATH: String:
	get: return Cfg.at("user://mp-samples.json")
static var RESETS_PATH: String:   # reset log + the last reset times seen (2026-11-30)
	get: return Cfg.at("user://resets.json")
const CLAUDE_USAGE_URL := "https://claude.ai/settings/usage"
var GREEN: String:
	get:
		return Look.hexc("good")
var YELLOW: String:
	get:
		return Look.hexc("warn")
var RED: String:
	get:
		return Look.hexc("bad")

## Claude's folder. It starts out pointing at nothing: _apply_settings() fills it in, and only once you allowed it. (It used to start
## with the real folder, and the first refresh read the limits from it before the setup had asked: 2026-12-27.)
var home := ProjectSettings.globalize_path("user://not-allowed-yet")
var sized: Array = []        # [node, theme property, base size]: rescaled by the text size setting
var ui_theme: Theme
var map_view: Control
var map_chips: HFlowContainer
var world_view: Control
var map_pick := "\u0001"      # "" = Auto (the busiest tab), "\u0001" = the world map
var map_names: Array = []
var settings_box: VBoxContainer
var set_top: HFlowContainer       # Settings: search, "Changed only", the note
var set_side: HFlowContainer      # Settings: the category buttons (a column on wide windows, a row on narrow ones)
var set_body: BoxContainer
var nav_row: HFlowContainer
var free_canvas: Control
var battles_scroll: ScrollContainer
var room_hint: Label
var room_bar: HFlowContainer      # page 2 toolbar: layout, size, and the free layout's tools
var undo_btn: Button
var free_undo: Array = []         # earlier free layouts, newest last (Ctrl+Z)
var _was_free := false
var skin_bg: Control
var skin_fx: Control
var main_box: VBoxContainer
var mini: MiniView
var resets: Dictionary = {}   # {mp_reset, wk_reset, mp_last, wk_last, log: [{kind, at, used}]}
var resets_loaded := false
var credit_note_lab: Label     # Settings > Limits: the line under the reset-credit adder
var credit_kind_i := 0        # the kind last picked there
var restore_fx: Control       # the "Restored!" flash over the whole window
var page_fx: Control          # the page change wipe (pagefx.gd)
var _fade_tw: Tween           # the Fade page change, killed if another flip comes first
var sfx: Node                 # sounds (sfx.gd)
var snd_level := 0            # the level last heard, for the LEVEL UP sound
var mini_on := false
var card_to_mini := ""  # the mini style to go back to when a card opened from mini mode closes
var full_rect := Rect2i()
var card_panel: PanelContainer
var theme_note: Label
var card: Control             # the info card: click a room, a hero or the monster on page 2
var card_text: RichTextLabel
var tab_card: TabCard          # the new info card (tabcard.gd)
var set_preview_bar: Button     # its title: a click folds the preview away
var set_preview: HBoxContainer # Settings: two sample rooms that change as you change things
var card_sid := ""
var card_focus := ""
var auto_inspect := ""
var selftest_free := false
var doctor_cli := false
var auto_scroll := -1
var demo := false
var log_path := ""
var run_s := 0.0
var page := "home"

var header: Label
var sub: Label
var nav: Dictionary = {}
var page_nodes: Dictionary = {}
var home_text: RichTextLabel   # the old text Home page (no longer shown)
var home_view: Control
var grid: GridContainer
var rooms: Array = []
var board_cache: Array = []
var board_state: Dictionary = {}
var board_top: RichTextLabel
var board_grid: GridContainer
var board_lanes: RichTextLabel
var wizard: Control
## False only on a first run, until the wizard's permission step: nothing is read from the AIs' folders before that.
var allowed := true
var tour: Control             # the first-run tour, over everything
var board_view: Control
var plate_view: Control       # "Clear my plate", over the Board
var guild_view: Control
var mini_btn: Button
var guild_bar: HFlowContainer   # its tabs and jump buttons
var tavern_view: Control
var hub_board := ""           # where the Hub's board file should be
var own_quests := false       # no Hub board: use GRIND's own list
var own_bar: VBoxContainer    # its controls, on top of the Board page
var tavern: RefCounted = preload("res://tavernfeed.gd").new()
var codec: Control
var mail: Control
var board_cards: Array = []
var party_text: RichTextLabel
var roster: Dictionary = {}
var roster_loaded := false
var board_at := 0.0
var board_read := -1000.0
var poll_t := 0.0
var elapsed := 0.0
var fps_samples: Array = []
var demo_tabs: Array = []
var pass2_test := false
var usage_view: Control      # the Usage page (usageview.gd, movable panels like Home; 2026-12-02)
var dash_undo: Dictionary = {}  # dash key -> its page's Undo button
var mp_samples: Array = []   # [{at, mp}] from the freshest feed, one a minute at most, kept across restarts
var samples_loaded := false


func _ready() -> void:
	if not Cfg.demo and (OS.has_feature("template") or OS.get_environment("GRIND_ALONE") == "1") and not preload("res://savefile.gd").alone():
		set_process(false)
		if DisplayServer.get_name() != "headless":
			OS.alert("GRIND is already open. Look for it in the taskbar.", "GRIND")
		print("ALREADY OPEN")
		get_tree().quit()
		return
	Cfg.load_cfg()
	if DrawEngine.hand_over():
		set_process(false)
		get_tree().quit()
		return
	get_tree().auto_accept_quit = false   # closing goes through _leave()
	Packs.load_parts()   # 2D and 3D, before anything asks for a room or the town
	_preset_true()
	PAGES = (Cfg.data["page_order"] as Array).duplicate()
	page = str(Cfg.data.get("start_page", "home"))
	var icon := Look.load_image("res://icon.png")
	if icon:
		DisplayServer.set_icon(icon)
	for a in OS.get_cmdline_user_args():
		if a == "--doctor":
			doctor_cli = true
		if a == "--demo":
			demo = true
			Cfg.demo = true
			Cfg.read_only = true  # fake tabs must never be saved into your layout (2026-11-29 fix)
		elif a.begins_with("--log="):
			log_path = a.substr(6)
		elif a.begins_with("--seconds="):
			run_s = float(a.substr(10))
		elif a.begins_with("--page="):
			page = a.substr(7)
		elif a.begins_with("--set="):
			Cfg.read_only = true  # test aid: --set=key=value for one run, never saved
			var kv := a.substr(6).split("=", true, 1)
			if kv.size() == 2 and Cfg.data.has(kv[0]):
				var cur: Variant = Cfg.data[kv[0]]
				if cur is Dictionary:
					var pj: Variant = JSON.parse_string(kv[1])  # e.g. --set=dash_board={"legend":{"min":true}}
					if pj is Dictionary:
						Cfg.data[kv[0]] = pj
				else:
					Cfg.data[kv[0]] = int(kv[1]) if cur is int else (float(kv[1]) if cur is float else (kv[1] == "true" if cur is bool else kv[1]))
		elif a.begins_with("--drain-at="):
			RoomScript.test_drain = float(a.substr(11))
		elif a == "--mini" or a.begins_with("--mini="):
			var ms := a.substr(7) if a.begins_with("--mini=") else "list"  # test aid: --mini=scene / dock
			get_tree().create_timer(1.0).timeout.connect(func():
				mini.style = ms
				_set_mini(true))
		elif a == "--pass2-test":
			pass2_test = true  # test aid: demo tab 1 plays arrival, spawn, a summon in and out, a hit, a win
		elif a.begins_with("--restore="):
			var rk := a.substr(10)  # test aid: --restore=mp|wk plays the flash 1.5 s in
			get_tree().create_timer(1.5).timeout.connect(func(): _restore_flash(rk))
		elif a.begins_with("--flip="):
			var fl := a.substr(7).split(":")  # test aid: --flip=usage:3:gate flips to that page 2 s in, the effect taking 3 s
			Cfg.read_only = true
			if fl.size() > 2:
				Cfg.data["page_fx"] = fl[2]
			get_tree().create_timer(2.0).timeout.connect(func():
				if fl.size() > 1:
					page_fx.set("dur", float(fl[1]))
				_show_page(fl[0]))
		elif a == "--sound-test":
			get_tree().create_timer(1.0).timeout.connect(func(): sfx.call("play_all"))  # test aid
		elif a == "--levelup":
			get_tree().create_timer(1.5).timeout.connect(func(): home_view.level_up_now())  # test aid
		elif a == "--selftest-credits":
			Cfg.read_only = true  # test aid: reset credits (date reader, add, group, plan, used/remove, expiry); saves nothing
			get_tree().create_timer(1.0).timeout.connect(_selftest_credits)
		elif a == "--guild-demo":
			Cfg.read_only = true  # test aid: sample dice and molds in the Guild; saves nothing
			get_tree().create_timer(1.0).timeout.connect(func():
				var dd: Array = []
				for m in [["d4", "crimson"], ["d6", "bone"], ["d8", "azure"], ["d10", "verdant"], ["d12", "amethyst"], ["d20", "goldleaf"], ["d%", "ink"], ["d20", "watermelon"], ["d6", "starlight"]]:
					dd.append({"mold": m[0], "pig": m[1], "charged": m[0] in ["d8", "d20"]})
				dd.append({"mold": "d6", "pig": "bone"})
				dd.append({"mold": "d6", "pig": "bone", "charged": true})
				guild_view.set("state", {"spent": {}, "dice": dd, "potions": 2, "got": {"mold_d8": 2, "mold_d10": 3, "resin": 6}}))
		elif a == "--selftest-names":
			Cfg.read_only = true  # test aid: monster names for sample prompts and the board's quests; saves nothing
			get_tree().create_timer(1.5).timeout.connect(_selftest_names)
		elif a == "--selftest-guild":
			Cfg.read_only = true  # test aid: Guild loot rolls, personal pack, crafting, dice tray; saves nothing
			get_tree().create_timer(1.5).timeout.connect(_selftest_guild)
		elif a == "--selftest-dash":
			Cfg.read_only = true  # test aid: movable panels on Home (move, fill, lock, reset, undo); saves nothing
			Cfg.data["dash_home"] = {}
			get_tree().create_timer(2.0).timeout.connect(_selftest_dash)
		elif a == "--selftest-mini":
			Cfg.read_only = true  # test aid: mini styles, M cycle, and a card opened from mini returns to it
			get_tree().create_timer(1.0).timeout.connect(_selftest_mini)
		elif a.begins_with("--tear-at="):
			var at := float(a.substr(10))  # test aid: fire one texture tear at T seconds
			get_tree().create_timer(at).timeout.connect(func(): skin_fx.tear_now(4.0))
		elif a.begins_with("--theme="):
			Cfg.read_only = true  # test aid: try a theme without saving anything
			Cfg.data["theme"] = a.substr(8)
			Look.use(a.substr(8))
			if Look.font_choice("body") != "":
				Cfg.data["font"] = Look.font_choice("body")
			if Look.font_choice("heading") != "":
				Cfg.data["heading_font"] = Look.font_choice("heading")
		elif a.begins_with("--layout="):
			Cfg.read_only = true  # test aid: try a layout without saving anything
			Cfg.data["room_layout"] = a.substr(9)
			Cfg.data["free_v2"] = {}
			Cfg.data["free_migrated"] = true
		elif a == "--selftest-free":
			Cfg.read_only = true
			Cfg.data["room_layout"] = "free"
			Cfg.data["free_v2"] = {}
			Cfg.data["free_migrated"] = true
			selftest_free = true
		elif a.begins_with("--scroll="):
			auto_scroll = int(a.substr(9))  # test aid: scroll the page down this far, 2 s in
		elif a.begins_with("--inspect="):
			auto_inspect = a.substr(10)  # test aid: "room index:focus", opened 3 s in
	if not page in PAGES:
		page = "home"
	get_window().title = (_app_name() if OS.has_feature("template") else "Party & Quest Board for Claude") + (" (demo)" if demo else "")
	if DisplayServer.get_name() != "headless":
		get_window().min_size = FULL_MIN
	_codex_feed.threaded = true
	allowed = not Cfg.first_run or Cfg.read_only or demo or (DisplayServer.get_name() == "headless" and OS.get_environment("GRIND_FIRST") != "1")   # GRIND_FIRST: test_consent.gd
	Cfg.hold = not allowed
	if not allowed:   # a first start: letters that fit the screen's scaling (the setup lets you change it)
		Cfg.data["text_size"] = first_text(DisplayServer.screen_get_dpi())
	_build_ui()
	_build_card()
	mini = MiniView.new()
	mini.set_anchors_preset(Control.PRESET_FULL_RECT)
	mini.visible = false
	add_child(mini)
	mini.restore.connect(func(): _set_mini(false))
	mini.pick_style.connect(_mini_style)
	mini.menu.connect(func(at: Vector2): _mini_menu(Vector2i(at) + get_window().position))
	mini.open_tab.connect(func(sid: String):
		var back := mini.style
		_set_mini(false)
		_home_open_tab(sid)
		card_to_mini = back)  # closing that card drops you back into the same mini style
	sfx = preload("res://sfx.gd").new()
	add_child(sfx)
	page_fx = preload("res://pagefx.gd").new()  # page change wipe; clicks pass through
	page_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(page_fx)
	restore_fx = preload("res://restorefx.gd").new()  # "MP RESTORED" flash; clicks pass through
	restore_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(restore_fx)
	tour = preload("res://tour.gd").new()
	add_child(tour)
	tour.go_page.connect(func(p: String):
		if p != page or (town and town.visible):
			_show_page(p))
	tour.ended.connect(func():
		(home_view.get_parent() as ScrollContainer).scroll_vertical = 0
		Cfg.save_cfg())   # a settings file on disk = the tour has been seen
	tips = preload("res://tips.gd").new()
	tips.read_only = Cfg.read_only
	tips.visible = false
	add_child(tips)
	resized.connect(func(): tips.place.call_deferred())
	resized.connect(_keep_bar_room)
	get_tree().node_added.connect(_bar_room_for)
	tips.guide.connect(_open_guide)
	pace = preload("res://realm/pace.gd").new()
	pace.read_only = Cfg.read_only
	pace.visible = false
	add_child(pace)
	resized.connect(func(): pace.place.call_deferred())
	pace.changed.connect(func(_what: String):
		if _preset_true() and not Cfg.read_only:
			Cfg.save_cfg()
		for s in _awake_stages(true):
			s.refit()
		_settings_sync()
		if town and town.visible:
			town._say(pace.text()))
	updates = UpdatesView.new()
	updates.read_only = Cfg.read_only
	updates.run = _updates_run
	updates.ask = _comms_ask
	add_child(updates)
	closer = preload("res://lookcloser.gd").new()
	add_child(closer)
	closer.card_wanted.connect(func(s: String): _open_card(s, ""))
	replay = preload("res://replayview.gd").new()
	add_child(replay)
	guild_view.look_closer.connect(func(id: String): closer.open(id, battles.beasts))
	wizard = preload("res://wizard.gd").new()
	add_child(wizard)
	wizard.live.connect(_set_cfg)
	wizard.allow.connect(func():
		allowed = true
		_apply_settings())
	wizard.finished.connect(_wizard_done)
	wizard.connect_feed.connect(_connect_feed)
	if not allowed:
		get_tree().create_timer(0.8).timeout.connect(_wizard_start)
	skin_fx = LookFX.new()  # last child: drawn over everything, clicks pass through
	skin_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(skin_fx)
	_apply_settings()
	if demo:
		_make_demo()
		if pass2_test:
			_pass2_script()
	if not demo and allowed:
		_old_fights()
	_show_page(page)
	var eng := DrawEngine.at_start()
	_engine_bar(eng if eng != "" or preload("res://savefile.gd").old_used.is_empty() else "old")
	# Low-processor mode is off (project.godot): on the Vulkan renderer it spun a full CPU core on still pages
	# (tested 2026-11-21). The 30 fps cap keeps the cost down instead.


func _build_ui() -> void:
	ui_theme = Theme.new()
	theme = ui_theme
	Look.use(str(Cfg.data.get("theme", Look.DEFAULT)))
	skin_bg = LookBG.new()
	skin_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(skin_bg)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.add_theme_constant_override("separation", 6)
	for m in [[SIDE_LEFT, 12], [SIDE_TOP, 6], [SIDE_RIGHT, -12], [SIDE_BOTTOM, -8]]:   # a little air round everything
		box.set_offset(m[0], m[1])
	add_child(box)
	main_box = box
	header = Label.new()
	_size(header, "font_size", 20)
	header.add_theme_color_override("font_color", Look.col("title"))
	header.clip_text = true
	header.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var hrow := HFlowContainer.new()   # wraps: with giant letters in a small window it made every page wider than the window (2026-12-30)
	hrow.add_theme_constant_override("h_separation", 16)
	hrow.add_theme_constant_override("v_separation", 0)
	box.add_child(hrow)
	hrow.add_child(header)
	header.clip_text = false
	header.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	demo_badge = Label.new()
	demo_badge.text = " DEMO · pretend tabs "
	demo_badge.visible = demo
	demo_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	demo_badge.add_theme_color_override("font_color", Color("1A1206"))
	var dsb := StyleBoxFlat.new()
	dsb.bg_color = Color(GOLD)
	dsb.set_corner_radius_all(5)
	dsb.set_content_margin_all(3)
	demo_badge.add_theme_stylebox_override("normal", dsb)
	header.get_parent().add_child(demo_badge)
	sub = Label.new()
	sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_size(sub, "font_size", 13)
	sub.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	sub.clip_text = true
	sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hrow.add_child(sub)

	# Page buttons
	nav_row = HFlowContainer.new()   # a second row in a narrow window, instead of names too small to read (2026-12-24)
	nav_row.add_theme_constant_override("h_separation", 4)
	nav_row.add_theme_constant_override("v_separation", 4)
	box.add_child(nav_row)
	for p in PAGES:
		var b := Button.new()
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = "Drag onto another page button to swap them"
		b.pressed.connect(_show_page.bind(p))
		b.set_drag_forwarding(_nav_drag.bind(p, b), _nav_can_drop, _nav_drop.bind(p))
		nav_row.add_child(b)
		nav[p] = b
	_label_nav()
	nav_row.resized.connect(func(): _fit_nav.call_deferred())
	# Mini mode (2026-11-28): not a page, a smaller window
	var mb := Button.new()
	mini_btn = mb
	mb.text = "Mini"
	mb.focus_mode = Control.FOCUS_NONE
	mb.tooltip_text = "M: toggle Mini. Tab: next layout. 1–4: List, Scene, Dock, Strip."
	mb.pressed.connect(_mini_toggle)
	var pair := HBoxContainer.new()   # together, so the little arrow never wraps onto a line of its own
	pair.add_theme_constant_override("separation", 2)
	hrow.add_child(pair)   # in the header, where there is room: at the usual size it took a row of its own
	pair.add_child(mb)
	var mb2 := Button.new()
	mb2.text = "▾"
	mb2.focus_mode = Control.FOCUS_NONE
	mb2.tooltip_text = "Choose a mini style"
	mb2.pressed.connect(func(): _mini_menu(Vector2i(mb2.get_screen_position() + Vector2(-240, mb2.size.y + 4)) if not get_viewport().gui_embed_subwindows else Vector2i(mb2.global_position + Vector2(-260, mb2.size.y + 4))))
	pair.add_child(mb2)

	# Home page
	# Home: a drawn dashboard (homeview.gd) in a scroll box
	home_view = HomeView.new()
	page_nodes["home"] = _dash_page(box, home_view)
	# The number tiles: a panel each, or one bar. The button sits before Lock all.
	var jt := Button.new()
	jt.focus_mode = Control.FOCUS_NONE
	jt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_size(jt, "font_size", 12)
	var jt_label := func():
		var on := bool(home_view.call("tiles_joined"))
		jt.text = "Split tiles" if on else "Join tiles"
		jt.tooltip_text = "Split the number bar: each tile becomes its own panel you can move, resize and lock." if on 			else "Join the number tiles into one bar that moves as one piece."
	jt.pressed.connect(func(): home_view.call("join_tiles", not bool(home_view.call("tiles_joined"))))
	_min_buttons(page_nodes["home"], home_view)
	home_view.connect("layout_changed", jt_label)
	jt_label.call()
	var hbar: Node = page_nodes["home"].get_child(0)
	hbar.add_child(jt)
	_layout_tool(jt)
	hbar.move_child(jt, 1)
	home_view.open_tab.connect(_home_open_tab)
	home_view.open_page.connect(func(p: String):
		if p == "updates":
			updates.open()
		else:
			_show_page(p))
	home_view.dismiss_early.connect(_dismiss_early)
	home_view.dismiss_haul.connect(func():
		guild_view.call("dismiss_haul")
		_refresh())
	home_view.ai_reset.connect(_reset_menu_open)

	# Battles page
	# One room per open tab, two to a row; scrolls when they don't fit
	var bpage := VBoxContainer.new()
	bpage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bpage.add_theme_constant_override("separation", 6)
	box.add_child(bpage)
	page_nodes["battles"] = bpage
	room_bar = HFlowContainer.new()
	room_bar.add_theme_constant_override("h_separation", 6)
	room_bar.add_theme_constant_override("v_separation", 4)
	bpage.add_child(room_bar)
	room_hint = Label.new()
	room_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # wraps, so it never widens the page
	room_hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.5))
	bpage.add_child(room_hint)
	var battles := SmoothScroll.new()
	battles.size_flags_vertical = Control.SIZE_EXPAND_FILL
	battles.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	bpage.add_child(battles)
	battles_scroll = battles
	grid = GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var holder := VBoxContainer.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	battles.add_child(holder)
	no_tabs = Label.new()   # a page without rooms says what to do next
	no_tabs.text = "No chats open right now.\n\nOpen a new Claude Code tab and send it a message: its fight starts here.\nNothing happens? Settings › Files & tools › Check my setup."
	no_tabs.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	no_tabs.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	no_tabs.custom_minimum_size.y = 220.0
	no_tabs.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	no_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	no_tabs.visible = false
	_size(no_tabs, "font_size", 16)
	holder.add_child(no_tabs)
	holder.add_child(grid)
	# Free layout: rooms sit where you drag them
	free_canvas = Control.new()
	free_canvas.mouse_filter = Control.MOUSE_FILTER_PASS
	holder.add_child(free_canvas)
	# Re-fit the rooms as soon as the window is resized, not on the next refresh
	battles.resized.connect(func(): if page == "battles": _refresh.call_deferred())

	# Usage page
	usage_view = UsageView.new()
	page_nodes["usage"] = _dash_page(box, usage_view)
	_min_buttons(page_nodes["usage"], usage_view)
	usage_view.act.connect(_usage_meta)

	# Board page, laid out like the Hub's Gate in board: Poison, Doom and the top 5 on top, then one card per tab
	# (Next, top 3 main quests, 3 quick knock-outs) in a grid, then the PlainBoard lanes. One scroll for all.
	# Makeover 2026-12-03: movable panels (dash.gd) in the layout picked in Settings › Board page. The old text
	# blocks below stay in the code, hidden.
	board_view = BoardView.new()
	page_nodes["board"] = _dash_page(box, board_view)
	# Minimize all / Expand all; each panel also has its arrow box, a right-click on its title,
	# and ↑ / ↓ while the mouse is over it
	_min_buttons(page_nodes["board"], board_view)
	var bbox := VBoxContainer.new()
	bbox.visible = false
	page_nodes["board"].add_child(bbox)
	board_top = _rich(true)
	bbox.add_child(board_top)
	board_grid = GridContainer.new()
	board_grid.columns = 2
	board_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board_grid.add_theme_constant_override("h_separation", 8)
	board_grid.add_theme_constant_override("v_separation", 8)
	bbox.add_child(board_grid)
	board_lanes = _rich(true)
	bbox.add_child(board_lanes)
	board_top.visible = false
	board_grid.visible = false
	board_lanes.visible = false
	board_view.open_tab_named.connect(_board_open_tab)
	# "Clear my plate" (2026-12-24, user pick C): what waits on you, one at a time, over the Board
	plate_view = PlateView.new()
	plate_view.read_only = Cfg.read_only
	plate_view.visible = false
	page_nodes["board"].add_child(plate_view)
	plate_view.closed.connect(_plate_show.bind(false))
	plate_view.answered.connect(_plate_answered)
	plate_view.open_tab.connect(_board_open_tab)
	plate_view.ask.connect(func(p: String, sys: String, out: String): _comms_ask("claude", p, sys, out))
	plate_view.is_open = func(tab: String) -> bool: return _board_sid(tab) != ""
	plate_view.savepoint = func(tab: String) -> String:
		var dir := str(plate_view.folders.get(tab, ""))
		if dir == "":
			return ""
		for d in DirAccess.get_directories_at(home + "/savepoints"):   # named after the folder, letter case varies
			if str(d).to_lower() == _slug(dir):
				return home + "/savepoints/" + d + "/latest.md"
		return ""
	board_view.plate_opened.connect(_plate_show.bind(true))
	board_view.legend_toggled.connect(func(show): _set_cfg("board_legend", show))
	own_bar = VBoxContainer.new()
	own_bar.visible = false
	page_nodes["board"].add_child(own_bar)
	page_nodes["board"].move_child(own_bar, 0)

	# Guild page (was Party; 2026-12-03): movable panels: the party, sprites in use, loot shelf, crafting, dice tray.
	# The old text page stays in the code, hidden.
	guild_view = GuildView.new()
	page_nodes["party"] = _dash_page(box, guild_view)
	guild_view.armory_act.connect(_armory_act)
	guild_view.rebirth.connect(_rebirth)
	guild_view.hero_set.connect(func(key: String, val: String): _set_cfg(key, val))
	_min_buttons(page_nodes["party"], guild_view)
	# Three tabs (2026-12-24), and the quick jumps for the panels of the one you're on
	guild_view.tab = str(Cfg.data.get("guild_tab", "party")) if GuildView.tab_panels(str(Cfg.data.get("guild_tab", "party")))[0] != "party" else "party"
	guild_bar = HFlowContainer.new()
	guild_bar.add_theme_constant_override("h_separation", 6)
	guild_bar.add_theme_constant_override("v_separation", 4)
	page_nodes["party"].add_child(guild_bar)
	page_nodes["party"].move_child(guild_bar, 0)
	_guild_tabs()
	guild_view.tab_changed.connect(_guild_tabs)
	party_text = _rich(false)
	party_text.visible = false
	page_nodes["party"].add_child(party_text)

	# Tavern page: hand-offs between the AIs (2026-12-24)
	tavern_view = CommsView.new()
	tavern_view.read_only = Cfg.read_only
	tavern_view.ask = _comms_ask
	tavern_view.crew_calls = {"projects": _crew_projects, "ideas": _crew_ideas, "spare": _crew_spare, "run": _crew_run, "targets": _crew_targets, "ask": _comms_ask, "board": _comms_board, "specials": _crew_specials, "gpt_models": _gpt_models, "skill": _crew_skill}
	tavern_view.board_text = _comms_board
	tavern_view.ask_logs = _comms_logs
	tavern_view.inbox_of = _inbox_of
	tavern_view.covered = func() -> bool: return tour.visible or wizard.visible or (card != null and card.visible) or not get_viewport().get_embedded_subwindows().is_empty()
	tavern_view.open_tab.connect(_home_open_tab)
	tavern_view.go_page.connect(func(p: String):
		if p == "report":
			_report()
		else:
			_show_page(p))
	page_nodes["tavern"] = tavern_view
	box.add_child(tavern_view)
	get_window().files_dropped.connect(func(files: PackedStringArray):
		if page == "tavern" and not mini_on:
			tavern_view.review_add(files))
	tavern_view.open_file.connect(func(p: String):
		if Cfg.local_absolute(p) and FileAccess.file_exists(p):
			Cfg.open(p))

	# Map page: one tab's lot-map ring, large, with its feed
	var mbox := VBoxContainer.new()
	mbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(mbox)
	page_nodes["map"] = mbox
	map_chips = HFlowContainer.new()
	map_chips.add_theme_constant_override("h_separation", 10)  # more room between the tab buttons
	map_chips.add_theme_constant_override("v_separation", 8)
	mbox.add_child(map_chips)
	map_view = MapView.new()
	map_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mbox.add_child(map_view)
	world_view = WorldView.new()
	world_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	world_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mbox.add_child(world_view)
	if str(Cfg.data.get("map_start", "world")) == "ring":
		map_pick = ""
	world_view.go.connect(func(what: String, f: Dictionary):
		if what == "ring":
			_pick_map(str(f.get("tab", f.get("name", ""))))
		elif what == "card":
			_home_open_tab(str(f.get("sid", "")))
		else:
			_show_page("board"))

	# Settings page
	# (2026-12-24) The search box and the categories stay put; only the options scroll
	var spanel := PanelContainer.new()
	spanel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(spanel)
	page_nodes["settings"] = spanel
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 10)
	spanel.add_child(sv)
	set_top = HFlowContainer.new()
	set_top.add_theme_constant_override("h_separation", 12)
	set_top.add_theme_constant_override("v_separation", 6)
	sv.add_child(set_top)
	_build_preview()
	set_preview_bar = Button.new()
	set_preview_bar.flat = true
	set_preview_bar.focus_mode = Control.FOCUS_ALL
	set_preview_bar.alignment = HORIZONTAL_ALIGNMENT_LEFT
	set_preview_bar.tooltip_text = "Fold the preview away, or open it"
	_size(set_preview_bar, "font_size", 12)
	set_preview_bar.pressed.connect(func():
		Cfg.data["preview_min"] = not bool(Cfg.data.get("preview_min", false))
		Cfg.save_cfg()
		_filter_settings())
	sv.add_child(set_preview_bar)
	sv.add_child(set_preview)
	set_body = BoxContainer.new()
	set_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	set_body.add_theme_constant_override("separation", 12)
	sv.add_child(set_body)
	set_side = HFlowContainer.new()
	set_side.add_theme_constant_override("h_separation", 6)
	set_side.add_theme_constant_override("v_separation", 6)
	set_body.add_child(set_side)
	var sscroll := SmoothScroll.new()
	sscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sscroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	set_body.add_child(sscroll)
	settings_box = VBoxContainer.new()
	settings_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sscroll.add_child(settings_box)
	_build_settings()
	spanel.resized.connect(func():
		if _set_cols_for(size.x) != _set_ncols and page == "settings":
			_build_settings.call_deferred())


## Minimize all / Expand all on a page bar (Board, Guild; user 2026-12-03). Each panel also has its arrow box,
## a right-click on its title, and ↑ / ↓ while the mouse is over it.
func _min_buttons(pg: Node, view: Control) -> void:
	var bar: Node = pg.get_child(0)
	var at := 1
	for mb2 in [["Minimize all", true, "Fold every panel down to its title bar."], ["Expand all", false, "Open every panel."]]:
		var b2 := Button.new()
		b2.text = mb2[0]
		b2.tooltip_text = mb2[2]
		b2.focus_mode = Control.FOCUS_NONE
		b2.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_size(b2, "font_size", 12)
		b2.pressed.connect(func(): view.call("set_min_all", mb2[1]))
		bar.add_child(b2)
		_layout_tool(b2)
		bar.move_child(b2, at)
		at += 1
	var hint := bar.get_child(0) as Label
	hint.text = "Drag a title to move · edges resize · arrow box or ↑ ↓ minimizes"
	hint.tooltip_text += "
Minimize a panel to its title bar: click the arrow box next to the padlock, right-click its title,
or hover it and press ↑ (↓ opens it again). Minimize all / Expand all do every panel."


## A page of movable panels (Home, Usage): a slim bar (how-to, Lock all, Unlock all, Reset all, Undo) over a
## scroll box holding the drawn view (dash.gd). Returns the page.
func _dash_page(box: VBoxContainer, view: Control) -> Control:
	var pg := VBoxContainer.new()
	pg.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pg.add_theme_constant_override("separation", 4)
	box.add_child(pg)
	var bar := HFlowContainer.new()   # wraps: as one line it held the whole page wider than a narrow window
	bar.add_theme_constant_override("h_separation", 6)
	bar.add_theme_constant_override("v_separation", 4)
	pg.add_child(bar)
	var hint := Label.new()
	hint.text = "Drag a title to move · right edge resizes · padlock locks"
	hint.tooltip_text = "Drag a panel's title to move it. Drag its right edge to make it wider or narrower.
On list panels, drag the bottom edge to set the height (double-click it: automatic again).
Double-click a title to fill the width (again: back). The padlock at its top right locks it in place."
	hint.mouse_filter = Control.MOUSE_FILTER_PASS
	# One line cut with "…": wrapping plus clipping gave the label no height, so it never showed (fixed 2026-12-24)
	hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hint.custom_minimum_size.x = 40.0
	hint.clip_text = true
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.45))
	_size(hint, "font_size", 11)
	bar.add_child(hint)
	var scroll: SmoothScroll = SmoothScroll.new()
	scroll.scrolled.connect(func(): view.call("scrolled"))
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pg.add_child(scroll)
	scroll.add_child(view)  # its _ready sets its dash key
	var key := str(view.get("dash_key"))
	for b in [["Lock all", func(): view.call("lock_all", true), "Lock every panel where it is."],
			["Unlock all", func(): view.call("lock_all", false), ""],
			["Reset all", func(): view.call("reset_all"), "Every unlocked panel goes back to its default spot. Locked ones stay. Undo brings your layout back."],
			["Tidy up", func(): view.call("tidy"), "Close the gaps: cards side by side fill the row and share a height. Undo brings it back."],
			["Undo", func(): view.call("undo"), "Undo the last move, resize, lock or reset."]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.focus_mode = Control.FOCUS_NONE
		btn.tooltip_text = b[2]
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_size(btn, "font_size", 12)
		btn.pressed.connect(b[1])
		bar.add_child(btn)
		_layout_tool(btn)
		if b[0] == "Undo":
			btn.disabled = true
			dash_undo[key] = btn
	view.connect("layout_changed", func(): (dash_undo[key] as Button).disabled = not bool(view.call("can_undo")))
	_layout_tool(hint)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(gap)
	var lay := Button.new()
	lay.text = "Layout"
	lay.toggle_mode = true
	lay.focus_mode = Control.FOCUS_NONE
	lay.tooltip_text = "Move, resize, fold and lock the panels of this page. Dragging a panel's title works any time."
	_size(lay, "font_size", 12)
	lay.toggled.connect(func(on: bool):
		gap.visible = not on
		for c in bar.get_children():
			if c.has_meta("layout"):
				c.visible = on)
	bar.add_child(lay)
	return pg


## The layout tools of a page wait behind its Layout button (2026-12-30): they took two rows above everything a newcomer looks for.
func _layout_tool(c: Control) -> void:
	c.set_meta("layout", true)
	c.visible = false


## Page change animation (setting page_fx; user 2026-12-02: three kinds plus Off).
## Wipe pulls a themed curtain back across the new page, Gate opens it from the center inside a gold ring,
## Fade fades it in.
func _page_anim(p: String, dir: int) -> void:
	var mode := str(Cfg.data.get("page_fx", "wipe")) if not bool(Cfg.data.get("calm", false)) else "off"
	var node: Control = page_nodes[p]
	if node == null:
		return
	if _fade_tw and _fade_tw.is_valid():
		_fade_tw.kill()
	node.modulate.a = 1.0  # in case a fade was cut short by another page flip
	if mode == "off":
		return
	if mode == "fade":
		node.modulate.a = 0.0
		_fade_tw = create_tween()
		_fade_tw.tween_property(node, "modulate:a", 1.0, 1.2)  # slow and soft
		return
	# Wipe and Gate: wait one frame so the new page has its real size before measuring it
	await get_tree().process_frame
	if page == p and node.visible:
		page_fx.call("play", node.get_global_rect(), dir, mode)


## Pages you've switched off (Settings > Window) stay in the order but have no button.
func _page_on(p: String) -> bool:
	if Veil.on and p in ["usage", "tavern"]:
		return false   # Streamer mode: numbers and messages stay off screen
	return bool(Cfg.data.get({"party": "guild_page", "tavern": "tavern_page"}.get(p, ""), true))


func _pages_on() -> Array:
	return PAGES.filter(_page_on)


func _show_page(p: String) -> void:
	_leave_town()
	if not _page_on(p):
		p = "home"
	if card != null and card.visible and p != "battles":
		_close_card()
	var flip := p != page and Engine.get_process_frames() > 30
	if sfx and flip:
		sfx.call("play", "click", false, "")
	var dir := signi(PAGES.find(p) - PAGES.find(page))
	page = p
	if flip:
		_page_anim(p, dir)
	for k in PAGES:
		page_nodes[k].visible = k == p
		nav[k].button_pressed = k == p
		if k == p:
			nav[k].add_theme_color_override("font_color", Color(GOLD))
			nav[k].add_theme_color_override("font_pressed_color", Color(GOLD))
			nav[k].add_theme_color_override("font_hover_pressed_color", Color(GOLD))
		else:
			nav[k].remove_theme_color_override("font_color")
			nav[k].remove_theme_color_override("font_pressed_color")
			nav[k].remove_theme_color_override("font_hover_pressed_color")
	# Rooms only animate while the Battles page shows. (A 10 fps cap on still pages cost MORE CPU, 51% vs 15%
	# of a core, as Godot's frame limiter waits busily; tested 2026-11-21. All pages stay at the 30 fps cap.)
	for room in rooms:
		room.set_process(p == "battles" and room.visible)
	map_view.set_process(p == "map" and map_pick != "\u0001")
	world_view.set_process(p == "map" and map_pick == "\u0001")
	home_view.set_process(p == "home")
	_refresh()


func _unhandled_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey) or not ev.pressed or ev.echo:
		return
	if ev.keycode == KEY_F8:
		_set_cfg("streamer", not bool(Cfg.data.get("streamer", false)))
		return
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	if card.visible and ev.keycode == KEY_ESCAPE:
		_close_card()
		return
	if ev.keycode == KEY_M and not ev.ctrl_pressed:
		_mini_toggle()   # M: full window <-> the mini style you used last
		return
	if mini_on:
		match ev.keycode:
			KEY_ESCAPE, KEY_N:
				_set_mini(false)
			KEY_TAB, KEY_RIGHT, KEY_DOWN:
				_mini_style(MiniView.STYLES[(MiniView.STYLES.find(mini.style) + (MiniView.STYLES.size() - 1 if ev.shift_pressed else 1)) % MiniView.STYLES.size()])
			KEY_LEFT, KEY_UP:
				_mini_style(MiniView.STYLES[(MiniView.STYLES.find(mini.style) + MiniView.STYLES.size() - 1) % MiniView.STYLES.size()])
			KEY_1, KEY_2, KEY_3, KEY_4:
				_mini_style(MiniView.STYLES[ev.keycode - KEY_1])
		return  # page keys do nothing in mini mode
	if page == "battles" and ev.keycode == KEY_Z and ev.ctrl_pressed:
		_free_undo()
		return
	var shown := _pages_on()
	var i := shown.find(page)
	# Number keys follow the page order shown on the buttons
	var num := -1
	if ev.keycode >= KEY_1 and ev.keycode <= KEY_9:
		num = ev.keycode - KEY_1
	elif ev.keycode >= KEY_KP_1 and ev.keycode <= KEY_KP_9:
		num = ev.keycode - KEY_KP_1
	if num >= 0:
		if num < shown.size():
			_show_page(shown[num])
		return
	match ev.keycode:
		KEY_TAB, KEY_RIGHT:
			_show_page(shown[(i + 1) % shown.size()])
		KEY_LEFT:
			_show_page(shown[(i + shown.size() - 1) % shown.size()])


## Full speed while you're using the window; a calmer 30 when you aren't touching it, so it stays light beside your work.
var _awake_until := 2.0


func _input(ev: InputEvent) -> void:
	if ev is InputEventMouse or ev is InputEventKey:
		_awake_until = elapsed + 1.5
		_pace_frames()


## Frames a second: the active limit while you use the window, the resting one when you don't, ten when it is minimized (nobody sees it,
## and Godot counts at most 0.13 s a frame, so any slower and timers and alerts would run late). Only the light engine rests below 30:
## with Vulkan the driver spins while it waits, and minimized at 10 cost 6.6% of the PC instead of 1.5% (measured 2026-12-30).
const MINIMIZED_FPS := 10
func _pace_frames() -> void:
	var top := int(Cfg.data.get("fps", 60))
	if elapsed > _awake_until:
		top = mini(top, int(Cfg.data.get("idle_fps", 30)) if DrawEngine.light() else 30)
		if _minimized() and DrawEngine.light():
			top = MINIMIZED_FPS
	if Engine.max_fps != top:
		Engine.max_fps = top


var _drawing_asleep := false
var pretend_minimized := false   # for tests


## Without a screen (every test run) Godot calls the window minimized. That must not put GRIND to sleep.
func _minimized() -> bool:
	return pretend_minimized or (DisplayServer.get_name() != "headless" and get_window().mode == Window.MODE_MINIMIZED)


func _process(delta: float) -> void:
	elapsed += delta
	var sleep_now: bool = bool(Cfg.data.get("sleep_hidden", false)) and _minimized()
	if sleep_now != _drawing_asleep:
		_drawing_asleep = sleep_now
		RenderingServer.render_loop_enabled = not sleep_now
		if not sleep_now:
			_pace_frames()
	if sleep_now:
		# A real sleep, eight looks a second. Off by default: with nothing drawn, a thread of the engine or driver spins, a whole core, four times
		# what the drawing itself cost (measured 2026-12-29). Every time: a setting saved meanwhile puts the limit back.
		Engine.max_fps = 0
		OS.delay_msec(120)   # not longer: Godot counts at most 0.13 s a frame, and every timer and alert would run slow
		poll_t += delta
		if poll_t >= POLL_S:
			poll_t = 0.0
			_refresh()
		if log_path != "" and run_s > 0.0 and elapsed >= run_s:   # a measured run ends on time, minimized or not
			_write_report()
			get_tree().quit()
		return
	if mini_on:
		_mini_turns(delta)
	if Engine.max_fps != 0:   # 0: a test that wants every frame it can get
		_pace_frames()
	poll_t += delta
	_stage_t += delta
	if _stage_t >= 0.2:   # soon after a scroll, not only once a refresh
		_stage_t = 0.0
		_share_stages()
	if _wants_3d() or (town and town.visible and "stage" in town):
		pace.frame(delta, _awake_stages())
	if demo:
		_tick_demo()
	if poll_t >= POLL_S:
		poll_t = 0.0
		_refresh()
	if auto_scroll >= 0 and elapsed >= 2.0:
		var sc: Variant = settings_box.get_parent() if page == "settings" else (page_nodes[page] if page_nodes[page] is ScrollContainer else battles_scroll)
		(sc as ScrollContainer).scroll_vertical = auto_scroll
		auto_scroll = -1
	if doctor_cli and elapsed >= 2.0:
		doctor_cli = false
		for row in _doctor_rows():
			print("%s  %s: %s" % [{"ok": "OK  ", "warn": "WARN", "bad": "FAIL"}[row[0]], row[1], row[2]])
		get_tree().quit()
	if selftest_free and elapsed >= 3.0:
		selftest_free = false
		_selftest_free()
	if auto_inspect != "" and elapsed >= 3.0:
		var parts := auto_inspect.split(":")
		auto_inspect = ""
		var ri := int(parts[0])
		if ri < rooms.size():
			_open_card(rooms[ri]._who, parts[1] if parts.size() > 1 else "")
	if log_path != "":
		fps_samples.append(Engine.get_frames_per_second())
		if run_s > 0.0 and elapsed >= run_s:
			_write_report()
			get_tree().quit()


func _now_ms() -> float:
	return Time.get_unix_time_from_system() * 1000.0


func _read_json(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var txt := f.get_as_text()
	f.close()
	# Another program may be half way through rewriting the file: use the last good copy instead of dropping the tab
	# for a second (and logging an error, 6 times on 2026-12-24)
	var j := JSON.new()
	if j.parse(txt) != OK:
		return _json_kept.get(path)
	if path.contains("/sessions/") or path.contains("/tabs/"):
		if _json_kept.size() > 200:
			_json_kept.clear()
		_json_kept[path] = j.data
	return j.data


var _json_kept := {}


var battles: BattleLog = BattleLog.new()   # after-battle reports (2026-12-24)
var _codex_feed: RefCounted = preload("res://codexfeed.gd").new()


## Open tabs: interactive sessions whose process still runs. Each one is joined with its feed when it has one.
func _load_tabs() -> Array:
	var out: Array = []
	var dir := DirAccess.open(home + "/sessions")
	if dir == null:
		return out
	var now := _now_ms()
	for fname in dir.get_files():
		if not fname.ends_with(".json"):
			continue
		var s: Dictionary = Shape.file(_read_json(home + "/sessions/" + fname), Shape.SESSION)
		# "bg": a chat that runs on in the background (Claude Code's agent view). It works like any tab, so it counts as one.
		var bg: bool = s.get("kind", "") == "bg" and (s.get("status", "") == "busy" or now - _num(s.get("statusUpdatedAt")) < 43200000.0)
		if s.get("kind", "") != "interactive" and not bg:
			continue
		if str(s.get("entrypoint", "")).begins_with("sdk"):
			continue   # started by a program, not a tab of yours: a crew's agent or a Comms question (2026-12-25)
		if not _alive(int(s.get("pid", 0))):
			continue
		var sid: String = s["sessionId"]
		if sid == "":
			continue
		var feed: Variant = _read_json(home + "/hud/party-window/tabs/" + sid + ".json")
		var tab: Dictionary = {}
		if feed is Dictionary:
			feed = Shape.file(feed, Shape.TAB)
			if not feed["turn"].has("startedAt"):
				feed["turn"] = {}
			tab = feed.duplicate()
			var turn: Variant = feed.get("turn")
			tab["turn"] = turn if turn is Dictionary else {}
			if not tab["turn"].is_empty():
				tab["size"] = _fight_size(tab["turn"], now)
			var v: Variant = feed.get("vitals")
			if not (v is Dictionary and v.get("hp") != null):
				# The stand-alone feed keeps the status line's numbers in a file of their own (2026-12-25)
				var vf: Variant = _read_json(home + "/hud/party-window/vitals/" + sid + ".json")
				if vf is Dictionary:
					v = Shape.file(vf, Shape.TAB["vitals"])
					tab["vitals"] = v
			if v is Dictionary and v.get("hp") != null:
				tab["hp"] = _num(v["hp"])
		else:
			# A tab opened before the mod update: name it from its folder, state from the session file
			var cwd: String = str(s.get("cwd", "")).replace("\\", "/").trim_suffix("/")
			tab = {"name": gate_names.get(cwd.to_lower(), cwd.get_file()), "nofeed": true, "turn": {}}
		tab["name"] = _known_name(str(tab["name"]), str(tab.get("cwd", s.get("cwd", ""))))
		tab["sessionId"] = sid
		if bg:
			tab["bg"] = true
		tab["home"] = str(s.get("cwd", "")).to_lower()
		tab["stoppedAt"] = _num(s.get("statusUpdatedAt"))
		tab["openedAt"] = _num(s.get("startedAt"))  # the Radar page lists tabs in the order they opened
		# Real prompt-cache state, written by statusline.js (2026-11-30)
		var pc: Variant = _read_json(home + "/hud/party-window/cache/" + sid + ".json")
		if pc is Dictionary:
			pc = Shape.file(pc, Shape.CACHE)
			tab["cache"] = pc
		# Needs you: notify.js drops a marker while a permission prompt or question waits (at > 0)
		var nm: Variant = _read_json(home + "/hud/needs-you/" + sid + ".json")
		tab["needsAt"] = _num(nm.get("at")) if nm is Dictionary else 0.0
		tab["questionCode"] = nm.get("code", "") if nm is Dictionary and nm.get("src") == "grind-feed" and nm.get("code") is String else ""
		tab["state"] = "working" if s.get("status", "") == "busy" else "waiting"
		if tab["state"] == "waiting" and pc is Dictionary:
			tab["cold"] = _cold_text(pc, now)
		if tab["state"] == "waiting":
			tab["waitMs"] = now - float(s.get("statusUpdatedAt", now))
		out.append(tab)
	# The window a background chat came from still lists its old copy, stopped at the moment the chat moved: that's one chat, not two
	for b in out.filter(func(t): return t.get("bg", false)):
		out = out.filter(func(t): return t.get("bg", false) or t["home"] != b["home"] or t["state"] != "waiting" or absf(float(t["stoppedAt"]) - float(b["openedAt"])) > 60000.0)
	# ChatGPT desktop's Work/Codex chats join as rooms of their own (2026-12-21)
	if bool(Cfg.data.get("ai_rooms", true)) and allowed:
		for g in _codex_feed.tabs(_codex_dir(), now, float(Cfg.data.get("ai_rooms_min", 30)) * 60000.0):
			var gt: Dictionary = (g as Dictionary).duplicate()
			if not (gt["turn"] as Dictionary).is_empty():
				gt["size"] = _fight_size(gt["turn"], now)
			out.append(gt)
	# Working tabs first, then the most recently active
	out.sort_custom(func(a, b):
		if a["state"] != b["state"]:
			return a["state"] == "working"
		return float(a.get("waitMs", 0)) < float(b.get("waitMs", 0)))
	return out


## "A reply re-sends 288k tokens (≈9% MP)" for a resting tab whose cache went cold, or is about to; "" when it's cheap.
## The big chat that goes cold next, for the header on every page, and one flash of the taskbar button per pause
##.
## Measured that day: 63 such replies in 14 days had reloaded 26M tokens. Reloading costs 40x a warm read (Opus 5.6).
var _cold_told := {}     # session -> the expiry it was told about


func _going_cold(tabs: Array) -> String:
	var floor_k := float(Cfg.data.get("cold_warn", 100))
	if floor_k <= 0.0 or not bool(Cfg.data.get("cold_ping", true)):
		return ""
	var best := {}
	for t in tabs:
		var pc: Variant = t.get("cache")
		if t["state"] != "waiting" or not (pc is Dictionary):
			continue
		var h := BattleLog.reheat(pc, _now_ms())
		if h.is_empty() or h["left"] <= 0.0 or h["left"] > 10.0 or h["tokens"] < maxf(200000.0, floor_k * 1000.0):
			continue
		var sid := str(t.get("sessionId", ""))
		if _cold_told.get(sid, 0.0) != _num(pc.get("expiresAt")):
			_cold_told[sid] = _num(pc.get("expiresAt"))
			if not Cfg.read_only:
				get_window().request_attention()
		if best.is_empty() or h["left"] < best["left"]:
			best = {"left": h["left"], "text": "%s goes cold in %dm (%s): reply or Gate out" % [t.get("name", "?"), ceili(h["left"]), BattleLog.tok(h["tokens"])]}
	return str(best.get("text", ""))


func _cold_text(pc: Dictionary, now: float) -> String:
	var floor_k := float(Cfg.data.get("cold_warn", 100))
	var h := BattleLog.reheat(pc, now)
	if floor_k <= 0.0 or h.is_empty() or h["tokens"] < floor_k * 1000.0 or h["left"] > CACHE_WARN_MIN:
		return ""
	var per := battles.tokens_per_mp()
	var cost := "%s tokens%s" % [BattleLog.tok(h["tokens"]), " (≈%d%% MP)" % maxi(1, roundi(h["tokens"] / per)) if per > 0.0 else ""]
	return "Cold: a reply re-sends " + cost if h["left"] <= 0.0 else "Goes cold in %dm, then a reply re-sends %s" % [ceili(h["left"]), cost]


## Claude Code removes sessions/<pid>.json when a tab closes; this catches files a crash left behind.
## Godot's own process check only sees processes it started, so ask Windows every 15 s.
## The question takes Windows about 0.2 s, so a thread asks it: on the main thread it froze the window every 15 s
## (2026-12-24).
var _pids: Dictionary = {}
var _pids_at := -1000.0
var _pids_job := -1
static var _stop := [false]   # closing: the thread below ends its tasklist instead of waiting for it
static var tasks_exe := OS.get_environment("SystemRoot").path_join("System32/tasklist.exe") if OS.has_environment("SystemRoot") else "tasklist"
var _pids_box: Array = []   # the thread's answer goes in here; it never touches this window, so closing can't clash with it


func _alive(pid: int) -> bool:
	if _pids_job >= 0 and WorkerThreadPool.is_task_completed(_pids_job):
		WorkerThreadPool.wait_for_task_completion(_pids_job)   # only tidies up
		_pids_job = -1
		if not _pids_box.is_empty():
			_pids = _pids_box[0]
	if _pids_job < 0 and elapsed - _pids_at >= 15.0:
		_pids_at = elapsed
		_pids_box = []
		_stop = [false]
		_pids_job = WorkerThreadPool.add_task(_ask_pids.bind(_pids_box, _stop))
	return _pids.is_empty() or _pids.has(pid)   # no answer yet: trust the session file


## Closing while a background job still runs would crash on the way out: wait for them (a fifth of a second at most).
## Closing the window. Quitting in the first moments of the 3D view, while the graphics driver still builds it, hung GRIND for good
## (QA 2026-12-30, Vulkan, 15 of 15 on a first start): the 3D rooms go first, and two pictures later the program does.
var _leaving := false


func _leave() -> void:
	if _leaving:
		return
	_leaving = true
	set_process(false)
	if town:
		town.visible = false
	for r in rooms:
		if is_instance_valid(r):
			r.visible = false
			r.set_process(false)
	for i in 3:
		await get_tree().process_frame
	get_tree().quit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_leave()


func _exit_tree() -> void:
	_stop[0] = true
	if _pids_job >= 0:
		WorkerThreadPool.wait_for_task_completion(_pids_job)
		_pids_job = -1
	_codex_feed.finish()
	if tavern_view:
		tavern_view.logs.finish()
		tavern_view.apps.finish()
	if replay:
		replay.finish()
	if _sum_job >= 0:
		WorkerThreadPool.wait_for_task_completion(_sum_job)
		_sum_job = -1


## Static on purpose: a thread inside one of this window's own methods locks the window, and then it can't be closed.
## It never waits for tasklist longer than 8 seconds, and not at all once GRIND closes: on a PC where tasklist got stuck, GRIND stayed
## behind for good as "not responding" (ChatGPT's run of .14, 2026-12-30).
static func _ask_pids(box: Array, stop: Array, exe := tasks_exe, args := PackedStringArray(["/FI", "IMAGENAME eq claude.exe", "/FO", "CSV", "/NH"])) -> void:
	var got := {}
	var p := OS.execute_with_pipe(exe, args, false)
	if not p.is_empty():
		var said := PackedByteArray()
		var t0 := Time.get_ticks_msec()
		var on := true
		while on:
			on = OS.is_process_running(p["pid"])   # asked before reading, so nothing said at the very end is missed
			while true:
				var part: PackedByteArray = p["stdio"].get_buffer(4096)
				if part.is_empty():
					break
				said.append_array(part)
			if on and (stop[0] or Time.get_ticks_msec() - t0 > 8000):
				OS.kill(p["pid"])
				said.clear()
				break
			if on:
				OS.delay_msec(15)
		p["stdio"].close()
		p["stderr"].close()
		for line in said.get_string_from_ascii().split("\n"):
			var cols := line.split("\",\"")
			if cols.size() > 1 and cols[1].is_valid_int():
				got[int(cols[1])] = true
	box.append(got)


var replay: Control            # a finished fight again (replayview.gd)


func _open_replay(r: Dictionary) -> void:
	if r.is_empty() or str(r.get("ai", "claude")) != "claude":
		return
	if card and card.visible:
		card_to_mini = ""
		_close_card()
	replay.open(r, _find_chat(str(r["sid"])))


## The helpers of a tab's running or last fight, read in a thread and kept for a few seconds (tabcard.gd shows them).
var _sum_got := {}      # key -> [read at, data]
var _sum_job := -1
var _sum_new: Variant = null


func _summons_for(d: Dictionary, rep: Dictionary, sid := "") -> Dictionary:
	if d.has("ai") or demo:
		return {}
	if _sum_new is Array:
		if _sum_got.size() > 40:
			_sum_got.clear()
		_sum_got[_sum_new[0]] = [elapsed, _sum_new[1]]
		_sum_new = null
	var turn: Dictionary = d.get("turn", {}) if d.get("turn") is Dictionary else {}
	var fight: bool = d.get("state", "") == "working" and _num(turn.get("startedAt")) > 0.0
	if not fight and rep.is_empty():
		return {}
	var a := _num(turn.get("startedAt")) if fight else float(rep["start"])
	var b := _now_ms() if fight else float(rep["end"])
	var key := "%s|%d|%s" % [sid if sid != "" else card_sid, int(a), fight]
	var have: Array = _sum_got.get(key, [])
	if _sum_job >= 0 and WorkerThreadPool.is_task_completed(_sum_job):
		WorkerThreadPool.wait_for_task_completion(_sum_job)
		_sum_job = -1
	if _sum_job < 0 and (have.is_empty() or (fight and elapsed - float(have[0]) > 6.0)):
		var path := _chat_path(d)
		if path != "":
			_sum_job = WorkerThreadPool.add_task(func(): set_deferred("_sum_new", [key, {"start": a, "end": b, "helpers": preload("res://replaydata.gd").helpers(path, a, b)}]))
	return have[1] if not have.is_empty() else {}


const UpdatesView := preload("res://updatesview.gd")
var pace: Control              # steps the 3D picture down when it's too much for this PC (realm/pace.gd)
var tips: Control              # one tip at a time, in the corner (tips.gd)
var no_tabs: Label
var demo_badge: Label          # "DEMO" beside the title, on every page
var updates: Control           # what changed in your AIs, and whether GRIND still fits (updatesview.gd)
var closer: Control            # the close-up of a hero or monster (lookcloser.gd)


## A click on a hero, a summon or the monster: a close-up. Anywhere else in the room: the tab's card.
func _room_clicked(session: String, focus: String) -> void:
	var id := ""
	var title := ""
	if focus == "replay":
		_open_replay(battles.last_for(session))
		return
	if focus == "" and session.begins_with("crew-"):
		_open_crew(session)
		return
	if focus.begins_with("s:"):
		id = focus.trim_prefix("s:")
	elif focus == "monster":
		for r in rooms:
			if r._who == session and r.visible:
				var size_name := str(r.data.get("size", "solo"))
				var mon: Dictionary = Monsters.for_prompt(r.quest, r.quest_name, size_name)
				id = str(mon.get("art", ""))
				title = str(mon["name"])
				var worn: Variant = Cfg.data.get("mon_skin", {}).get(size_name)
				if worn is String and worn != "" and Look.load_image("res://sprites/tonzoffun/%s.png" % worn) != null:
					id = worn
	elif focus != "":
		var pk := Look.hero_pick(focus)
		id = pk if pk != "" else focus
	if id == "" or Veil.on:
		_open_card(session, focus)   # drawn monsters have no sheet to look at
	else:
		closer.open(id, battles.beasts, session, title)


## ---- Battle view (2026-12-28): Classic rooms, or rooms that can also show 3D figures (realm/battle3d.gd) ----
## Nothing of the 3D part is loaded while the setting says Classic.

func _new_room() -> Control:
	var room: Control = (load("res://realm/battle3d.gd") if _wants_3d() else RoomScript).new()
	room.swap_rooms.connect(_swap_rooms)
	room.free_changed.connect(_free_changed)
	room.inspect.connect(_room_clicked)
	room.inspect.connect(func(sid: String, _focus: String): _live_pick = sid)
	room.lock_toggled.connect(_free_lock)
	room.reset_one.connect(_free_reset_one)
	room.maximize.connect(_free_max)
	room.drag_started.connect(_free_push_undo)
	room.bar_resize.connect(_bar_resize)
	if room.has_signal("to_town"):
		room.cover = replay
		room.to_town.connect(_open_town.bind("camp"))
	return room


## One product (2026-12-30): 2D and 3D are parts you install, not editions.
static func _app_name() -> String:
	return "GRIND"


static func _wants_3d() -> bool:
	return Packs.battles_3d()


## Town can be a lightweight destination list or a walkable square, independent of battles.
var town: Control


func _town_is_3d() -> bool:
	return Packs.town_3d()


func _town_hint() -> String:
	return "Walk through the town to the Guild, kitchen or forge." if _town_is_3d() else "Visit the town square for quick access to the Guild, Workshop and battles."


func _has_town() -> bool:
	return _town_is_3d() or ResourceLoader.exists("res://town2d.gd")


func _open_town(from := "") -> void:
	if not _has_town() or mini_on:
		return
	if town == null:
		town = load("res://realm/town3d.gd" if _town_is_3d() else "res://town2d.gd").new()
		town.guild = guild_view
		town.visible = false
		town.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		town.size_flags_vertical = Control.SIZE_EXPAND_FILL
		(page_nodes["home"] as Control).get_parent().add_child(town)
		town.leave.connect(func(to: String):
			_show_page({"": page, "guild": "party", "workshop": "party", "collection": "party"}.get(to, to))
			if to in ["guild", "workshop", "collection"]:
				guild_view.show_tab("party" if to == "guild" else to))
		town.open_tab.connect(_home_open_tab)
		town.to_battle.connect(func(sid: String):
			if sid != "":
				_live_pick = sid
			_show_page("battles"))
		town.dressed.connect(func():
			for room in rooms:
				room.apply_cfg())
	if card != null and card.visible:
		_close_card()
	if closer.visible:   # a close-up still open lay over the town and took its clicks (chaos seed 22422)
		closer.close()
	guild_view.set_model(_guild_model())
	for k in PAGES:
		page_nodes[k].visible = false
	town.visible = true
	town.apply_cfg()
	town.enter(from)
	_refresh()


func _leave_town() -> void:
	if town:
		town.visible = false


func _town_tabs(tabs: Array) -> Array:
	return tabs.map(func(x): return {"sid": str(x.get("sessionId", "")), "name": Veil.tab(str(x.get("name", ""))) if Veil.on else str(x.get("name", "")), "state": str(x.get("state", "")), "needsAt": _num(x.get("needsAt"))})


## The setting changed: every room is replaced where it stands and carries on with what the old one knew.
func _rooms_to_view() -> void:
	if rooms.is_empty() or ("live" in rooms[0]) == _wants_3d():
		return
	for i in rooms.size():
		var old: Control = rooms[i]
		var room := _new_room()
		var at := old.get_index()
		var where := old.get_parent()
		where.add_child(room)
		where.move_child(room, at)
		if room.has_method("adopt"):
			room.adopt(old)
		else:
			for k in ["t", "data", "_who", "_seen", "_seen_ready", "_party", "_party_known", "_last_hp", "_exp_key", "_exp_base", "_exp_gain", "quest", "quest_name", "report", "usual_ms", "live_tokens", "free_layout", "bar_layout", "locked", "fixed", "canvas_w", "_target"]:
				room.set(k, old.get(k))
		room.custom_minimum_size = old.custom_minimum_size
		room.position = old.position
		room.size = old.size
		room.visible = old.visible
		room.set_process(old.is_processing())
		where.remove_child(old)
		old.queue_free()
		rooms[i] = room


## The 3D scenes being drawn right now, or all there are.
func _awake_stages(all := false) -> Array:
	var out: Array = []
	for x in rooms + ([town] if town else []) + ([replay.room] if replay and replay.room else []):
		var s: Variant = x.get("stage")
		if s != null and is_instance_valid(s) and (all or s.awake):
			out.append(s)
	return out


var _live_pick := ""   # the room you clicked last
const STAGES := 8      # rooms drawn in 3D at the same time, at most
var _stage_t := 0.0


## Every fight and camp you can see is in 3D, up to STAGES: the one you clicked first, then fights, then camps, top down.
## (One room at a time until 2026-12-28: it could be a fight further down the page, so the page looked like Classic.)
## A room scrolled away keeps its scene, asleep, until another one needs the place.
func _share_stages() -> void:
	if not _wants_3d() or battles_scroll == null:
		return
	var most := clampi(int(_num(Cfg.data.get("rooms3d", STAGES))), 1, STAGES)
	if not battles_scroll.is_visible_in_tree():   # another page: nothing new, but a lower limit counts at once (chaos seed 5722)
		var on := 0
		for r in rooms:
			if "live" in r and r.live:
				on += 1
				r.live = on <= most
		return
	var view := battles_scroll.get_global_rect()
	var want: Array = []
	for i in rooms.size():
		var room: Control = rooms[i]
		if not "live" in room:
			continue
		var seen: bool = room.visible and room.get_global_rect().intersects(view)
		room.off_view = not seen
		if not room.visible or room.data.is_empty() or room._mode() == "hp" or not (seen or room.live):
			room.live = false
			continue
		var rank := 0 if seen else 100000
		rank += 0 if room._who == _live_pick else (1000 if room._mode() == "battle" else 2000)
		want.append([rank + i, room])
	want.sort_custom(func(x, y): return x[0] < y[0])
	for i in want.size():
		want[i][1].live = i < most


## Folder -> the tab's name on the 4-T page.
var gate_names: Dictionary = _read_names()


## A tab that stepped into a folder inside its own keeps its name ("party-window" is still Party & Claude, 2026-12-25).
func _known_name(name: String, cwd: String) -> String:
	var c := cwd.replace("\\", "/").trim_suffix("/").to_lower()
	if name.to_lower() == c.get_file() and not gate_names.has(c) and c.get_base_dir() != _user_home().replace("\\", "/").to_lower():
		return str(gate_names.get(c.get_base_dir(), name))
	return name


static func _read_names() -> Dictionary:
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(Cfg.at("user://tab_names.json"))) if FileAccess.file_exists(Cfg.at("user://tab_names.json")) else {}
	return Shape.file(v, {"*": ""})


const CrewFeed := preload("res://crewfeed.gd")
var _quest_said := {}    # session -> the last quest you named there; the messages after it are about it too


## A fight's monster, with the quest and project it counts for.
func _foe_of(t: Dictionary) -> Dictionary:
	var tq := _tab_quest(t)
	var m: Dictionary = (Monsters.for_prompt(_last_prompt(t), str(tq.get("name", "")), str(t.get("size", "solo"))) as Dictionary).duplicate()
	var sid := str(t.get("sessionId", ""))
	if bool(tq.get("said", false)):
		_quest_said[sid] = tq["id"]
	var id := str(t.get("quest", _quest_said.get(sid, tq.get("id", ""))))
	m["quest"] = id
	m["named"] = _quest_said.has(sid) or str(t.get("quest", "")) != ""
	m["proj"] = str(gate_names.get(str(t.get("cwd", "")).replace("\\", "/").trim_suffix("/").to_lower(), "")) if t.has("ai") else str(t.get("name", ""))
	return m


## Same rule as the mod; repeated here so a long fight turns Boss at 20 min between writes.
func _fight_size(t: Dictionary, now: float) -> String:
	var calls := int(t.get("calls", 0))
	var summons := int(t.get("summons", 0))
	if calls >= 50 or summons >= 3 or now - float(t.get("startedAt", now)) >= 20.0 * 60000.0:
		return "boss"
	if calls >= 10 or int(t.get("tests", 0)) >= 1 or summons >= 1:
		return "party"
	return "solo"


func _refresh() -> void:
	if header == null:
		return
	var tabs: Array = demo_tabs if demo else _load_tabs()
	var working := tabs.filter(func(x): return x["state"] == "working").size()
	# A crew is one room, not a tab: it shows on Battles and Comms, and isn't counted as a tab
	var crews: Array = [] if demo else CrewFeed.tabs(_now_ms())
	for c in crews:
		if not (c["turn"] as Dictionary).is_empty():
			c["size"] = _fight_size(c["turn"], _now_ms())
	var with_crews := tabs + crews
	var crews_out := crews.filter(func(x): return x["state"] == "working").size()
	var lv := _level()
	header.text = _app_name() + ("   Lv %d%s" % [lv["level"], " " + "★".repeat(mini(5, int(lv.get("stars", 0)))) if int(lv.get("stars", 0)) > 0 else ""] if lv["level"] > 0 else "")
	sub.text = ("STREAMER MODE (F8)  ·  " if Veil.on else "") + "%d tabs open · %d fighting · %d waiting%s" % [tabs.size(), working, tabs.size() - working, "" if crews_out == 0 else " · %s out" % BattleLog.many(crews_out, "crew")]
	var soon := _going_cold(tabs)
	if demo_badge:
		demo_badge.visible = demo
		_fit_badge()
	if soon != "" and not Veil.on:
		sub.text += "  ·  " + soon
	var fresh := _freshest_vitals(tabs)
	if not demo:
		_track_resets(fresh)
		battles.read_only = Cfg.read_only
		battles.observe(with_crews, _now_ms(), _chat_path, _foe_of)
		_forage(tabs, working + crews_out > 0)
		if _reports_seen >= 0 and battles.version != _reports_seen:
			_ai_exp(battles.version - _reports_seen)
		_reports_seen = battles.version
	_crew_queue()
	_updates_tick()
	var free: bool = not (town and town.visible) and not mini_on and not Cfg.read_only and not demo and allowed and not Veil.on and not tour.visible and not wizard.visible and not card.visible and not updates.visible and not plate_view.visible and not (tavern_view.doc != null and tavern_view.doc.visible)
	pace.show_if(free and page in ["home", "battles"])
	tips.show_for(page, free and not pace.visible)
	if page != "tavern" and not demo and elapsed - _review_at > 15.0:   # the files your tabs mention, also while Comms is closed
		_review_at = elapsed
		_comms_stand(tabs, _now_ms())
		tavern_view.set_review(_review_found)
	_set_room_limits(fresh)
	if page == "settings":
		_tick_preview()
	if sfx:
		sfx.call("observe", with_crews, _sound_focus(with_crews))
		var lvl := int(lv.get("level", 0))
		if snd_level > 0 and lvl > snd_level:
			sfx.call("play", "levelup", true, "")
		if lvl > 0:
			snd_level = lvl
	if mini_on:
		_mini_update(tabs.map(func(x): return Veil.feed(x)), lv)
		return
	if not fresh.is_empty():
		_record_sample(fresh)  # on every page, so the pace is ready when the Usage page opens
	if page == "usage":
		var um := _usage_model(tabs, fresh)
		if bool(Cfg.data.get("battle_report", true)):
			um["battles"] = _battles_model()
		usage_view.set_model(um)
	elif page == "board":
		_board_render(tabs)
	elif page == "tavern":
		tavern_view.set_jobs(_tavern_model())
		tavern_view.set_now(_comms_now(with_crews))
		tavern_view.set_review(_review_found)
	elif page == "party":
		guild_view.set_model(_guild_model())
	elif page == "battles":
		tabs = _ordered(with_crews)
		while rooms.size() < tabs.size():  # a room for each tab; spare rooms hide when tabs close
			var room := _new_room()
			grid.add_child(room)
			rooms.append(room)
		var free_mode := str(Cfg.data.get("room_layout", "grid")) == "free"
		var layout := _room_layout(tabs.size())
		grid.columns = layout[0]
		grid.visible = not free_mode
		no_tabs.visible = tabs.is_empty()
		no_tabs.add_theme_color_override("font_color", Look.dim())
		free_canvas.visible = free_mode
		var extent := Vector2.ZERO
		_name_slots(tabs)
		var frects: Dictionary = _free_rects(tabs, layout) if free_mode else {}
		var fw := _free_w()
		for i in rooms.size():
			var room: Control = rooms[i]
			var want_parent: Control = free_canvas if free_mode else grid
			if room.get_parent() != want_parent:
				room.reparent(want_parent, false)
				if not free_mode:
					grid.move_child(room, i)
			room.free_layout = free_mode
			if i < tabs.size():
				room.set_data(Veil.feed(tabs[i], true))
				room.bar_layout = str(Cfg.data.get("room_layout", "grid")) == "bars"
				room.quest_name = str(_tab_quest(tabs[i]).get("name", ""))
				var show_rep := bool(Cfg.data.get("battle_report", true)) and not Veil.on
				room.report = battles.last_for(str(tabs[i].get("sessionId", ""))) if show_rep else {}
				room.usual_ms = battles.usual_ms(str(tabs[i].get("name", ""))) if bool(Cfg.data.get("time_left", true)) else 0.0
				room.live_tokens = battles.live_tokens(str(tabs[i].get("sessionId", ""))) if show_rep else 0.0
				room.visible = true
				if free_mode:
					var nm := _slot_name(tabs[i])
					var r: Rect2 = frects[nm]
					room.canvas_w = fw
					room.locked = bool(_free_entry(nm).get("lock", false))
					room.fixed = _free_tight
					room.place(r, _was_free)
					extent = extent.max(r.end if room._drag_mode == "" else room.position + room.size)
				else:
					room.locked = false
					room._target = Rect2()
					room.set_box(layout[1])
			else:
				room.visible = false
			room.set_process(room.visible)
			if "live" in room:
				room.town_open = _has_town()
		# Height only: a minimum width here made the page 8 px wider each refresh, which refreshed again (lag fix)
		free_canvas.custom_minimum_size = Vector2(0.0, extent.y + 8.0)
		if free_mode and not _free_tight:
			_free_pin_new(false)
		if free_mode and _free_tight != _hint_tight:
			_room_hint_text()
		_was_free = free_mode
		if card.visible:
			_render_card()
	elif page == "map":
		_map_update(tabs)
	elif page == "home":
		home_view.set_model(Veil.home(_home_model(tabs, lv, fresh)))
	if town and town.visible:
		town.set_tabs(_town_tabs(tabs))
	_update_roster(tabs)  # every page, so battle EXP is counted while the window is open
	# Wider window, more columns: rooms need about 240 px, tab cards about 370
	board_grid.columns = maxi(1, int(size.x / float(Cfg.data.get("card_width", 370))))


## The Home page: level and EXP, tabs fighting now, tabs waiting on the user, top quests on the Hub board.
func _home_bbcode(tabs: Array, lv: Dictionary) -> String:
	var now := _now_ms()
	var s := ""
	if lv["level"] > 0:
		# The bar is spaces on a colored background: no special glyphs, so no slow system-font lookups
		var cells := 16
		var fill := int(round(float(lv["into"]) / float(lv["need"]) * cells))
		s += "[color=#%s][b]CLAUDE  Lv %d[/b][/color]  [bgcolor=#%s]%s[/bgcolor][bgcolor=#333845]%s[/bgcolor]  %d/%d to Lv %d\n" % [
			GOLD, lv["level"], GOLD, " ".repeat(fill), " ".repeat(cells - fill), lv["into"], lv["need"], lv["level"] + 1]
		s += "[color=#%s]Total %s EXP[/color]\n\n" % [DIMC, _commas(lv["total"])]

	# Running now: working tabs and the summons they have out
	var fighting := tabs.filter(func(x): return x["state"] == "working")
	s += "[color=#%s][b]RUNNING NOW[/b][/color]\n" % TEAL
	if fighting.is_empty():
		s += "[color=#%s]  No tab is fighting.[/color]\n" % DIMC
	for t in fighting:
		var turn: Dictionary = t.get("turn", {})
		var size: String = t.get("size", "solo")
		var mins := int((now - float(turn.get("startedAt", now))) / 60000.0) if not turn.is_empty() else 0
		var detail := "%d calls · %dm" % [int(turn.get("calls", 0)), mins] if not turn.is_empty() else "working"
		s += "  [color=#%s]•[/color] %s  [color=#%s]%s[/color]  [color=#%s]%s[/color]\n" % [SIZE_HEX.get(size, TEAL), t.get("name", "?"), SIZE_HEX.get(size, TEAL), size.to_upper(), DIMC, detail]
		for so in t.get("summonsOut", []):
			s += "      [color=#A770FF]+ %s[/color] [color=#%s]%s[/color]\n" % [so.get("ally", "?"), DIMC, str(so.get("task", "")).left(40)]

	# For you: tabs waiting on a reply, most recent first (white, yellow from 5 min, red from 15, as on 4-T)
	var waiting := tabs.filter(func(x): return x["state"] == "waiting")
	s += "\n[color=#%s][b]FOR YOU[/b][/color]  [color=#%s]tabs waiting on your reply[/color]\n" % [GOLD, DIMC]
	if waiting.is_empty():
		s += "[color=#%s]  Nothing waiting.[/color]\n" % DIMC
	var shown := 0
	for t in waiting:
		if shown >= 5:
			s += "[color=#%s]  +%d more[/color]\n" % [DIMC, waiting.size() - shown]
			break
		var ms := float(t.get("waitMs", 0))
		var col := "D2283C" if ms >= 15 * 60000 else ("F5D547" if ms >= 5 * 60000 else "FFFFFF")
		s += "  [color=#%s]• %s[/color]  %s\n" % [col, _wait_text(ms).rpad(8), t.get("name", "?")]
		shown += 1

	# Top quests from the Hub board (ACTIVE first, then by EXP)
	var quests := _top_quests(3)
	s += "\n[color=#%s][b]TOP QUESTS[/b][/color]" % GOLD
	if board_at > 0:
		s += "  [color=#%s]Hub board as of %s[/color]" % [DIMC, Time.get_datetime_string_from_unix_time(int(board_at / 1000.0) - _tz_offset_s(), true).left(16)]
	s += "\n"
	if quests.is_empty():
		s += "[color=#%s]  No board yet (Gate in to the Hub tab to build it).[/color]\n" % DIMC
	for q in quests:
		s += "  [color=#%s]%s[/color] %s  [color=#%s]%s EXP · %s · %s[/color]\n" % [GOLD, q["id"], q["name"], DIMC, q["exp"], q["status"], q["tab"]]
	return s


func _commas(n: int) -> String:
	var t := str(n)
	var out := ""
	while t.length() > 3:
		out = "," + t.right(3) + out
		t = t.left(t.length() - 3)
	return t + out


func _tz_offset_s() -> int:
	return -int(Time.get_time_zone_from_system().get("bias", 0)) * 60


func _wait_text(ms: float) -> String:
	var m := int(ms / 60000.0)
	if m < 1:
		return "now"
	if m < 60:
		return "%dm" % m
	return "%dh %dm" % [int(m / 60.0), m % 60]


## The board's open main quests across tabs: ACTIVE first, then by EXP. Re-read every 30 s.
func _top_quests(n: int) -> Array:
	if elapsed - board_read >= 30.0 or board_read < 0.0:
		board_read = elapsed
		board_cache = []
		if own_quests and allowed and FileAccess.file_exists(hub_board):   # not before permission: it would re-apply forever (2026-12-25)
			_apply_settings.call_deferred()   # the Hub's file is back (it may just have been mid-save)
		var st: Variant = OwnQuests.read() if own_quests else _read_json(BOARD_STATE)
		if st is Dictionary and st.get("tabs") is Dictionary:
			st = Shape.file(st, Shape.BOARD)
			board_state = st
			board_at = _num(st.get("syncedAt"))
			for tab in st["tabs"]:
				var main: Variant = st["tabs"][tab].get("main")
				if not (main is Array):
					continue
				for q in main:
					if not (q is Dictionary):
						continue
					var status := str(q.get("status", ""))
					if status.contains("DONE") or status.contains("PARKED"):
						continue
					board_cache.append({"id": str(q.get("id", "?")), "name": str(q.get("name", "?")).left(34),
						"exp": str(q.get("exp", "?")), "status": status.left(14), "tab": tab,
						"active": status.contains("ACTIVE"), "n": str(q.get("exp", "0")).strip_edges().get_slice(" ", 0).to_int()})
			board_cache.sort_custom(func(a, b):
				if a["active"] != b["active"]:
					return a["active"]
				return a["n"] > b["n"])
	return board_cache.slice(0, n)


## Claude's level from Adventurer Log.md's total EXP (curve 100 + 25(L-1) per level): level, EXP into it, EXP it needs.
func _level() -> Dictionary:
	var none := {"level": 0, "into": 0, "need": 1, "total": 0}
	if own_quests:   # no Adventurer Log either: the level comes from the quests you've finished here
		_top_quests(0)
		return Cfg.reborn(OwnQuests.total_exp({"completed": board_state.get("completed", [])}))
	var f := FileAccess.open(_quest_log_dir() + "/Adventurer Log.md", FileAccess.READ)
	if f == null:
		return none
	var head := f.get_buffer(4096).get_string_from_utf8()
	f.close()
	var re := RegEx.create_from_string("(?i)total exp[^0-9]{0,6}([0-9][0-9,]*)")
	var m := re.search(head)
	if m == null:
		return none
	var total := int(m.get_string(1).replace(",", ""))
	return Cfg.reborn(total)


# ---- Board page (PlainBoard-style lanes from the Hub board state) ----

## Each main quest lands in exactly one lane, first match wins:
## For you (Confuse, Blind, Silence: needs the user's choice, fact or hands) > Review (Sleep: needs a test or look)
## > In progress (ACTIVE) > Backlog (Stone or Stop: too big or blocked) > To do (the rest of QUEUED).
## Poison quests sort to the top of their lane. Side quests have no status, so they show only as a count.
func _board_bbcode(tabs: Array) -> String:
	_top_quests(0)  # re-reads the board state every 30 s
	if board_state.is_empty():
		return "[color=#%s]No board yet. Gate in to the Hub tab to build it.[/color]" % DIMC
	var lanes := {"for_you": [], "review": [], "doing": [], "todo": [], "backlog": []}
	var sides := 0
	for tab in board_state["tabs"]:
		var td: Variant = board_state["tabs"][tab]
		if not (td is Dictionary):
			continue
		if td.get("side") is Array:
			sides += (td["side"] as Array).size()
		if not (td.get("main") is Array):
			continue
		for q in td["main"]:
			if not (q is Dictionary):
				continue
			var w := str(q.get("waiting", ""))
			var status := str(q.get("status", ""))
			var row := {"id": str(q.get("id", "?")), "name": str(q.get("name", "?")).left(30), "tab": tab, "waiting": w,
				"poison": w.contains("☠"), "n": str(q.get("exp", "0")).to_int()}
			if w.contains("🌀") or w.contains("🌫") or w.contains("🔇"):
				lanes["for_you"].append(row)
			elif w.contains("💤"):
				lanes["review"].append(row)
			elif status.contains("ACTIVE"):
				lanes["doing"].append(row)
			elif w.contains("🪨") or w.contains("⏱"):
				lanes["backlog"].append(row)
			else:
				lanes["todo"].append(row)
	for k in lanes:
		lanes[k].sort_custom(func(a, b):
			if a["poison"] != b["poison"]:
				return a["poison"]
			return a["n"] > b["n"])

	var s := "[color=#%s][b]LANES[/b][/color]  [color=#%s]every main quest in one lane, PlainBoard style[/color]\n\n" % [GOLD, DIMC]
	s += _lane("FOR YOU", "your choice, a fact only you have, or your hands", GOLD, lanes["for_you"], 8)

	# Running now comes from the live tabs, not the board
	s += "[color=#%s][b]RUNNING NOW[/b][/color]\n" % TEAL
	var fighting := tabs.filter(func(x): return x["state"] == "working")
	if fighting.is_empty():
		s += "[color=#%s]  No tab is fighting.[/color]\n" % DIMC
	for t in fighting:
		var turn: Dictionary = t.get("turn", {})
		var mins := int((_now_ms() - _num(turn.get("startedAt"))) / 60000.0) if not turn.is_empty() else 0
		s += "  [color=#%s]•[/color] %s  [color=#%s]%dm[/color]\n" % [TEAL, t.get("name", "?"), DIMC, mins]
		for so in t.get("summonsOut", []):
			s += "      [color=#A770FF]+ %s[/color] [color=#%s]%s[/color]\n" % [so.get("ally", "?"), DIMC, str(so.get("task", "")).left(36)]
	s += "\n"
	s += _lane("IN PROGRESS", "ACTIVE quests", "3399FF", lanes["doing"], 8)
	s += _lane("REVIEW", "waiting on your test or look", "3399FF", lanes["review"], 6)
	s += _lane("TO DO", "queued, ready to start", "FFFFFF", lanes["todo"], 6)
	s += _lane("BACKLOG", "too big to start, or blocked", DIMC, lanes["backlog"], 3)
	if sides > 0:
		s += "[color=#%s]  + %d side quests (no status on the board)[/color]\n\n" % [DIMC, sides]

	# Done: the newest finished quests
	var done: Array = (board_state.get("completed", []) as Array).duplicate() if board_state.get("completed") is Array else []
	done.sort_custom(func(a, b): return str(a.get("date", "")) > str(b.get("date", "")))
	s += "[color=#%s][b]DONE[/b][/color]  [color=#%s]%d finished · newest first[/color]\n" % [GREEN, DIMC, done.size()]
	for d in done.slice(0, 5):
		s += "  [color=#%s]%s[/color] %s  [color=#%s]%s · %s EXP · %s[/color]\n" % [GREEN, d.get("id", "?"), str(d.get("name", "?")).left(28), DIMC, d.get("tab", "?"), str(d.get("exp", "?")), str(d.get("date", "")).left(10)]
	return s


func _rich(fit: bool) -> RichTextLabel:
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = fit
	rt.scroll_active = not fit
	rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not fit:
		rt.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_size(rt, "normal_font_size", 14)
	_size(rt, "bold_font_size", 14)
	return rt


## The Board page: top section, one card per tab, then the lanes. Text is only reset when it changed.
func _board_render(tabs: Array) -> void:
	var bm := _board_model(tabs)
	bm["plate"] = plate_view.left(bm)
	bm["answered"] = plate_view.answered_keys(bm)
	board_view.set_model(Veil.board(bm))
	return
	@warning_ignore("unreachable_code")
	var lanes := _board_bbcode(tabs)
	if board_state.is_empty():
		_set_text(board_top, lanes)
		return
	_set_text(board_top, _board_top_bbcode())
	_set_text(board_lanes, lanes)
	# Tab cards, the most recently saved first
	var names: Array = board_state["tabs"].keys()
	names.sort_custom(func(a, b): return _num(board_state["tabs"][a].get("at")) > _num(board_state["tabs"][b].get("at")))
	names = names.filter(func(n): return board_state["tabs"][n] is Dictionary and (board_state["tabs"][n].get("main") is Array) and not (board_state["tabs"][n]["main"] as Array).is_empty())
	while board_cards.size() < names.size():
		var panel := PanelContainer.new()
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var rt := _rich(true)
		_size(rt, "normal_font_size", 13)
		_size(rt, "bold_font_size", 13)
		panel.add_child(rt)
		board_grid.add_child(panel)
		board_cards.append(panel)
	for i in board_cards.size():
		var panel: PanelContainer = board_cards[i]
		panel.visible = i < names.size()
		if not panel.visible:
			continue
		var td: Dictionary = board_state["tabs"][names[i]]
		var poison := false
		var active := false
		for q in td["main"]:
			if q is Dictionary:
				poison = poison or str(q.get("waiting", "")).contains("☠")
				active = active or str(q.get("status", "")).contains("ACTIVE")
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(Look.col("panel"), 0.95)
		sb.border_color = Color(RED) if poison else (Color(GOLD) * Color(1, 1, 1, 0.7) if active else Color(Look.col("border"), 0.6))
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(mini(Look.radius(), 12))
		sb.set_content_margin_all(8)
		panel.add_theme_stylebox_override("panel", sb)
		_set_text(panel.get_child(0), _card_bbcode(names[i], td))


func _set_text(rt: RichTextLabel, bb: String) -> void:
	if rt.text != bb:
		rt.text = bb


## Top of the board, as on the Hub's Gate in: Poison (cure first), Doom (one small step back in), top 5.
func _board_top_bbcode() -> String:
	var s := "[color=#%s]Hub board as of %s · each tab's card is from its last Gate out[/color]\n\n" % [DIMC,
		Time.get_datetime_string_from_unix_time(int(board_at / 1000.0) - _tz_offset_s(), true).left(16)]
	var poison: Array = []
	var doom: Array = []
	for tab in board_state["tabs"]:
		var td: Variant = board_state["tabs"][tab]
		if not (td is Dictionary) or not (td.get("main") is Array):
			continue
		for q in td["main"]:
			if not (q is Dictionary):
				continue
			var w := str(q.get("waiting", ""))
			var row := "  [color=#%s]%s[/color] %s  [color=#%s]%s[/color]" % [GOLD, q.get("id", "?"), str(q.get("name", "?")).left(34), DIMC, tab]
			if w.contains("☠"):
				poison.append(row + "\n      [color=#%s]%s[/color]\n" % [DIMC, _effect_detail(w, "☠").left(90)])
			elif w.contains("💀"):
				doom.append(row + "\n")
	s += "[color=#%s][b]POISON[/b][/color]  [color=#%s]%d · work at risk, cure these first[/color]\n" % [RED, DIMC, poison.size()]
	s += "".join(poison) if not poison.is_empty() else "[color=#%s]  None.[/color]\n" % DIMC
	s += "\n[color=#A770FF][b]DOOM[/b][/color]  [color=#%s]%d · important, untouched 2+ weeks[/color]\n" % [DIMC, doom.size()]
	s += "".join(doom.slice(0, 5)) if not doom.is_empty() else "[color=#%s]  None.[/color]\n" % DIMC
	if doom.size() > 5:
		s += "[color=#%s]  +%d more; each tab's Gate in lists its own[/color]\n" % [DIMC, doom.size() - 5]
	s += "\n[color=#%s][b]TOP 5[/b][/color]  [color=#%s]across all tabs, ACTIVE first, then EXP[/color]\n" % [GOLD, DIMC]
	var n := 1
	for q in _top_quests(5):
		s += "  %d. [color=#%s]%s[/color] %s  [color=#%s]%s · %s EXP · %s[/color]\n" % [n, GOLD, q["id"], q["name"], DIMC, q["tab"], q["exp"], q["status"]]
		n += 1
	return s


## The text after one effect's icon, up to the next " · ".
func _effect_detail(waiting: String, icon: String) -> String:
	var i := waiting.find(icon)
	if i < 0:
		return ""
	var rest := waiting.substr(i)
	var j := rest.find(" · ")
	return rest.left(j) if j > 0 else rest


## One tab card: name and save time, Next, top 3 main quests, 3 quick knock-outs.
func _card_bbcode(tab: String, td: Dictionary) -> String:
	var at := _num(td.get("at"))
	var when := Time.get_datetime_string_from_unix_time(int(at / 1000.0) - _tz_offset_s(), true).substr(5, 11) if at > 0 else "?"
	var s := "[color=#%s][b]%s[/b][/color]  [color=#%s]%s · %s[/color]\n" % [GOLD, tab, DIMC, when, td.get("source", "?")]
	var nxt := str(td.get("next", ""))
	if nxt != "":
		s += "[color=#%s]Next:[/color] %s\n" % [TEAL, nxt.left(140)]
	var main: Array = (td["main"] as Array).filter(func(q): return q is Dictionary)
	main.sort_custom(func(a, b):
		var aa := str(a.get("status", "")).contains("ACTIVE")
		var ba := str(b.get("status", "")).contains("ACTIVE")
		if aa != ba:
			return aa
		return str(a.get("exp", "0")).to_int() > str(b.get("exp", "0")).to_int())
	for q in main.slice(0, 3):
		var st := str(q.get("status", ""))
		var stc := "3399FF" if st.contains("ACTIVE") else DIMC
		s += "  [color=#%s]%s[/color] %s  [color=#%s]%s[/color] [color=#%s]%s[/color]%s\n" % [GOLD, q.get("id", "?"), str(q.get("name", "?")).left(30), DIMC, str(q.get("exp", "?")).get_slice(" ", 0), stc, st.left(8), _effect_words(str(q.get("waiting", "")))]
	if main.size() > 3:
		s += "[color=#%s]  +%d more main quests[/color]\n" % [DIMC, main.size() - 3]
	var wins: Array = td.get("wins", []) if td.get("wins") is Array else []
	if not wins.is_empty():
		s += "[color=#%s]Quick knock-outs[/color]\n" % GREEN
		for w in wins.slice(0, 3):
			var txt := str(w)
			if txt.begins_with("["):
				txt = txt.substr(txt.find("]") + 1).strip_edges()
			s += "  [color=#%s]•[/color] %s\n" % [GREEN, txt.left(90)]
	return s.strip_edges(false, true)


## One lane: title, count, up to `cap` rows, then "+N more". Each row: ID, name, tab, effect words.
func _lane(title: String, hint: String, hexcol: String, rows: Array, cap: int) -> String:
	var s := "[color=#%s][b]%s[/b][/color]  [color=#%s]%d · %s[/color]\n" % [hexcol if hexcol != "FFFFFF" else GOLD, title, DIMC, rows.size(), hint]
	if rows.is_empty():
		s += "[color=#%s]  Nothing here.[/color]\n" % DIMC
	for r in rows.slice(0, cap):
		s += "  [color=#%s]%s[/color] %s  [color=#%s]%s[/color]%s\n" % [GOLD, r["id"], r["name"], DIMC, r["tab"], _effect_words(r["waiting"])]
	if rows.size() > cap:
		s += "[color=#%s]  +%d more[/color]\n" % [DIMC, rows.size() - cap]
	return s + "\n"


func _effect_words(waiting: String) -> String:
	var out := ""
	for e in EFFECTS:
		if waiting.contains(e[0]):
			out += "  [color=#%s]%s[/color]" % [e[2], e[1]]
	return out


# ---- Party page: roster and loot shelf ----

## What a tab's count adds: [new EXP, the count to remember]. Counts only grow, except when the tab's mod reloads and starts
## over near 0; then whatever it has counted since is new. A small dip is an older copy of the file arriving late: worth
## nothing, or the same EXP would be paid again once the newer copy is back (2026-12-27).
static func exp_gain(prev: float, cur: float) -> Array:
	if cur >= prev:
		return [cur - prev, cur]
	return [cur, cur] if cur < prev * 0.5 else [0.0, prev]


## Adds each tab's new battle EXP to the roster.
func _update_roster(tabs: Array) -> void:
	if demo:
		return
	if not roster_loaded:
		roster_loaded = true
		var saved: Variant = preload("res://savefile.gd").read(ROSTER_PATH)
		roster = Shape.file(saved, Shape.ROSTER)
		if str(roster["since"]) == "":
			roster["since"] = Time.get_date_string_from_system()
	var changed := false
	for t in tabs:
		var b: Variant = t.get("battle")
		var sid: String = str(t.get("sessionId", ""))
		if not (b is Dictionary) or sid == "":
			continue
		var seen: Dictionary = roster["seen"].get(sid, {})
		for h in HEROES:
			var cur := _num(b.get(h[0]))
			var prev := _num(seen.get(h[0]))
			var got: Array = exp_gain(prev, cur)
			if got[0] > 0.0:
				roster["exp"][h[0]] = _num(roster["exp"].get(h[0])) + float(got[0])
				changed = true
			if got[1] != prev:
				seen[h[0]] = got[1]
				changed = true
		roster["seen"][sid] = seen
	if changed and not Cfg.read_only:
		preload("res://savefile.gd").write(ROSTER_PATH, JSON.stringify(roster))


## Level from total EXP on the 100 + 25(L-1) curve: {level, into, need}.
func _curve(total: int) -> Dictionary:
	return Cfg.curve(total)


func _bar_bb(into: float, need: float, hexcol: String, cells: int) -> String:
	var fill := clampi(int(round(into / maxf(need, 1.0) * cells)), 0, cells)
	return "[bgcolor=#%s]%s[/bgcolor][bgcolor=#333845]%s[/bgcolor]" % [hexcol, "  ".repeat(fill), "  ".repeat(cells - fill)]


## One loot roll per cleared quest, the same every time (seeded by tab + ID). Bigger quests: better odds of
## the rare Gold d20 (2% plus 1% per 50 EXP, up to 20%) and of the better common items.
func _loot_for(d: Dictionary) -> String:
	var exp := _num(d.get("exp"))
	var key := "%s|%s|%s" % [d.get("tab", ""), d.get("id", ""), d.get("date", "")]
	var seed_n := absi(key.hash())
	var r1 := float(seed_n % 1000) / 1000.0
	var r2 := float((seed_n / 1000) % 1000) / 1000.0
	if r1 < clampf(0.02 + exp / 5000.0, 0.02, 0.2):
		return LOOT_RARE
	return LOOT[clampi(int((r2 * 0.75 + minf(exp / 1000.0, 0.5) * 0.5) * LOOT.size()), 0, LOOT.size() - 1)]


## The Guild page's data: Claude's level, each hero's level from the roster, the Hub board's cleared quests.
func _guild_model() -> Dictionary:
	_top_quests(0)
	var ex: Dictionary = roster.get("exp", {})
	var heroes: Array = []
	for h in HEROES:
		var total := int(_num(ex.get(h[0])))
		heroes.append([h[0], Look.hero_name(h[0]), h[2], h[3], _curve(total)])
	var done: Array = board_state.get("completed", []) if board_state.get("completed") is Array else []
	# Claude's own tools level up too, and the guild's level is the average of everyone in it
	var tl: Array = []
	var total_lv := 0
	for tn in battles.tools:
		var c := _curve(int(_num(battles.tools[tn].get("exp"))))
		tl.append([tn, c, int(_num(battles.tools[tn].get("uses"))), _num(battles.tools[tn].get("exp"))])
	tl.sort_custom(func(a, b): return a[3] > b[3] if a[3] != b[3] else a[0] < b[0])
	for h in heroes:
		total_lv += int(h[4]["level"])
	for x in tl:
		total_lv += int(x[1]["level"])
	var members := heroes.size() + tl.size()
	return {"level": _level(), "heroes": heroes, "done": done, "since": str(roster.get("since", "today")), "tools": tl,
		"guild": int(total_lv / float(maxi(1, members))), "members": members, "beasts": battles.beasts.duplicate(true), "armory": _armory(), "skill_uses": battles.skills.duplicate(),
		"logged": Time.get_date_string_from_unix_time(int(battles.since / 1000.0) + _local_offset_s()) if battles.since > 0.0 else "today"}


func _party_bbcode() -> String:
	var s := "[color=#%s][b]THE PARTY[/b][/color]\n" % GOLD
	# A table keeps the bars lined up (the font's letters are not all one width)
	s += "[table=4]"
	var lv := _level()
	if lv["level"] > 0:
		s += "[cell]  [color=#%s][b]Claude[/b][/color]   [/cell][cell]Lv %d  [/cell][cell]%s  [/cell][cell][color=#%s]%d/%d · from finished quests[/color][/cell]" % [GOLD, lv["level"], _bar_bb(lv["into"], lv["need"], GOLD, 10), DIMC, lv["into"], lv["need"]]
	var ex: Dictionary = roster.get("exp", {})
	for h in HEROES:
		var total := int(_num(ex.get(h[0])))
		var c := _curve(total)
		s += "[cell]  [color=#%s][b]%s[/b][/color]   [/cell][cell]Lv %d  [/cell][cell]%s  [/cell][cell][color=#%s]%d/%d · %s[/color][/cell]" % [h[2], h[1], c["level"], _bar_bb(c["into"], c["need"], h[2], 10), DIMC, c["into"], c["need"], h[3]]
	s += "[/table]\n"
	s += "[color=#%s]  Battle EXP: read 1 · edit 2 · test 3 · summon back 10. Counting since %s.[/color]\n" % [DIMC, roster.get("since", "today")]
	s += "[color=#%s]  Planner and Twin count for the Attacker; Wildcard is a guest and carries the loot.[/color]\n" % DIMC

	# Loot shelf from the board's cleared quests
	_top_quests(0)
	var done: Array = board_state.get("completed", []) if board_state.get("completed") is Array else []
	var counts := {}
	var drops: Array = []
	for d in done:
		if not (d is Dictionary):
			continue
		var item := _loot_for(d)
		counts[item] = int(counts.get(item, 0)) + 1
		drops.append({"item": item, "d": d})
	drops.sort_custom(func(a, b): return str(a["d"].get("date", "")) > str(b["d"].get("date", "")))
	s += "\n[color=#%s][b]LOOT SHELF[/b][/color]  [color=#%s]one roll per cleared quest · %d quests[/color]\n" % [GOLD, DIMC, done.size()]
	if done.is_empty():
		s += "[color=#%s]  Nothing yet. Clear a quest at Gate out to roll.[/color]\n" % DIMC
	else:
		s += "  "
		for item in LOOT + [LOOT_RARE]:
			s += "[color=#%s]%s[/color] ×%d    " % [GOLD if item == LOOT_RARE else "FFFFFF", item, int(counts.get(item, 0))]
		s += "\n\n[color=#%s]  Latest drops[/color]\n" % DIMC
		for x in drops.slice(0, 8):
			var d: Dictionary = x["d"]
			var rare: bool = x["item"] == LOOT_RARE
			s += "  [color=#%s]%s[/color]  [color=#%s]%s %s · %s · %s EXP[/color]\n" % [GOLD if rare else "FFFFFF", x["item"].rpad(14), DIMC, d.get("id", "?"), str(d.get("name", "?")).left(28), d.get("tab", "?"), int(_num(d.get("exp")))]
	s += "\n[color=#%s]Materials and crafting (hats, room furniture, new monsters) come in a later session.[/color]\n" % DIMC
	return s


# ---- Usage page ----

## MP and weekly are account-wide, so every tab reports the same numbers; use the newest feed.
## MP and week for the bars in every battle room.
func _set_room_limits(fresh: Dictionary) -> void:
	var out := {}
	var v: Dictionary = fresh["v"] if fresh.get("v") is Dictionary else {}
	var now := _now_ms()
	var c := {}
	for k in ["mp", "wk"]:
		if v.get(k) != null:
			var reset := BattleLog.iso_ms(str(v.get(k + "Reset", ""))) if str(v.get(k + "Reset", "")) != "" else 0.0
			c[k] = 100.0 if reset > 0.0 and reset < now else _num(v[k])   # that window is over: it's full again
	out["claude"] = c
	var g := {}
	var gt := _codex_limits() if not demo else {"mp": 80.0, "wk": 55.0}
	for k in ["mp", "wk"]:
		if gt.has(k):
			g[k] = float(gt[k])
	out["chatgpt"] = g
	RoomScript.limits = out


## Limits from anything that ran Claude here, not only open tabs: a closed tab, a program, a crew. On 2026-12-25 a research
## test used the whole 5 hours outside the tabs, and GRIND kept showing 76%. Looked for every 10 s.
var _else_at := -100.0
var _else_v: Array = []


func _elsewhere() -> Array:
	if elapsed - _else_at < 10.0:
		return _else_v
	_else_at = elapsed
	_else_v = []
	var dir := home + "/hud/party-window/tabs"
	var newest := ["", 0]
	for f in DirAccess.get_files_at(dir) if DirAccess.dir_exists_absolute(dir) else PackedStringArray():
		var mt := FileAccess.get_modified_time(dir + "/" + f)
		if f.ends_with(".json") and mt > newest[1]:
			var d: Variant = _read_json(dir + "/" + f)
			if d is Dictionary and d.get("vitals") is Dictionary and d["vitals"].get("mp") is float:
				newest = [f, mt]
				_else_v = [{"name": str(d.get("name", "?")), "updatedAt": _num(d.get("updatedAt")), "vitals": d["vitals"]}]
	for j in preload("res://crewview.gd").jobs():
		var l: Variant = j["state"].get("limits")
		if l is Dictionary and l.get("mp") is float:
			_else_v.append({"name": "Crew", "updatedAt": _num(l.get("at")), "vitals": l})
	return _else_v


func _freshest_vitals(tabs: Array) -> Dictionary:
	var best: Dictionary = {}
	var best_at := -1.0
	for t in tabs + ([] if demo else _elsewhere()):
		var v: Variant = t.get("vitals")
		if v is Dictionary and v.get("mp") != null and _num(t.get("updatedAt")) > best_at:
			best_at = _num(t.get("updatedAt"))
			best = {"v": v, "at": best_at, "name": t.get("name", "?")}
	return best


## One MP sample a minute at most, from the newest feed. A rise means the 5-hour window reset: start over.
func _record_sample(fresh: Dictionary) -> void:
	if not samples_loaded:
		samples_loaded = true
		var saved: Variant = Shape.file(preload("res://savefile.gd").read(SAMPLES_PATH), Shape.SAMPLES)
		if saved is Array:
			mp_samples = saved
	var at: float = fresh["at"]
	var mp := _num(fresh["v"].get("mp"))
	var reset := str(fresh["v"].get("mpReset", ""))
	if not mp_samples.is_empty():
		var last: Dictionary = mp_samples[-1]
		if at <= float(last["at"]) or at - float(last["at"]) < 60000.0:
			return
		# Another tab can report a slightly older, higher number: only a new window counts as a refill. (Any small rise
		# used to throw every sample away, so the page kept saying "still measuring", fixed 2026-12-24.)
		if str(last.get("reset", reset)) == reset and mp > float(last["mp"]):
			mp = float(last["mp"])
	mp_samples.append({"at": at, "mp": mp, "wk": _num(fresh["v"].get("wk")), "reset": reset})
	var cutoff := _now_ms() - 6.0 * 3600000.0
	mp_samples = mp_samples.filter(func(s): return float(s["at"]) >= cutoff)
	if demo or Cfg.read_only:
		return
	preload("res://savefile.gd").write(SAMPLES_PATH, JSON.stringify(mp_samples))


## MP used per hour over the last 90 min. -1 when there are under 10 minutes of samples.
func _mp_per_hour() -> float:
	var cutoff := _now_ms() - PACE_WINDOW_MIN * 60000.0
	var win := str(mp_samples[-1].get("reset", "")) if not mp_samples.is_empty() else ""
	var recent := mp_samples.filter(func(s): return float(s["at"]) >= cutoff and str(s.get("reset", win)) == win)
	if recent.size() < 2:
		return -1.0
	var span_h := (float(recent[-1]["at"]) - float(recent[0]["at"])) / 3600000.0
	if span_h < 10.0 / 60.0:
		return -1.0
	return maxf(0.0, (float(recent[0]["mp"]) - float(recent[-1]["mp"])) / span_h)


## The Usage page's panels (usageview.gd; redesigned 2026-12-02 from the old text page, same numbers).
func _usage_model(tabs: Array, fresh: Dictionary) -> Dictionary:
	var now := _now_ms()
	var m := {"empty": fresh.is_empty(), "log": _reset_log_rows()}
	var mp := 100.0
	var wk := 100.0
	var mp_reset := 0.0
	var wk_reset := 0.0
	if not fresh.is_empty():
		var v: Dictionary = fresh["v"]
		mp_reset = _parse_iso_ms(str(v.get("mpReset", "")))
		wk_reset = _parse_iso_ms(str(v.get("wkReset", "")))
		# A reset that already passed means the stored number is old: the limit is full again
		mp = 100.0 if mp_reset > 0 and now >= mp_reset else _num(v.get("mp"))
		wk = 100.0 if wk_reset > 0 and now >= wk_reset else _num(v.get("wk"))
	m["credits"] = _credit_model(mp, wk, mp_reset, wk_reset, now)
	if fresh.is_empty():
		return m
	var dim := Look.dim()
	var src := "from %s, %s ago" % [fresh["name"], _span_text(now - float(fresh["at"]))]

	# MP and the week, each in its own panel
	var mp_lines: Array = []
	if mp_reset > now:
		mp_lines.append(["resets in %s (%s)" % [_span_text(mp_reset - now), _clock(mp_reset, false)], dim])
	elif mp_reset > 0.0:
		mp_lines.append(["reset passed; full again", dim])
	mp_lines.append([src, dim])
	m["mp"] = {"pct": mp, "reserve": MP_RESERVE, "warn": 30.0, "color": _limit_color(mp, MP_RESERVE, 30.0), "lines": mp_lines}
	var wk_lines: Array = []
	var even := -1.0
	if wk_reset > now:
		wk_lines.append(["resets %s (in %s)" % [_clock(wk_reset, true), _span_text(wk_reset - now)], dim])
		# Even pace: what would be left now if the week were used evenly to the reset (the white mark)
		even = clampf((wk_reset - now) / (7.0 * 86400000.0), 0.0, 1.0) * 100.0
		if wk >= even + 2.0:
			wk_lines.append(["ahead of even pace (mark %d%%)" % int(even), Color(GREEN)])
		elif wk < even - 2.0:
			wk_lines.append(["behind even pace (mark %d%%)" % int(even), Color(YELLOW)])
		else:
			wk_lines.append(["right on even pace", Color(GREEN)])
	elif wk_reset > 0.0:
		wk_lines.append(["reset passed; full again", dim])
	m["wk"] = {"pct": wk, "reserve": WK_RESERVE, "warn": 40.0, "color": _limit_color(wk, WK_RESERVE, 40.0), "lines": wk_lines, "even": even}

	# Pace: how fast MP is going, and whether it lasts to the reset
	var rate := _mp_per_hour()
	var mp_use := mp - MP_RESERVE
	var to_reset := mp_reset - now if mp_reset > now else -1.0
	var hours_left := -1.0
	var pace := {"note": "estimate, last %d min" % int(PACE_WINDOW_MIN), "start": "now",
		"end": ("MP resets %s" % _clock(mp_reset, false)) if mp_reset > now else "", "hit": -1.0}
	if rate < 0.0:
		pace["state"] = "measuring"
		pace["line"] = "MP: still measuring (needs about 10 minutes of samples)."
		pace["line_color"] = dim
	elif rate < 0.5:
		pace["state"] = "ok"
		pace["line"] = "MP: barely moving. Lasts to the reset."
		pace["line_color"] = Color(GREEN)
	else:
		hours_left = maxf(0.0, mp_use) / rate
		var lasts := to_reset < 0.0 or hours_left * 3600000.0 >= to_reset
		if lasts:
			pace["state"] = "ok"
			pace["line"] = "MP: about %d%% an hour. Lasts to the reset." % int(round(rate))
			pace["line_color"] = Color(GREEN)
		else:
			pace["state"] = "short"
			pace["line"] = "MP: about %d%% an hour. Hits the %d%% reserve %s (%s), before the reset." % [int(round(rate)), int(MP_RESERVE), ("in about " + _span_text(hours_left * 3600000.0) if hours_left > 0.0167 else "any minute now"), _clock(now + hours_left * 3600000.0, false)]
			pace["line_color"] = Color(YELLOW)
			pace["hit"] = clampf(hours_left * 3600000.0 / to_reset, 0.0, 1.0)
			pace["hit_text"] = "reserve " + _clock(now + hours_left * 3600000.0, false)
	if wk_reset > now:
		var days := maxf((wk_reset - now) / 86400000.0, 0.04)
		var per_day := (wk - WK_RESERVE) / days
		if per_day <= 0.0:
			pace["wk_line"] = "Weekly: at the %d%% reserve." % int(WK_RESERVE)
			pace["wk_color"] = Color(RED)
		elif days < 1.0:
			pace["wk_line"] = "Weekly: %d%% above the reserve, and it resets in %s." % [int(wk - WK_RESERVE), _span_text(wk_reset - now)]
		else:
			pace["wk_line"] = "Weekly: about %d%% a day keeps the %d%% reserve." % [int(per_day), int(WK_RESERVE)]
	m["pace"] = pace
	# The graph: this 5-hour window's readings, where it's heading, and the fights in it
	var w0 := mp_reset - 5.0 * 3600000.0
	var cur := str(mp_samples[-1].get("reset", "")) if not mp_samples.is_empty() else ""
	m["chart"] = {"from": w0, "to": mp_reset, "now": int(now / 20000.0) * 20000.0, "pts": mp_samples.filter(func(x): return float(x["at"]) >= w0 and str(x.get("reset", cur)) == cur).map(func(x): return [x["at"], x["mp"]]),
		"mp": mp, "rate": rate, "reserve": MP_RESERVE,
		"fights": battles.reports.slice(-60).filter(func(x): return float(x["end"]) >= w0).map(func(x): return [x["end"], x["name"], BattleLog.line(x)])} if mp_reset > now else {}
	var gl := _codex_limits()
	m["ais"] = [] if gl.is_empty() else _ai_limits("gpt", "ChatGPT", gl, now)

	# Cache timers: real numbers from Claude Code (statusline.js writes each tab's prompt-cache state) when a
	# tab has them; otherwise the old estimate, warm about CACHE_TTL_MIN after the tab's last reply.
	var warm: Array = []
	var cold: Array = []
	var busy: Array = []
	var n_real := 0
	for t in tabs:
		if t.has("ai"):
			continue  # ChatGPT keeps its own cache; these timers are Claude's
		if t["state"] == "working":
			busy.append(t.get("name", "?"))
			continue
		var pc: Dictionary = t.get("cache", {}) if t.get("cache") is Dictionary else {}
		var left_min := 0.0
		var real: bool = pc.has("expiresAt") and _num(pc.get("expiresAt")) > 0.0
		if real:
			n_real += 1
			left_min = (_num(pc["expiresAt"]) * 1000.0 - now) / 60000.0
			if pc.get("warm") == false and left_min > 0.0:
				left_min = 0.0
		else:
			var idle := _num(t.get("waitMs"))
			if _num(t.get("lastTurnEndAt")) > 0.0:  # null until the tab finishes its first turn
				idle = now - _num(t["lastTurnEndAt"])
			left_min = CACHE_TTL_MIN - idle / 60000.0
		var row := {"name": t.get("name", "?"), "left": left_min, "hp": float(t.get("hp", -1.0)), "real": real,
			"recache": _num(pc.get("recacheIfCold")), "hits": _num(pc.get("hitRatio"))}
		if left_min > 0.0:
			warm.append(row)
		else:
			cold.append(row)
	warm.sort_custom(func(x, y): return x["left"] < y["left"])
	var est_n := warm.size() + cold.size() - n_real
	var how := "real numbers from Claude Code"
	if n_real == 0:
		how = "estimate: warm about %d min after a tab's last reply" % int(CACHE_TTL_MIN)
	elif est_n > 0:
		how = "real for %d tabs, estimated for %d" % [n_real, est_n]
	var crows: Array = []
	if not busy.is_empty():
		crows.append({"color": Color(GREEN), "left": "in use", "name": ", ".join(busy)})
	for r in warm:
		var extra := "" if r["hits"] <= 0.0 else "%d%% cache hits" % int(r["hits"] * 100.0)
		if not r["real"]:
			extra = "(est.)" + ("  " + extra if extra != "" else "")
		crows.append({"color": Color(YELLOW) if r["left"] <= CACHE_WARN_MIN else Color(GREEN), "left": "%dm left" % int(ceil(r["left"])), "name": r["name"], "extra": extra})
		if crows.size() >= 9:
			break
	for r in cold:
		if crows.size() >= 9:
			break
		var cost := ""
		if r["recache"] > 0.0:
			cost = "next message re-sends about %dk tokens" % int(r["recache"] / 1000.0)
		elif r["hp"] >= 0.0:
			cost = "chat %d%% full" % int(100.0 - r["hp"])
		crows.append({"color": Color(RED), "left": "cold", "name": r["name"], "extra": cost})
	var hidden := (1 if not busy.is_empty() else 0) + warm.size() + cold.size() - crows.size()
	var foot := ""
	if hidden > 0:
		foot = "+%d more. " % hidden
	if not cold.is_empty():
		foot += "Cold: the next message re-reads that whole chat, so it costs more MP."
	m["cache"] = {"how": how, "rows": crows, "foot": foot}

	# Do this: one pick from the budget, the cache and the board
	var do_rows: Array = []
	var expiring := warm.filter(func(r): return r["left"] <= CACHE_WARN_MIN)
	if mp_use <= 0.0:
		do_rows.append(["MP is at your %d%% reserve. Light work until it resets%s: notes, reading, planning." % [int(MP_RESERVE), " in " + _span_text(to_reset) if to_reset > 0.0 else ""], Color(YELLOW)])
	else:
		if not expiring.is_empty():
			do_rows.append(["Reply to %s in the next %d min, while its cache is warm." % [expiring[0]["name"], int(ceil(expiring[0]["left"]))], Color(YELLOW)])
		var q := _top_quests(1)
		var room := "MP for %d%% more before the reserve" % int(mp_use)
		if hours_left >= 0.0 and to_reset > 0.0 and hours_left * 3600000.0 < to_reset:
			room = "about %s of MP at this pace" % _span_text(hours_left * 3600000.0)
		elif rate >= 0.0:
			room = "MP lasts to the reset at this pace"
		if q.is_empty():
			do_rows.append(["You have %s." % room, Color(TEAL)])
		else:
			do_rows.append(["You have %s. Top quest: %s %s (%s)." % [room, q[0]["id"], q[0]["name"], q[0]["tab"]], Color(TEAL)])
		var spare := crew_offer(_num(fresh["v"].get("mp")), _num(fresh["v"].get("wk")), BattleLog.iso_ms(str(fresh["v"].get("wkReset", ""))) - now) if str(fresh["v"].get("wkReset", "")) != "" and fresh["v"].get("wk") != null else ""
		if spare != "":
			do_rows.append([spare + " Comms > Crew.", Color(TEAL)])
		var heavy := cold.filter(func(r): return r["recache"] >= 150000.0)
		heavy.sort_custom(func(x, y): return x["recache"] > y["recache"])
		if not heavy.is_empty():
			do_rows.append(["%s has gone cold: replying there re-sends %s tokens. A new chat with Gate in usually costs less." % [heavy[0]["name"], BattleLog.tok(heavy[0]["recache"])], Color("F5A05A")])
		if wk - WK_RESERVE <= 0.0:
			do_rows.append(["Weekly is at its reserve: keep to one tab until %s." % _clock(wk_reset, true), Color(RED)])
	m["do"] = do_rows
	return m


## Another AI's limits as big bars like Claude's. l: {mp, mp_reset, wk, wk_reset, at}, a missing one is left out.
## Its reserves are Settings > Limits "<id>_mp_reserve" and "<id>_wk_reserve"; a new AI only needs a reader that gives the same l.
func _ai_limits(id: String, name_ai: String, l: Dictionary, now: float) -> Array:
	var out: Array = []
	var age := now - float(l.get("at", now))
	for k in [["mp", "5-HOUR", "5-hour limit", 18000000.0, 30.0, 10], ["wk", "WEEK", "weekly limit", 604800000.0, 40.0, 20]]:
		if float(l.get(k[0], -1.0)) < 0.0:
			continue
		var pct := float(l[k[0]])
		var at := float(l.get(str(k[0]) + "_reset", 0.0))
		var lines: Array = []
		var even := -1.0
		if at > now:
			lines.append(["resets in %s (%s)" % [_span_text(at - now), _clock(at, k[0] == "wk")], Look.dim()])
			even = clampf(100.0 * (at - now) / float(k[3]), 0.0, 100.0)
			if k[0] == "wk":
				lines.append(["%d%% ahead of an even pace" % int(pct - even) if pct > even + 2.0 else ("%d%% behind an even pace" % int(even - pct) if pct < even - 2.0 else "right on an even pace"), Color(TEAL) if pct > even + 2.0 else (Color(YELLOW) if pct < even - 2.0 else Color(GREEN))])
		elif at > 0.0:
			pct = 100.0
			lines.append(["reset passed; full again", Look.dim()])
		if age > 900000.0:
			lines.append(["as of %s ago" % _span_text(age), Color(YELLOW)])
		var keep := float(Cfg.data.get("%s_%s_reserve" % [id, k[0]], k[5]))
		out.append({"id": "%s_%s" % [id, k[0]], "title": "%s %s" % [name_ai.to_upper(), k[1]], "note": k[2], "week": k[0] == "wk",
			"d": {"pct": pct, "reserve": keep, "warn": k[4], "color": _limit_color(pct, keep, k[4]), "lines": lines, "even": even if k[0] == "wk" else -1.0}})
	return out


## Usage page: the latest after-battle reports, and today's total.
func _battles_model() -> Dictionary:
	var now := _now_ms()
	var today := Time.get_date_string_from_system()
	var n := 0
	var tk := 0.0
	var by_tab := {}
	for r in battles.reports:
		if Time.get_date_string_from_unix_time(int(float(r["end"]) / 1000.0) + _local_offset_s()) == today:
			n += 1
			tk += BattleLog.fresh(r)
			var e0: Array = by_tab.get(BattleLog.who(r), [0.0, 0])
			by_tab[BattleLog.who(r)] = [float(e0[0]) + BattleLog.fresh(r), int(e0[1]) + 1]
	var rows: Array = []
	for i in range(battles.reports.size() - 1, maxi(-1, battles.reports.size() - 9), -1):
		var r: Dictionary = battles.reports[i]
		var sz := str(r.get("size", "solo"))
		rows.append({"lead": sz.to_upper(), "lead_color": Color(SIZE_HEX.get(sz, TEAL)), "text": str(r["name"]), "right": BattleLog.line(r), "right_color": Color(1, 1, 1, 0.8),
			"line2": "%s  ·  %s in %s  ·  %s ago%s" % [str(r.get("monster", "")), BattleLog.many(int(_num(r.get("calls"))), "call"), _span_text(float(r["end"]) - float(r["start"])), _span_text(now - float(r["end"])),
				("  ·  shared with " + ", ".join(r["with"])) if r.get("with") is Array and not (r["with"] as Array).is_empty() else ""]})
		if str(r.get("ai", "claude")) == "claude" and _num(r.get("calls")) > 1.0:   # a click plays it again
			rows[-1]["act"] = ["meta", "replay:%s:%d" % [r["sid"], int(r["start"])]]
	var top := ""
	var most := 0.0
	for k in by_tab:
		if by_tab[k][0] > most:
			most = by_tab[k][0]
			top = k
	var week := {}
	for r in battles.reports:
		if now - float(r["end"]) < 7.0 * 86400000.0:
			var e: Array = week.get(BattleLog.who(r), [0.0, 0])
			week[BattleLog.who(r)] = [float(e[0]) + BattleLog.fresh(r), int(e[1]) + 1]
	# The last 7 days, oldest first: each day's tokens by tab
	var days: Array = []
	for d in range(6, -1, -1):
		var at := now / 1000.0 + _local_offset_s() - d * 86400.0
		var date := Time.get_date_string_from_unix_time(int(at))
		days.append({"date": date, "label": "Today" if d == 0 else ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][int(Time.get_datetime_dict_from_unix_time(int(at))["weekday"])], "by": {}})
	for r in battles.reports:
		var rd := Time.get_date_string_from_unix_time(int(float(r["end"]) / 1000.0) + _local_offset_s())
		for d in days:
			if d["date"] == rd:
				d["by"][BattleLog.who(r)] = float(d["by"].get(BattleLog.who(r), 0.0)) + BattleLog.fresh(r)
	var first := str(battles.reports[0].get("end", "")) if not battles.reports.is_empty() else ""
	var names := {}
	for q in _board_model([]).get("quests", []):
		names[q["id"]] = q["name"]
	return {"costs": battles.costs(), "costs_week": battles.costs(now - 7.0 * 86400000.0), "quest_names": names, "days": days, "since": _date_text(float(first)) if first != "" and now - float(first) < 6.0 * 86400000.0 else "", "by_day": by_tab, "by_week": week, "rows": rows, "note": "" if n == 0 else "today: %d battle%s · %s tokens%s" % [n, "" if n == 1 else "s", BattleLog.tok(tk), " · most by %s (%s)" % [top, BattleLog.tok(most)] if by_tab.size() > 1 else ""]}


## The tab whose small sounds play: the one picked in mini Scene, else the busiest fight (most calls this turn).
func _sound_focus(tabs: Array) -> String:
	if mini and mini.pinned_sid != "":
		return mini.pinned_sid
	var best := ""
	var best_calls := -1
	for t in tabs:
		if str(t.get("state", "")) != "working":
			continue
		var calls := int((t.get("turn", {}) as Dictionary).get("calls", 0)) if t.get("turn") is Dictionary else 0
		if calls > best_calls:
			best_calls = calls
			best = str(t.get("sessionId", t.get("name", "")))
	return best


# ---- Reset credits, reset log, "Restored!" (2026-11-30) ----
# Several credits: Settings >
# Limits adds them (Enter), they live on the Usage page, and "I used it" takes one away.

const CREDIT_NAMES := {"full": "Full reset", "weekly": "Weekly reset", "session": "5-hour reset"}
const MONTHS := ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
const WHEN_RES := [
	"^(\\d{4})-(\\d{1,2})-(\\d{1,2})(?:[ t,]+(\\d{1,2})(?::(\\d{2}))?(?:\\s*([ap])\\.?m\\.?)?)?",
	"^(\\d{1,2})/(\\d{1,2})(?:/(\\d{2,4}))?(?:,?\\s*(?:at\\s+)?(\\d{1,2})(?::(\\d{2}))?(?:\\s*([ap])\\.?m\\.?)?)?",
	"^(?:[a-z]+,?\\s+)?([a-z]{3})[a-z]*\\.?\\s+(\\d{1,2})(?:st|nd|rd|th)?(?:,?\\s+(\\d{4}))?(?:,?\\s*(?:at\\s+)?(\\d{1,2})(?::(\\d{2}))?(?:\\s*([ap])\\.?m\\.?)?)?",
]
var _when_re: Array = []


## A date the user typed, read as their local time -> unix ms; 0 when blank or unreadable. Takes "Dec 10, 2:00 PM"
## (as claude.ai shows it), "12/10 2pm" and "2026-12-10 14:00". No time: the end of that day. No year: the next one.
func _parse_when(txt: String) -> float:
	var t := txt.strip_edges().to_lower()
	if t == "":
		return 0.0
	if _when_re.is_empty():
		for pat in WHEN_RES:
			var r := RegEx.new()
			r.compile(pat)
			_when_re.append(r)
	var y := 0
	var mo := 0
	var d := 0
	var tm: Array = ["", "", ""]  # hour, minute, a/p
	for i in _when_re.size():
		var m: RegExMatch = (_when_re[i] as RegEx).search(t)
		if m == null:
			continue
		if i == 0:
			y = int(m.get_string(1))
			mo = int(m.get_string(2))
			d = int(m.get_string(3))
		elif i == 1:
			mo = int(m.get_string(1))
			d = int(m.get_string(2))
			if m.get_string(3) != "":
				y = int(m.get_string(3))
				if y < 100:
					y += 2000
		else:
			if not m.get_string(1) in MONTHS:
				continue
			mo = MONTHS.find(m.get_string(1)) + 1
			d = int(m.get_string(2))
			if m.get_string(3) != "":
				y = int(m.get_string(3))
		tm = [m.get_string(4), m.get_string(5), m.get_string(6)]
		break
	if mo < 1 or mo > 12 or d < 1 or d > 31:
		return 0.0
	var hh := 23
	var mi := 59
	if str(tm[0]) != "":
		hh = int(tm[0])
		mi = int(tm[1]) if str(tm[1]) != "" else 0
		if str(tm[2]) != "":
			if hh < 1 or hh > 12:
				return 0.0
			hh = hh % 12 + (12 if str(tm[2]) == "p" else 0)
	if hh > 23 or mi > 59:
		return 0.0
	var year := y if y > 0 else int(Time.get_datetime_dict_from_system()["year"])
	var ms := _local_ms(year, mo, d, hh, mi)
	if y <= 0 and ms < _now_ms() - 86400000.0:
		ms = _local_ms(year + 1, mo, d, hh, mi)  # "Jan 3" typed in December: next year
	return ms


func _local_ms(y: int, mo: int, d: int, hh: int, mi: int) -> float:
	var u := Time.get_unix_time_from_datetime_dict({"year": y, "month": mo, "day": d, "hour": hh, "minute": mi, "second": 0})
	return float(u - _local_offset_s()) * 1000.0


## Unix ms -> "2026-12-10 14:00" (local), the form the credits are kept in.
func _when_text(ms: float) -> String:
	var dd := Time.get_datetime_dict_from_unix_time(int(ms / 1000.0) + _local_offset_s())
	return "%04d-%02d-%02d %02d:%02d" % [int(dd["year"]), int(dd["month"]), int(dd["day"]), int(dd["hour"]), int(dd["minute"])]


## Unix ms -> "Dec 10, 2:00 PM" (local).
func _date_text(ms: float) -> String:
	var dd := Time.get_datetime_dict_from_unix_time(int(ms / 1000.0) + _local_offset_s())
	return "%s %d, %s" % [str(MONTHS[int(dd["month"]) - 1]).capitalize(), int(dd["day"]), _clock(ms, false)]


## Unix ms -> "Dec 10" (local).
func _day_text(ms: float) -> String:
	var dd := Time.get_datetime_dict_from_unix_time(int(ms / 1000.0) + _local_offset_s())
	return "%s %d" % [str(MONTHS[int(dd["month"]) - 1]).capitalize(), int(dd["day"])]


## The reset credits the user noted, soonest to expire first (no expiry noted: last). Each: {id, kind, exp (unix ms,
## 0 = none)}. One whose time has passed leaves the list and goes into the reset log as expired.
func _credits() -> Array:
	_load_resets()
	var now := _now_ms()
	var keep: Array = []
	var out: Array = []
	var gone: Array = []
	for c in resets["credits"]:
		if not (c is Dictionary):
			continue
		var e := _parse_when(str(c.get("expires", "")))
		if e > 0.0 and e <= now:
			gone.append(e)
			continue
		keep.append(c)
		out.append({"id": str(c.get("id", "")), "kind": str(c.get("kind", "full")), "exp": e})
	if not gone.is_empty():
		resets["credits"] = keep
		for at in gone:
			_log_reset("credit_expired", float(at), -1, false)  # saves resets.json
	out.sort_custom(func(p, q):
		var ep: float = p["exp"] if float(p["exp"]) > 0.0 else 1e18
		var eq: float = q["exp"] if float(q["exp"]) > 0.0 else 1e18
		if ep != eq:
			return ep < eq
		return str(p["kind"]) < str(q["kind"]))
	return out


## When each dated credit of one group should be used so they all fit in before they expire: about one every
## `gap`, the tightest spacing any of them needs (the first k to expire, spread over the time to the k-th expiry),
## planned backward from the last expiry. The plan slides with the clock: the next one is always at least one gap
## away, and the gap shrinks as the expiries come closer (then "use one today").
## pace: how long one refill lasts at this week's pace (5-hour credits: this hour's MP pace); 0 when it can't be
## measured yet. -> {due: [unix ms, in expiry order], gap: ms, pace: ms, last: unix ms}
func _credit_plan(group: Array, weekly: bool, pct: float, reset_at: float, now: float) -> Dictionary:
	var dated := group.filter(func(c): return float(c["exp"]) > 0.0)
	var n := dated.size()
	if n == 0:
		return {"due": [], "gap": 0.0, "pace": 0.0, "last": 0.0}
	var gap := 1e18
	for k in n:
		gap = minf(gap, (float(dated[k]["exp"]) - now) / float(k + 1))
	var due: Array = []
	due.resize(n)
	var nxt := 0.0
	for i in range(n - 1, -1, -1):
		var di := float(dated[i]["exp"])
		if i < n - 1:
			di = minf(di, nxt - gap)
		due[i] = di
		nxt = di
	var pace := 0.0
	if weekly:
		var started := reset_at - 7.0 * 86400000.0
		var used := 100.0 - pct
		if reset_at > now and now - started > 12.0 * 3600000.0 and used >= 5.0:
			pace = (100.0 - WK_RESERVE) / used * (now - started)
	else:
		var rate := _mp_per_hour()
		if rate >= 0.5:
			pace = (100.0 - MP_RESERVE) / rate * 3600000.0
	return {"due": due, "gap": gap, "pace": pace, "last": float(dated[n - 1]["exp"])}


## What to do with the credits: {lines: [[text, color, urgent], ...], plan: text}. Nothing on the PC reports them:
## the user types them in. A credit is worth the most when its limit is nearly out and the normal reset is far off;
## one that expires unused is worth nothing. Full and weekly credits go by the week, 5-hour ones by MP.
func _credit_advice(list: Array, mp: float, wk: float, mp_reset: float, wk_reset: float, now: float) -> Dictionary:
	var out := {"lines": [], "plan": ""}
	for weekly in [true, false]:
		var group := list.filter(func(c): return (str(c["kind"]) != "session") == weekly)
		if group.is_empty():
			continue
		var n := group.size()
		var pct := wk if weekly else mp
		var reserve := WK_RESERVE if weekly else MP_RESERVE
		var reset_at := wk_reset if weekly else mp_reset
		var to_reset := reset_at - now if reset_at > now else 0.0
		var soon := 24.0 * 3600000.0 if weekly else 2.0 * 3600000.0
		var what := "the week is" if weekly else "MP is"
		var plan := _credit_plan(group, weekly, pct, reset_at, now)
		var due: Array = plan["due"]
		var nd := due.size()
		var first: float = due[0] if nd > 0 else 0.0
		var last: float = plan["last"]
		var fit := ""
		if nd > 1:
			fit = " to fit %s in before %s" % ["both" if nd == 2 else "all %d" % nd, _day_text(last)]
		var line: Array
		if pct <= reserve and (to_reset > soon or (first > 0.0 and first < reset_at)):
			if to_reset > soon:
				line = ["Use one now: %s at %d%% left, and no reset for %s." % [what, int(pct), _span_text(to_reset)], GOLD, true]
			else:
				line = ["Use one now: %s at %d%% left, and one is due before it resets." % [what, int(pct)], GOLD, true]
		elif pct <= reserve:
			line = ["Wait: %s on its own in %s. Save %s." % ["your week resets" if weekly else "MP resets", _span_text(to_reset), "them" if n > 1 else "it"], TEAL, false]
		elif first > 0.0 and first - now < 86400000.0:
			if nd > 1:
				line = ["Use one today%s." % fit, RED, true]
			else:
				line = ["Use it today: it expires %s (in %s)." % [_date_text(first), _span_text(first - now)], RED, true]
		elif first > 0.0 and first - now < 3.0 * 86400000.0:
			line = ["Due soon: use one by %s (in %s)%s." % [_date_text(first), _span_text(first - now), fit], YELLOW, true]
		elif first > 0.0:
			if nd > 1:
				line = ["Next one due by %s (in %s)%s. Sooner if %s running low." % [_date_text(first), _span_text(first - now), fit, "the week is" if weekly else "MP is"], DIMC, false]
			else:
				line = ["Save it for a %s where you run out with time still to go. Use it by %s at the latest." % ["week" if weekly else "5-hour window", _date_text(first)], DIMC, false]
		else:
			line = ["No expiry noted: save %s for a %s where you run out with time still to go." % ["them" if n > 1 else "it", "week" if weekly else "5-hour window"], DIMC, false]
		(out["lines"] as Array).append(line)
		if nd > 1:
			var days: Array = due.map(func(x): return _day_text(float(x)))
			var gap: float = plan["gap"]
			var pace: float = plan["pace"]
			var txt := "Use-by plan: %s (about one every %s)." % [" · ".join(days), _span_text(gap)]
			var at := "this week's" if weekly else "this hour's"
			if pace > gap * 1.25:
				txt += " At %s pace a refill lasts you about %s; to use them all up, go about %.1f× faster." % [at, _span_text(pace), pace / gap]
			elif pace > 0.0:
				txt += " At %s pace a refill lasts you about %s, so that fits." % [at, _span_text(pace)]
			out["plan"] = str(out["plan"]) + ("" if str(out["plan"]) == "" else "\n  ") + txt
	return out


func _credit_bbcode(mp: float, wk: float, mp_reset: float, wk_reset: float, now: float) -> String:
	var list := _credits()
	var s := "\n[color=#%s][b]RESET CREDITS[/b][/color]  [color=#%s]%syou keep these up to date from claude.ai[/color]\n" % [GOLD, DIMC, ("%d noted · " % list.size()) if not list.is_empty() else ""]
	if list.is_empty():
		return s + "  [color=#%s]None noted. If claude.ai > Settings > Usage lists any under Limit resets, add them in [/color][url=settings]Settings > Limits[/url]\n" % DIMC
	# The same kind and expiry share one row: "Full reset ×3"
	var groups: Array = []
	for c in list:
		if not groups.is_empty() and groups[-1]["kind"] == c["kind"] and float(groups[-1]["exp"]) == float(c["exp"]):
			(groups[-1]["ids"] as Array).append(c["id"])
		else:
			groups.append({"kind": c["kind"], "exp": c["exp"], "ids": [c["id"]]})
	for g in groups:
		var n: int = (g["ids"] as Array).size()
		var e: float = g["exp"]
		var label: String = str(CREDIT_NAMES.get(g["kind"], "Reset")) + (" ×%d" % n if n > 1 else "")
		var exp_txt := "no expiry noted" if e <= 0.0 else "expires %s (in %s)" % [_date_text(e), _span_text(e - now)]
		s += "  [b]%s[/b]  [color=#%s]%s[/color]     [url=credit_used:%s]%s[/url]   [url=credit_remove:%s][color=#%s]remove[/color][/url]\n" % [label, DIMC, exp_txt, g["ids"][0], "I used one" if n > 1 else "I used it", g["ids"][0], DIMC]
	var adv := _credit_advice(list, mp, wk, mp_reset, wk_reset, now)
	for a in adv["lines"]:
		s += "  [color=#%s]%s[/color]\n" % [a[1], a[0]]
	if str(adv["plan"]) != "":
		s += "  [color=#%s]%s[/color]\n" % [DIMC, adv["plan"]]
	s += "  [url=open_usage]Open Claude usage[/url]      [url=settings]Add more[/url]\n"
	return s


## The Usage page's Reset credits panel as data: one row per kind and expiry (with I used it / remove), the
## advice lines and the use-by plan. Same rules as _credit_bbcode.
func _credit_model(mp: float, wk: float, mp_reset: float, wk_reset: float, now: float) -> Dictionary:
	var list := _credits()
	var out := {"note": ("%d noted · you keep these up to date from claude.ai" % list.size()) if not list.is_empty() else "you keep these up to date from claude.ai",
		"groups": [], "lines": []}
	if list.is_empty():
		return out
	var groups: Array = []
	for c in list:
		if not groups.is_empty() and groups[-1]["kind"] == c["kind"] and float(groups[-1]["exp"]) == float(c["exp"]):
			(groups[-1]["ids"] as Array).append(c["id"])
		else:
			groups.append({"kind": c["kind"], "exp": c["exp"], "ids": [c["id"]]})
	for g in groups:
		var n: int = (g["ids"] as Array).size()
		var e: float = g["exp"]
		(out["groups"] as Array).append({"label": str(CREDIT_NAMES.get(g["kind"], "Reset")) + (" ×%d" % n if n > 1 else ""),
			"exp": "no expiry noted" if e <= 0.0 else "expires %s (in %s)" % [_date_text(e), _span_text(e - now)],
			"id": str(g["ids"][0]), "used_label": "I used one" if n > 1 else "I used it"})
	var adv := _credit_advice(list, mp, wk, mp_reset, wk_reset, now)
	for a in adv["lines"]:
		(out["lines"] as Array).append([str(a[0]), Color(str(a[1]))])
	if str(adv["plan"]) != "":
		(out["lines"] as Array).append([str(adv["plan"]).replace("\n  ", "\n"), Look.dim()])
	return out


## The reset log as rows for the Usage page: newest first, 8 at most.
func _reset_log_rows() -> Array:
	_load_resets()
	var lg: Array = resets.get("log", [])
	var names := {"mp": "MP (5-hour) reset", "wk": "Weekly reset", "mp_early": "MP refilled early", "wk_early": "Week refilled early (reset credit?)",
		"gpt_mp": "ChatGPT 5-hour reset", "gpt_wk": "ChatGPT weekly reset", "gpt_mp_early": "ChatGPT 5-hour reset EARLY", "gpt_wk_early": "ChatGPT week reset EARLY",
		"credit_full": "Used a full reset credit", "credit_weekly": "Used a weekly reset credit", "credit_session": "Used a 5-hour reset credit",
		"credit_expired": "A reset credit expired unused"}
	var out: Array = []
	for i in range(lg.size() - 1, -1, -1):
		if out.size() >= 8:
			break
		var e: Dictionary = lg[i]
		var used := int(e.get("used", -1))
		var k := str(e.get("kind"))
		var col := Color(GOLD) if k.begins_with("wk") or k.begins_with("credit") else Color(TEAL)
		if k == "credit_expired":
			col = Color(RED)
		out.append({"when": _clock(float(e.get("at", 0)), true), "what": str(names.get(k, k)), "color": col,
			"used": ("you'd used %d%%" % used) if used >= 0 and used <= 100 else ""})
	return out


func _history_time(at: float) -> String:
	if at <= 0:
		return "unknown"
	return Time.get_datetime_string_from_unix_time(int(at / 1000.0) + _local_offset_s(), true).left(16)


func _history_text(provider: int, days: int, mode: int) -> String:
	var now := _now_ms()
	var entries: Array = resets.get("log", []).duplicate()
	entries.sort_custom(func(a, b): return float(a.at) > float(b.at))
	var lines := PackedStringArray()
	var occasions := {}
	var possible := 0
	var last_credit := ""
	var last_early := ""
	for e in entries:
		var k := str(e.kind)
		var at := float(e.at)
		var gpt := k.begins_with("gpt_")
		if (days > 0 and at < now - days * 86400000.0) or (provider == 1 and gpt) or (provider == 2 and not gpt):
			continue
		var early := k.ends_with("_early")
		var credit := k.begins_with("credit_")
		var guess := str(e.get("how", "")) == "jump"
		var ai := "ChatGPT" if gpt else "Claude"
		var stamp := _history_time(at)
		var title := "Weekly" if k.contains("wk") else "5-hour"
		var source := "scheduled"
		if credit:
			title = "Credit"
			source = "expired" if k == "credit_expired" else "marked used · " + k.trim_prefix("credit_")
			if k != "credit_expired" and last_credit == "":
				last_credit = stamp
		elif early:
			if guess:
				possible += 1
				source = "possible refill · percentage jump"
			else:
				source = "early · inferred from window"
				occasions[ai + str(int(at / 60000.0))] = true
				if last_early == "":
					last_early = stamp
		if (mode == 1 and not early) or (mode == 2 and not credit):
			continue
		var detail := ""
		var used := int(e.get("used", -1))
		if used >= 0 and used <= 100:
			detail += "   ·   %d%% used before reset" % used
		if e.has("seen_at"):
			detail += "   ·   logged " + _history_time(float(e.seen_at))
		if e.has("first_use"):
			detail += "   ·   first activity observed " + _history_time(float(e.first_use))
		lines.append(stamp + "    " + ai + "   /   " + title + "   /   " + source + "\n" + detail.trim_prefix("   ·   "))
	var summary := "%d early occasions   ·   %d possible jumps   ·   Latest early %s" % [occasions.size(), possible, last_early if last_early != "" else "—"]
	if provider != 2:
		summary += "\nLast credit marked used   " + (last_credit if last_credit != "" else "none recorded")
	return summary + "\n\n" + ("No matching records." if lines.is_empty() else "\n\n".join(lines))


func _show_reset_history() -> void:
	if Veil.on:
		return
	_load_resets()
	var popup := AcceptDialog.new()
	popup.title = "Reset history"
	popup.get_ok_button().text = "Close"
	add_child(popup)
	var pane := VBoxContainer.new()
	popup.add_child(pane)
	var bar := HBoxContainer.new()
	pane.add_child(bar)
	var filters: Array[OptionButton] = []
	for choices in [["Both providers", "Claude", "ChatGPT"], ["7 days", "30 days", "All retained"], ["All events", "Early and possible", "Credits"]]:
		var menu := OptionButton.new()
		for choice in choices:
			menu.add_item(choice)
		bar.add_child(menu)
		filters.append(menu)
	var note := Label.new()
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.text = "Current local offset. Same-provider early refills in the same minute count once. Percentage jumps are uncertain. Summary covers the selected provider and period. Event filter applies below."
	pane.add_child(note)
	var body := RichTextLabel.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.selection_enabled = true
	pane.add_child(body)
	var update := func(_i: int):
		body.text = _history_text(filters[0].selected, [7, 30, 0][filters[1].selected], filters[2].selected)
		body.scroll_to_line(0)
	for menu in filters:
		menu.item_selected.connect(update)
	update.call(0)
	popup.visibility_changed.connect(func():
		if not popup.visible:
			popup.queue_free())
	popup.popup_centered_clamped(Vector2i(780, 560), 0.94)


func _usage_meta(meta: Variant) -> void:
	var m := str(meta)
	if m.begins_with("replay:"):
		for r in battles.reports:
			if m == "replay:%s:%d" % [r["sid"], int(r["start"])]:
				_open_replay(r)
	elif m == "history_all":
		_show_reset_history()
	elif m == "open_usage":
		Cfg.open(CLAUDE_USAGE_URL)
	elif m == "settings":
		_show_page("settings")
	elif m.begins_with("credit_used:") or m.begins_with("credit_remove:"):
		# I used it: off the list and into the reset log. remove: off the list only (a typo, a doubled entry).
		var id := m.get_slice(":", 1)
		_load_resets()
		var list: Array = resets["credits"]
		for i in list.size():
			if list[i] is Dictionary and str(list[i].get("id", "")) == id:
				var kind := str(list[i].get("kind", "full"))
				list.remove_at(i)
				if m.begins_with("credit_used:"):
					_log_reset("credit_" + kind, _now_ms(), -1, false)
				else:
					_save_resets()
				break
		_credit_note("", false)
		_refresh()


## The Settings row that adds credits: kind, when it expires, how many, Add. Enter in the date box adds too; the
## box then clears, ready for the next one.
func _credit_add_controls() -> Control:
	var box := HFlowContainer.new()   # wraps in a small window
	box.add_theme_constant_override("h_separation", 6)
	var kinds := [["Full reset", "full"], ["Weekly reset", "weekly"], ["5-hour reset", "session"]]
	var ob := OptionButton.new()
	for i in kinds.size():
		ob.add_item(str(kinds[i][0]), i)
	ob.select(credit_kind_i)
	ob.item_selected.connect(func(i): credit_kind_i = i)
	var le := LineEdit.new()
	le.placeholder_text = "expires: Dec 10 2:00 PM"
	le.custom_minimum_size = Vector2(200, 0)
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.tooltip_text = "When it expires, your time. Dec 10 2:00 PM, 12/10 14:00 and 2026-12-10 14:00 all work. Leave it blank if there's no date."
	var sp := SpinBox.new()
	sp.min_value = 1
	sp.max_value = 10
	sp.value = 1
	sp.prefix = "×"
	sp.tooltip_text = "How many with this kind and expiry."
	var add := Button.new()
	add.text = "Add"
	add.pressed.connect(func(): _credit_add(str(kinds[ob.selected][1]), le, sp))
	le.text_submitted.connect(func(_tx): _credit_add(str(kinds[ob.selected][1]), le, sp))
	box.add_child(ob)
	box.add_child(le)
	box.add_child(sp)
	box.add_child(add)
	return box


func _credit_add(kind: String, le: LineEdit, sp: SpinBox) -> void:
	var txt := le.text.strip_edges()
	var e := 0.0
	if txt != "":
		e = _parse_when(txt)
		if e <= 0.0:
			_credit_note("Couldn't read \"%s\". Try Dec 10 2:00 PM, 12/10 14:00 or 2026-12-10 14:00." % txt, true)
			return
		if e <= _now_ms():
			_credit_note("%s has already passed." % _date_text(e), true)
			return
	_load_resets()
	var n := int(sp.value)
	var stamp := int(_now_ms())
	for i in n:
		(resets["credits"] as Array).append({"id": "%d-%d" % [stamp, i], "kind": kind, "expires": _when_text(e) if e > 0.0 else ""})
	_save_resets()
	le.text = ""
	sp.value = 1
	var what := "%d × %s" % [n, str(CREDIT_NAMES.get(kind, "reset"))] if n > 1 else str(CREDIT_NAMES.get(kind, "Reset"))
	_credit_note("Added %s, %s. It's on the Usage page now." % [what, ("expires " + _date_text(e)) if e > 0.0 else "no expiry noted"], false)
	_refresh()


## The line under the adder: what just happened, then how many are noted.
func _credit_note(msg: String, bad: bool) -> void:
	if credit_note_lab == null or not is_instance_valid(credit_note_lab):
		return
	_load_resets()
	var n := (resets["credits"] as Array).size()
	var count := "None noted yet." if n == 0 else "%d noted; they're listed on the Usage page." % n
	credit_note_lab.text = (msg + "  " if msg != "" else "") + count
	credit_note_lab.add_theme_color_override("font_color", Color(RED) if bad else Color(1, 1, 1, 0.6))


func _load_resets() -> void:
	if resets_loaded:
		return
	resets_loaded = true
	var saved: Variant = preload("res://savefile.gd").read(RESETS_PATH)
	resets = Shape.file(saved, Shape.RESETS)
	if not (resets.get("log") is Array):
		resets["log"] = []
	if not (resets.get("credits") is Array):
		resets["credits"] = []
		# Settings used to hold one credit: move it here, once
		if not Cfg.legacy_credit.is_empty():
			(resets["credits"] as Array).append({"id": "%d-0" % int(_now_ms()), "kind": str(Cfg.legacy_credit["kind"]), "expires": str(Cfg.legacy_credit["expires"])})
		_save_resets()


func _save_resets() -> void:
	if demo or Cfg.read_only:
		return
	preload("res://savefile.gd").write(RESETS_PATH, JSON.stringify(resets))


func _logged(kind: String, at: float) -> bool:
	for e in resets["log"]:
		if str(e.get("kind")) == kind and absf(float(e.get("at", 0)) - at) < 60000.0:
			return true
	return false


## One line in the reset log; `flash` plays the "Restored!" moment (only when it happens while the window is open).
func _log_reset(kind: String, at: float, used: int, flash: bool) -> void:
	_load_resets()
	(resets["log"] as Array).append({"kind": kind, "at": at, "used": used, "seen_at": _now_ms()})
	while (resets["log"] as Array).size() > 2048:
		(resets["log"] as Array).pop_front()
	_save_resets()
	if flash:
		_restore_flash(kind)


## Watches the 5-hour and weekly windows of every AI we can read: Claude (the tabs' vitals) and ChatGPT
## (Codex's session logs, 2026-12-14). A reset time that passes is logged (with how much was used by then); a
## window that starts again before its reset was due (a reset credit, or the AI resetting everyone early, as
## ChatGPT did on 12-11) is logged as an early refill and flashes, so the fresh limit isn't wasted.
func _track_resets(fresh: Dictionary) -> void:
	_load_resets()
	var now := _now_ms()
	var changed := false
	if not fresh.is_empty():
		var v: Dictionary = fresh["v"]
		changed = _track_one("mp", _num(v.get("mp")), _parse_iso_ms(str(v.get("mpReset", ""))), now) or changed
		changed = _track_one("wk", _num(v.get("wk")), _parse_iso_ms(str(v.get("wkReset", ""))), now) or changed
	var gpt := _codex_limits()
	for key in ["mp", "wk"]:
		if gpt.has(key):
			changed = _track_one("gpt_" + key, float(gpt[key]), float(gpt[key + "_reset"]), now) or changed
	# A reset time passing while the window is open: log it and flash
	for key in ["mp", "wk", "gpt_mp", "gpt_wk"]:
		var seen2 := float(resets.get(key + "_reset", 0.0))
		if seen2 > 0.0 and now >= seen2 and not _logged(key, seen2):
			_log_reset(key, seen2, int(100.0 - float(resets.get(key + "_last", 0.0))), now - seen2 < 120000.0)
	if changed:
		_save_resets()


const WINDOW_MS := {"mp": 5.0 * 3600000.0, "wk": 7.0 * 86400000.0}


## One window (key "mp", "wk", "gpt_mp" or "gpt_wk"): pct left now, r its reset time (ms). True if anything changed.
func _track_one(key: String, pct: float, r: float, now: float) -> bool:
	var changed := false
	var seen := float(resets.get(key + "_reset", 0.0))
	var last := float(resets.get(key + "_last", pct))
	var win: float = WINDOW_MS["wk" if key.ends_with("wk") else "mp"]
	var early := false
	# The new window began (its reset minus its length) well before the old reset was due
	if r > 0.0 and seen > 0.0 and r > seen + 600000.0 and r - win < seen - 600000.0:
		early = true
		if not _logged(key + "_early", r - win):
			_log_reset(key + "_early", r - win, int(100.0 - last), true)
	# Refilled while its reset was still ahead (Claude's reset credits)
	elif seen > now + 60000.0 and pct > last + 15.0 and not _logged(key + "_early", now):
		_log_reset(key + "_early", now, int(100.0 - last), false)
		(resets["log"] as Array)[-1]["how"] = "jump"   # a guess from the percent (tabs can disagree, #24): log only
	if r > 0.0 and r != seen:
		if seen > 0.0 and seen <= now and not early and not _logged(key, seen):
			_log_reset(key, seen, int(100.0 - last), false)  # passed while the window was closed
		resets[key + "_reset"] = r
		changed = true
	# A drop in the remaining allowance is evidence of activity, not a provider receipt.
	if pct < last and pct >= 0.0 and r == seen and r > now:
		var log_rows: Array = resets["log"]
		for idx in range(log_rows.size() - 1, -1, -1):
			var entry: Dictionary = log_rows[idx]
			if str(entry.kind) not in [key, key + "_early"]:
				continue
			if not entry.has("first_use") and entry.has("seen_at") and absf(float(entry.at) - (r - win)) < 60000.0 and entry.get("how","") != "jump":
				entry["first_use"] = now
				changed = true
			break
	if pct != last or not resets.has(key + "_last"):
		resets[key + "_last"] = pct
		changed = true
	return changed


# ---- ChatGPT limits from Codex's session logs (2026-12-14) ----
# Each Codex reply writes "rate_limits" into ~/.codex/sessions/<y>/<m>/<d>/rollout-*.jsonl: primary = the 5-hour
# window, secondary = the weekly one (told apart by window_minutes), used_percent and resets_at (unix seconds).
# Only as fresh as the last Codex/ChatGPT-app reply; checked once a minute, the file read only when it changed.
var _codex := {}
var _codex_checked := 0.0
var _codex_file := ""
var _codex_mtime := 0


## Rooms hidden and limits off (setup, step 2) means: nothing of ChatGPT is read or started by itself.
func _gpt_on() -> bool:
	return bool(Cfg.data.get("ai_rooms", true)) or bool(Cfg.data.get("track_codex", true))


func _codex_dir() -> String:
	var d := str(Cfg.data.get("codex_folder", "")).strip_edges()
	if d == "":
		d = OS.get_environment("CODEX_HOME")
	if d == "":
		d = OS.get_environment("USERPROFILE").path_join(".codex")
	return Cfg.folder(d.replace("\\", "/"))


## {mp, wk: percent left, mp_reset, wk_reset: ms, at: ms of the reading} or {} when there is nothing to read.
func _codex_limits() -> Dictionary:
	if not bool(Cfg.data.get("track_codex", true)) or not allowed:
		return {}
	var now := _now_ms()
	if _codex_checked > 0.0 and now - _codex_checked < (3000.0 if now - _live_asked < 15000.0 else 60000.0):
		return _codex_fill(_codex, now)
	_codex_checked = now
	var live := _codex_live(now)
	if not live.is_empty() and float(live["at"]) >= float(_codex.get("at", 0.0)):
		_codex = live
	if now - float(_codex.get("at", 0.0)) < 600000.0:
		return _codex_fill(_codex, now)   # fresh from the source: no need to dig through logs
	var found: Array = _codex_feed.logs   # every log, newest first (the feed keeps the list fresh)
	if found.is_empty():
		_codex_feed._look(_codex_dir().path_join("sessions"))
		found = _codex_feed.logs
	if found.is_empty():
		_codex_checked = 0.0   # still being listed: ask again next second
		return _codex_fill(_codex, now)
	if not (found[0][1] == _codex_file and found[0][0] == _codex_mtime):
		_codex_file = found[0][1]
		_codex_mtime = found[0][0]
		# The newest log can be one of ChatGPT's own "Guardian review" side runs, which carry no limits, so look
		# back through the latest few until one has a reading (2026-12-21: the ChatGPT rows had vanished).
		for f in found.slice(0, 15):
			var got := _codex_read(f[1])
			if not got.is_empty():
				if float(got.get("at", 0.0)) >= float(_codex.get("at", 0.0)):
					_codex = got
				break
	return _codex_fill(_codex, now)


## A reset that already passed means the stored number is old: that limit is full again.
func _codex_fill(c: Dictionary, now: float) -> Dictionary:
	if c.is_empty():
		return {}
	var out := c.duplicate()
	for k in ["mp", "wk"]:
		if out.has(k) and float(out[k + "_reset"]) > 0.0 and now >= float(out[k + "_reset"]):
			out[k] = 100.0
		if out.has(k):
			var mm: Array = _apply_manual("gpt_" + k, float(out[k]), float(out[k + "_reset"]), float(out.get("at", 0.0)))
			out[k] = mm[0]
			out[k + "_reset"] = mm[1]
	return out


# ---- "It reset!" button: mark a window as freshly reset yourself ----
# Click an AI RESETS row on Home: the window shows 100% with a new reset time (now + 5 h or 7 d) until a newer real
# reading arrives, which always wins. Kept in resets.json "manual": {key: ms}.

## [pct, reset ms] for a window, after any reset you marked by hand that is newer than the reading.
func _apply_manual(key: String, pct: float, r: float, reading_at: float) -> Array:
	_load_resets()
	var mk: Dictionary = resets.get("manual", {}) if resets.get("manual") is Dictionary else {}
	var at := float(mk.get(key, 0.0))
	var win: float = WINDOW_MS["wk" if key.ends_with("wk") else "mp"]
	if at > 0.0 and at > reading_at and _now_ms() < at + win:
		return [100.0, at + win]
	return [pct, r]


func _mark_reset(key: String) -> void:
	_load_resets()
	var mk: Dictionary = resets.get("manual", {}) if resets.get("manual") is Dictionary else {}
	var now := _now_ms()
	mk[key] = now
	resets["manual"] = mk
	# The tracker will log this as an early reset; you already know, so the card skips it
	var seen: Array = resets.get("early_seen", []) if resets.get("early_seen") is Array else []
	seen.append(now)
	resets["early_seen"] = seen.slice(-40)
	_save_resets()
	_codex_checked = 0.0
	_refresh()


func _unmark_reset(key: String) -> void:
	_load_resets()
	if resets.get("manual") is Dictionary:
		(resets["manual"] as Dictionary).erase(key)
		_save_resets()
	_codex_checked = 0.0
	_refresh()


func _reset_menu_pick(id: int) -> void:
	if id == 0:
		_mark_reset(_reset_menu_key)
	elif id == 1:
		_unmark_reset(_reset_menu_key)
	elif id == 2:
		_show_page("usage")


var _reset_menu: PopupMenu
var _reset_menu_key := ""
const RESET_LABELS := {"mp": "Claude 5-hour", "wk": "Claude weekly", "gpt_mp": "ChatGPT 5-hour", "gpt_wk": "ChatGPT weekly"}


func _reset_menu_open(key: String) -> void:
	if _reset_menu == null:
		_reset_menu = PopupMenu.new()
		add_child(_reset_menu)
		_reset_menu.id_pressed.connect(_reset_menu_pick)
	_reset_menu_key = key
	_reset_menu.clear()
	var nm := str(RESET_LABELS.get(key, key))
	_reset_menu.add_item("It reset! Mark %s as fresh now (100%%)" % nm, 0)
	var mk: Dictionary = resets.get("manual", {}) if resets.get("manual") is Dictionary else {}
	if mk.has(key):
		_reset_menu.add_item("Undo the reset I marked", 1)
	_reset_menu.add_separator()
	_reset_menu.add_item("Open the Usage page", 2)
	_reset_menu.position = Vector2i(get_window().position) + Vector2i(get_viewport().get_mouse_position())
	_reset_menu.popup()


func _codex_read(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var n := f.get_length()
	var take := mini(n, 600000)
	f.seek(n - take)
	var text := f.get_buffer(take).get_string_from_utf8()
	f.close()
	var idx := text.rfind("\"rate_limits\"")
	if idx < 0:
		return {}
	var ls := text.rfind("\n", idx) + 1
	var le := text.find("\n", idx)
	var j: Variant = JSON.parse_string(text.substr(ls, (le if le > 0 else text.length()) - ls))
	var rl: Variant = _find_key(j, "rate_limits", 0)
	if not (rl is Dictionary):
		return {}
	var out := {"at": _parse_iso_ms(str(j.get("timestamp", ""))) if j is Dictionary else 0.0}
	for w in ["primary", "secondary"]:
		var e: Variant = rl.get(w)
		if e is Dictionary and e.get("used_percent") != null:
			var key := "wk" if int(_num(e.get("window_minutes"))) >= 1440 else "mp"
			out[key] = clampf(100.0 - _num(e.get("used_percent")), 0.0, 100.0)
			out[key + "_reset"] = _num(e.get("resets_at")) * 1000.0
	return out if out.has("mp") or out.has("wk") else {}


static func _find_key(v: Variant, key: String, depth: int) -> Variant:
	if depth > 6:
		return null
	if v is Dictionary:
		if v.has(key):
			return v[key]
		for k in v:
			var r: Variant = _find_key(v[k], key, depth + 1)
			if r != null:
				return r
	elif v is Array:
		for x in v:
			var r2: Variant = _find_key(x, key, depth + 1)
			if r2 != null:
				return r2
	return null


func _reset_log_bbcode() -> String:
	_load_resets()
	var lg: Array = resets.get("log", [])
	var s := "\n[color=#%s][b]RESET LOG[/b][/color]  [color=#%s]newest first[/color]\n" % [GOLD, DIMC]
	if lg.is_empty():
		return s + "  [color=#%s]Nothing yet. Each 5-hour and weekly reset lands here, with how much you'd used.[/color]\n" % DIMC
	var names := {"mp": "MP (5-hour) reset", "wk": "Weekly reset", "mp_early": "MP refilled early", "wk_early": "Week refilled early (reset credit?)",
		"gpt_mp": "ChatGPT 5-hour reset", "gpt_wk": "ChatGPT weekly reset", "gpt_mp_early": "ChatGPT 5-hour reset EARLY", "gpt_wk_early": "ChatGPT week reset EARLY",
		"credit_full": "Used a full reset credit", "credit_weekly": "Used a weekly reset credit", "credit_session": "Used a 5-hour reset credit",
		"credit_expired": "A reset credit expired unused"}
	var shown := 0
	for i in range(lg.size() - 1, -1, -1):
		if shown >= 8:
			break
		var e: Dictionary = lg[i]
		var used := int(e.get("used", -1))
		var k := str(e.get("kind"))
		var col := GOLD if k.begins_with("wk") or k.begins_with("credit") else TEAL
		if k == "credit_expired":
			col = RED
		var used_txt := ("  [color=#%s]you'd used %d%%[/color]" % [DIMC, used]) if used >= 0 and used <= 100 else ""
		s += "  [color=#%s]%s[/color]  [color=#%s]%s[/color]%s\n" % [DIMC, _clock(float(e.get("at", 0)), true).rpad(14), col, names.get(k, k), used_txt]
		shown += 1
	return s


## "MP RESTORED" / "WEEK RESTORED": a short heal flash over the whole window, and a sound.
func _restore_flash(kind: String) -> void:
	var wk := kind.begins_with("wk") or kind.begins_with("gpt_wk") or kind == "credit_full" or kind == "credit_weekly"
	var txt := "WEEK RESTORED" if wk else "MP RESTORED"
	if kind.begins_with("gpt_"):
		txt = "CHATGPT " + ("WEEK" if wk else "5-HOUR") + (" RESET EARLY" if kind.ends_with("_early") else " RESTORED")
	if restore_fx:
		restore_fx.call("play", txt)
	if sfx:
		sfx.call("play", "restore", true, "")


## One limit row: bar (green, yellow under `warn`, red at the reserve), percent left, reset countdown.
func _limit_line(label: String, pct: float, reserve: float, warn: float, reset_ms: float, now: float, with_day: bool) -> String:
	var col := RED if pct <= reserve else (YELLOW if pct <= warn else GREEN)
	var cells := 20
	var fill := clampi(int(round(pct / 100.0 * cells)), 0, cells)
	# Two spaces per cell: one space is too narrow to read as a bar
	var line := "  [b]%s[/b]  [bgcolor=#%s]%s[/bgcolor][bgcolor=#333845]%s[/bgcolor]  [color=#%s]%d%% left[/color]" % [label, col, "  ".repeat(fill), "  ".repeat(cells - fill), col, int(pct)]
	# The countdown sits on its own line so the wider bar never wraps
	if reset_ms > now:
		line += "\n        [color=#%s]resets in %s (%s)[/color]" % [DIMC, _span_text(reset_ms - now), _clock(reset_ms, with_day)]
	elif reset_ms > 0.0:
		line += "\n        [color=#%s]reset passed; full again[/color]" % DIMC
	return line + "\n"


## A feed number that may be missing or null (JSON null) -> 0.
func _num(x: Variant) -> float:
	return float(x) if (x is float or x is int) else 0.0


## "2026-11-23T07:10:00.000Z" -> unix ms (UTC). 0 when it can't be read.
func _parse_iso_ms(iso: String) -> float:
	if iso.length() < 19:
		return 0.0
	var u := Time.get_unix_time_from_datetime_string(iso.left(19))
	return float(u) * 1000.0 if u > 0 else 0.0


## Seconds the local clock is ahead of UTC, from the system's own local time (daylight saving included).
func _local_offset_s() -> int:
	return Time.get_unix_time_from_datetime_dict(Time.get_datetime_dict_from_system()) - int(Time.get_unix_time_from_system())


func _clock(ms: float, with_day: bool) -> String:
	var d := Time.get_datetime_dict_from_unix_time(int(ms / 1000.0) + _local_offset_s())
	var h := int(d["hour"])
	var h12 := h % 12
	if h12 == 0:
		h12 = 12
	var txt := "%d:%02d %s" % [h12, int(d["minute"]), "AM" if h < 12 else "PM"]
	if with_day:
		txt = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][int(d["weekday"])] + " " + txt
	return txt


func _span_text(ms: float) -> String:
	var m := int(ms / 60000.0)
	if m < 1:
		return "under 1m"
	if m < 60:
		return "%dm" % m
	if m < 24 * 60:
		return "%dh %dm" % [int(m / 60.0), m % 60]
	return "%dd %dh" % [int(m / 1440.0), int((m % 1440) / 60.0)]


# ---- Demo mode: 6 busy rooms for the GPU check ----

const DEMO_QUESTS := ["fix the save script crash", "research pixel office apps", "write the Reddit post",
	"run the game and list the errors", "check why the page is slow", "rename the photos by date", "build the world map", "add sounds to the menu"]
const DEMO_SAID := ["Every photo has its date in the name now.\n\n---\n✅ **Result:** 212 photos renamed, none lost.\n\n👉 **Your move:**\n1. **Open the folder** and check a few.\n\n❓ **Decide:**\n1. **Photos without a date:** (A) leave them, (B) use the day the file was made. *My pick: B.*",
	"The world map is drawn.\n\n---\n✅ **Result:** 7 places and the roads between them.\n\n❓ **Decide:**\n1. **Rivers:** (A) yes, (B) no.\n2. **Names on the map:** (A) always, (B) when you point at a place.", "The menu has sounds.\n\n---\n✅ **Result:** open, close and pick each have a sound. Nothing left to do."]
const DEMO_DID := {"tool": ["Read notes.md", "Edit menu.js", "Bash npm run build", "Grep \"title\"", "Read style.css", "Edit player.js"], "test": ["npm test", "run the tests"], "hit": ["Bash failed", "Edit failed"]}


func _make_demo() -> void:
	var names := ["Main Quest", "Web Shop", "Game Jam", "Campaign Notes", "Homework", "Mods", "Photo Sorter", "Research"]
	var now := _now_ms()
	for i in names.size():
		demo_tabs.append({"sessionId": "demo-%d" % i, "openedAt": now - (60.0 - i) * 60000.0, "name": names[i], "state": "working", "hp": 90.0 - i * 11.0,
			"turn": {"startedAt": now - i * 4.0 * 60000.0, "calls": i * 9, "hits": 0, "tests": 0, "summons": 0},
			"size": ["solo", "party", "boss"][i % 3], "battle": {"stranger": i * 4, "kite": i * 3, "abe": i},
			"events": [{"at": now - 1500.0, "kind": "prompt", "text": DEMO_QUESTS[i]}],
			"summonsOut": [{"ally": "Worker", "task": "tidy the old scripts"}, {"ally": "Finder", "task": "find where the title is set"}, {"ally": "Planner", "task": "plan the next level"}].slice(0, i % 4)})
	# Usage page: one tab carries the vitals; the last three wait (warm, expiring, cold)
	demo_tabs[0]["updatedAt"] = now
	demo_tabs[0]["vitals"] = {"hp": 90, "mp": 42, "mpReset": Time.get_datetime_string_from_unix_time(int(now / 1000.0) + 7200) + "Z",
		"wk": 33, "wkReset": Time.get_datetime_string_from_unix_time(int(now / 1000.0) + 2 * 86400) + "Z"}
	for k in 3:
		var t: Dictionary = demo_tabs[5 + k]
		t["state"] = "waiting"
		t["lastTurnEndAt"] = now - [20.0, 50.0, 95.0][k] * 60000.0
		t["waitMs"] = [20.0, 50.0, 95.0][k] * 60000.0
	mp_samples = [{"at": now - 40.0 * 60000.0, "mp": 54.0}]
	for k in 3:   # what the resting tabs last said, so Comms has something to show
		demo_tabs[5 + k]["exchange"] = {"ok": true, "you": DEMO_QUESTS[5 + k], "aura": DEMO_SAID[k], "you_at": "", "aura_at": ""}
	# Causes table in the demo: a low-HP campfire, a needs-you "!", a fresh victory
	demo_tabs[2]["hp"] = 24.0
	demo_tabs[3]["needsAt"] = now - 7.0 * 60000.0
	demo_tabs[3]["questionCode"] = "q0"
	demo_tabs[5]["events"] = [{"at": now - 500.0, "kind": "turn", "ok": true}]
	samples_loaded = true
	_demo_past(names, now)


## A made-up week for the demo's Usage and Guild pages: fights, tools, heroes and beaten monsters. Kept in memory only.
func _demo_past(names: Array, now: float) -> void:
	if not Cfg.read_only:
		return
	var foes := ["glitchmite", "off-by-one", "race-condition", "memory-leak", "spaghetti-hydra"]
	guild_view.state["got"] = {"resin": 11, "mold_d4": 8, "mold_d6": 7, "mold_d8": 3, "mold_d10": 2, "mold_d12": 1, "mold_d20": 1, "ink": 6, "bone": 5, "crimson": 4, "azure": 6, "verdant": 5, "amethyst": 2,
		"herb": 4, "mushroom": 3, "water": 5, "blueleaf": 3, "flour": 4, "honey": 3, "ribs": 2, "ember": 2, "salt": 1, "sugar": 2}   # so the Workshop can be tried
	battles.reports = []
	for i in 26:
		var big: int = [0, 1, 0, 1, 2][i % 5]
		var end := now - (0.6 + pow(i, 1.35) * 1.9) * 3600000.0
		battles.reports.push_front({"sid": "demo-old-%d" % i, "name": names[(i * 3) % names.size()], "ai": "claude", "start": end - (3.0 + big * 14.0) * 60000.0, "end": end, "monster": str(battles_name(foes[i % 5])), "size": ["solo", "party", "boss"][big],
			"in": 30000.0 + big * 90000.0 + (i % 4) * 9000.0, "re": 400000.0 * (big + 1), "out": 4000.0 + big * 11000.0, "help": 0.0, "hp0": 90.0 - i % 30, "hp1": 84.0 - i % 30 - big * 6.0, "mp": 1.0 + big * 2.2, "wk": 0.2, "calls": 6.0 + big * 24.0, "hits": float(i % 3), "tests": float(big), "summons": 0.0})
	battles.since = now - 7.0 * 86400000.0
	battles.tools = {}
	for x in [["Bash", 420, 420], ["Edit", 610, 305], ["Read", 388, 388], ["Grep", 140, 140], ["Write", 90, 45]]:
		battles.tools[x[0]] = {"exp": float(x[1]), "uses": float(x[2])}
	battles.beasts = {}
	for i in foes.size():
		battles.beasts[foes[i]] = {"n": 9.0 - i, "best": 30.0 + i * 12.0, "first": now - 6.0 * 86400000.0, "last": now, "name": battles_name(foes[i])}
	battles.loaded = true
	battles.version += 1
	_reports_seen = battles.version
	roster = {"exp": {"stranger": 640.0, "kite": 910.0, "abe": 380.0, "mage": 720.0, "summoner": 160.0}, "seen": {}, "since": "2026-12-01"}
	roster_loaded = true


static func battles_name(id: String) -> String:
	return id.replace("-", " ").capitalize()


## --demo --pass2-test: two rooms; the first plays every pass 2 animation on a fixed timeline.
func _pass2_script() -> void:
	demo_tabs = demo_tabs.slice(0, 2)
	demo_tabs[1]["state"] = "waiting"  # so the scripted tab holds the sound focus
	demo_tabs[1]["waitMs"] = 120000.0
	var tab: Dictionary = demo_tabs[0]
	tab["size"] = "solo"
	tab["summonsOut"] = []
	tab["state"] = "waiting"
	tab["events"] = []
	var at := func(sec: float, f: Callable): get_tree().create_timer(sec).timeout.connect(f)
	at.call(2.0, func():
		var now := _now_ms()
		tab["state"] = "working"
		tab["turn"] = {"startedAt": now, "calls": 0, "hits": 0, "tests": 0, "summons": 0}
		tab["events"] = [{"at": now, "kind": "prompt", "text": "fix the gate script"}])
	at.call(5.5, func():
		tab["summonsOut"] = [{"ally": "Finder", "task": "scout the files"}]
		(tab["events"] as Array).append({"at": _now_ms(), "kind": "summon", "text": "Finder: scout the files"}))
	at.call(8.0, func(): (tab["events"] as Array).append({"at": _now_ms(), "kind": "hit", "by": "kite", "text": "Edit failed"}))
	at.call(10.0, func():
		tab["summonsOut"] = []
		(tab["events"] as Array).append({"at": _now_ms(), "kind": "return", "text": "Finder came back"}))
	at.call(12.5, func():
		tab["battle"]["kite"] = int(tab["battle"]["kite"]) + 14
		tab["state"] = "waiting"
		tab["waitMs"] = 0.0
		tab["lastTurnEndAt"] = _now_ms()
		(tab["events"] as Array).append({"at": _now_ms(), "kind": "turn", "ok": true}))
	at.call(16.5, func(): tab["needsAt"] = _now_ms())


func _tick_demo() -> void:
	if pass2_test:
		return
	var now := _now_ms()
	for tab in demo_tabs:
		if randf() < 0.12:
			var kind := "hit" if randf() < 0.1 else ("test" if randf() < 0.1 else "tool")
			var evs: Array = tab["events"]
			evs.append({"at": now, "kind": kind, "by": ["stranger", "kite", "mage", "lead"][randi() % 4] if kind == "tool" else "abe", "ok": randf() < 0.7, "text": DEMO_DID[kind][randi() % DEMO_DID[kind].size()]})
			if evs.size() > 30:
				evs.pop_front()
			tab["turn"]["calls"] += 1


func _write_report() -> void:
	var sum := 0.0
	var lo := 1e9
	for s in fps_samples:
		sum += s
		lo = minf(lo, float(s))
	var avg := sum / float(maxi(1, fps_samples.size()))
	var lines := [
		"Party Window perf report (%s, %d rooms, %.0f s)" % ["demo" if demo else "live", (demo_tabs if demo else _load_tabs()).size(), elapsed],
		"fps avg %.1f, low %.1f (cap 30)" % [avg, lo],
		"frame process time %.2f ms" % (Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0),
		"static memory %.1f MB" % (Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0),
		"drawing engine %s" % RenderingServer.get_current_rendering_method(),
		"video memory %.1f MB" % (Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0),
		"draw calls per frame %d" % int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
	]
	var f := FileAccess.open(log_path, FileAccess.WRITE)
	if f:
		f.store_string("\n".join(lines) + "\n")
		f.close()


# ---------- settings (page 7) and map (page 6) ----------

func _size(node: Control, prop: String, base: int) -> void:
	sized.append([node, prop, base])
	node.add_theme_font_size_override(prop, Cfg.fs(base))


## Push the settings into every page: fonts, sizes, contrast, limits, paths, frame cap, rooms.
var _look_was: Array = []


func _apply_settings() -> void:
	_veil_sync()
	Look.use(str(Cfg.data.get("theme", Look.DEFAULT)))
	DIMC = Look.dim().to_html(false)
	# Touching the shared theme lays out every control again (about 2 s with the Settings page built), so only do it when the
	# look or the letters changed. Before 2026-12-27 every switch and slider froze the window for that long.
	var look_now := [Look.t.hash(), Cfg.data.get("text_size"), Cfg.data.get("font"), Cfg.data.get("heading_font"), Cfg.data.get("contrast")]
	var restyle := look_now != _look_was
	_look_was = look_now
	if restyle:
		RenderingServer.set_default_clear_color(Look.col("bg"))   # what shows for a moment while the window changes size: it was a grey flash
		theme = null   # off while it changes, back on below: laid out once instead of after every change (6 s became 0.5 s)
		Look.style_ui(ui_theme)
	if skin_bg:
		skin_bg.refresh()
	if skin_fx:
		skin_fx.refresh()
	header.add_theme_color_override("font_color", Look.col("title"))
	sub.add_theme_color_override("font_color", Look.dim())
	# Text pages get a solid panel so busy theme backgrounds never sit behind the words
	for pn in ["settings", "party"]:
		var node: Control = page_nodes.get(pn)
		if node:
			var psb := StyleBoxFlat.new()
			psb.bg_color = Color(Look.col("panel"), 0.94)
			psb.border_color = Color(Look.col("border"), 0.5)
			psb.set_border_width_all(1)
			psb.set_corner_radius_all(mini(Look.radius(), 12))
			psb.set_content_margin_all(10)
			node.add_theme_stylebox_override("normal" if node is RichTextLabel else "panel", psb)
	if card_panel:
		var csb := card_panel.get_theme_stylebox("panel") as StyleBoxFlat
		csb.bg_color = Color(Look.col("panel"), 0.98)
		csb.border_color = Color(Look.col("accent"), 0.8)
		csb.set_corner_radius_all(mini(Look.radius() + 2, 16))
		csb.set_border_width_all(maxi(1, int(Look.border_w())))
	BOARD_STATE = str(Cfg.data.get("board_file", "")).strip_edges().replace("\\", "/")
	if BOARD_STATE == "":
		BOARD_STATE = _user_home().replace("\\", "/") + "/Desktop/Claude/Hub/Reports/.quest-state.json"
	BOARD_STATE = Cfg.folder(BOARD_STATE)
	hub_board = BOARD_STATE
	own_quests = not FileAccess.file_exists(BOARD_STATE)   # no Hub here: GRIND keeps the list itself
	if own_quests:
		BOARD_STATE = OwnQuests.PATH
	if own_bar:
		_own_fill()
	MP_RESERVE = float(Cfg.data.get("mp_reserve", 10))
	WK_RESERVE = float(Cfg.data.get("wk_reserve", 20))
	CACHE_TTL_MIN = float(Cfg.data.get("cache_ttl", 60))
	var cf := str(Cfg.data.get("claude_folder", "")).strip_edges().replace("\\", "/")
	home = Cfg.folder(cf) if cf != "" else _default_claude_dir()
	if not allowed:
		home = ProjectSettings.globalize_path("user://not-allowed-yet")   # empty on purpose
		BOARD_STATE = OwnQuests.PATH
		own_quests = true
	if restyle:
		ui_theme.default_font = Cfg.font()
		ui_theme.default_font_size = Cfg.fs(14)
		ui_theme.set_font("bold_font", "RichTextLabel", Cfg.bold_font())
		for item in sized:
			if is_instance_valid(item[0]):
				(item[0] as Control).add_theme_font_size_override(item[1], Cfg.fs(item[2]))
		theme = ui_theme
	header.add_theme_font_override("font", Cfg.heading_font())
	_awake_until = elapsed + 2.0
	_pace_frames()
	# "Open this window when a Claude tab starts": party-hud looks for this flag file at each session start
	if not Cfg.read_only and allowed:
		var flag := home + "/hud/party-window/open-with-claude.on"
		if bool(Cfg.data.get("open_with_claude", false)):
			if not FileAccess.file_exists(flag):
				var ff := FileAccess.open(flag, FileAccess.WRITE)
				if ff:
					ff.store_string("on\n")
		elif FileAccess.file_exists(flag):
			DirAccess.remove_absolute(flag)
	get_window().always_on_top = mini_on or bool(Cfg.data.get("on_top", false))
	_rooms_to_view()
	if town:
		if ("stage" in town) != _town_is_3d():
			var reopen_town := town.visible
			town.hide()
			town.queue_free()
			town = null
			if reopen_town:
				_open_town.call_deferred()
		else:
			town.apply_cfg()
	for room in rooms:
		room.apply_cfg()
	if set_preview:
		for room in set_preview.get_children():
			room.apply_cfg()
	_build_room_bar()
	_fit_nav.call_deferred()
	if home_view:
		home_view.queue_redraw()
	if usage_view:
		usage_view.queue_redraw()
		board_view.queue_redraw()
		if plate_view.visible:
			plate_view.build()
		guild_view.queue_redraw()
	if tavern_view and tavern_view.is_inside_tree():
		tavern_view.build()
	board_read = -1000.0
	_refresh()


var _stripe_i := 0


## Settings page (rebuilt 2026-12-24: categories on the left that stay put,
## a search box over all of them, one framed card per section. Every option has a short name with its explanation
## underneath, a "reset" button while it differs from the default, and goes dim (with the reason) while another
## setting makes it do nothing. Same schema and saving as before.
var _sb: Control                 # the card body rows go into while building
var _set_rows: Array = []        # [search text, row node, card, key] for the search box
var _set_cards := {}             # section name -> card
var _set_meta := {}              # key -> {reset: Button, row: Control, note: Label, note_text: String, def}
var _empty_search: Label
var _set_query := ""
var _set_idle_open := {}        # section card -> showing its options that do nothing right now
var _set_changed := false        # "Changed only"
var _set_cat := "Performance"
var _set_ncols := 0              # built with this many columns; a resize past a step rebuilds
var _set_cat_btns := {}
const SET_CATS := [
	["Performance", ["Performance", "Town and battles"]],
	["Look", ["Look", "Text"]],
	["Battles", ["Town and battles", "Battle layout", "Heroes", "In the fight", "Resting and reports", "ChatGPT rooms"]],
	["Pages", ["Home", "Board page", "Guild page", "Radar page", "Comms page"]],
	["Window & sound", ["Window", "Sound"]],
	["Limits", ["Limits"]],
	["Files & tools", ["Data", "Tools"]],
	["About & credits", ["About", "Credits"]],
]
const SECTION_NOTES := {
	"Performance": "Eco shows one fight in 3D, Balanced two, Quality eight. For the lightest GRIND: 2D battles, Eco and the Light engine. Your styles stay yours.",
	"Town and battles": "Mix styles freely. Try 2D battles with a walkable 3D town. No extra AI calls.",
	"Look": "Theme, background and screen effects.",
	"Text": "Size, fonts and contrast.",
	"Battle layout": "How the rooms are arranged and sized.",
	"Heroes": "Which hero does each job.",
	"In the fight": "What plays while a tab is working.",
	"Resting and reports": "What a room shows between fights.",
	"ChatGPT rooms": "ChatGPT desktop's Work/Codex chats, as rooms.",
	"Home": "Colours and tiles.",
	"Board page": "Lanes, cards and legend.",
	"Guild page": "Loot, dice and potions.",
	"Radar page": "The big ring and its feed.",
	"Comms page": "Which AI is which, and what turns up under To review.",
	"Window": "Start page, speed and page changes.",
	"Sound": "Which sounds play, and how loud.",
	"Limits": "Usage reserves, the prompt cache, and reset credits.",
	"Data": "Where GRIND reads its files. Leave a box blank for the default.",
}
## key -> [the setting it depends on, the values that make it matter, what to say otherwise]
const SET_NEEDS := {
	"rooms3d": ["battle_view", ["3d"], "Choose 3D battles to use this limit"],
	"bg_anim": ["calm", [false], "Off while Calm mode is on"],
	"page_fx": ["calm", [false], "Off while Calm mode is on"],
	"shake": ["calm", [false], "Off while Calm mode is on"],
	"columns": ["room_layout", ["grid"], "Only in the Grid layout"],
	"bar_columns": ["room_layout", ["bars"], "Only in the Bars layout"],
	"bar_height": ["room_layout", ["bars"], "Only in the Bars layout"],
	"free_snap": ["room_layout", ["free"], "Only in the Free layout"],
	"free_overlap": ["room_layout", ["free"], "Only in the Free layout"],
	"room_size": ["room_layout", ["grid", "bars"], "Free rooms have their own sizes"],
	"hero_attacker": ["hero_art", ["tonzoffun"], "Classic art uses its own"],
	"hero_ranger": ["hero_art", ["tonzoffun"], "Classic art uses its own"],
	"hero_healer": ["hero_art", ["tonzoffun"], "Classic art uses its own"],
	"camp_min": ["idle_view", ["both"], "Only when resting tabs show camp, then the HP circle"],
	"ai_exp": ["ai_rooms", [true], "Turn on ChatGPT rooms first"],
	"ai_rooms_min": ["ai_rooms", [true], "Turn on ChatGPT rooms first"],
	"codex_folder": ["track_codex", [true], "Turn on ChatGPT limits first"],
	"sound_volume": ["sound_on", [true], "Sounds are off"],
	"sound_pack": ["sound_on", [true], "Sounds are off"],
	"sound_moves": ["sound_on", [true], "Sounds are off"],
	"sound_big": ["sound_on", [true], "Sounds are off"],
	"sound_needs": ["sound_on", [true], "Sounds are off"],
	"sound_ui": ["sound_on", [true], "Sounds are off"],
	"sound_ambience": ["sound_on", [true], "Sounds are off"],
}


static func _set_cols_for(w: float) -> int:
	return 3 if w >= 1300.0 else (1 if w < 900.0 else 2)   # 1 = one column, categories on top; 2 = with the sidebar; 3 = sidebar + two columns


## "Name (explanation)" or "Name: explanation" -> [name, explanation].
static func _set_words(label: String) -> Array:
	var name := label
	var notes: Array = []
	if name.ends_with(")") and name.contains(" ("):
		var i := name.find(" (")
		notes.append(name.substr(i + 2, name.length() - i - 3))
		name = name.left(i)
	if name.contains(": "):
		var j := name.find(": ")
		notes.push_front(name.substr(j + 2))
		name = name.left(j)
	var note := " · ".join(notes)
	return [name, note.left(1).to_upper() + note.substr(1)]


func _build_settings() -> void:
	_stripe_i = 0
	for bx in [settings_box, set_top, set_side]:
		for ch in bx.get_children():
			bx.remove_child(ch)
			ch.queue_free()
	_set_rows.clear()
	_set_idle_open.clear()
	_set_cards.clear()
	_set_meta.clear()
	_set_cat_btns.clear()
	settings_box.add_theme_constant_override("separation", 10)
	var search := LineEdit.new()
	search.placeholder_text = "Search every setting…"
	search.clear_button_enabled = true
	search.custom_minimum_size = Vector2(225, 0)
	search.text = _set_query
	search.text_changed.connect(func(tx: String):
		_set_query = tx
		_filter_settings())
	set_top.add_child(search)
	var chb := Button.new()
	chb.text = "Changed only"
	chb.toggle_mode = true
	chb.button_pressed = _set_changed
	chb.focus_mode = Control.FOCUS_ALL
	chb.tooltip_text = "Show only what you've changed from the defaults."
	chb.toggled.connect(func(on: bool):
		_set_changed = on
		_filter_settings())
	set_top.add_child(chb)
	var intro := Label.new()
	intro.text = "Preview only" if Cfg.read_only or demo else "Saves automatically"
	intro.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	intro.add_theme_color_override("font_color", Look.dim())
	set_top.add_child(intro)
	# Categories: a sidebar when there's room, a row of buttons on top when there isn't
	_set_ncols = _set_cols_for(size.x)
	set_body.vertical = _set_ncols == 1
	set_side.custom_minimum_size.x = 0.0 if _set_ncols == 1 else 130.0 * Cfg.scale()
	for ct in SET_CATS:
		var cb0 := Button.new()
		cb0.text = ct[0]
		cb0.toggle_mode = true
		cb0.focus_mode = Control.FOCUS_ALL
		cb0.alignment = HORIZONTAL_ALIGNMENT_LEFT if _set_ncols > 1 else HORIZONTAL_ALIGNMENT_CENTER
		cb0.custom_minimum_size.x = set_side.custom_minimum_size.x
		cb0.tooltip_text = ", ".join(ct[1])
		for st in ["font_pressed_color", "font_hover_pressed_color"]:
			cb0.add_theme_color_override(st, Color(GOLD))
		var cname: String = ct[0]
		cb0.pressed.connect(func(): _pick_cat(cname))
		set_side.add_child(cb0)
		_set_cat_btns[cname] = cb0
	var cols_box := HBoxContainer.new()
	cols_box.add_theme_constant_override("separation", 12)
	settings_box.add_child(cols_box)
	_empty_search = Label.new()
	_empty_search.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	settings_box.add_child(_empty_search)
	var cols: Array = []
	var rows_in := [0, 0]
	var cat_now := ""
	for ci in (2 if _set_ncols == 3 else 1):
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 12)
		cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cols_box.add_child(cv)
		cols.append(cv)
	var sec_rows := {}
	var cur_sec := ""
	for row in Cfg.SCHEMA:
		if str(row[2]) == "section":
			cur_sec = str(row[1])
		else:
			sec_rows[cur_sec] = int(sec_rows.get(cur_sec, 0)) + (4 if str(row[2]) in ["theme", "credit_add"] else 1)
	var card: Control = null
	for row in Cfg.SCHEMA:
		var key: String = row[0]
		var kind: String = row[2]
		if kind == "section":
			var name := str(row[1])
			card = _settings_card(name, str(SECTION_NOTES.get(name, "")))
			var in_cat := ""
			for ct in SET_CATS:
				if name in ct[1] and in_cat == "":   # "Town and battles" stands in two categories: the first one places it
					in_cat = ct[0]
			if in_cat != cat_now:   # each category balances its own two columns
				cat_now = in_cat
				rows_in = [0, 0]
			var pick := 0 if (cols.size() == 1 or rows_in[0] <= rows_in[1]) else 1
			(cols[pick] as Control).add_child(card)
			rows_in[pick] += int(sec_rows.get(name, 1)) + 2
			_set_cards[name] = card
			_stripe_i = 0
			continue
		# The reset-credit adder has four controls: they go under its label instead of beside it
		var line: BoxContainer = VBoxContainer.new() if kind == "credit_add" else HBoxContainer.new()
		line.add_theme_constant_override("separation", 6 if kind == "credit_add" else 12)
		var holder_node: Control = line
		_stripe_i += 1
		if bool(Cfg.data.get("settings_stripes", true)):
			# Each row sits on its own band (every other one shaded) so the eye can follow it across
			var band := PanelContainer.new()
			var bsb := StyleBoxFlat.new()
			bsb.bg_color = Color(Look.col("panel_alt"), 0.85) if _stripe_i % 2 == 0 else Color(Look.col("panel_alt"), 0.35)
			bsb.border_color = Color(Look.col("accent"), 0.0)
			bsb.set_corner_radius_all(mini(Look.radius(), 6))
			bsb.content_margin_left = 8
			bsb.content_margin_right = 6
			bsb.content_margin_top = 3
			bsb.content_margin_bottom = 3
			band.add_theme_stylebox_override("panel", bsb)
			band.mouse_entered.connect(func(): bsb.border_color = Color(Look.col("accent"), 0.8); bsb.set_border_width_all(1))
			band.mouse_exited.connect(func(): bsb.set_border_width_all(0))
			band.mouse_filter = Control.MOUSE_FILTER_PASS
			_sb.add_child(band)
			band.add_child(line)
			holder_node = band
		else:
			_sb.add_child(line)
		# The option's name, its explanation in small print underneath, and "reset" while it isn't at its default
		var nt: Array = _set_words(str(row[1]))
		nt[1] = Packs.note(key, nt[1])   # a part that isn't there says so here
		var lv := VBoxContainer.new()
		lv.add_theme_constant_override("separation", 0)
		lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(lv)
		var lab := Label.new()
		lab.text = nt[0]
		lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lv.add_child(lab)
		var small := Label.new()
		small.text = nt[1]
		small.visible = small.text != ""
		small.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		small.add_theme_font_size_override("font_size", Cfg.fs(11))
		small.add_theme_color_override("font_color", Look.dim())
		lv.add_child(small)
		if key != "":
			var rb := Button.new()
			rb.text = "reset"
			rb.focus_mode = Control.FOCUS_ALL
			rb.flat = true
			rb.visible = false
			rb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			rb.add_theme_font_size_override("font_size", Cfg.fs(11))
			rb.add_theme_color_override("font_color", Color(GOLD))
			rb.tooltip_text = "Back to the default"
			var dflt: Variant = row[4]
			rb.pressed.connect(func():
				_set_cfg(key, dflt)
				_build_settings.call_deferred())
			line.add_child(rb)
			_set_meta[key] = {"reset": rb, "row": line, "note": small, "note_text": nt[1], "def": dflt}
		var val: Variant = Cfg.data.get(key)
		var ctl: Control = null
		var words := str(row[1]) + " " + key.replace("_", " ") + " " + cat_now
		match kind:
			"theme":
				var tb := OptionButton.new()
				var themes: Array = Look.list()
				for i in themes.size():
					tb.add_item(str(themes[i][1]), i)
					words += " " + str(themes[i][1])
					if str(themes[i][0]) == str(val):
						tb.select(i)
				tb.item_selected.connect(func(i): _set_cfg("theme", str(themes[i][0])))
				ctl = tb
			"choice":
				var ob := OptionButton.new()
				var opts: Array = row[3]
				if key in ["font", "heading_font"] and str(val).begins_with("file:"):
					opts = opts + [["Theme font (%s)" % str(val).get_file(), val]]
				for i in opts.size():
					var face: Texture2D = _hero_face(str(opts[i][1])) if key.begins_with("hero_") and key != "hero_art" else null
					if face:
						ob.add_icon_item(face, str(opts[i][0]), i)   # see who you're picking
					else:
						ob.add_item(str(opts[i][0]), i)
					words += " " + str(opts[i][0])
					ob.set_item_disabled(i, Packs.closed(key, opts[i][1]))
					if _same(opts[i][1], Packs.shown(key, val)):
						ob.select(i)
				ob.item_selected.connect(func(i): _set_cfg(key, opts[i][1]))
				ctl = ob
			"bool":
				var cb := CheckButton.new()
				cb.button_pressed = bool(val)
				cb.toggled.connect(func(on): _set_cfg(key, on))
				ctl = cb
			"int":
				var sp := SpinBox.new()
				sp.min_value = row[3][0]
				sp.max_value = row[3][1]
				sp.value = float(val)
				sp.value_changed.connect(func(v): _set_cfg(key, int(v)))
				ctl = sp
			"credit_add":
				ctl = _credit_add_controls()
				words += " reset credit"
			"color":
				ctl = _color_controls(key, str(val))
			"text":
				var le := LineEdit.new()
				le.text = str(val)
				le.text_submitted.connect(func(tx): _set_cfg(key, tx))
				le.focus_exited.connect(func(): _set_cfg(key, le.text))
				ctl = le
		if ctl == null:
			continue
		ctl.custom_minimum_size = Vector2(260, 0)
		if ctl is CheckButton:
			# A switch keeps its own small size, at the left of the same column as the other controls
			ctl.custom_minimum_size = Vector2.ZERO
			var holder := HBoxContainer.new()
			holder.custom_minimum_size = Vector2(260, 0)
			holder.add_child(ctl)
			ctl = holder
		if ctl is OptionButton:
			# Long choices are cut with "…" instead of widening the box, so every box starts at the same place
			(ctl as OptionButton).fit_to_longest_item = false
			(ctl as OptionButton).clip_text = true
			(ctl as OptionButton).text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			ctl.tooltip_text = (ctl as OptionButton).get_item_text((ctl as OptionButton).selected)
		ctl.size_flags_horizontal = Control.SIZE_SHRINK_END
		ctl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(ctl)
		_set_rows.append([words.to_lower(), holder_node, card, key])
		if kind == "credit_add":
			credit_note_lab = Label.new()
			credit_note_lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_sb.add_child(credit_note_lab)
			_set_rows.append(["reset credit", credit_note_lab, card])
			_credit_note("Pick the kind, type when it expires, how many, then Enter.", false)
		if kind == "theme":
			_theme_rows()
	# Tools: the one-off buttons, each with a line saying what it does
	card = _settings_card("Tools", "Checks, tests and resets. Nothing here runs on its own.")
	(cols[cols.size() - 1] as Control).add_child(card)
	_set_cards["Tools"] = card
	for b in [["Run the setup again", "The first-run questions, starting from what you have now. Also tests the connection to Claude.", _wizard_start],
			["Read the guide", "Every page in plain words, with things to try. Also in Comms, under To review.", func(): _open_guide()],
			["Report a problem", "Opens a form on GRIND's GitHub page in your browser. Nothing is sent until you press the button there.", _report],
			["Take the tour", "A one-minute walk through the pages. It changes nothing; Esc leaves it.", _tour_start],
			["Updates", "What changed in Claude Code and ChatGPT, whether GRIND still fits, and what to do about it.", func(): updates.open()],
			["Check my setup", "Checks the Claude folder, chat history, the battle feed, the Hub board and more. Read-only.", _open_doctor],
			["Play every sound", "Plays each sound of the chosen pack once, 1.6 s apart (about 35 s).", func(): if sfx: sfx.call("play_all")],
			["Reset room order and positions", "Rooms go back to their default order and spots.", _reset_rooms],
			["Reset the page order", "The page buttons go back to Home, Battles, Radar, Usage, Board, Guild, Settings.", _reset_order],
			["Reset everything to defaults", "All settings, folders and layouts go back to their defaults. Heroes, loot, outfits and quests stay. Asks once more.", _reset_cfg]]:
		var tl := BoxContainer.new()
		tl.vertical = _set_ncols == 1 and size.x < 620.0   # the line under its button when there is no room beside it
		tl.add_theme_constant_override("separation", 12)
		var tb2 := Button.new()
		tb2.text = b[0]
		tb2.custom_minimum_size = Vector2(250, 0)
		tb2.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if b[2] == _reset_cfg:   # can't be undone: the first press only asks
			tb2.pressed.connect(_ask_twice.bind(tb2, "Press again to reset", _reset_cfg))
		else:
			tb2.pressed.connect(b[2])
		tl.add_child(tb2)
		var td := Label.new()
		td.text = b[1]
		td.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		td.add_theme_font_size_override("font_size", Cfg.fs(11))
		td.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		td.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		td.add_theme_color_override("font_color", Look.dim())
		tl.add_child(td)
		_sb.add_child(tl)
		_set_rows.append([(str(b[0]) + " " + str(b[1])).to_lower(), tl, card])
	var tip := Label.new()
	tip.text = "Page order: drag a page button onto another to swap them; number keys follow the order. Battle rooms: drag a room's title onto another room to swap them, or pick the Free layout to move and resize rooms anywhere."
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.add_theme_color_override("font_color", Look.dim())
	_sb.add_child(tip)
	_set_rows.append([tip.text.to_lower(), tip, card])
	var where := Label.new()
	where.text = "Settings file: " + ("none, this is the demo" if demo else ProjectSettings.globalize_path(Cfg.PATH))
	where.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	where.add_theme_color_override("font_color", Color(Look.dim(), 0.8))
	_sb.add_child(where)
	_set_rows.append(["settings file " + where.text.to_lower(), where, card])
	_about_cards(cols)
	for name in _set_cards:   # the last line of each card
		var cd: Control = _set_cards[name]
		var mb := Button.new()
		mb.flat = true
		mb.focus_mode = Control.FOCUS_ALL
		mb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		mb.visible = false
		mb.add_theme_font_size_override("font_size", Cfg.fs(12))
		mb.add_theme_color_override("font_color", Look.dim())
		mb.pressed.connect(func():
			_set_idle_open[cd] = not bool(_set_idle_open.get(cd, false))
			_filter_settings())
		cd.get_child(0).add_child(mb)
		cd.set_meta("more", mb)
	_settings_sync()


## A hero's portrait for the pickers (its first standing frame when there's no portrait).
var _faces := {}


func _hero_face(id: String) -> Texture2D:
	if not _faces.has(id):
		var img := Look.load_image("res://sprites/tonzoffun/portraits/%s-portrait.png" % id)
		if img == null:
			var sh := Look.load_image("res://sprites/%s.png" % id)
			if sh:
				var cell := sh.get_region(Rect2i(0, 0, 96, 104))
				var used := cell.get_used_rect()
				var s := mini(used.size.x, used.size.y)
				img = cell.get_region(Rect2i(used.position.x + int((used.size.x - s) / 2.0), used.position.y, s, s))
		if img:
			img.resize(32, 32, Image.INTERPOLATE_LANCZOS)
		_faces[id] = ImageTexture.create_from_image(img) if img else null
	return _faces[id]


func _pick_cat(name: String) -> void:
	_set_cat = name
	if _set_query != "" or _set_changed:   # picking a category leaves the search
		_set_query = ""
		_set_changed = false
		for c in set_top.get_children():
			if c is LineEdit:
				(c as LineEdit).text = ""
			elif c is Button:
				(c as Button).set_pressed_no_signal(false)
	_filter_settings()
	(settings_box.get_parent() as ScrollContainer).scroll_vertical = 0


func _is_changed(key: String) -> bool:
	return _set_meta.has(key) and not _same(Cfg.data.get(key), _set_meta[key]["def"])


## After any change: which options show "reset", and which are dim because another setting makes them do nothing.
func _settings_sync() -> void:
	_settings_dim()
	_filter_settings()   # an option that just started or stopped mattering comes or goes


func _set_applies(key: String) -> bool:
	return not SET_NEEDS.has(key) or (SET_NEEDS[key][1] as Array).any(func(v): return _same(v, Packs.shown(SET_NEEDS[key][0], Cfg.data.get(SET_NEEDS[key][0]))))


func _settings_dim() -> void:
	for key in _set_meta:
		var mt: Dictionary = _set_meta[key]
		if not is_instance_valid(mt["row"]):
			continue
		(mt["reset"] as Button).visible = _is_changed(key)
		if SET_NEEDS.has(key):
			var nd: Array = SET_NEEDS[key]
			var on: bool = (nd[1] as Array).any(func(v): return _same(v, Packs.shown(nd[0], Cfg.data.get(nd[0]))))
			(mt["row"] as Control).modulate.a = 1.0 if on else 0.45
			var nl: Label = mt["note"]
			nl.text = str(mt["note_text"]) if on else Packs.note(key, str(nd[2]))
			nl.visible = nl.text != ""


## A section card: a framed panel with the section's title and a line about it. Sets _sb to its body.
func _settings_card(title: String, note: String) -> Control:
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(Look.col("panel"), 0.92)
	sb.border_color = Color(Look.col("accent"), 0.55)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(Look.radius())
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 12
	sb.shadow_color = Color(0, 0, 0, 0.3)
	sb.shadow_size = 4
	card.add_theme_stylebox_override("panel", sb)
	card.custom_minimum_size = Vector2(0, 0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	card.add_child(v)
	var head := VBoxContainer.new()   # the note under the title: beside it, long ones got four short lines
	head.add_theme_constant_override("separation", 0)
	v.add_child(head)
	var h := Label.new()
	h.text = title.to_upper()
	h.add_theme_color_override("font_color", Color(GOLD))
	h.add_theme_font_override("font", Cfg.heading_font())
	h.add_theme_font_size_override("font_size", Cfg.fs(17))
	head.add_child(h)
	if note != "":
		var n := Label.new()
		n.text = note
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		n.add_theme_color_override("font_color", Look.dim())
		n.add_theme_font_size_override("font_size", Cfg.fs(12))
		head.add_child(n)
	var rule := ColorRect.new()
	rule.color = Color(Look.col("accent"), 0.35)
	rule.custom_minimum_size = Vector2(0, 1)
	v.add_child(rule)
	_sb = v
	return card


## What shows: the picked category, or (searching, or "Changed only") every matching option from all of them.
func _filter_settings() -> void:
	var q := _set_query.strip_edges().to_lower()
	var everywhere := q != "" or _set_changed
	var shown := {}
	var idle := {}
	for r in _set_rows:
		var node: Control = r[1]
		if not is_instance_valid(node):
			continue
		var ok: bool = q == "" or Array(q.split(" ", false)).all(func(token): return str(r[0]).contains(token))
		if _set_changed:
			ok = ok and r.size() > 3 and _is_changed(str(r[3]))
		if ok and not everywhere and r.size() > 3 and not _set_applies(str(r[3])):
			idle[r[2]] = (idle.get(r[2], []) as Array) + [r[3]]   # does nothing right now: out of the way
			ok = bool(_set_idle_open.get(r[2], false))
		node.visible = ok
		if ok:
			shown[r[2]] = true
	for name in _set_cards:
		var card0: Control = _set_cards[name]
		var mb: Button = card0.get_meta("more") if is_instance_valid(card0) and card0.has_meta("more") else null
		if mb == null:
			continue
		var n := (idle.get(card0, []) as Array).size()
		mb.visible = n > 0
		mb.text = "Hide inactive settings" if _set_idle_open.get(card0, false) else "Show inactive settings (%d)" % n
		mb.tooltip_text = "Show them anyway, with what would switch them on. Search finds them too."
	var secs: Array = []
	for ct in SET_CATS:
		if ct[0] == _set_cat:
			secs = ct[1]
		(_set_cat_btns[ct[0]] as Button).set_pressed_no_signal(ct[0] == _set_cat and not everywhere)
	set_preview_bar.visible = str(Cfg.data.get("preview", "moving")) != "off" and not everywhere and _set_cat in ["Look", "Battles"] and size.y > 640.0
	set_preview_bar.text = "▸  PREVIEW  ·  minimized" if bool(Cfg.data.get("preview_min", false)) else "▾  PREVIEW"
	set_preview.visible = set_preview_bar.visible and not bool(Cfg.data.get("preview_min", false))
	var col_on := {}
	if Veil.on:
		secs = secs.filter(func(x): return not x in ["Data", "Tools"])   # they show folder names
		for name in ["Data", "Tools"]:
			shown.erase(_set_cards.get(name))
	for name in _set_cards:
		var c: Control = _set_cards[name]
		if is_instance_valid(c):
			c.visible = shown.has(c) if everywhere else name in secs
			col_on[c.get_parent()] = bool(col_on.get(c.get_parent(), false)) or c.visible
	if is_instance_valid(_empty_search):
		_empty_search.visible = everywhere and shown.is_empty()
		_empty_search.text = "Nothing has changed from the defaults." if q.is_empty() else "No matches. Try fewer words or clear the filter."
	for col in col_on:   # a column with nothing in it gives its room to the other one
		(col as Control).visible = col_on[col]


## A color setting's row: a color wheel button, Rainbow and Theme . The picked one shows in gold.
func _color_controls(key: String, cur: String) -> Control:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	var cp := ColorPickerButton.new()
	cp.edit_alpha = false
	cp.custom_minimum_size = Vector2(110, 0)
	cp.color = Color.html(cur) if Color.html_is_valid(cur) else (CommsView.ai_col(key.trim_prefix("ai_")) if key.begins_with("ai_") else (Look.col("gold") if key == "level_color" else Look.col("teal")))
	cp.tooltip_text = "Pick any color (a color wheel opens)."
	cp.color_changed.connect(func(c: Color):
		Cfg.data[key] = c.to_html(false)  # live while you drag; saved when the picker closes
		home_view.queue_redraw())
	cp.popup_closed.connect(func():
		Cfg.save_cfg()
		if key.begins_with("ai_"):
			tavern_view.build.call_deferred()
		_build_settings.call_deferred())
	box.add_child(cp)
	for opt in ([["Default", ""]] if key.begins_with("ai_") else [["Rainbow", "rainbow"], ["Theme", ""]]):
		var b := Button.new()
		b.text = opt[0]
		b.focus_mode = Control.FOCUS_ALL
		if cur == opt[1]:
			b.add_theme_color_override("font_color", Color(GOLD))
		b.pressed.connect(func():
			_set_cfg(key, opt[1])
			_build_settings.call_deferred())
		box.add_child(b)
	return box


## What you earned or set up on other pages lives in the same file, but isn't a setting: a reset leaves it alone.
const RESET_KEEPS := ["ai_rooms", "track_codex", "streamer", "wardrobe", "mon_skin", "rebirths", "rules_log", "crew_opts", "tips_seen", "updates_seen"]


## The strip about the drawing engine: a restart is needed ("again"), a first try to confirm ("ask"), or it went back ("back").
var engine_strip: Control


func _engine_bar(what: String) -> void:
	if engine_strip:
		engine_strip.queue_free()
		engine_strip = null
	if what == "" or DisplayServer.get_name() == "headless" and DrawEngine.pretend == "":
		return
	var p := PanelContainer.new()
	engine_strip = p
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(Look.col("panel"), 0.98)
	sb.border_color = Color(GOLD)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(10)
	p.add_theme_stylebox_override("panel", sb)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 10)
	p.add_child(row)
	var lab := Label.new()
	lab.text = {"again": "The drawing engine changes the next time you open GRIND.", "ask": "You're trying the Light engine. Does everything look right?",
		"old": "Another program held %s, so GRIND opened an older copy. The newer one is kept beside it, with .kept in its name." % ", ".join(preload("res://savefile.gd").old_used), "back": "The Light engine didn't work or wasn't kept, so GRIND is back on Standard."}[what]
	lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lab.custom_minimum_size.x = minf(420.0, size.x - 60.0)
	row.add_child(lab)
	for b in ([["Keep it", func(): DrawEngine.answer(true)], ["Go back to Standard", func(): DrawEngine.answer(false); _build_settings.call_deferred(); _engine_bar.call_deferred("again")]] if what == "ask" else [["OK", func(): pass]]):
		var bt := Button.new()
		bt.text = b[0]
		var act: Callable = b[1]
		bt.pressed.connect(func(): _engine_bar(""); act.call())
		row.add_child(bt)
	add_child(p)
	p.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 12)
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN


## A button that needs a second press within four seconds.
func _ask_twice(b: Button, ask: String, act: Callable) -> void:
	if b.has_meta("asked"):
		if Time.get_ticks_msec() - int(b.get_meta("asked")) < 500:   # the second half of a double-click is no answer
			return
		b.remove_meta("asked")
		act.call()
		return
	var was := b.text
	b.set_meta("asked", Time.get_ticks_msec())
	b.text = ask
	await get_tree().create_timer(4.0).timeout
	if is_instance_valid(b):
		b.remove_meta("asked")
		b.text = was


func _reset_cfg() -> void:
	_set_cfg("rules", Cfg.defaults()["rules"])   # by the normal way, so quests you finished keep the loot they gave
	var fresh := Cfg.defaults()
	for k in RESET_KEEPS:
		if Cfg.data.has(k):
			fresh[k] = Cfg.data[k]
	Cfg.data = fresh
	DrawEngine.write(false)
	_engine_bar("again" if DrawEngine.light() else "")
	Cfg.save_cfg()
	_set_order(Cfg.data["page_order"])
	_build_settings.call_deferred()
	_apply_settings()


const PERF_PROFILES := {
	"eco": {"fps": 30, "idle_fps": 15, "rooms3d": 1, "render3d": "balanced", "sleep_hidden": false},
	"balanced": {"fps": 60, "idle_fps": 30, "rooms3d": 2, "render3d": "balanced", "sleep_hidden": false},
	"quality": {"fps": 60, "idle_fps": 30, "rooms3d": 8, "render3d": "clear", "sleep_hidden": false}
}


## A preset's name only stands while its values do: a save from before presets, a hand-edited file or the 3D view stepping down
## by itself (realm/pace.gd) can leave them apart. True when the name had to change.
static func _preset_true() -> bool:
	var p: Dictionary = PERF_PROFILES.get(str(Cfg.data.get("preset", "custom")), {})
	if p.keys().all(func(k): return Cfg.data.get(k) == p[k]):
		return false
	Cfg.data["preset"] = "custom"
	return true


func _set_cfg(key: String, val: Variant) -> void:
	if Cfg.data.get(key) == val:
		return
	Cfg.data[key] = val
	if key == "engine":
		DrawEngine.pick(str(val))
		_engine_bar("again" if DrawEngine.light() != (val == "gl") else "")
	if key == "preset":
		if PERF_PROFILES.has(val):
			Cfg.data.merge(PERF_PROFILES[val], true)
			pace.chosen()
			pace.shut()
		_build_settings.call_deferred()
	elif PERF_PROFILES["eco"].has(key) and Cfg.data.get("preset") != "custom":
		Cfg.data["preset"] = "custom"
		_build_settings.call_deferred()
	if key in ["render3d", "rooms3d"]:
		pace.chosen()
		pace.shut()
	if key == "rules":   # loot follows the new rules from the next day's quests on
		var today := Time.get_date_string_from_system()
		Cfg.data["rules_log"] = (Cfg.data.get("rules_log", []) as Array).filter(func(x): return x is Array and x.size() == 2 and str(x[0]) != today) + [[today, val]]
		snd_level = 0   # a new curve isn't a level up
	if key.begins_with("hero_"):
		Look.version += 1  # sprite caches reload on the next draw
	if key == "theme":
		# A theme brings its own fonts; pick others afterwards on this page if you like
		Look.use(str(val))
		var fb := Look.font_choice("body")
		var fh := Look.font_choice("heading")
		if fb != "":
			Cfg.data["font"] = fb
		if fh != "":
			Cfg.data["heading_font"] = fh
	Cfg.save_cfg()
	_apply_settings()
	_settings_sync()
	if key in ["battle_view", "town_view"]:
		_guild_tabs()   # the Town button comes and goes with it
	if key in ["guild_page", "tavern_page", "streamer", "dock_on"]:
		_label_nav()
		_fit_nav.call_deferred()
	if key in ["heading_font", "theme"]:
		_build_settings.call_deferred()


## The Map page: tab chips (Auto + one per tab) and the big ring for the picked tab.
func _map_update(tabs: Array) -> void:
	var by_open := tabs.duplicate()
	by_open.sort_custom(func(a, b):
		var ha := str(a.get("name", "")).to_lower().begins_with("hub")
		var hb := str(b.get("name", "")).to_lower().begins_with("hub")
		if ha != hb:
			return ha
		var oa := _num(a.get("openedAt"))
		var ob := _num(b.get("openedAt"))
		if oa != ob:
			return oa < ob
		return str(a.get("name", "")) < str(b.get("name", "")))
	var names: Array = by_open.map(func(x): return str(x.get("name", "?")))
	if names.map(Veil.tab) != map_names:
		map_names = names.map(Veil.tab)
		for ch in map_chips.get_children():
			ch.queue_free()
		for nm in ["\u0001", ""] + names:
			var b := Button.new()
			b.text = "World map" if nm == "\u0001" else ("Auto (busiest)" if nm == "" else Veil.tab(str(nm)))
			b.toggle_mode = true
			b.focus_mode = Control.FOCUS_NONE
			b.button_pressed = str(nm) == map_pick
			b.pressed.connect(_pick_map.bind(str(nm)))
			map_chips.add_child(b)
			if nm == "":
				var gap := Control.new()  # Auto stands apart from the tabs
				gap.custom_minimum_size = Vector2(22, 0)
				map_chips.add_child(gap)
	var world := map_pick == "\u0001"
	world_view.visible = world
	map_view.visible = not world
	if world:
		var wm := Veil.world(_world_model(tabs))
		world_view.set_model(wm[0], wm[1])
		return
	var pick: Dictionary = {}
	for x in tabs:
		if map_pick != "" and str(x.get("name", "")) == map_pick:
			pick = x
	if pick.is_empty():
		var best := -1.0
		for x in tabs:
			var turn: Dictionary = x.get("turn", {}) if x.get("turn") is Dictionary else {}
			var score := float(turn.get("calls", 0)) + (1000.0 if x.get("state", "") == "working" else 0.0)
			if score > best:
				best = score
				pick = x
	map_view.set_data(Veil.feed(pick))


## The world map's places: [every tab but the Hub, the Hub]. Open tabs first by what they are, then the Hub board's
## tabs that aren't open; sorted by name so nothing jumps around.
func _world_model(tabs: Array) -> Array:
	var bm := _board_model(tabs)
	var by := {}
	for c in bm.get("cards", []):
		var n := (bm["quests"] as Array).filter(func(q): return q["tab"] == c["tab"]).size()
		by[c["tab"]] = {"name": c["tab"], "open": false, "state": "", "next": c["next"], "when": c["when"], "n": n,
			"quests": (c["quests"] as Array).map(func(q): return [q["id"], q["name"], q["exp"], str(q["status"]).contains("ACTIVE")])}
	var sids := {}
	for k in by:
		var sid := _board_sid(k)
		if sid != "":
			sids[sid] = k
	for t in tabs:
		var nm := str(t.get("name", "?"))
		var key: String = sids.get(str(t.get("sessionId", "")), nm)
		if by.has(key) and by[key]["open"]:
			key = nm + " (2)" if by.has(nm) else nm   # two tabs on one board
		var f: Dictionary = by.get(key, {"name": key, "n": 0, "quests": [], "next": "", "when": ""})
		var turn: Dictionary = t.get("turn", {}) if t.get("turn") is Dictionary else {}
		f["open"] = true
		f["tab"] = nm
		f["sid"] = str(t.get("sessionId", ""))
		f["state"] = t["state"]
		f["needs"] = float(t.get("needsAt", 0.0)) > 0.0
		f["calls"] = int(_num(turn.get("calls")))
		if t.has("hp"):
			f["hp"] = t["hp"]
		f["foe"] = str(Monsters.for_prompt(_last_prompt(t), str(_tab_quest(t).get("name", "")), str(t.get("size", "solo")))["name"])
		var rep := battles.last_for(f["sid"])
		f["report"] = BattleLog.line(rep) if not rep.is_empty() else ""
		by[key] = f
	var hub_f: Dictionary = by.get("Hub", {"name": "Hub", "open": false, "n": 0, "quests": []})
	by.erase("Hub")
	var names := by.keys()
	names.sort()
	return [names.map(func(k): return by[k]), hub_f]


func _pick_map(nm: String) -> void:
	map_pick = nm
	map_names = []
	map_view.set_process(nm != "\u0001")
	world_view.set_process(nm == "\u0001")
	_refresh()


func _same(a: Variant, b: Variant) -> bool:
	if (typeof(a) == TYPE_INT or typeof(a) == TYPE_FLOAT) and (typeof(b) == TYPE_INT or typeof(b) == TYPE_FLOAT):
		return is_equal_approx(float(a), float(b))
	return str(a) == str(b)


# ---------- page order (drag a page button onto another) ----------

func _label_nav() -> void:
	for i in PAGES.size():
		var p: String = PAGES[i]
		nav[p].visible = _page_on(p)
		nav[p].text = str(Cfg.PAGE_NAMES.get(p, p))  # no numbers; keys 1-7 still follow this order
		nav[p].tooltip_text = "Press %d to jump here · drag onto another page button to swap them" % (_pages_on().find(p) + 1)
		nav[p].custom_minimum_size.x = 40
		nav_row.move_child(nav[p], i)


## Narrower than the full window may be (GRIND comes back from mini that way), a page is as wide as its contents plus the scroll bar.
## The bar came: wider, so the page buttons needed a row less, so the page was higher, so the bar went: narrower, and so on without
## end inside one picture, and GRIND stood still (chaos seeds 47000 and 47003, 2026-12-28). There the bar keeps its place, shown or not.
var _narrow := false


func _keep_bar_room() -> void:
	if (size.x < FULL_MIN.x) == _narrow or main_box == null:
		return
	_narrow = not _narrow
	for s: ScrollContainer in main_box.find_children("*", "ScrollContainer", true, false):
		if s.vertical_scroll_mode in [ScrollContainer.SCROLL_MODE_AUTO, ScrollContainer.SCROLL_MODE_RESERVE]:
			s.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE if _narrow else ScrollContainer.SCROLL_MODE_AUTO


## A list built while the window is narrow keeps the bar's place from the start (chaos seed 61003: Comms at 200 px, one tab).
func _bar_room_for(n: Node) -> void:
	if _narrow and n is ScrollContainer and main_box.is_ancestor_of(n) and n.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO:
		n.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE


## Short in a small window: the long badge pushed every page out of it.
func _fit_badge() -> void:
	demo_badge.text = " DEMO " if size.x < maxf(560.0, 320.0 * Cfg.scale()) else " DEMO · pretend tabs "


## The page buttons' text size. They wrap onto a second row when they don't fit, so it never has to shrink.
func _fit_nav() -> void:
	_fit_badge()
	for p in PAGES:
		(nav[p] as Button).add_theme_font_size_override("font_size", Cfg.fs(14))


func _nav_drag(_at: Vector2, p: String, b: Button) -> Variant:
	var ghost := Label.new()
	ghost.text = b.text
	b.set_drag_preview(ghost)
	return {"page": p}


func _nav_can_drop(_at: Vector2, d: Variant) -> bool:
	return d is Dictionary and d.has("page")


func _nav_drop(_at: Vector2, d: Variant, onto: String) -> void:
	var from: String = d["page"]
	if from == onto:
		return
	var order := PAGES.duplicate()
	var a := order.find(from)
	var b := order.find(onto)
	order[a] = onto
	order[b] = from
	_set_order(order)


func _set_order(order: Array) -> void:
	PAGES = order.duplicate()
	Cfg.data["page_order"] = PAGES.duplicate()
	Cfg.save_cfg()
	_label_nav()


func _reset_order() -> void:
	_set_order(Cfg.HIDDEN["page_order"])


## Battle room layout: [columns, box size]. Fit fills the window (2 tabs = 2 big panels; 9 tabs scroll),
## fixed sizes keep their box, Bars give each tab one full-width line.
func _room_layout(n: int) -> Array:
	var scroll: Control = battles_scroll
	var W := maxf(320.0, scroll.size.x - 14.0)
	var H := maxf(240.0, scroll.size.y - 4.0)
	var gap := 4.0
	var n2 := maxi(1, n)
	var sz := str(Cfg.data.get("room_size", "fit"))
	if str(Cfg.data.get("room_layout", "grid")) == "bars":
		# Bars grow with the text so the title and footer never squeeze out the scene
		var text_extra := float(Cfg.fs(16) + Cfg.fs(13)) - 29.0
		var floor_h := 215.0 + text_extra  # taller than before
		var bc := clampi(int(Cfg.data.get("bar_columns", 1)), 1, 2) if W >= 480.0 else 1
		var rows := ceili(float(n2) / bc)
		var bh: float = clampf(H / rows - gap, floor_h, floor_h + 160.0) if sz == "fit" else float(Cfg.BAR_HEIGHTS.get(sz, 190.0)) + 40.0 + text_extra
		if int(Cfg.data.get("bar_height", 0)) > 0:
			bh = float(Cfg.data["bar_height"])
		return [bc, Vector2(220.0, bh)]
	var cols := int(Cfg.data.get("columns", 0))
	if sz == "fit":
		var best_c := 1
		var best := -1.0
		for c in range(1, n2 + 1):
			var rw := W / c - gap
			if c > 1 and rw < 320.0:
				break
			var rh := H / ceili(float(n2) / c) - gap
			var score := minf(rw / 1.6, rh)  # rooms read best about 1.6x wider than tall
			if score > best:
				best = score
				best_c = c
		if cols > 0:
			best_c = cols
		# Better narrower than cut off: another column while the last row wouldn't fit
		while cols == 0 and best_c < n2 and ceili(float(n2) / best_c) * (220.0 + gap) > H and W / (best_c + 1) - gap >= 236.0:
			best_c += 1
		var rw2 := W / best_c - gap
		var rh2 := maxf(220.0, minf(H / ceili(float(n2) / best_c) - gap, rw2 / 1.3))
		return [best_c, Vector2(minf(rw2, 220.0), rh2)]
	var box: Vector2 = Cfg.ROOM_SIZES.get(sz, Vector2(460, 300))
	var c2 := cols if cols > 0 else maxi(1, int(W / (box.x + gap)))
	return [c2, Vector2(minf(box.x, 220.0) if cols == 0 else 220.0, box.y)]


# ---------- room order and the free layout (page 2) ----------

## Tabs in the order you dragged them into; tabs you never moved keep their place after those.
func _ordered(tabs: Array) -> Array:
	var order: Array = Cfg.data.get("room_order", [])
	var out := tabs.duplicate()
	out.sort_custom(func(a, b):
		var ia := order.find(str(a.get("name", "")))
		var ib := order.find(str(b.get("name", "")))
		if ia == -1 and ib == -1:
			return tabs.find(a) < tabs.find(b)
		if ia == -1 or ib == -1:
			return ia != -1
		return ia < ib)
	return out


func _swap_rooms(a: String, b: String) -> void:
	var tabs: Array = _ordered(demo_tabs if demo else _load_tabs())
	var names: Array = tabs.map(func(x): return str(x.get("name", "")))
	var ia := names.find(a)
	var ib := names.find(b)
	if ia == -1 or ib == -1:
		return
	names[ia] = b
	names[ib] = a
	Cfg.data["room_order"] = names
	Cfg.save_cfg()
	_refresh()


func _reset_rooms() -> void:
	_free_push_undo()
	Cfg.data["room_order"] = []
	Cfg.data["free_rooms"] = {}
	Cfg.data["free_v2"] = {}
	Cfg.save_cfg()
	_refresh()


# ---------- info card (page 2): click a room, a hero or the monster ----------

const HERO_INFO := {
	"kite": ["Attacker", "3399FF", "Edits and writes files. Dashes in with his blades."],
	"stranger": ["Ranger", "E8A04A", "Reads and searches files. Fires from range."],
	"abe": ["Healer", "3DDC84", "Runs tests and calls summons. Heals the party on a pass."],
	"mage": ["Mage", "B57BFF", "Runs shell commands. Casts from the back row."],
	"summoner": ["Summoner", "F2D25A", "Sends out agents and calls them back."],
	"lead": ["Claude", "FFFFFF", "Every other call: shell, web and the rest. Casts the white bolt."],
}


func _build_card() -> void:
	card = Control.new()
	card.set_anchors_preset(Control.PRESET_FULL_RECT)
	card.visible = false
	add_child(card)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.55)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed: _close_card())
	card.add_child(shade)
	var panel := PanelContainer.new()
	card_panel = panel
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.13, 0.98)
	sb.border_color = Color(GOLD) * Color(1, 1, 1, 0.7)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", sb)
	panel.anchor_left = 0.06
	panel.anchor_right = 0.94
	panel.anchor_top = 0.07
	panel.anchor_bottom = 0.93
	card.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	panel.add_child(col)
	codec = CodecCard.new()  # comms-link header (Nightwatch Ops or Settings › Info card style)
	codec.visible = false
	col.add_child(codec)
	mail = MailCard.new()  # opening-mail header (Dusk Realm or Settings › Info card style)
	mail.visible = false
	col.add_child(mail)
	tab_card = TabCard.new()
	tab_card.visible = false
	col.add_child(tab_card)
	tab_card.go.connect(func(what: String):
		var nm := str(tab_card.model.get("tab", ""))
		var path := str(tab_card.model.get("log", ""))
		var ai := str(tab_card.model.get("ai", "claude"))
		card_to_mini = ""
		_close_card()
		if what == "replay":
			_open_replay(battles.last_for(str(tab_card.model.get("sid", ""))))
		elif what == "ring":
			_show_page("map")
			_pick_map(nm)
		elif what == "board":
			_show_page("board")
		else:
			_show_page("tavern")
			tavern_view.show_view("logs")
			tavern_view._show_log(path, ai))
	card_text = RichTextLabel.new()
	card_text.bbcode_enabled = true
	card_text.scroll_active = true
	card_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_size(card_text, "normal_font_size", 15)
	_size(card_text, "bold_font_size", 15)
	col.add_child(card_text)
	var close := Button.new()
	close.text = "Close (Esc)"
	close.focus_mode = Control.FOCUS_NONE
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	_size(close, "font_size", 14)
	close.pressed.connect(_close_card)
	col.add_child(close)


func _open_card(sid: String, focus: String) -> void:
	if Veil.on:
		return   # the card shows your messages
	card_sid = sid
	card_focus = focus
	card.visible = true
	_codec_start(sid)
	_render_card()


func _close_card() -> void:
	var back := card_to_mini
	card_to_mini = ""
	if back != "" and card.visible and not mini_on:
		mini.style = back
		_set_mini.call_deferred(true)
	card.visible = false
	if codec:
		codec.visible = false
		codec.set_process(false)
		mail.visible = false
		mail.set_process(false)
	card_sid = ""


func _render_card() -> void:
	for room in rooms:
		if room.visible and room._who == card_sid:
			var fresh_card: bool = str(Cfg.data.get("card_style", "auto")) == "auto"
			tab_card.visible = fresh_card
			card_text.visible = not fresh_card
			if fresh_card:
				tab_card.set_model(_card_model(room))
				return
			var bb := _room_card_bbcode(room)
			if bb != card_text.text:
				card_text.text = bb
			return
	_close_card()  # the tab closed


static func _esc(t: String) -> String:
	return t.replace("[", "[lb]")


## The tab's quest on the Hub board: {id, name, exp, status, desc, board, quests (that board tab's open main quests), next}.
## Tab names map onto board names by the "Tab names on the Hub board" setting, else by the same name.
## A quest ID in your last message (like A-12) picks that quest; otherwise ACTIVE first, then the most EXP.
func _tab_quest(t: Dictionary) -> Dictionary:
	_top_quests(0)  # keeps board_state fresh (re-read every 30 s)
	var tabs_b: Variant = board_state.get("tabs") if board_state is Dictionary else null
	if not (tabs_b is Dictionary):
		return {}
	var nm := str(t.get("name", ""))
	var board := ""
	for pair in str(Cfg.data.get("tab_quest_map", "")).split(";", false):
		var kv := pair.split("=", false, 1)
		if kv.size() == 2 and kv[0].strip_edges().to_lower() == nm.to_lower():
			board = kv[1].strip_edges()
	if board == "" or not tabs_b.has(board):
		board = ""
		for k in tabs_b:
			if str(k).to_lower() == nm.to_lower():
				board = str(k)
	if board == "":
		return {}
	var key := board + "|" + str(board_at) + "|" + _last_prompt(t).substr(0, 200)
	if _tq_cache.has(key):
		return _tq_cache[key]
	var entry: Dictionary = tabs_b[board]
	var open: Array = []
	if entry.get("main") is Array:
		for q in entry["main"]:
			if q is Dictionary:
				var st := str(q.get("status", ""))
				if not (st.contains("DONE") or st.contains("PARKED")):
					open.append(q)
	var pick: Dictionary = {}
	var said := _last_prompt(t).to_upper()
	for q in open:
		var qid := str(q.get("id", "")).to_upper()
		if qid != "" and RegEx.create_from_string("(^|[^A-Z0-9])" + qid.replace(".", "\\.") + "($|[^0-9])").search(said):
			pick = q
	var said_it := not pick.is_empty()
	if pick.is_empty():
		var best := -1
		for q in open:
			var sc := str(q.get("exp", "0")).strip_edges().get_slice(" ", 0).to_int() + (100000 if str(q.get("status", "")).contains("ACTIVE") else 0)
			if sc > best:
				best = sc
				pick = q
	var out := {"board": board, "quests": open, "next": _plain(str(entry.get("next", "")))}
	if not pick.is_empty():
		out["id"] = str(pick.get("id", "?"))
		out["said"] = said_it
		out["name"] = _plain(str(pick.get("name", "?")))
		out["exp"] = _plain(str(pick.get("exp", "?")))
		out["status"] = _plain(str(pick.get("status", "")))
		out["desc"] = _plain(str(pick.get("desc", "")))
		out["waiting"] = _plain(str(pick.get("waiting", "")))
	if _tq_cache.size() > 60:
		_tq_cache.clear()
	_tq_cache[key] = out
	return out


var _tq_cache := {}
var _ex_cache := {}


## Who answers in a room: Claude, or ChatGPT in one of its own.
static func _speaker(t: Dictionary) -> String:
	return {"chatgpt": "ChatGPT", "crew": "The crew"}.get(str(t.get("ai", "")), "Claude")


## Board text carries emoji the window's fonts lack (each one costs a slow system-font lookup); drop them.
static func _plain(t: String) -> String:
	var o := ""
	for i in t.length():
		var c := t.unicode_at(i)
		if (c >= 0x2600 and c < 0x2800) or c >= 0x1F000 or (c >= 0xFE00 and c <= 0xFE0F) or c == 0x200D:
			continue  # symbols, dingbats, emoji and their joiners
		o += char(c)
	return o.replace("  ", " ").strip_edges()


## The last thing you said in a tab and the last thing Claude said back, read from the tab's chat file
## (~/.claude/projects/<folder>/<session>.jsonl). Cached until the file changes. {you, aura, you_at, aura_at, ok}.
func _last_exchange(t: Dictionary) -> Dictionary:
	if t.get("exchange") is Dictionary:
		return t["exchange"]  # a ChatGPT room carries its own
	var path := _chat_path(t)
	if path == "":
		return {"ok": false}
	var mt := FileAccess.get_modified_time(path)
	if _ex_cache.has(path) and _ex_cache[path]["mt"] == mt:
		return _ex_cache[path]["v"]
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"ok": false}
	var ln := f.get_length()
	var v := {}
	for take in [mini(ln, 600000), mini(ln, 6000000)]:  # a long reply can push your message far back
		f.seek(ln - take)
		v = _scan_exchange(f.get_buffer(take).get_string_from_utf8(), take < ln)
		if v["you"] != "" or take >= ln:
			break
	f.close()
	if _ex_cache.size() > 40:
		_ex_cache.clear()
	_ex_cache[path] = {"mt": mt, "v": v}
	return v


## ChatGPT's finished fights earn hero EXP too, when that's switched on (off until the user decides; asked 2026-12-21).
var _reports_seen := -1


func _ai_exp(n: int) -> void:
	if not bool(Cfg.data.get("ai_exp", false)):
		return
	var changed := false
	for r in battles.reports.slice(-n):
		if str(r.get("ai", "claude")) == "claude" or not (r.get("by") is Dictionary):
			continue
		for h in r["by"]:
			roster["exp"][h] = _num(roster["exp"].get(h)) + _num(r["by"][h])
			changed = true
	if changed and not Cfg.read_only:
		preload("res://savefile.gd").write(ROSTER_PATH, JSON.stringify(roster))


## Fight lengths from before the battle log existed: each old tab's feed still holds its last fight.
var tab_names := {}   # chat-log folder -> the tab's name, learned from the feeds


func _old_fights() -> void:
	var dir := DirAccess.open(home + "/hud/party-window/tabs")
	if dir == null:
		return
	for fn in dir.get_files():
		var d: Variant = Shape.file(_read_json(home + "/hud/party-window/tabs/" + fn), Shape.TAB)
		if d is Dictionary and str(d.get("cwd", "")) != "" and str(d.get("name", "")) != "":
			tab_names[_slug(str(d["cwd"]).replace("\\", "/"))] = str(d["name"])
		if d is Dictionary and d.get("turn") is Dictionary and d["turn"].has("startedAt") and _num(d.get("lastTurnEndAt")) > _num(d["turn"].get("startedAt")):
			var nm := str(d.get("name", ""))
			if not battles.past.has(nm):
				battles.past[nm] = []
			(battles.past[nm] as Array).append(_num(d.get("lastTurnEndAt")) - _num(d["turn"].get("startedAt")))


## The built-in quest list's controls: a line to add a quest, then Start, Done and Remove for each open one.
func _own_fill() -> void:
	own_bar.visible = own_quests
	for ch in own_bar.get_children():
		own_bar.remove_child(ch)
		ch.queue_free()
	if not own_quests:
		return
	var d := OwnQuests.read()
	if _own_bad:
		var no := Label.new()
		no.text = "That couldn't be saved, so nothing was changed. Is the disk full, or quests.json read-only? It's in " + OS.get_user_data_dir()
		no.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		no.add_theme_color_override("font_color", Color(RED))
		own_bar.add_child(no)
	var row := HFlowContainer.new()   # wraps in a small window or with big letters
	own_bar.add_child(row)
	var le := LineEdit.new()
	le.placeholder_text = "New quest: what needs doing?" if not OwnQuests.open_list(d).is_empty() else "Your first quest. For example: Fix the login bug"
	le.max_length = 120
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.custom_minimum_size.x = 200.0 * Cfg.scale()
	row.add_child(le)
	var sz := OptionButton.new()
	for s in OwnQuests.SIZES:
		sz.add_item("%s · %d EXP" % s)
	sz.selected = 1
	row.add_child(sz)
	var ab := Button.new()
	ab.text = "Add quest"
	row.add_child(ab)
	var add := func():
		var dd := OwnQuests.read()
		if OwnQuests.add(dd, le.text, int(OwnQuests.SIZES[sz.selected][1])):
			_own_save(dd)
	ab.pressed.connect(add)
	le.text_submitted.connect(func(_t): add.call())
	var list := VBoxContainer.new()
	var qs := OwnQuests.open_list(d)
	if qs.size() > 4:
		var sc := ScrollContainer.new()
		sc.custom_minimum_size.y = 170.0 * Cfg.scale() / 1.2
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(list)
		own_bar.add_child(sc)
	else:
		own_bar.add_child(list)
	for q in qs:
		var id := str(q["id"])
		var l := HFlowContainer.new()
		list.add_child(l)
		var t := Label.new()
		t.custom_minimum_size.x = 130.0 * Cfg.scale()
		t.text = "%s  %s  ·  %s EXP" % [id, q["name"], q["exp"]]
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		t.clip_text = true
		if str(q["status"]) == "ACTIVE":
			t.add_theme_color_override("font_color", Color(TEAL))
		l.add_child(t)
		for b in [["Pause" if str(q["status"]) == "ACTIVE" else "Start", func(dd): OwnQuests.toggle(dd, id)],
				["Done", func(dd): OwnQuests.finish(dd, id, Time.get_date_string_from_system())], ["Remove", func(dd): OwnQuests.remove(dd, id)]]:
			var bt := Button.new()
			bt.text = b[0]
			bt.focus_mode = Control.FOCUS_NONE
			var act: Callable = b[1]
			var go := func():
				var dd := OwnQuests.read()
				act.call(dd)
				_own_save(dd)
			bt.pressed.connect(_ask_twice.bind(bt, "Remove?", go) if b[0] == "Remove" else go)
			l.add_child(bt)


var _own_bad := false   # the last save of the quest list failed: _own_fill says so


func _own_save(d: Dictionary) -> void:
	if not Cfg.read_only or OS.get_environment("GRIND_TEST") == "1":
		_own_bad = not OwnQuests.write(d, _now_ms())
	board_read = -1000.0
	_own_fill.call_deferred()
	_refresh()


var armory: RefCounted = preload("res://armoryfeed.gd").new()


func _armory() -> Array:
	if allowed:
		armory.refresh(_now_ms(), home, _codex_dir() if _gpt_on() else "", _mod_dirs())
	return armory.items


## Is a question already open? Two at once can't both have the window (chaos seed 5104, 2026-12-28).
func _asking() -> bool:
	return get_children().any(func(c): return c is ConfirmationDialog and c.visible)


## Armory clicks. A file is only ever shown in its folder, never run: some of these are scripts.
## Asked for on the Guild page: start the level over with a star. The same button takes it back on the same day.
func _rebirth(undo: bool) -> void:
	var lv := _level()
	var rb: Array = (Cfg.data.get("rebirths", []) as Array).duplicate()
	if undo and rb.is_empty() or not undo and int(lv["level"]) < Cfg.REBIRTH_AT:
		return
	if _asking():
		return
	var d := ConfirmationDialog.new()
	d.title = "Take the Rebirth back?" if undo else "Rebirth"
	d.dialog_text = "Your level goes back to what it was, without the star." if undo else "Your level starts over at 1, with a star and the title \"%s\".\nWhat you earn from now on counts 5%% more.\nYour total EXP, loot, dice and tables all stay. You can take it back today." % Cfg.TITLES[mini(rb.size(), Cfg.TITLES.size() - 1)]
	d.ok_button_text = "Take it back" if undo else "Rebirth"
	add_child(d)
	d.confirmed.connect(func():
		if undo:
			rb.pop_back()
		else:
			rb.append({"at": int(lv["total"]), "date": Time.get_date_string_from_system()})
		Cfg.data["rebirths"] = rb
		snd_level = 0
		Cfg.save_cfg()
		if sfx and not undo:
			sfx.call("play", "levelup", true, "")
		_refresh())
	d.visibility_changed.connect(func(): if not d.visible: d.queue_free())
	d.popup_centered()


func _armory_act(what: String, value: String) -> void:
	if what == "arm_open":
		if FileAccess.file_exists(value) or DirAccess.dir_exists_absolute(value):
			Cfg.reveal(value)
		elif value.begins_with("https://"):
			Cfg.open(value)
	elif what == "arm_remove":
		armory.remove(value)
		_refresh()
	else:
		if _asking():
			return
		var dlg := ConfirmationDialog.new()
		dlg.title = "Add to the Armory"
		dlg.ok_button_text = "Add"
		var v := VBoxContainer.new()
		var les: Array = []
		for ph in ["Name", "What it does", "File, folder or https link (optional)"]:
			var le := LineEdit.new()
			le.placeholder_text = ph
			le.custom_minimum_size.x = 420
			v.add_child(le)
			les.append(le)
		dlg.add_child(v)
		add_child(dlg)
		dlg.confirmed.connect(func():
			if (les[0] as LineEdit).text.strip_edges() != "":
				armory.add(les[0].text, les[1].text, les[2].text)
				guild_view.set("arm_shelf", "mine")
				_refresh())
		dlg.visibility_changed.connect(func(): if not dlg.visible: dlg.queue_free())
		dlg.popup_centered()
		(les[0] as LineEdit).grab_focus()


## Everything the new info card shows, as plain values.
func _card_model(room: Control) -> Dictionary:
	var d: Dictionary = room.data
	var now := _now_ms()
	var turn: Dictionary = d.get("turn", {}) if d.get("turn") is Dictionary else {}
	var evs: Array = d.get("events", [])
	var fight: bool = d.get("state", "") == "working"
	var tq := _tab_quest(d)
	var mon: Dictionary = Monsters.for_prompt(room.quest, str(tq.get("name", "")), str(d.get("size", "solo")))
	var ex := _last_exchange(d)
	var tl: Dictionary = room._time_left()
	var moves := {}
	var steps: Array = []
	var names := Look.hero_names()
	for i in range(evs.size() - 1, -1, -1):
		var e: Dictionary = evs[i]
		if e.get("kind") in ["tool", "test", "hit"]:
			var who: String = room._actor(str(e.get("by", "lead")))
			moves[who] = int(moves.get(who, 0)) + 1
			if steps.size() < 9:
				steps.append([str(names.get(who, "Claude")), str(e.get("text", "")), Look.hexc("bad") if e.get("kind") == "hit" or e.get("ok") == false else str(HERO_INFO[who][1])])
	var hp := int(float(d.get("hp", 100.0)))
	var tiles: Array = [["%d%%" % hp, "chat HP", Look.hexc("bad") if hp <= 25 else (Look.hexc("warn") if hp <= 50 else Look.hexc("good"))],
		[str(int(_num(turn.get("calls")))), "step" if int(_num(turn.get("calls"))) == 1 else "steps", Look.hexc("text")],
		[str(int(_num(turn.get("hits")))), "hits taken", Look.hexc("bad") if _num(turn.get("hits")) > 0 else Look.hexc("text")]]
	if fight:
		tiles.append([_span_text(now - _num(turn.get("startedAt", now))), "so far" if tl.is_empty() or tl["left"] < 0.0 else "of about " + _span_text(battles.usual_ms(str(d.get("name", "")))), Look.hexc("text")])
		var lt := battles.live_tokens(card_sid)
		if lt > 0.0:
			tiles.append([BattleLog.tok(lt), "tokens so far", Look.hexc("gold")])
	var q := {}
	if tq.has("id"):
		q = {"id": tq["id"], "name": _plain(str(tq["name"])), "exp": str(tq["exp"]).strip_edges().get_slice(" ", 0), "status": _plain(str(tq["status"])),
			"next": _clip(_plain(str(tq.get("next", ""))), 260), "waiting": _clip(_plain(str(tq.get("waiting", ""))), 200)}
	var state := "waiting on your answer" if _num(d.get("needsAt")) > 0.0 else (str(d.get("size", "solo")) + " fight" if fight else "resting " + _span_text(_num(d.get("waitMs"))))
	var rep := battles.last_for(card_sid)
	return {"timeline": _summons_for(d, rep), "can_replay": not d.has("ai") and _num(rep.get("calls")) > 1.0, "sid": card_sid, "tab": str(d.get("name", "")), "name": str(d.get("name", "?")), "ai": str(d.get("ai", "claude")), "log": _chat_path(d), "fighting": fight, "state": state,
		"foe": mon["name"], "foe_hex": (mon["color"] as Color).to_html(false), "art": str(mon.get("art", "")), "foe_hp": snappedf(room._mon_hp(), 0.02) if fight else 0.0,
		"tiles": tiles, "speaker": _speaker(d), "you": str(ex.get("you", "")) if str(ex.get("you", "")) != "" else str(room.quest), "you_when": _ago_iso(str(ex.get("you_at", ""))) if ex.get("ok", false) else "",
		"reply": str(ex.get("aura", "")), "reply_when": _ago_iso(str(ex.get("aura_at", ""))) if ex.get("ok", false) else "", "doing": steps[0][1] if not steps.is_empty() else "getting started",
		"quest": q, "report": BattleLog.rows(rep, bool(Cfg.data.get("battle_grade", true))) if not rep.is_empty() else [], "steps": steps,
		"party": ["kite", "stranger", "abe", "mage", "summoner", "lead"].map(func(k): return [Look.hero_name(k), HERO_INFO[k][1], int(moves.get(k, 0))])}


# ---- Settings: live preview ----

## Two sample rooms above the options, one fighting and one at camp. They read the same settings, so a change shows at once.
func _build_preview() -> void:
	set_preview = HBoxContainer.new()
	set_preview.add_theme_constant_override("separation", 10)
	for i in 2:
		var rm: Control = RoomScript.new()
		rm.custom_minimum_size = Vector2(0, 230)
		rm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_preview.add_child(rm)


var _pv_step := 0


func _tick_preview() -> void:
	if set_preview == null or not set_preview.is_visible_in_tree():
		return
	var now := _now_ms()
	_pv_step += 1
	var acts := [["stranger", "tool", "Read the plan"], ["kite", "tool", "Edit the script"], ["mage", "tool", "Run a command"], ["abe", "test", "Test it"], ["kite", "hit", "A step failed"]]
	var evs: Array = [{"at": now - 60000.0, "kind": "prompt", "text": "fix the save script"}]
	var still := str(Cfg.data.get("preview", "moving")) == "still"
	if still:
		_pv_step = 5   # the same moment every time, between two moves
	for k in 5:   # a move every 8 seconds
		var a: Array = acts[posmod(_pv_step / 8 - k, acts.size())]
		evs.insert(1, {"at": now - (_pv_step % 8) * 1000.0 - k * 8000.0, "kind": a[1], "by": a[0], "text": a[2], "ok": true})
	var r0: Control = set_preview.get_child(0)
	var r1: Control = set_preview.get_child(1)
	r0.usual_ms = 150000.0
	for r in [r0, r1]:
		r.still = still
	r0.set_data({"name": "Preview: a fight", "sessionId": "pv0", "state": "working", "hp": 72.0, "size": "party", "turn": {"startedAt": now - 70000.0 - (_pv_step % 60) * 1000.0, "calls": 14 + _pv_step % 20, "hits": 1, "tests": 2, "summons": 0}, "events": evs})
	r1.report = {"monster": "Sly Glitchmite", "start": now - 200000.0, "end": now - 60000.0, "in": 41000.0, "out": 6000.0, "re": 210000.0, "mp": 2.0, "wk": 0.3, "hp0": 80.0, "hp1": 76.0} if bool(Cfg.data.get("battle_report", true)) else {}
	r1._party = ["kite", "stranger", "abe"]
	r1.set_data({"name": "Preview: resting", "sessionId": "pv1", "state": "waiting", "waitMs": 60000.0 if str(Cfg.data.get("idle_view", "both")) != "hp" else 9.0e7, "hp": 76.0, "size": "solo", "turn": {}, "events": [], "lastTurnEndAt": now - 60000.0})


## Tells the Guild when work happens, so idle hours turn into foraged ingredients.
func _forage(tabs: Array, working: bool) -> void:
	var last := 0.0
	for t in tabs:   # a tab that just started still shows when its last fight ended
		last = maxf(last, _num(t.get("lastTurnEndAt")))
	if not battles.reports.is_empty():
		last = maxf(last, _num(battles.reports[-1].get("end")))
	guild_view.call("forage_tick", working, last, _now_ms())


## Why now is a good time for a small job, or "": a limit refills soon and plenty of it would go to waste.
func _bounty_reason(mp: float, mp_reset: float, wk: float, wk_reset: float, now: float) -> String:
	var wk_spare := wk < 0.0 or wk - WK_RESERVE >= 10.0
	var to_mp := mp_reset - now
	if to_mp > 0.0 and to_mp <= 90.0 * 60000.0 and mp - MP_RESERVE >= 25.0 and wk_spare:
		return "%d%% MP left and it refills in %s" % [int(mp), _span_text(to_mp)]
	var to_wk := wk_reset - now
	if wk >= 0.0 and to_wk > 0.0 and to_wk <= 24.0 * 3600000.0 and wk - WK_RESERVE >= 15.0:
		return "%d%% of the week left and it refills in %s" % [int(wk), _span_text(to_wk)]
	return ""


## The three smallest quests nothing is blocking.
func _bounty_quests(tabs: Array) -> Array:
	var bm := _board_model(tabs)
	var free: Array = (bm.get("quests", []) as Array).filter(func(q): return (q["fx"] as Array).is_empty() and int(q["exp"]) > 0)
	free.sort_custom(func(a, b): return int(a["exp"]) < int(b["exp"]) if int(a["exp"]) != int(b["exp"]) else str(a["id"]) < str(b["id"]))
	return free.slice(0, 3)


## Comms: start one question to one AI (chat/ask.js does the waiting). The answer lands in `out`.
## ChatGPT's Codex tool, "" when it isn't installed.
func _codex_exe() -> String:
	var codex := ""
	var bins := Cfg.folder(OS.get_environment("LOCALAPPDATA").replace("\\", "/")) + "/OpenAI/Codex/bin"
	var newest := -1
	for d in DirAccess.get_directories_at(bins) if DirAccess.dir_exists_absolute(bins) else PackedStringArray():
		var p := bins + "/" + d + "/codex.exe"   # the folder's name changes with every update
		if FileAccess.file_exists(p) and FileAccess.get_modified_time(p) > newest:
			newest = FileAccess.get_modified_time(p)
			codex = p
	return codex


## A helper script's real path. Exported builds keep it inside the .pck, where node can't read it, so it's copied out.
func _chat_script(fn: String) -> String:
	var script := ProjectSettings.globalize_path("res://chat/" + fn)
	# In a finished program that path is only "chat/x.js", which Godot still finds (inside itself) and Node doesn't: always copy there
	if OS.has_feature("template") or not FileAccess.file_exists(script):
		script = ProjectSettings.globalize_path("user://comms/" + fn)
		DirAccess.make_dir_recursive_absolute(script.get_base_dir())
		var sf := FileAccess.open(script, FileAccess.WRITE)
		if sf:
			sf.store_string(FileAccess.get_file_as_string("res://chat/" + fn))
			sf.close()
	return script


## ChatGPT's limits straight from its own tool, every 5 minutes (its session logs stopped carrying them, 2026-12-24).
static var CODEX_LIVE: String:
	get: return Cfg.at("user://codex_limits.json")
var _live_asked := -1.0e12


func _codex_live(now: float) -> Dictionary:
	if now - _live_asked > 300000.0 and not Cfg.read_only and not demo:
		_live_asked = now
		var exe := _codex_exe()
		if exe != "":
			Cfg.launch("node", [_chat_script("limits.js"), exe, ProjectSettings.globalize_path(CODEX_LIVE)], false)
	var v: Variant = _read_json(CODEX_LIVE) if FileAccess.file_exists(CODEX_LIVE) else null
	var out := {}
	if v is Dictionary and _num(v.get("at")) > 0.0:
		for k in ["at", "mp", "mp_reset", "wk", "wk_reset"]:
			if v.get(k) is float:
				out[k] = v[k]
	for k in ["mp", "wk"]:
		if not (out.has(k) and out.has(k + "_reset")):
			out.erase(k)
			out.erase(k + "_reset")
	return out if out.has("mp") or out.has("wk") else {}


## ---- Comms > Crew (crewview.gd) ----
var _git_at := {}       # folder -> is it in a git project


func _crew_projects() -> Array:
	var out: Array = []
	var seen := {}
	var dirs := {}
	for x in str(Cfg.data.get("crew_projects", "")).split(";", false):
		if x.contains("="):
			dirs[x.get_slice("=", 1).strip_edges().replace("\\", "/").trim_suffix("/").to_lower()] = x.get_slice("=", 0).strip_edges()
	for k in gate_names:
		dirs[k] = gate_names[k]
	for t in _load_tabs():
		if str(t.get("cwd", "")) != "" and not t.has("ai"):
			dirs[str(t["cwd"]).replace("\\", "/").to_lower()] = str(t["name"])
	for d in dirs:
		if seen.has(dirs[d]) or d == _user_home().replace("\\", "/").to_lower() or not DirAccess.dir_exists_absolute(d):
			continue
		seen[dirs[d]] = true
		if not _git_at.has(d):
			var up: String = d
			var git := false
			while up.length() > 3 and not git:
				git = DirAccess.dir_exists_absolute(up + "/.git") or FileAccess.file_exists(up + "/.git")
				up = up.get_base_dir()
			_git_at[d] = git
		out.append([dirs[d], d, _git_at[d]])
	return out


## Quests a crew could take: research and bugs first, then active ones nothing is blocking.
func _crew_ideas() -> Array:
	var where := {}
	for p in _crew_projects():
		where[p[0]] = p
	var out: Array = []
	for pass_n in 2:
		for q in _board_model([]).get("quests", []):
			var fx: Array = (q["fx"] as Array).map(func(e): return str(e[0]))
			var bug: bool = "databug" in fx
			if bug != (pass_n == 0) or fx.any(func(e): return e in ["stop", "confuse", "blind", "silence", "sleep"]) or (pass_n == 1 and not q["active"]):
				continue
			var p: Array = where.get(q["tab"], ["", "", false])
			var why := ""
			for e in q["fx"]:
				if str(e[0]) == "databug":
					why = str(e[1])
			out.append({"label": "%s %s" % [q["id"], q["name"]], "quest": q["id"], "kind": "research" if bug else ("build" if p[2] else "make"), "project": p[1],
				"goal": _plain("%s: %s\n%s%s" % [q["name"], q.get("desc", ""), "What's needed: " + why if why != "" else "", ""]).strip_edges()})
	return out


## The offer: allowance that's on course to go unused.
func _crew_spare() -> Dictionary:
	var v: Dictionary = _freshest_vitals(_load_tabs()).get("v", {})
	var out := {"mp": _num(v["mp"]) if v.get("mp") != null else -1.0, "wk": -1.0, "offer": ""}
	if v.get("wk") == null or str(v.get("wkReset", "")) == "":
		return out
	out["wk"] = _num(v["wk"])
	var left := BattleLog.iso_ms(str(v["wkReset"])) - _now_ms()
	out["offer"] = crew_offer(out["mp"], out["wk"], left)
	return out


static func crew_offer(mp: float, wk: float, wk_left_ms: float) -> String:
	if wk_left_ms <= 0.0 or mp < 35.0:
		return ""
	var even := 100.0 * wk_left_ms / (7.0 * 86400000.0)   # what would be left at an even pace
	var extra := wk - even
	if extra < 12.0:
		return ""
	var days := wk_left_ms / 86400000.0
	return "You have allowance to spare: %d%% of the week is left with %s to go, about %d%% more than an even pace. That's a good moment to send a crew." % [int(wk), "%.1f days" % days if days >= 1.0 else "%d hours" % int(days * 24.0), int(extra)]


## Claude Code's program: its own installer's place, else what PATH leads to. From npm that is claude.cmd, which Node can't start, so the
## real program (or script) is read from its package.
func _claude_exe() -> String:
	var own := _user_home().replace("\\", "/") + "/.local/bin/claude.exe"
	if FileAccess.file_exists(own):
		return own
	for d in OS.get_environment("PATH").replace("\\", "/").replace("\"", "").split(";", false):
		if d.substr(1, 1) != ":":
			continue
		if FileAccess.file_exists(d.path_join("claude.exe")):
			return d.path_join("claude.exe")
		var pack := d.path_join("node_modules/@anthropic-ai/claude-code")
		if FileAccess.file_exists(d.path_join("claude.cmd")) and FileAccess.file_exists(pack + "/package.json"):
			var j: Variant = _read_json(pack + "/package.json")
			var bin: Variant = j.get("bin") if j is Dictionary else null
			var to := pack.path_join(str(bin.get("claude", "")) if bin is Dictionary else str(bin)).simplify_path()
			if FileAccess.file_exists(to):
				return to
	return "claude"


func _crew_run(mode: String, dir: String) -> void:
	if Cfg.read_only:
		return
	if mode in ["run", "go"]:
		var j: Variant = _read_json(dir + "/job.json")
		if j is Dictionary:
			j["claude"] = _claude_exe()
			j["codex"] = _codex_exe() if _codex_exe() != "" else "codex"
			var f := FileAccess.open(dir + "/job.json", FileAccess.WRITE)
			f.store_string(JSON.stringify(j))
			f.close()
	if Cfg.launch("node", [_chat_script("crew.js"), mode, dir], false) <= 0:
		var e := FileAccess.open(dir + "/state.json", FileAccess.WRITE)
		e.store_string(JSON.stringify({"phase": "failed", "problem": "Node.js isn't installed, and a crew needs it.", "agents": [], "at": _now_ms(), "beat": _now_ms()}))


func _comms_ask(ai: String, prompt: String, system: String, out: String) -> void:
	if Cfg.read_only and OS.get_environment("GRIND_ASK") != "1":
		return   # tests never spend your allowance
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	var codex := _codex_exe()
	var script := _chat_script("ask.js")
	var f := FileAccess.open(out + ".req", FileAccess.WRITE)
	f.store_string(JSON.stringify({"ai": ai, "prompt": prompt, "system": system, "out": out, "model": str(Cfg.data.get("comms_model", "sonnet")),
		"claude": _claude_exe(), "codex": codex if codex != "" else "codex",
		"settings": home + "/hud/bridge-settings.json", "cwd": out.get_base_dir() + "/desk"}))
	f.close()
	if Cfg.launch("node", [script, out + ".req"], false) <= 0:
		var ef := FileAccess.open(out, FileAccess.WRITE)
		ef.store_string(JSON.stringify({"ok": false, "error": "Node.js isn't installed, and Comms needs it."}))


const GUIDE := "res://guide/GRIND guide.md"
const CREDITS := "res://guide/CREDITS.md"   # the only copy: the build puts this same file beside the program and on GitHub
const MEANING := "Gamified Real-work Interface for Nerdy Devs"


## Settings > About & credits. Both read files inside the program, so they work offline and in the demo.
func _about_cards(cols: Array) -> void:
	var a := _settings_card("About", "What this is, and who to tell when it breaks.")
	(cols[0] as Control).add_child(a)
	_set_cards["About"] = a
	var said := Label.new()
	said.text = "GRIND %s · %s\nA free, open-source desktop window for your AI chats. It only watches: nothing here costs tokens until you ask, plan or send a crew." % [ProjectSettings.get_setting("application/config/version", "?"), MEANING]
	said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sb.add_child(said)
	_set_rows.append(["about grind version name meaning " + said.text.to_lower(), said, a])
	var fl := HFlowContainer.new()
	fl.add_theme_constant_override("h_separation", 8)
	fl.add_theme_constant_override("v_separation", 8)
	for b in [["What GRIND keeps", func(): _open_guide("What GRIND keeps")], ["Run the setup again", _wizard_start], ["Read the guide", func(): _open_guide()], ["Report a problem", _report], ["Open the licence texts", _open_licences]]:
		var bt := Button.new()
		bt.text = b[0]
		bt.pressed.connect(b[1])
		fl.add_child(bt)
	_sb.add_child(fl)
	_set_rows.append(["about privacy history delete setup guide report licence", fl, a])
	var c := _settings_card("Credits", "The people, projects and tools behind it.")
	(cols[cols.size() - 1] as Control).add_child(c)
	_set_cards["Credits"] = c
	var Doc := preload("res://docview.gd")
	for s in Doc.parse(FileAccess.get_file_as_string(CREDITS)):
		if int(s["lv"]) == 2:
			_credit_line(c, "[b][color=#%s]%s[/color][/b]" % [GOLD, Doc.inline(s["title"])])
		for bl in s["blocks"]:
			match str(bl["t"]):
				"p":
					_credit_line(c, Doc.inline(str(bl["text"]).replace("\n", " ")))
				"li":
					_credit_line(c, "•  " + Doc.inline(str(bl["text"]).replace("\n", " ")))
				"table":
					for r in bl["rows"]:
						_credit_line(c, "•  " + Doc.inline(str(r[0])) + ": " + Doc.inline(str(r[1])))


func _credit_line(c: Control, bb: String) -> void:
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.scroll_active = false
	rt.selection_enabled = true
	rt.mouse_filter = Control.MOUSE_FILTER_PASS
	rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rt.add_theme_font_override("bold_font", Cfg.bold_font())
	rt.text = bb
	rt.meta_clicked.connect(func(x):
		if str(x).begins_with("https://") and (demo or not Cfg.read_only):   # a link you click is yours to open, also in the demo
			Cfg.open(str(x)))
	_sb.add_child(rt)
	_set_rows.append([rt.get_parsed_text().to_lower() + " credits", rt, c])


## The full texts lie beside the program; from source there is only the fonts folder.
func _open_licences() -> void:
	var p := OS.get_executable_path().get_base_dir().path_join("THIRD_PARTY_NOTICES.txt")
	if not OS.has_feature("template"):
		p = ProjectSettings.globalize_path("res://fonts")
	if DisplayServer.get_name() != "headless" and (FileAccess.file_exists(p) or DirAccess.dir_exists_absolute(p)):
		Cfg.open(p)


## Opens a new report on GRIND's GitHub page in your browser, with only the versions filled in. You read it before it's sent.
static func report_url() -> String:
	var body := "**What happened?**\n\n\n**What did you do just before?**\n\n\n**A screenshot helps** (F8 hides names first): drag it in here.\n\nGRIND %s, %s" % [ProjectSettings.get_setting("application/config/version", "?"), OS.get_distribution_name() + " " + OS.get_version()]
	return "https://github.com/%s/issues/new?body=%s" % [UpdatesView.REPO, body.uri_encode()]


func _report() -> void:
	if not Cfg.read_only:
		Cfg.open(report_url())


## The text size a new user starts with: 1.4 on a normal screen, larger where Windows scales everything up.
static func first_text(dpi: int) -> float:
	return 1.4 if dpi < 130 else (1.7 if dpi < 180 else 2.0)


## The guide, in Comms' reader, at the section whose title starts with `part`.
func _open_guide(part := "") -> void:
	_show_page("tavern")
	tavern_view.read({"it": GUIDE})
	if part != "":
		tavern_view.doc.to_title(part)


## Starts chat/updates.js: "look" compares (and asks online for versions), "claude" runs Claude Code's own update.
func _updates_run(mode: String, online: bool) -> void:
	if Cfg.read_only:
		return
	var out := ProjectSettings.globalize_path(UpdatesView.DID if mode == "claude" else UpdatesView.OUT)
	var seen := str(Cfg.data.get("updates_seen", "")).get_slice("|", 0)
	var f := FileAccess.open(out + ".req", FileAccess.WRITE)
	f.store_string(JSON.stringify({"out": out, "claude": _claude_exe(), "codex": _codex_exe() if _gpt_on() else "", "home": home, "codexHome": _codex_dir(),
		"online": online, "seen": seen, "repo": UpdatesView.REPO, "version": str(ProjectSettings.get_setting("application/config/version", ""))}))
	f.close()
	if Cfg.launch("node", [_chat_script("updates.js"), mode, out + ".req"], false) <= 0:
		var e := FileAccess.open(out, FileAccess.WRITE)
		e.store_string(JSON.stringify({"problem": "Node.js isn't installed, and this check needs it."}))


## A look at what's installed when GRIND opens (offline), and online once a day if you switched that on.
var _upd_at := -1.0


func _updates_tick() -> void:
	if Cfg.read_only or demo or not allowed or updates.busy != "" or elapsed < 20.0 or (_upd_at >= 0.0 and elapsed - _upd_at < 3600.0):
		return
	_upd_at = elapsed
	var d: Dictionary = UpdatesView.read(UpdatesView.OUT)
	if str(Cfg.data.get("updates_seen", "")) == "" and str(UpdatesView.part(d, "claude").get("have", "")) != "":
		Cfg.data["updates_seen"] = "%s|%s" % [UpdatesView.part(d, "claude")["have"], UpdatesView.part(d, "codex").get("have", "")]   # what to compare the next update with
		Cfg.save_cfg()
	var old := _now_ms() - _num(d.get("online_at")) > 86400000.0
	updates.start("look", bool(Cfg.data.get("update_check", false)) and old)


## Tabs that have an inbox, for Comms > Crew > Send to a chat: the open ones first.
func _crew_targets() -> Array:
	_top_quests(0)
	var out: Array = []
	if own_quests:
		return out
	for t in board_state.get("tabs", {}):
		out.append({"name": str(t), "file": "%s/Inbox/%s.md" % [_quest_log_dir(), t], "open": _board_sid(str(t)) != ""})
	out.sort_custom(func(a, b): return a["open"] and not b["open"] if a["open"] != b["open"] else a["name"] < b["name"])
	return out


## Your own agent types (~/.claude/agents/*.md): a crew can work by one's instructions.
func _crew_specials() -> Array:
	var out: Array = []
	var dir := home + "/agents"
	for f in DirAccess.get_files_at(dir) if DirAccess.dir_exists_absolute(dir) else PackedStringArray():
		if f.ends_with(".md"):
			var t := FileAccess.get_file_as_string(dir + "/" + f).replace("\r", "")
			var cut := t.find("\n---", 3) if t.begins_with("---") else -1
			out.append([f.get_basename(), t.substr(cut + 4).strip_edges() if cut > 0 else t.strip_edges()])
	return out


## ChatGPT's models as its own tool lists them: [[name, id, what it's for, [effort levels]]].
func _gpt_models() -> Array:
	var v: Variant = _read_json(_codex_dir() + "/models_cache.json")
	var out: Array = []
	for m in (v["models"] if v is Dictionary and v.get("models") is Array else []):
		if m is Dictionary and str(m.get("slug", "")) != "" and str(m.get("visibility", "list")) == "list":
			out.append([str(m.get("display_name", m["slug"])), str(m["slug"]), str(m.get("description", "")), (m.get("supported_reasoning_levels", []) as Array).map(func(r): return str(r.get("effort", "")) if r is Dictionary else str(r)) if m.get("supported_reasoning_levels") is Array else []])
	return out


## The /crew command for your chats (~/.claude/skills/crew): is it there? add = true puts it there, never over an existing one.
func _crew_skill(add: bool) -> bool:
	var p := home + "/skills/crew/SKILL.md"
	if add and not Cfg.read_only and not FileAccess.file_exists(p):
		DirAccess.make_dir_recursive_absolute(p.get_base_dir())
		var f := FileAccess.open(p, FileAccess.WRITE)
		if f:
			f.store_string(FileAccess.get_file_as_string("res://chat/crew-skill.md").replace("{{SCRIPT}}", _chat_script("crewlink.js").replace("\\", "/")))
			f.close()
	return FileAccess.file_exists(p)


## Jobs you told to wait for spare allowance: one a minute is looked at, and only when no crew is out.
var _queue_at := 0.0


func _crew_queue() -> void:
	if elapsed - _queue_at < 60.0 or Cfg.read_only or demo or not allowed:
		return
	_queue_at = elapsed
	var j: Dictionary = preload("res://crewview.gd").next_queued()
	if not j.is_empty() and str(_crew_spare()["offer"]) != "":
		_crew_run(str(j["state"].get("next", "run")), ProjectSettings.globalize_path("user://crew/" + str(j["id"])))


## Your open quests in plain text, for "+ my quest list".
func _comms_board() -> String:
	var out := ""
	for q in (_board_model([]).get("quests", []) as Array).slice(0, 70):
		var why := ", ".join((q["fx"] as Array).map(func(e): return "%s%s" % [e[0], (": " + str(e[1])) if str(e[1]) != "" else ""]))
		out += "- %s %s (%s, %d EXP%s)%s\n" % [q["id"], q["name"], q["tab"], int(q["exp"]), ", active" if q["active"] else "", " blocked by " + why if why != "" else ""]
	return out


func _comms_logs(logs: RefCounted) -> bool:
	var names := {}
	for k in gate_names:
		names[_slug(k)] = gate_names[k]
	names.merge(tab_names, true)
	return logs.refresh(home, _codex_feed.logs, _codex_feed._names, names)


static func _slug(path: String) -> String:
	var o := ""
	for ch in path.to_lower():
		o += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else "-"
	return o


## Comms › Right now: who is working on what, and who told whom, from every tab's feed.
func _comms_now(tabs: Array) -> Dictionary:
	var now := _now_ms()
	var work: Array = []
	var flow: Array = []
	for t in tabs:
		var ai := str(t.get("ai", "claude"))
		var me := _speaker(t)
		var nm := str(t.get("name", "?")).trim_prefix("ChatGPT: ").trim_prefix("Crew: ")
		var evs: Array = t.get("events", [])
		for e in evs:
			var at := _num(e.get("at"))
			var tx := str(e.get("text", ""))
			match str(e.get("kind", "")):
				"prompt":
					flow.append({"at": at, "from": "You", "to": me, "where": nm, "text": tx})
				"summon":
					flow.append({"at": at, "from": me, "to": tx.get_slice(":", 0), "where": nm, "text": "sent out" + (": " + tx.substr(tx.find(":") + 1).strip_edges() if tx.contains(":") else "")})
				"return":
					flow.append({"at": at, "from": tx.get_slice(":", 0), "to": me, "where": nm, "text": "came back with a report"})
				"turn":
					flow.append({"at": at, "from": me, "to": "You", "where": nm, "text": "finished" if e.get("ok") != false else "stopped"})
		if t["state"] != "working" and _num(t.get("needsAt")) <= 0.0:
			continue
		var turn: Dictionary = t.get("turn", {}) if t.get("turn") is Dictionary else {}
		var last := ""
		for i in range(evs.size() - 1, -1, -1):
			if evs[i].get("kind") in ["tool", "test", "hit"]:
				last = str(evs[i].get("text", ""))
				break
		var asked := _last_prompt(t)
		var tl := {}
		var u := battles.usual_ms(str(t.get("name", "")))
		if u > 0.0 and turn.has("startedAt"):
			tl = RoomScript.TimeLeft.at(now - _num(turn["startedAt"]), u)
		work.append({"timeline": _summons_for(t, {}, str(t.get("sessionId", ""))) if not (t.get("summonsOut", []) as Array).is_empty() else {}, "ai": ai, "who": me, "tab": nm, "sid": str(t.get("sessionId", "")), "asked": asked, "doing": last, "needs": _num(t.get("needsAt")) > 0.0,
			"since": _span_text(now - _num(turn.get("startedAt", now))), "calls": int(_num(turn.get("calls"))),
			"left": ("about %s left" % _span_text(tl["left"]) if tl["left"] > 0.0 else "longer than usual") if not tl.is_empty() else "",
			"helpers": (t.get("summonsOut", []) as Array).map(func(x): return ("%s: %s" % [x.get("ally", "?"), x.get("task", "")]).trim_suffix(": ") if x is Dictionary else str(x)) if t.get("summonsOut") is Array else []})
	for s in tavern.scrolls:
		flow.append({"at": s["at"], "from": s["from"], "to": s["to"], "where": s["project"], "text": "%s: %s" % [{"back": "finished the job", "seal": "wrote a job for your OK", "road": "passed on a job", "blocked": "is stuck on"}.get(s["kind"], "left a note"), s["title"]]})
	flow.sort_custom(func(a, b): return a["at"] > b["at"])
	flow = flow.slice(0, 40)
	for f in flow:
		f["when"] = _span_text(now - float(f["at"])) + " ago"
		f.erase("at")
	return {"work": work, "flow": flow, "stand": _comms_stand(tabs, now)}


## The inbox file a tab reads at Gate in, "" when it has none (no Hub board tab by that name).
func _inbox_of(tab_name: String) -> String:
	var want := tab_name.to_lower()
	for pair in str(Cfg.data.get("tab_quest_map", "")).split(";", false):
		var kv := pair.split("=", false, 1)
		if kv.size() == 2 and kv[0].strip_edges().to_lower() == want:
			want = kv[1].strip_edges().to_lower()
	for t in board_state.get("tabs", {}):
		if str(t).to_lower() == want and not own_quests:
			return "%s/Inbox/%s.md" % [_quest_log_dir(), t]
	return ""


## Where each resting tab stands: the summary block of its last reply, newest first. Links and files from those replies
## go to _review_found. A chat is read once per change and one per refresh, so opening the page never stalls.
const Summary := preload("res://summary.gd")
var _review_found: Array = []
var _review_at := -10.0


func _comms_stand(tabs: Array, now: float) -> Array:
	var out: Array = []
	var found: Array = []
	var reads := 1
	for t in tabs:
		if t["state"] == "working" or bool(t.get("nofeed", false)) or t.has("crew"):
			continue
		var ex: Dictionary
		if t.get("exchange") is Dictionary:
			ex = t["exchange"]
		else:
			var p := _chat_path(t)
			if p == "":
				continue
			if not (_ex_cache.has(p) and _ex_cache[p]["mt"] == FileAccess.get_modified_time(p)):
				if reads <= 0:
					continue
				reads -= 1
			ex = _last_exchange(t)
		var said := str(ex.get("aura", ""))
		if said == "":
			continue
		var at := _num(t.get("lastTurnEndAt"))
		if at <= 0.0:
			at = now - _num(t.get("waitMs"))
		var nm := str(t.get("name", "?")).trim_prefix("ChatGPT: ").trim_prefix("Crew: ")
		var ai := str(t.get("ai", "claude"))
		out.append({"ai": ai, "who": _speaker(t), "tab": nm, "sid": str(t.get("sessionId", "")), "at": at, "when": _span_text(now - at) + " ago",
			"parts": Summary.parse(said), "gist": _clip(said, 220)})
		if bool(Cfg.data.get("review_auto", true)):
			var cwd := str(t.get("cwd", "")).replace("\\", "/")
			for x in Summary.finds(said, 10, [cwd]):
				found.append({"it": x, "tab": nm, "ai": ai, "at": at, "cwd": cwd, "sec": Summary.sections(said, x)})
	out.sort_custom(func(a, b): return a["at"] > b["at"])
	for o in out:
		o.erase("at")
	found.sort_custom(func(a, b): return a["at"] > b["at"])
	_review_found = found
	return out


## The Comms page's jobs: hand-offs sorted by whose move it is.
func _tavern_read() -> void:
	if not allowed:   # the setup is still asking: no hand-offs, no log
		return
	tavern.refresh(_now_ms(), str(Cfg.data.get("handoff_folder", "") if not demo else "").strip_edges().replace("\\", "/"), _quest_log_dir().path_join("Shared Brain/Bridge Log.md"))


func _tavern_model() -> Dictionary:
	_tavern_read()
	var now := _now_ms()
	var m := {"found": tavern.found, "seal": [], "road": [], "back": [], "letters": [], "errands": []}
	var notes: Array = []
	for s in tavern.scrolls:
		var k := str(s["kind"])
		var when := _span_text(now - float(s["at"])) + " ago"
		var named: bool = s["title"] != s["id"]
		if k == "back":
			(m["back"] as Array).append({"lead": s["id"] if named else "", "text": s["title"], "strong": false, "right": when, "line2": "%s → %s  ·  %s" % [s["from"], s["to"], s["project"]], "act": ["file", s["path"]]})
		elif k == "note":
			notes.append({"title": s["title"], "to": s["to"], "at": s["at"], "path": s["path"], "status": s["status"]})
		else:
			var it: Dictionary = s.duplicate()
			it.erase("at")
			it["when"] = when
			it["wax"] = {"road": "work"}.get(k, k)
			(m["seal" if k == "seal" else "road"] as Array).append(it)
	notes += tavern.letters
	notes.sort_custom(func(x, y): return float(x["at"]) > float(y["at"]))
	m["back"] = (m["back"] as Array).slice(0, 12)
	for l in notes.slice(0, 12):
		(m["letters"] as Array).append({"text": l["title"], "strong": false, "right": "to %s · %s ago" % [l["to"], _span_text(now - float(l["at"]))], "act": ["file", l["path"]]})
	for e in tavern.errands.slice(0, 12):
		(m["errands"] as Array).append({"lead": str(e["date"]).substr(5), "text": _plain(str(e["task"])), "strong": false, "right": e["who"], "line2": _plain(str(e["result"])), "act": ["file", _quest_log_dir().path_join("Shared Brain/Bridge Log.md")]})
	return m


## Where a Claude tab keeps its chat log ("" when there is none).
func _chat_path(t: Dictionary) -> String:
	var sid := str(t.get("sessionId", ""))
	var cwd := str(t.get("cwd", ""))
	if sid == "" or cwd == "" or t.has("ai"):
		return ""
	var slug := ""
	for i in cwd.length():
		var ch := cwd[i]
		var c := cwd.unicode_at(i)
		slug += ch if ((c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122)) else "-"
	var path := home + "/projects/" + slug + "/" + sid + ".jsonl"
	if not FileAccess.file_exists(path):
		path = _find_chat(sid)  # a tab that changed folders keeps its chat file under the folder it started in
	return path


## " · 34k tokens · MP 2%" for a finished fight, when there is a report for it.
func _report_tag(t: Dictionary, end: float) -> String:
	if not bool(Cfg.data.get("battle_report", true)):
		return ""
	var r := battles.last_for(str(t.get("sessionId", "")))
	return "  ·  " + BattleLog.line(r) if not r.is_empty() and absf(float(r["end"]) - end) < 60000.0 else ""


var _chat_paths := {}


## Looks through every project folder once for <session>.jsonl; remembers the answer (or a miss, retried after 60 s).
func _find_chat(sid: String) -> String:
	if _chat_paths.has(sid) and (_chat_paths[sid][0] != "" or elapsed - float(_chat_paths[sid][1]) < 60.0):
		return _chat_paths[sid][0]
	var found := ""
	var dir := DirAccess.open(home + "/projects")
	if dir:
		for sub in dir.get_directories():
			var cand := home + "/projects/" + sub + "/" + sid + ".jsonl"
			if FileAccess.file_exists(cand):
				found = cand
				break
	_chat_paths[sid] = [found, elapsed]
	return found


static var _paste_re := RegEx.create_from_string("</?pasted_content[^>]*>")


func _scan_exchange(text: String, cut_first: bool) -> Dictionary:
	var lines := text.split("\n", false)
	var aura := ""
	var aura_at := ""
	var you := ""
	var you_at := ""
	for i in range(lines.size() - 1, 0 if cut_first else -1, -1):  # the first line may be cut in half
		var ln_s: String = lines[i]
		if not (ln_s.contains("\"type\":\"assistant\"") or ln_s.contains("\"type\":\"user\"")):
			continue
		var e: Variant = JSON.parse_string(ln_s)
		if not (e is Dictionary) or e.get("isMeta", false) or e.get("isSidechain", false):
			continue
		var msg: Variant = e.get("message")
		if not (msg is Dictionary):
			continue
		var content: Variant = msg.get("content")
		if str(e.get("type")) == "assistant":
			if aura == "" and content is Array:
				for part in content:
					if part is Dictionary and str(part.get("type")) == "text" and str(part.get("text", "")).strip_edges() != "":
						aura = str(part["text"])
						aura_at = str(e.get("timestamp", ""))
		else:
			var org: Variant = e.get("origin")
			if e.has("pluginPrompt") or (org is Dictionary and str(org.get("kind", "user")) not in ["user", "human"]):
				continue  # a plugin's or a hook's message, not one you typed
			var said := ""
			if content is String:
				said = content
			elif content is Array:
				for part in content:
					if part is Dictionary and str(part.get("type")) == "text":
						said = str(part.get("text", ""))
			said = _paste_re.sub(said, "", true).strip_edges()   # text you pasted arrives inside a tag; it's still your message
			if said == "" or said.begins_with("<") or said.begins_with("[Request interrupted"):
				continue  # tool results, system notes and command echoes are not your messages
			you = said
			you_at = str(e.get("timestamp", ""))
			break
	return {"ok": you != "" or aura != "", "you": you, "aura": aura, "you_at": you_at, "aura_at": aura_at}


## Long text cut at a word break with an ellipsis; markdown marks and blank-line runs tidied.
static func _clip(t: String, n: int) -> String:
	t = t.replace("**", "").replace("`", "").replace("\r", "")
	while t.contains("\n\n\n"):
		t = t.replace("\n\n\n", "\n\n")
	t = t.strip_edges()
	if t.length() <= n:
		return t
	var cut := t.substr(0, n)
	var sp := cut.rfind(" ")
	return (cut.substr(0, sp) if sp > n - 40 else cut) + " …"


func _ago_iso(iso: String) -> String:
	var ms := _parse_iso_ms(iso)
	return (_span_text(_now_ms() - ms) + " ago") if ms > 0 else ""


func _section(title: String, right := "") -> String:
	var s := "[font_size=%d][b][color=#%s]%s[/color][/b][/font_size]" % [Cfg.fs(15), GOLD, title]
	if right != "":
		s += "   [color=#%s]%s[/color]" % [DIMC, right]
	return s + "\n[font_size=%d][color=#%s]%s[/color][/font_size]\n" % [maxi(6, Cfg.fs(6)), "3A4058", "─".repeat(110)]


func _room_card_bbcode(room: Control) -> String:
	var d: Dictionary = room.data
	var now := _now_ms()
	var mode: String = room._mode()
	var fight := str(d.get("size", "solo"))
	var turn: Dictionary = d.get("turn", {}) if d.get("turn") is Dictionary else {}
	var events: Array = d.get("events", [])
	var tq := _tab_quest(d)

	# Header: tab name, where the party is, and (like Gate in) the next step from the board
	var out := "[font_size=%d][b][color=#%s]%s[/color][/b][/font_size]\n" % [Cfg.fs(22), GOLD, _esc(str(d.get("name", "?")))]
	var face := "res://sprites/tonzoffun/portraits/%s-portrait.png" % str(Monsters.for_prompt(str(room.quest), str(tq.get("name", "")), fight).get("art", ""))
	if ResourceLoader.exists(face):
		out = "[img=48x48]%s[/img]  " % face + out
	var state := ""
	match mode:
		"battle":
			state = "In battle  ·  [color=#%s]%s fight[/color]" % [SIZE_HEX.get(fight, TEAL), fight.to_upper()]
		"camp":
			state = "At camp for " + room._wait_text(float(d.get("waitMs", 0.0)))
		_:
			state = "Resting for " + room._wait_text(float(d.get("waitMs", 0.0)))
	if float(d.get("needsAt", 0.0)) > 0.0:
		state += "  ·  [color=#%s]waiting on your answer %s[/color]" % [YELLOW, _span_text(now - float(d["needsAt"]))]
	out += "[color=#%s]%s[/color]\n\n" % [DIMC, state]

	# QUEST: the board quest this tab is on, styled like the Quest Board
	var q := _section("QUEST", ("Hub board · " + str(tq["board"])) if tq.has("board") else "")
	if tq.has("id"):
		var st_c := TEAL if str(tq["status"]).contains("ACTIVE") else DIMC
		var exp_s := str(tq["exp"]).strip_edges()
		var exp_n := exp_s.get_slice(" ", 0)
		var exp_rest := exp_s.substr(exp_n.length()).strip_edges()
		q += "[font_size=%d][b][color=#%s]%s[/color]  %s[/b][/font_size]\n" % [Cfg.fs(18), GOLD, _esc(str(tq["id"])), _esc(str(tq["name"]))]
		q += "[b][color=#%s]%s EXP[/color][/b] [color=#%s]%s[/color]   [b][color=#%s]%s[/color][/b]\n" % [GOLD, _esc(exp_n), DIMC, _esc(exp_rest), st_c, _esc(str(tq["status"]))]
		if str(tq.get("desc", "")) != "":
			q += "[color=#%s]%s[/color]\n" % [DIMC, _esc(_clip(str(tq["desc"]), 260))]
		if str(tq.get("waiting", "")) != "":
			q += "[color=#%s]Waiting: %s[/color]\n" % [YELLOW, _esc(_clip(str(tq["waiting"]), 160))]
		var others: Array = (tq["quests"] as Array).filter(func(x): return str(x.get("id", "")) != str(tq["id"]))
		if not others.is_empty():
			q += "[color=#%s]Also on this board:[/color] " % DIMC
			var bits: Array = []
			for o in others.slice(0, 4):
				bits.append("[color=#%s]%s[/color] %s [color=#%s](%s)[/color]" % [GOLD, _esc(str(o.get("id", "?"))), _esc(_plain(str(o.get("name", "?"))).left(26)), DIMC, _esc(_plain(str(o.get("exp", "?"))).get_slice(" ", 0))])
			q += "  ·  ".join(bits) + "\n"
	elif tq.has("board"):
		q += "[color=#%s]No open main quest on the %s board.[/color]\n" % [DIMC, _esc(str(tq["board"]))]
	else:
		q += "[color=#%s]This tab isn't on the Hub board. Pair it in Settings › Data › Tab names on the Hub board.[/color]\n" % DIMC
	if str(tq.get("next", "")) != "":
		q += "[color=#%s]Next step:[/color] %s\n" % [TEAL, _esc(_clip(str(tq["next"]), 220))]
	q += "\n"

	# LAST EXCHANGE: your last message and Claude's last reply, word for word (trimmed), as at Gate in
	var ex := _last_exchange(d)
	var x := _section("LAST EXCHANGE")
	var you: String = str(ex.get("you", "")) if ex.get("ok", false) else str(room.quest)
	if you != "":
		x += "[b][color=#%s]You said[/color][/b]  [color=#%s]%s[/color]\n[indent]%s[/indent]\n" % [GOLD, DIMC, _ago_iso(str(ex.get("you_at", ""))), _esc(_clip(you, 700))]
	else:
		x += "[color=#%s]No message seen yet.[/color]\n" % DIMC
	if mode == "battle":
		x += "[b][color=#%s]%s is replying…[/color][/b]  [color=#%s]%d calls so far[/color]\n" % [TEAL, _speaker(d), DIMC, int(turn.get("calls", 0))]
	elif str(ex.get("aura", "")) != "":
		x += "[b][color=#%s]%s replied[/color][/b]  [color=#%s]%s[/color]\n[indent]%s[/indent]\n" % [TEAL, _speaker(d), DIMC, _ago_iso(str(ex.get("aura_at", ""))), _esc(_clip(str(ex["aura"]), 1100))]
	elif not ex.get("ok", false):
		x += "[color=#%s]Claude's reply isn't readable here (chat file not found).[/color]\n" % DIMC
	x += "\n"

	# ENCOUNTER: the monster and this turn's numbers
	var mon: Dictionary = Monsters.for_prompt(room.quest, str(tq.get("name", "")), str(room.data.get("size", "solo")))
	var mhex: String = (mon["color"] as Color).lightened(0.25).to_html(false)
	var mon_state := "defeated"
	if mode == "battle":
		mon_state = "HP %d%%" % int(room._mon_hp() * 100.0)
		var tl: Dictionary = room._time_left()
		if not tl.is_empty():
			mon_state += "  ·  about %s left" % _span_text(tl["left"]) if tl["left"] > 0.0 else "  ·  running longer than usual"
	var f := _section("ENCOUNTER")
	f += "%s[b][color=#%s]%s[/color][/b]  ·  %s  ·  %s\n" % ["▶ " if card_focus == "monster" else "", mhex, _esc(str(mon["name"])), mon["about"], mon_state]
	if turn.is_empty():
		f += "[color=#%s]No turn yet.[/color]\n" % DIMC
	else:
		f += "%d calls  ·  %d hits taken  ·  %d tests  ·  %d summons  ·  %s\n" % [int(turn.get("calls", 0)), int(turn.get("hits", 0)),
			int(turn.get("tests", 0)), int(turn.get("summons", 0)), _span_text(now - float(turn.get("startedAt", now)))]
	var vit := "Chat HP %d%%" % int(float(d.get("hp", 100.0)))
	var v: Variant = d.get("vitals")
	if v is Dictionary:
		if v.get("mp") != null:
			vit += "  ·  MP %d%%" % int(_num(v["mp"]))
		if v.get("wk") != null:
			vit += "  ·  Week %d%%" % int(_num(v["wk"]))
	f += "[color=#%s]%s[/color]\n" % [DIMC, vit]
	var so: Array = d.get("summonsOut", []) if d.get("summonsOut") is Array else []
	if not so.is_empty():
		f += "Summons out: %s\n" % ", ".join(so.map(func(y): return _esc(str(y.get("ally", "?")) if y is Dictionary else str(y))))
	f += "\n"

	# LAST BATTLE: what the last finished fight cost
	var rep := battles.last_for(str(d.get("sessionId", ""))) if bool(Cfg.data.get("battle_report", true)) else {}
	if not rep.is_empty():
		f += _section("AFTER-BATTLE REPORT", _span_text(now - float(rep["end"])) + " ago")
		for row in BattleLog.rows(rep):
			f += "%s%s\n" % [("[color=#%s]%s[/color]  " % [DIMC, row[0]]) if row[0] != "" else "", "[b]%s[/b]" % _esc(row[1]) if row[2] != "dim" else "[color=#%s]%s[/color]" % [DIMC, _esc(row[1])]]
		f += "\n"

	# PARTY: one line per hero
	var moves := {"kite": 0, "stranger": 0, "abe": 0, "mage": 0, "summoner": 0, "lead": 0}
	for i in range(events.size() - 1, -1, -1):
		var ev: Dictionary = events[i]
		if ev.get("kind", "") == "prompt":
			break
		if ev.get("kind", "") in ["tool", "hit", "test"]:
			var who: String = room._actor(str(ev.get("by", "lead")))
			moves[who] = int(moves.get(who, 0)) + 1
	var bexp: Dictionary = d.get("battle", {}) if d.get("battle") is Dictionary else {}
	var p := _section("PARTY", "Solo fight: Attacker makes every move himself" if room._party.size() == 1 else "")
	var order := ["kite", "stranger", "abe", "mage", "summoner", "lead"]
	if card_focus in order:
		order.erase(card_focus)
		order.push_front(card_focus)
	for k in order:
		var info: Array = HERO_INFO[k]
		var in_fight: bool = k == "lead" or k in room._party
		var line := "%s[b][color=#%s]%s[/color][/b]" % ["▶ " if k == card_focus else "", info[1] if in_fight else DIMC, Look.hero_name(k)]
		line += "  [color=#%s]%d moves this turn%s%s[/color]\n" % [DIMC, int(moves.get(k, 0)),
			("  ·  %d battle EXP" % int(_num(bexp.get(k, 0)))) if k != "lead" else "", "" if in_fight else "  ·  not in this fight"]
		if k == card_focus:
			line += "[indent][color=#%s]%s[/color][/indent]\n" % [DIMC, (Look.hero_about(k) + " " + str(info[2]).split(". ")[0] + ".").strip_edges() if Look.hero_about(k) != "" else info[2]]
		p += line
	p += "\n"

	# LATEST: every move, newest first (kept, now at the bottom)
	var names := Look.hero_names()
	var l := _section("LATEST")
	var shown := 0
	for i in range(events.size() - 1, -1, -1):
		if shown >= 12:
			break
		var ev: Dictionary = events[i]
		var kind: String = ev.get("kind", "")
		var txt := ""
		var c := "FFFFFF"
		match kind:
			"tool", "test", "hit":
				var who: String = room._actor(str(ev.get("by", "lead")))
				txt = "%s: %s" % [names.get(who, "Claude"), _esc(str(ev.get("text", "")))]
				c = RED if kind == "hit" or ev.get("ok") == false else str(HERO_INFO[who][1])
			"prompt":
				txt = "You: “%s”" % _esc(str(ev.get("text", "")).substr(0, 120))
				c = GOLD
			"turn":
				txt = _esc(str(ev.get("text", "Reply done")))
				c = GOLD
			"summon", "return", "fell":
				txt = "Summon: " + _esc(str(ev.get("text", "")))
				c = "A770FF"
			_:
				continue
		l += "[color=#%s]%s[/color]  [color=#%s]%s ago[/color]\n" % [c, txt, DIMC, _span_text(now - float(ev.get("at", now)))]
		shown += 1
	if shown == 0:
		l += "[color=#%s]Nothing yet.[/color]\n" % DIMC
	if (codec and codec.visible) or (mail and mail.visible):
		x = ""  # the comms link or the mail above shows the last exchange
	if card_focus == "monster":
		return out + f + q + x + p + l
	if card_focus != "":
		return out + p + q + x + f + l
	return out + q + x + f + p + l


# ---------- page 2 toolbar ----------

func _build_room_bar() -> void:
	if room_bar == null:
		return
	for ch in room_bar.get_children():
		ch.queue_free()
	undo_btn = null
	var lay := str(Cfg.data.get("room_layout", "grid"))
	_bar_label("Layout")
	var grp := ButtonGroup.new()
	for opt in [["Grid", "grid"], ["Bars", "bars"], ["Free", "free"]]:
		var b := _bar_button(opt[0], _bar_set.bind("room_layout", opt[1]))
		b.toggle_mode = true
		b.button_group = grp
		b.button_pressed = lay == opt[1]
	_bar_label("   Size")
	var ob := OptionButton.new()
	ob.focus_mode = Control.FOCUS_NONE
	ob.add_theme_font_size_override("font_size", Cfg.fs(13))
	var opts: Array = []
	for row in Cfg.SCHEMA:
		if row[0] == "room_size":
			opts = row[3]
	for j in opts.size():
		ob.add_item(str(opts[j][0]), j)
		if str(opts[j][1]) == str(Cfg.data.get("room_size", "fit")):
			ob.select(j)
	ob.item_selected.connect(func(j): _bar_set("room_size", opts[j][1]))
	room_bar.add_child(ob)
	if lay == "bars":
		_bar_label("   Columns")
		var cg := ButtonGroup.new()
		for k in [1, 2]:
			var cb := _bar_button(str(k), _bar_set.bind("bar_columns", k))
			cb.toggle_mode = true
			cb.button_group = cg
			cb.button_pressed = int(Cfg.data.get("bar_columns", 1)) == k
		if int(Cfg.data.get("bar_height", 0)) > 0:
			_bar_button("Fit height", _bar_set.bind("bar_height", 0)).tooltip_text = "Forget the dragged height and fit the bars to the window again."
	if lay == "free":
		_bar_label("  ")
		var snap := str(Cfg.data.get("free_snap", "grid"))
		var sb := _bar_button("Snap: " + snap, _cycle_snap)
		sb.tooltip_text = "Grid: rooms line up in 12 columns and close up, so there are no holes.\nEdges: any width, lined up with the rooms beside it. Also closes up.\nOff: put them anywhere, holes and all.\nHold Shift while dragging to skip snapping once."
		_bar_button("Lock all", _free_lock_all.bind(true)).tooltip_text = "Pin every room where it is."
		_bar_button("Unlock all", _free_lock_all.bind(false))
		_bar_button("Reset", _free_reset_unlocked).tooltip_text = "Every room back in equal rows that fill the window. Locked rooms keep their spot. Undo brings your old layout back."
		undo_btn = _bar_button("Undo", _free_undo)
		undo_btn.tooltip_text = "Undo the last move, resize, lock or reset (Ctrl+Z)."
		undo_btn.disabled = free_undo.is_empty()
	_bar_label("View")
	var vg := ButtonGroup.new()
	for opt in [["2D", "classic"], ["3D", "3d"]]:
		var vb := _bar_button(opt[0], _bar_set.bind("battle_view", opt[1]))
		vb.toggle_mode = true
		vb.button_group = vg
		vb.button_pressed = Packs.shown("battle_view", Cfg.data.get("battle_view", "classic")) == opt[1]
		vb.disabled = Packs.closed("battle_view", opt[1])
		vb.tooltip_text = Packs.note("battle_view", "Battles as 2D sprites or in 3D. The town has its own switch: Settings > Battles > Town and battles.")
	if _has_town():
		_bar_label("  ")
		_bar_button("Town", _open_town).tooltip_text = _town_hint()
	_room_hint_text()
	room_hint.add_theme_font_size_override("font_size", Cfg.fs(12))


var _hint_tight := false


func _room_hint_text() -> void:
	var lay := str(Cfg.data.get("room_layout", "grid"))
	_hint_tight = _free_tight and lay == "free"
	room_hint.text = "This window is too narrow for the layout you made, so the rooms are lined up for now. Make it wider and your layout comes back." if _hint_tight else ("Drag a bar's bottom edge to make every bar taller or shorter · drag a title onto another to swap · click a hero or monster for info"
		if lay == "bars" else "Drag a title to move, or onto another room to trade places · drag an edge or corner to resize · double-click a title to fill the width · pin locks a room · Shift skips snapping · Ctrl+Z undoes"
		if lay == "free" else ("Drag a bar's bottom edge to make every bar taller or shorter · drag a title onto another to swap · click a hero or monster for info"
		if lay == "bars" else "Drag a room's title onto another to swap them · click a hero or monster for info"))


func _bar_label(t: String) -> void:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", Cfg.fs(13))
	l.add_theme_color_override("font_color", Color(GOLD))
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	room_bar.add_child(l)


func _bar_button(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", Cfg.fs(13))
	b.pressed.connect(cb)
	room_bar.add_child(b)
	return b


func _bar_set(key: String, val: Variant) -> void:
	_set_cfg(key, val)
	_build_settings.call_deferred()  # keep the Settings page in step
	_build_room_bar.call_deferred()


func _cycle_snap() -> void:
	var order := ["grid", "edges", "off"]
	var cur := order.find(str(Cfg.data.get("free_snap", "grid")))
	_bar_set("free_snap", order[(cur + 1) % order.size()])
	_refresh()


# ---------- free layout: positions, locks, defaults, push-aside, undo ----------
# Saved as fractions of the page width ([x, y, w, h] / width), so the whole layout scales with the window.
# free_v2 = {room name: {r: [x, y, w, h], lock: bool, restore: [..] while filled to the width}}

func _free_w() -> float:
	return maxf(320.0, battles_scroll.size.x - 14.0)


func _free_entry(nm: String) -> Dictionary:
	var fv: Dictionary = Cfg.data.get("free_v2", {})
	return fv[nm] if fv.get(nm) is Dictionary else {}


func _to_frac(r: Rect2, W: float) -> Array:
	return [r.position.x / W, r.position.y / W, r.size.x / W, r.size.y / W]


func _from_frac(v: Array, W: float) -> Rect2:
	var r := Rect2(float(v[0]) * W, float(v[1]) * W, float(v[2]) * W, float(v[3]) * W)
	r.size = r.size.max(RoomScript.MIN_SIZE)
	r.size.x = minf(r.size.x, W)
	r.position.x = clampf(r.position.x, 0.0, W - r.size.x)
	r.position.y = maxf(0.0, r.position.y)
	return r


## Older saves kept pixels; turn them into fractions of today's width once.
func _migrate_free() -> void:
	# Wait for the page's real width; at startup it is still tiny and the fractions came out 3-6x too big
	if battles_scroll.size.x < 200.0:
		return
	var fv: Dictionary = Cfg.data.get("free_v2", {})
	var bad := []
	for nm in fv:
		var e: Variant = fv[nm]
		if e is Dictionary and e.get("r") is Array and ((e["r"] as Array).size() != 4 or float(e["r"][0]) >= 1.0 or float(e["r"][2]) > 1.001):
			bad.append(nm)
	if Cfg.data.get("free_migrated", false) and bad.is_empty():
		return
	Cfg.data["free_migrated"] = true
	var old: Dictionary = Cfg.data.get("free_rooms", {})
	# Convert against the width the old layout was made for (its right-most edge), or today's page if wider
	var W := _free_w()
	for nm in old:
		var v0: Variant = old[nm]
		if v0 is Array and (v0 as Array).size() == 4:
			W = maxf(W, float(v0[0]) + float(v0[2]))
	for nm in bad:
		var keep_lock: bool = bool(fv[nm].get("lock", false))
		fv.erase(nm)
		if keep_lock and not old.has(nm):
			fv[nm] = {"lock": true}
	for nm in old:
		var v: Variant = old[nm]
		if v is Array and (v as Array).size() == 4 and not (fv.has(nm) and fv[nm].has("r")):
			var e2: Dictionary = fv.get(nm, {})
			e2["r"] = _to_frac(Rect2(float(v[0]), float(v[1]), float(v[2]), float(v[3])), W)
			fv[nm] = e2
	Cfg.data["free_v2"] = fv
	Cfg.save_cfg()


const Free := preload("res://freelayout.gd")


## Have you moved or resized any room? Until then nothing is saved: a layout pinned while the page was still opening (320 px
## wide) is what made rooms "start in a random location".
func _free_custom() -> bool:
	var fv: Dictionary = Cfg.data.get("free_v2", {})
	return fv.values().any(func(e): return e is Dictionary and e.get("r") is Array and not bool(e.get("lock", false)))


func _free_locks() -> Dictionary:
	var out := {}
	var fv: Dictionary = Cfg.data.get("free_v2", {})
	for nm in fv:
		if fv[nm] is Dictionary and bool(fv[nm].get("lock", false)):
			out[nm] = true
	return out


## Rooms close up behind each other unless you asked for none of that (Snap: off, or rooms may overlap).
func _free_falls() -> bool:
	return str(Cfg.data.get("free_snap", "grid")) != "off" and not bool(Cfg.data.get("free_overlap", false))


## Every room's rect: saved ones where you put them, new ones in the first free spot, no holes and no overlaps.
func _free_rects(tabs: Array, _layout: Array) -> Dictionary:
	_migrate_free()
	var W := _free_w()
	var out := {}
	var squeezed := false   # a room would have to be smaller than rooms can get
	var new: Array = []
	for t in tabs:
		var nm := _slot_name(t)
		var e := _free_entry(nm)
		if e.get("r") is Array and (e["r"] as Array).size() == 4:
			squeezed = squeezed or float(e["r"][2]) * W < RoomScript.MIN_SIZE.x - 1.0 or float(e["r"][3]) * W < RoomScript.MIN_SIZE.y - 1.0
			out[nm] = _from_frac(e["r"], W)
		else:
			new.append(nm)
	if not _free_custom():   # nothing moved yet, or Reset: equal rows that follow the window and the tabs you have open
		var fixed := {}
		for nm in out:
			if bool(_free_entry(nm).get("lock", false)):
				fixed[nm] = out[nm]
		var by_age := tabs.duplicate()
		by_age.sort_custom(func(a, b): return _num(a.get("openedAt")) < _num(b.get("openedAt")) if _num(a.get("openedAt")) != _num(b.get("openedAt")) else _slot_name(a) < _slot_name(b))
		out = Free.tidy(by_age.map(func(t): return _slot_name(t)).filter(func(n): return not fixed.has(n)), W, _free_h(), RoomScript.MIN_SIZE, RoomScript.GAP, fixed)
		squeezed = false
	else:
		var size_n: Vector2 = (Free.tidy(out.keys() + new, W, _free_h(), RoomScript.MIN_SIZE, RoomScript.GAP).values()[0] as Rect2).size
		for nm in new:
			out[nm] = Free.hole(out.values(), size_n, W, RoomScript.GAP)
	if not bool(Cfg.data.get("free_overlap", false)) and (_free_falls() or _any_overlap(out)):
		out = Free.rise(out, _free_locks(), RoomScript.GAP) if _free_falls() else _apart(out)
	_free_tight = squeezed and not bool(Cfg.data.get("free_overlap", false))
	return _line_up_rooms(out, W) if _free_tight else out


## Snap off: a tab that came back may lie on another; only then does it move, straight down.
func _apart(rects: Dictionary) -> Dictionary:
	var out := {}
	var locks := _free_locks()
	var names := rects.keys()
	names.sort_custom(func(a, b): return locks.has(a) and not locks.has(b) if locks.has(a) != locks.has(b) else (rects[a] as Rect2).position.y < (rects[b] as Rect2).position.y)
	for n in names:
		out[n] = rects[n] if locks.has(n) else Free.settle(rects[n], out.values(), (rects[n] as Rect2).position.y, RoomScript.GAP)
	return out


func _free_h() -> float:
	return maxf(240.0, battles_scroll.size.y - 12.0)


## Two tabs with one name (the same project open twice) need a spot each.
static func _slot_name(t: Dictionary) -> String:
	return str(t.get("slot", t.get("name", "")))


## True while the window is too narrow for the Free layout you made.
var _free_tight := false


static func _any_overlap(rects: Dictionary) -> bool:
	var a := rects.values()
	for i in a.size():
		for j in range(i + 1, a.size()):
			if (a[i] as Rect2).grow(-1.0).intersects(a[j]):
				return true
	return false


## The rooms in tidy rows, in the order you had them (top to bottom, left to right). Only shown, never saved.
static func _line_up_rooms(rects: Dictionary, W: float) -> Dictionary:
	var gap: float = RoomScript.GAP
	var names := rects.keys()
	names.sort_custom(func(a, b):
		var ra: Rect2 = rects[a]
		var rb: Rect2 = rects[b]
		return ra.position.y < rb.position.y - 20.0 if absf(ra.position.y - rb.position.y) > 20.0 else ra.position.x < rb.position.x)
	var cols := clampi(int((W + gap) / (RoomScript.MIN_SIZE.x + gap)), 1, maxi(1, names.size()))
	var w := (W - gap * (cols - 1)) / cols
	var h := clampf(w * 0.66, RoomScript.MIN_SIZE.y, 300.0)
	var out := {}
	for i in names.size():
		out[names[i]] = Rect2((i % cols) * (w + gap), floori(float(i) / cols) * (h + gap), w, h)
	return out


## Where each visible room is (or is gliding to) right now.
func _room_rects() -> Dictionary:
	var out := {}
	for room in rooms:
		if room.visible:
			out[room._name()] = room._target if room._target.size != Vector2.ZERO else Rect2(room.position, room.size)
	return out


func _free_push_undo() -> void:
	free_undo.append((Cfg.data.get("free_v2", {}) as Dictionary).duplicate(true))
	if free_undo.size() > 30:
		free_undo.pop_front()
	if undo_btn and is_instance_valid(undo_btn):
		undo_btn.disabled = false


func _free_undo() -> void:
	if free_undo.is_empty() or str(Cfg.data.get("room_layout", "grid")) != "free":
		return
	Cfg.data["free_v2"] = free_undo.pop_back()
	if undo_btn and is_instance_valid(undo_btn):
		undo_btn.disabled = free_undo.is_empty()
	Cfg.save_cfg()
	_refresh()


## A room was dropped at r: rooms it now covers slide down out of the way (locked ones never move;
## a room dropped on a locked one goes below it). "Free rooms may overlap" turns this off.
func _free_changed(nm: String, r: Rect2) -> void:
	_commit(nm, r, true)


func _commit(nm: String, r: Rect2, drop_restore: bool) -> void:
	var W := _free_w()
	var before := _room_rects()
	var rects := before.duplicate()
	rects[nm] = r
	if not Cfg.data.get("free_overlap", false):
		rects = Free.drop(nm, r, before, _free_locks(), W, RoomScript.GAP, _free_falls())
	var fv: Dictionary = Cfg.data.get("free_v2", {})
	for k in rects:
		if k.begins_with("Crew: ") and k != nm:
			continue
		var e: Dictionary = (fv[k] as Dictionary).duplicate() if fv.get(k) is Dictionary else {}
		e["r"] = _to_frac(rects[k], W)
		if k == nm and drop_restore:
			e.erase("restore")
		fv[k] = e
	Cfg.data["free_v2"] = fv
	Cfg.save_cfg()
	_refresh()


func _free_lock(nm: String) -> void:
	_free_push_undo()
	var fv: Dictionary = Cfg.data.get("free_v2", {})
	var e: Dictionary = _free_entry(nm).duplicate()
	var cur := _room_rects()
	var locking := not bool(e.get("lock", false))
	if locking and not _free_custom():   # the others stay where they are too, instead of rearranging around it
		for k in cur:
			if k != nm and not fv.has(k) and not k.begins_with("Crew: "):
				fv[k] = {"r": _to_frac(cur[k], _free_w())}
	if locking and cur.has(nm):
		e["r"] = _to_frac(cur[nm], _free_w())  # pinned right where you see it
	e["lock"] = locking
	fv[nm] = e
	Cfg.data["free_v2"] = fv
	Cfg.save_cfg()
	_refresh()


func _free_lock_all(on: bool) -> void:
	_free_push_undo()
	var fv: Dictionary = Cfg.data.get("free_v2", {})
	var cur := _room_rects()
	for nm in cur:
		var e: Dictionary = _free_entry(nm).duplicate()
		if on and not e.has("r") and not _free_tight:
			e["r"] = _to_frac(cur[nm], _free_w())
		e["lock"] = on
		fv[nm] = e
	Cfg.data["free_v2"] = fv
	Cfg.save_cfg()
	_refresh()


func _free_reset_one(nm: String) -> void:
	_free_push_undo()
	var fv: Dictionary = Cfg.data.get("free_v2", {})
	if not bool(_free_entry(nm).get("lock", false)):
		fv.erase(nm)
	Cfg.data["free_v2"] = fv
	Cfg.save_cfg()
	_refresh()


## Reset: back to equal rows that fill this window, in the order the tabs were opened. Locked rooms keep their spot . Everything else is forgotten, also the spots of tabs that aren't open.
func _free_reset_unlocked() -> void:
	_free_push_undo()
	var fv: Dictionary = Cfg.data.get("free_v2", {})
	var keep := {}
	for nm in fv:
		if fv[nm] is Dictionary and bool(fv[nm].get("lock", false)):
			keep[nm] = fv[nm]
	Cfg.data["free_v2"] = keep
	Cfg.data["free_rooms"] = {}
	Cfg.data["free_migrated"] = true
	_save_cfg_quiet()
	_refresh()


## Gives the second tab of the same name a spot of its own ("Shop", "Shop (2)").
static func _name_slots(tabs: Array) -> void:
	var n := {}
	for t in tabs:
		var nm := str(t.get("name", ""))
		n[nm] = int(n.get(nm, 0)) + 1
		t.erase("slot")
		if n[nm] > 1:
			t["slot"] = "%s (%d)" % [nm, n[nm]]


## Free layout: a room with no saved spot gets the next empty grid cell. Save that cell right away, so the
## room doesn't hop to a different cell whenever tabs open, close or change order (the "random spots" bug).
func _free_pin_new(force_save: bool) -> void:
	if battles_scroll.size.x < 480.0 or not _free_custom():
		return  # wait for the page's real width; and an automatic layout has nothing to pin
	var fv: Dictionary = Cfg.data.get("free_v2", {})
	var W := _free_w()
	var changed := false
	for room in rooms:
		if not room.visible or room._target.size == Vector2.ZERO:
			continue
		var nm: String = room._name()
		if nm == "" or nm.begins_with("Crew: "):
			continue   # a crew's room comes and goes: its spot isn't worth keeping
		var e: Dictionary = (fv[nm] as Dictionary).duplicate() if fv.get(nm) is Dictionary else {}
		if not (e.get("r") is Array):
			e["r"] = _to_frac(room._target, W)
			fv[nm] = e
			changed = true
	if changed or force_save:
		Cfg.data["free_v2"] = fv
		_save_cfg_quiet()


## Fill the page width (and at least the visible height); the same again puts it back.
func _free_max(nm: String) -> void:
	if bool(_free_entry(nm).get("lock", false)):
		return
	_free_push_undo()
	var W := _free_w()
	var cur := _room_rects()
	if not cur.has(nm):
		return
	var fv: Dictionary = Cfg.data.get("free_v2", {})
	var e: Dictionary = _free_entry(nm).duplicate()
	var target: Rect2
	if e.get("restore") is Array:
		target = _from_frac(e["restore"], W)
		e.erase("restore")
	else:
		var c: Rect2 = cur[nm]
		e["restore"] = _to_frac(c, W)
		target = Rect2(0.0, c.position.y, W, maxf(c.size.y, battles_scroll.size.y - 12.0))
	fv[nm] = e
	Cfg.data["free_v2"] = fv
	_commit(nm, target, false)


## --selftest-free: lock, push-aside, fill width, reset and undo on the demo rooms; prints PASS/FAIL lines.
func _selftest_free() -> void:
	_show_page("battles")   # it may have opened on another page
	await get_tree().create_timer(0.5).timeout
	var names: Array = _room_rects().keys()
	var fails := 0
	var check := func(label: String, ok: bool) -> int:
		print(("PASS " if ok else "FAIL ") + label)
		return 0 if ok else 1
	var a: String = names[0]
	var b: String = names[1]
	var c: String = names[2]
	var ra: Rect2 = _room_rects()[a]
	_free_lock(a)
	fails += check.call("lock pins the room where it is", bool(_free_entry(a).get("lock")) and _from_frac(_free_entry(a)["r"], _free_w()).is_equal_approx(ra))
	_free_changed(b, Rect2(ra.position + Vector2(10, 10), Vector2(300, 200)))
	var rb: Rect2 = _room_rects()[b]
	fails += check.call("a room dropped on a locked one doesn't cover it", not rb.intersects(ra) and (_room_rects()[a] as Rect2).is_equal_approx(ra))
	var r_all := _room_rects()
	var overlaps := 0
	for x in r_all:
		for y in r_all:
			if x < y and (r_all[x] as Rect2).intersects(r_all[y]):
				overlaps += 1
	fails += check.call("no rooms overlap after the drop (%d)" % overlaps, overlaps == 0)
	var before_c: Rect2 = _room_rects()[c]
	_free_max(c)
	var rc: Rect2 = _room_rects()[c]
	fails += check.call("fill width spans the page", is_equal_approx(rc.size.x, _free_w()) and rc.position.x == 0.0)
	_free_max(c)
	fails += check.call("fill width again restores it", _room_rects()[c].size.is_equal_approx(before_c.size))
	var two := [_room_rects()[b], _room_rects()[c]]
	_free_changed(b, Rect2((two[1] as Rect2).get_center() - (two[0] as Rect2).size * 0.5, (two[0] as Rect2).size))
	fails += check.call("dropped on another room, they trade places", (_room_rects()[b] as Rect2).size.is_equal_approx((two[1] as Rect2).size) and (_room_rects()[c] as Rect2).size.is_equal_approx((two[0] as Rect2).size))
	_free_changed(c, Rect2(Vector2(37, 900), Vector2(260, 190)))  # scatter one more room
	var pre_b: Array = _free_entry(b)["r"]
	var seen_b: Rect2 = _room_rects()[b]
	_free_reset_unlocked()
	var rb2: Rect2 = _room_rects()[b]
	fails += check.call("reset all keeps the locked room in its spot", _free_entry(a).get("lock") == true and (_room_rects()[a] as Rect2).is_equal_approx(ra))
	fails += check.call("reset forgets where they were", not _free_entry(b).has("r") and not _free_entry(c).has("r"))
	var ov2 := 0
	var r_all2 := _room_rects()
	for x in r_all2:
		for y in r_all2:
			if x < y and (r_all2[x] as Rect2).intersects(r_all2[y]):
				ov2 += 1
	fails += check.call("reset all lays rooms around the locked one, no overlaps (%d)" % ov2, ov2 == 0)
	_refresh()
	_refresh()
	fails += check.call("a refresh doesn't move the reset rooms", (_room_rects()[b] as Rect2).is_equal_approx(rb2))
	_free_lock(a)
	_free_reset_unlocked()
	var ys := {}
	for r9 in _room_rects().values():
		ys[roundi(r9.position.y)] = float(ys.get(roundi(r9.position.y), 0.0)) + r9.size.x + RoomScript.GAP
	fails += check.call("reset with nothing locked: full rows, edge to edge", ys.values().all(func(w): return absf(w - RoomScript.GAP - _free_w()) < 2.0))
	_free_undo()
	_free_undo()
	_free_undo()
	fails += check.call("undo brings back the old layout", _free_entry(b).get("r") == pre_b and (_room_rects()[b] as Rect2).position.distance_to(seen_b.position) < 2.0)
	var w0 := battles_scroll.size.x
	for k in 5:
		_refresh()
		await get_tree().process_frame
	fails += check.call("page width holds steady across refreshes (%.0f -> %.0f)" % [w0, battles_scroll.size.x], absf(battles_scroll.size.x - w0) < 1.0)
	print("SELFTEST free layout: %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	for room in rooms.slice(0, 2):
		room._hover = true  # so a screenshot shows the title buttons
		room.queue_redraw()
	get_tree().quit()


# ---------- Home page model (drawn by homeview.gd) ----------

func _open_crew(sid: String) -> void:
	_show_page("tavern")
	tavern_view.show_view("crew")
	if tavern_view.crew:
		tavern_view.crew.show_job(sid.trim_prefix("crew-"))


func _home_open_tab(sid: String) -> void:
	if sid.begins_with("crew-"):
		_open_crew(sid)
		return
	_show_page("battles")
	_open_card(sid, "")


func _limit_color(left: float, reserve: float, warn: float) -> Color:
	if left <= reserve:
		return Color("FF5A6A")
	if left <= warn:
		return Color(YELLOW)
	return Color(GREEN)


func _last_prompt(t: Dictionary) -> String:
	var evs: Array = t.get("events", []) if t.get("events") is Array else []
	for i in range(evs.size() - 1, -1, -1):
		if evs[i] is Dictionary and evs[i].get("kind", "") == "prompt":
			return str(evs[i].get("text", ""))
	return ""


## Home's banner: the reset credit count, always while any are noted, with when the next one
## expires, or the urgent advice instead when one is due soon (credits: _credits(); lines: _credit_advice's).
func _credit_tag(creds: Array, lines: Array) -> String:
	var n := creds.size()
	if n == 0:
		return ""
	var tag := "%d reset credit%s" % [n, "" if n == 1 else "s"]
	for a in lines:
		if a[2]:
			return tag + ": " + str(a[0]).get_slice(":", 0).get_slice(" to fit", 0).trim_suffix(".").to_lower() + " (Usage page)"
	var soon := float(creds[0]["exp"])
	if soon > 0.0:
		tag += ", next expires " + _day_text(soon)
	return tag


## "resets in 1h 20m (4:00 PM)" for a limit tile; the AI Resets card said the same and is gone (2026-12-24, user pick A).
func _reset_in(at: float, with_day: bool, now: float) -> String:
	return "resets in %s (%s)" % [_span_text(at - now), _clock(at, with_day)] if at > now else ("it reset: full again" if at > 0.0 else "")


const EARLY_NAMES := {"mp_early": "Claude MP refilled early", "wk_early": "Claude week refilled early", "gpt_mp_early": "ChatGPT 5-hour reset early", "gpt_wk_early": "ChatGPT week reset early"}


func _early_name(kind: String) -> String:
	return str(EARLY_NAMES.get(kind, kind))


## Early resets for the EARLY RESET card: only ones logged since the card existed (resets.json "early_from",
## set the first time), the newest per AI and window, while that fresh window still runs, and not clicked away.
func _early_unseen() -> Array:
	_load_resets()
	var now := _now_ms()
	if not resets.has("early_from"):
		resets["early_from"] = now
		_save_resets()
	var from := float(resets["early_from"])
	var seen: Array = resets.get("early_seen", []) if resets.get("early_seen") is Array else []
	var newest := {}
	for e in resets.get("log", []):
		var k := str(e.get("kind", ""))
		var at := float(e.get("at", 0.0))
		var win: float = WINDOW_MS["wk" if k.contains("wk") else "mp"]
		if EARLY_NAMES.has(k) and str(e.get("how", "")) != "jump" and at >= from - 86400000.0 and now - at < win and (not newest.has(k) or at > float(newest[k]["at"])):
			newest[k] = e
	var out: Array = []
	for k in newest:
		var e2: Dictionary = newest[k]
		if not seen.any(func(x): return absf(float(x) - float(e2.get("at", 0.0))) < 1000.0):
			out.append(e2)
	return out


func _dismiss_early(at: float) -> void:
	_load_resets()
	var seen: Array = resets.get("early_seen", []) if resets.get("early_seen") is Array else []
	seen.append(at)
	resets["early_seen"] = seen.slice(-40)
	_save_resets()
	if sfx:
		sfx.call("play", "click", true, "")
	_refresh()


func _home_model(tabs: Array, lv: Dictionary, fresh: Dictionary) -> Dictionary:
	var now := _now_ms()
	var fighting := tabs.filter(func(x): return x["state"] == "working")
	var waiting := tabs.filter(func(x): return x["state"] == "waiting")
	var asking := tabs.filter(func(x): return float(x.get("needsAt", 0.0)) > 0.0)
	var m := {"level": lv}

	# Tiles
	var tiles: Array = [
		{"id": "open", "value": str(tabs.size()), "label": "tabs open", "color": Look.col("accent").lightened(0.25)},
		{"id": "battle", "value": str(fighting.size()), "label": "in battle", "color": Color(TEAL)},
		{"id": "waiting", "value": str(waiting.size()), "label": "resting", "color": Color.WHITE},
		{"id": "asking", "value": str(asking.size()), "label": "needs you" if asking.size() == 1 else "need you", "color": Look.col("bad") if asking.size() > 0 else Color(1, 1, 1, 0.5), "alert": asking.size() > 0},
	]
	var creds := _credits()
	var credit_lines: Array = []
	if not fresh.is_empty():
		var v: Dictionary = fresh["v"]
		var mp_reset := _parse_iso_ms(str(v.get("mpReset", "")))
		var wk_reset := _parse_iso_ms(str(v.get("wkReset", "")))
		var mp := 100.0 if mp_reset > 0 and now >= mp_reset else _num(v.get("mp"))
		var wk := 100.0 if wk_reset > 0 and now >= wk_reset else _num(v.get("wk"))
		var cm2: Array = _apply_manual("mp", mp, mp_reset, float(fresh.get("at", 0.0)))   # a reset you marked by hand
		var cw2: Array = _apply_manual("wk", wk, wk_reset, float(fresh.get("at", 0.0)))
		mp = cm2[0]
		mp_reset = cm2[1]
		wk = cw2[0]
		wk_reset = cw2[1]
		credit_lines = _credit_advice(creds, mp, wk, mp_reset, wk_reset, now)["lines"] as Array
		var old_ms := now - float(fresh.get("at", now))
		tiles.append({"id": "mp", "value": "%d%%" % int(mp), "label": "MP left (5-hour)" if old_ms < 600000.0 else "MP, as of %s ago" % _span_text(old_ms), "color": _limit_color(mp, MP_RESERVE, 30.0), "frac": mp / 100.0, "alert": mp <= 30.0,
			"sub": _reset_in(mp_reset, false, now), "key": "mp"})
		if v.get("wk") != null:
			tiles.append({"id": "wk", "value": "%d%%" % int(wk), "label": "week left", "color": _limit_color(wk, WK_RESERVE, 40.0), "frac": wk / 100.0, "alert": wk <= 40.0,
				"sub": _reset_in(wk_reset, true, now), "key": "wk"})
	# Other AIs' limit tiles: ChatGPT's 5-hour and weekly, read from Codex's logs
	var gt := _codex_limits() if bool(Cfg.data.get("ai_tiles", true)) else {}
	# Codex only writes a reading when it replies, so say how old it is once it's past 3 hours
	var g_old := ""
	if float(gt.get("at", 0.0)) > 0.0 and now - float(gt["at"]) > 3.0 * 3600000.0:
		g_old = "as of %s ago" % _span_text(now - float(gt["at"]))
	if gt.has("mp"):
		var gm := float(gt["mp"])
		var gmr := float(gt.get("mp_reset", 0.0))
		tiles.append({"id": "gpt_mp", "value": "%d%%" % int(gm), "label": "ChatGPT 5-hour left", "color": _limit_color(gm, MP_RESERVE, 30.0), "frac": gm / 100.0, "alert": gm <= 30.0,
			"sub": _reset_in(gmr, false, now), "sub2": g_old, "key": "gpt_mp"})
	if gt.has("wk"):
		var gw := float(gt["wk"])
		var gwr := float(gt.get("wk_reset", 0.0))
		tiles.append({"id": "gpt_wk", "value": "%d%%" % int(gw), "label": "ChatGPT week left", "color": _limit_color(gw, WK_RESERVE, 40.0), "frac": gw / 100.0, "alert": gw <= 40.0,
			"sub": _reset_in(gwr, true, now), "sub2": g_old, "key": "gpt_wk"})
	m["tiles"] = tiles
	var tag := []
	if fighting.size() > 0:
		tag.append("%d in battle" % fighting.size())
	if asking.size() > 0:
		tag.append(("%d needs an answer" if asking.size() == 1 else "%d need an answer") % asking.size())
	m["banner_tag"] = "  ·  ".join(tag)

	# EARLY RESET card: every early reset not yet clicked away stays on Home
	var early_rows: Array = []
	for e in _early_unseen():
		early_rows.append({"dot": Color(GOLD), "strong": true, "act": ["dismiss_early", float(e["at"])],
			"text": "%s: a fresh limit to use" % _early_name(str(e["kind"])), "right": "since %s (%s ago)" % [_clock(float(e["at"]), true), _span_text(now - float(e["at"]))]})
	m["early"] = early_rows
	# Reset credits: their own box right above Needs you, while any are noted. The note keeps
	# the count and the next expiry (or the urgent advice); each row opens the Usage page.
	m["credits_note"] = _credit_tag(creds, credit_lines).replace(" (Usage page)", "")
	var crows: Array = []
	for c in creds:
		if crows.size() >= 4:
			break
		var e: float = c["exp"]
		crows.append({"dot": Color(GOLD), "text": str(CREDIT_NAMES.get(c["kind"], "Reset")), "strong": true,
			"right": "no expiry noted" if e <= 0.0 else "expires %s (in %s)" % [_date_text(e), _span_text(e - now)],
			"act": ["page", "usage"]})
	if creds.size() > 4:
		crows.append({"text": "+%d more on the Usage page" % (creds.size() - 4), "strong": false, "color": Look.dim(), "act": ["page", "usage"]})
	for a in credit_lines:
		crows.append({"text": str(a[0]), "strong": false, "color": Color(str(a[1])), "act": ["page", "usage"]})
	m["credits"] = crows

	# Needs you: questions and permission prompts first, then replies waiting (newest first)
	var needs: Array = []
	asking.sort_custom(func(a, b): return float(a["needsAt"]) < float(b["needsAt"]))
	for t in asking:
		var mins := (now - float(t["needsAt"])) / 60000.0
		needs.append({"dot": Color("FF5A6A") if mins >= 15.0 else (Color(YELLOW) if mins >= 5.0 else Color.WHITE),
			"text": str(t.get("name", "?")), "right": "question · " + _wait_text(now - float(t["needsAt"])),
			"right_color": Color(YELLOW), "act": ["tab", str(t.get("sessionId", ""))]})
	if _page_on("tavern"):
		_tavern_read()
		var drafts: Array = tavern.scrolls.filter(func(s): return s["kind"] == "seal")
		if not drafts.is_empty():
			needs.append({"dot": Color("B3261E"), "text": "%s %s" % [drafts[0]["id"], drafts[0]["title"]] if drafts.size() == 1 else "%d hand-offs" % drafts.size(), "strong": false,
				"right": "needs your OK · Comms", "act": ["page", "tavern"]})
	waiting.sort_custom(func(a, b): return float(a.get("waitMs", 0)) < float(b.get("waitMs", 0)))
	var shown := 0
	for t in waiting:
		if float(t.get("needsAt", 0.0)) > 0.0:
			continue
		if shown >= 6:
			break
		shown += 1
		var ms := float(t.get("waitMs", 0))
		var row := {"dot": Color(1, 1, 1, 0.35), "text": str(t.get("name", "?")), "strong": false, "right": _wait_text(ms),
			"act": ["tab", str(t.get("sessionId", ""))]}
		var wmin := ms / 60000.0
		if str(t.get("cold", "")) != "":   # before you reply: what it will cost
			row["line2"] = t["cold"]
			row["line2_color"] = Color("F5A05A") if str(t["cold"]).begins_with("Cold") else Color(YELLOW)
		elif not t.has("ai") and not t.has("cache") and wmin >= CACHE_TTL_MIN - CACHE_WARN_MIN and wmin < CACHE_TTL_MIN:
			row["line2"] = "prompt cache expires in %dm (reply soon to keep it)" % int(CACHE_TTL_MIN - wmin)
			row["line2_color"] = Color(YELLOW)
		needs.append(row)
	var more := waiting.size() - shown - asking.size()
	var upd: String = UpdatesView.news(UpdatesView.read(UpdatesView.OUT), str(Cfg.data.get("updates_seen", ""))) if not demo else ""
	if upd != "":
		needs.push_front({"dot": Color(TEAL), "text": upd, "strong": true, "right": "look", "act": ["updates"]})
	m["needs"] = needs
	m["needs_note"] = ("+%d more on Battles" % more) if more > 0 else ""

	# In battle
	var running: Array = []
	for t in fighting:
		var turn: Dictionary = t.get("turn", {}) if t.get("turn") is Dictionary else {}
		var sz := str(t.get("size", "solo"))
		var mins := _span_text(now - float(turn.get("startedAt", now))) if not turn.is_empty() else ""
		var mon: Dictionary = Monsters.for_prompt(_last_prompt(t), str(_tab_quest(t).get("name", "")), str(t.get("size", "solo")))
		var l2 := "vs " + str(mon["name"])
		var so: Array = t.get("summonsOut", []) if t.get("summonsOut") is Array else []
		if not so.is_empty():
			l2 += "   ·   summons out: " + ", ".join(so.map(func(x): return str(x.get("ally", "?")) if x is Dictionary else str(x)))
		running.append({"lead": sz.to_upper(), "lead_color": Color(SIZE_HEX.get(sz, TEAL)), "text": str(t.get("name", "?")),
			"right": ("%s · %s" % [BattleLog.many(int(turn.get("calls", 0)), "call"), mins]) if mins != "" else "starting", "line2": l2,
			"line2_color": (mon["color"] as Color).lightened(0.3), "act": ["tab", str(t.get("sessionId", ""))]})
	m["running"] = running

	# Top quests
	var quests: Array = []
	for q in _top_quests(5):
		quests.append({"lead": str(q["id"]), "text": str(q["name"]), "strong": false,
			"line2": "%s EXP  ·  %s  ·  %s" % [str(q["exp"]).get_slice(" ", 0), str(q["status"]).get_slice(" (", 0), q["tab"]],
			"line2_color": Color(TEAL) if q["active"] else Color(1, 1, 1, 0.55), "act": ["page", "board"]})
	m["quests"] = quests
	m["board_note"] = ("as of " + _clock(board_at, true)) if board_at > 0 else ""

	# Back from foraging, and small quests for MP that's about to refill
	var haul: String = guild_view.call("haul_text")
	if haul != "":
		m["haul"] = [{"dot": Look.col("good"), "text": haul, "act": ["dismiss_haul", ""], "right": "while you were away %dh" % int(_num((guild_view.state["haul"] as Dictionary).get("hours")))}]
	if bool(Cfg.data.get("bounties", true)) and not fresh.is_empty():
		var bv: Dictionary = fresh["v"]
		var why := _bounty_reason(_num(bv.get("mp")), _parse_iso_ms(str(bv.get("mpReset", ""))), _num(bv.get("wk")) if bv.get("wk") != null else -1.0, _parse_iso_ms(str(bv.get("wkReset", ""))), now)
		if why != "":
			m["bounty_note"] = why
			var bl: Array = []
			for q in _bounty_quests(tabs):
				bl.append({"lead": str(q["id"]), "text": str(q["name"]), "strong": false, "right": "%d EXP · %s" % [int(q["exp"]), q["tab"]], "act": ["page", "board"]})
			m["bounties"] = bl

	# Recent victories: replies that finished in the last 2 hours, newest first
	var wins: Array = []
	for t in tabs:
		var end := _num(t.get("lastTurnEndAt"))
		if end > 0.0 and now - end < 2.0 * 3600000.0 and t["state"] == "waiting":
			var mon2: Dictionary = Monsters.for_prompt(_last_prompt(t), str(_tab_quest(t).get("name", "")), str(t.get("size", "solo")))
			wins.append({"end": end, "dot": Color(GOLD), "text": str(t.get("name", "?")), "strong": false,
				"right": _wait_text(now - end) + " ago", "line2": str(mon2["name"]) + " defeated" + _report_tag(t, end),
				"line2_color": (mon2["color"] as Color).lightened(0.3), "act": ["tab", str(t.get("sessionId", ""))]})
	wins.sort_custom(func(a, b): return float(a["end"]) > float(b["end"]))
	for wv in wins:
		wv.erase("end")
	m["wins"] = wins.slice(0, 6)
	return m


# ---------- themes (skin.gd): the rows under the Theme picker on the Settings page ----------

func _theme_rows() -> void:
	var about := Label.new()
	about.text = str(Look.t.get("about", ""))
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	about.add_theme_color_override("font_color", Look.dim())
	_sb.add_child(about)
	_set_rows.append(["theme " + about.text.to_lower(), about, _set_cards.get("Look")])
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	_sb.add_child(row)
	_set_rows.append(["theme import save themes folder", row, _set_cards.get("Look")])
	var b1 := Button.new()
	b1.text = "Import theme…"
	b1.tooltip_text = "Pick a theme folder (or its theme.json). It is copied into your themes folder; the original is left alone."
	b1.pressed.connect(_theme_import)
	row.add_child(b1)
	var b2 := Button.new()
	b2.text = "Save current as a new theme"
	b2.tooltip_text = "Writes this theme (with your font picks) to a new folder in your themes folder, ready to edit."
	b2.pressed.connect(_theme_save_copy)
	row.add_child(b2)
	var b3 := Button.new()
	b3.text = "Open themes folder"
	b3.pressed.connect(func():
		if not demo:
			DirAccess.make_dir_recursive_absolute(Look.themes_dir())
		Cfg.open(Look.themes_dir()))
	row.add_child(b3)
	theme_note = Label.new()
	theme_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	theme_note.add_theme_color_override("font_color", Color(TEAL))
	theme_note.visible = false
	_sb.add_child(theme_note)


func _theme_note(t: String) -> void:
	if is_instance_valid(theme_note):
		theme_note.text = t
		theme_note.visible = t != ""


func _theme_import() -> void:
	var fd := FileDialog.new()
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.file_mode = FileDialog.FILE_MODE_OPEN_ANY
	fd.title = "Pick a theme folder or its theme.json"
	fd.filters = PackedStringArray(["theme.json ; Theme file"])
	fd.use_native_dialog = true
	add_child(fd)
	var done := func(path: String):
		var new_id := Look.import_from(path)
		fd.queue_free()
		if new_id == "":
			_theme_note.call_deferred("No theme.json found there. A theme is a folder with a theme.json inside (see “Save current as a new theme” for a sample).")
			return
		_set_cfg("theme", new_id)
		_theme_note.call_deferred("Imported. Copied into " + Look.themes_dir() + "/" + new_id.substr(5))
	fd.file_selected.connect(done)
	fd.dir_selected.connect(done)
	fd.canceled.connect(fd.queue_free)
	fd.popup_centered_ratio(0.7)


func _theme_save_copy() -> void:
	var folder := Look.save_copy("My " + str(Look.t.get("name", "theme")))
	if folder == "":
		_theme_note("Couldn't write to the themes folder: " + Look.themes_dir())
		return
	_build_settings()
	_theme_note("Saved to " + folder + ". Edit theme.json there (colors, fonts, corners, background, sprites); pick it from Theme to see it.")
	Cfg.open(folder)


## Bars layout: a bar's bottom edge was dragged. Every bar follows live; the height is saved on release.
func _bar_resize(h: float, done: bool) -> void:
	Cfg.data["bar_height"] = int(h)
	for room in rooms:
		if room.visible:
			room.set_box(Vector2(220.0, h))
	if done:
		Cfg.save_cfg()
		_build_room_bar()
		_build_settings.call_deferred()


# ---------- paths and the setup check ----------

## The user's home folder on Windows, macOS or Linux.
static func _user_home() -> String:
	var h := OS.get_environment("USERPROFILE")
	if h == "":
		h = OS.get_environment("HOME")
	return Cfg.folder(h.replace("\\", "/"))


## Claude Code's folder: CLAUDE_CONFIG_DIR when set (Claude Code moves its folder there), else ~/.claude.
static func _default_claude_dir() -> String:
	var d := OS.get_environment("CLAUDE_CONFIG_DIR").strip_edges()
	return Cfg.folder(d.replace("\\", "/")) if d != "" else _user_home() + "/.claude"


func _quest_log_dir() -> String:
	if not allowed:
		return ProjectSettings.globalize_path("user://not-allowed-yet")
	var q := str(Cfg.data.get("quest_log_folder", "")).strip_edges().replace("\\", "/")
	return Cfg.folder(q) if q != "" else _user_home() + "/Desktop/Claude/Quest Log"


## Check my setup: [status ok|warn|bad, what, detail] for each thing the window needs. Read-only.
func _doctor_rows() -> Array:
	var rows: Array = []
	var now := _now_ms()
	# Claude folder and chats
	if DirAccess.dir_exists_absolute(home):
		rows.append(["ok", "Claude folder", home])
	else:
		rows.append(["bad", "Claude folder", "not found: %s (set it in Settings › Data)" % home])
	var chats := 0
	var pd := DirAccess.open(home + "/projects")
	if pd:
		for sub in pd.get_directories():
			var sd := DirAccess.open(home + "/projects/" + sub)
			if sd:
				for fl in sd.get_files():
					if fl.ends_with(".jsonl"):
						chats += 1
	rows.append(["ok" if chats > 0 else "warn", "Chat files", "%d found (used for the info card's last exchange)" % chats])
	# Chat cleanup: Claude Code deletes chats older than cleanupPeriodDays (default 30)
	var st: Variant = _read_json(home + "/settings.json")
	var days := int(st.get("cleanupPeriodDays", 30)) if st is Dictionary else 30
	if days >= 365:
		rows.append(["ok", "Chat history kept", "%d days (cleanupPeriodDays)" % days])
	else:
		rows.append(["warn", "Chat history kept", "%d days. Claude Code deletes older chats at startup; add \"cleanupPeriodDays\": 36500 to %s/settings.json to keep them" % [days, home]])
	# The party-hud feed
	var fd := DirAccess.open(home + "/hud/party-window/tabs")
	var newest := 0
	var feeds := 0
	if fd:
		for fl in fd.get_files():
			if fl.ends_with(".json"):
				feeds += 1
				newest = maxi(newest, FileAccess.get_modified_time(home + "/hud/party-window/tabs/" + fl))
	if feeds == 0:
		rows.append(["bad", "Battle feed", "no tab feed files in %s/hud/party-window/tabs (run Connect Claude in GRIND's folder, or install the party-hud plugin)" % home])
	else:
		var age_m := (Time.get_unix_time_from_system() - newest) / 60.0
		rows.append(["ok" if age_m < 30.0 else "warn", "Battle feed", "%d tab files, newest %s ago" % [feeds, _span_text(age_m * 60000.0)]])
		if not bool(_feed_heard()["limits"]) and not demo and _freshest_vitals(_load_tabs()).is_empty():
			rows.append(["warn", "HP, MP and week", "no numbers yet. They come with a chat's first reply. Still nothing? Run Connect Claude again, or see \"Usage numbers\" in the README"])
	rows.append(["ok" if _has_node() else "bad", "Node.js", "found" if _has_node() else "not found. The battle feed, Comms and crews need it: get it from nodejs.org, then start GRIND again"])
	# Hub board
	if BOARD_STATE == "":
		rows.append(["warn", "Hub board", "no board file set (optional: Settings › Data › Hub board file)"])
	else:
		var b: Variant = _read_json(BOARD_STATE)
		if b is Dictionary and b.get("tabs") is Dictionary:
			var synced := _num(b.get("syncedAt"))
			rows.append(["ok", "Hub board", "%d tabs%s" % [(b["tabs"] as Dictionary).size(), (", synced " + _span_text(now - synced) + " ago") if synced > 0 else ""]])
		else:
			rows.append(["warn", "Hub board", "can't read %s" % BOARD_STATE])
	# Quest Log (level and EXP)
	var lv := _level()
	if int(lv["level"]) > 0:
		rows.append(["ok", "Quest Log", "Adventurer Log found: Lv %d, %s EXP" % [lv["level"], _commas(lv["total"])]])
	else:
		rows.append(["warn", "Quest Log", "no Adventurer Log.md in %s (optional: level and EXP)" % _quest_log_dir()])
	# Themes folder
	var td := Look.themes_dir()
	if not demo:
		DirAccess.make_dir_recursive_absolute(td)
	rows.append(["ok" if DirAccess.dir_exists_absolute(td) else "warn", "Themes folder", td])
	rows.append(["ok", "Window", "Godot %s · theme %s" % [Engine.get_version_info().get("string", "?"), str(Look.t.get("name", Look.id))]])
	return rows


func _doctor_bbcode() -> String:
	var icon := {"ok": ["✓", GREEN], "warn": ["!", YELLOW], "bad": ["✗", RED]}
	var out := "[font_size=%d][b][color=#%s]Check my setup[/color][/b][/font_size]\n[color=#%s]Read-only: nothing is changed or sent anywhere.[/color]\n\n" % [Cfg.fs(22), GOLD, DIMC]
	for row in _doctor_rows():
		var ic: Array = icon[row[0]]
		out += "[b][color=#%s]%s[/color]  %s[/b]\n[indent][color=#%s]%s[/color][/indent]\n" % [ic[1], ic[0], _esc(str(row[1])), DIMC, _esc(str(row[2]))]
	return out


func _open_doctor() -> void:
	mail.visible = false
	mail.set_process(false)
	codec.visible = false
	codec.set_process(false)
	card_sid = ""
	card.visible = true
	card_text.text = _doctor_bbcode()


# ---------- Board page model (drawn by boardview.gd) ----------

## Effect icons and names as they appear in a quest's Waiting text -> boardview's effect ids.
const EFFECT_KEYS := [["☠", "poison"], ["⏱", "stop"], ["🐛", "databug"], ["🌫", "blind"], ["🌀", "confuse"], ["💤", "sleep"],
	["🔇", "silence"], ["🪨", "stone"], ["💀", "doom"], ["⚡", "haste"], ["💚", "regen"], ["✨", "datadrain"],
	["Poison", "poison"], ["Stop", "stop"], ["Data Bug", "databug"], ["Blind", "blind"], ["Confuse", "confuse"], ["Sleep", "sleep"],
	["Silence", "silence"], ["Stone", "stone"], ["Doom", "doom"], ["Haste", "haste"], ["Regen", "regen"], ["Data Siphon", "datadrain"]]


## A quest's effects: [[id, reason], ...] from its Waiting text ("💀 Doom: 2 wk · 🐛 Data Bug: research X").
func _quest_effects(waiting: String) -> Array:
	var out: Array = []
	for part in waiting.split(" · ", false):
		var p := str(part).strip_edges()
		var id := ""
		for kv in EFFECT_KEYS:
			if p.begins_with(str(kv[0])) or p.contains(str(kv[0]) + ":") or p.contains(str(kv[0]) + " "):
				id = str(kv[1])
				break
		if id == "":
			continue
		var reason := p.substr(p.find(":") + 1).strip_edges() if p.contains(":") else ""
		out.append([id, _plain(reason)])
	return out


func _board_model(tabs: Array) -> Dictionary:
	_top_quests(0)  # refresh board_state (every 30 s)
	var m := {"ok": board_state.get("tabs") is Dictionary}
	if not m["ok"]:
		return m
	var now := _now_ms()
	var open_names := {}
	for t in tabs:
		open_names[str(t.get("name", "")).to_lower()] = true
	var counts := {}
	var poison: Array = []
	var doom: Array = []
	var lane_rows := {}
	var n_open := 0
	var n_active := 0
	var cards: Array = []
	var flat: Array = []
	var wk_re := RegEx.create_from_string("([0-9]+) wk")
	for tab in board_state["tabs"]:
		var td: Variant = board_state["tabs"][tab]
		if not (td is Dictionary) or not (td.get("main") is Array):
			continue
		var quests: Array = []
		var poisoned := false
		var active := false
		for q in td["main"]:
			if not (q is Dictionary):
				continue
			var st := str(q.get("status", ""))
			if st.contains("DONE") or st.contains("PARKED") or st.contains("MOVED"):
				continue
			n_open += 1
			if st.contains("ACTIVE"):
				n_active += 1
				active = true
			var effs := _quest_effects(str(q.get("waiting", "")))
			var row_base := [str(q.get("id", "?")), _plain(str(q.get("name", "?"))), str(tab)]
			for e in effs:
				var eid: String = e[0]
				counts[eid] = int(counts.get(eid, 0)) + 1
				var row: Array = row_base + [str(e[1]), eid]
				if eid == "poison":
					poison.append(row)
					poisoned = true
				elif eid == "doom":
					doom.append(row)
				else:
					if not lane_rows.has(eid):
						lane_rows[eid] = []
					lane_rows[eid].append(row)
			var wk_m := wk_re.search(str(q.get("waiting", "")))
			flat.append({"id": str(q.get("id", "?")), "name": _plain(str(q.get("name", "?"))), "tab": str(tab),
				"exp": str(q.get("exp", "0")).strip_edges().get_slice(" ", 0).to_int(), "active": st.contains("ACTIVE"),
				"fx": effs, "wk": wk_m.get_string(1).to_int() if wk_m else 0,
				"desc": _plain(str(q.get("desc", ""))), "files": str(q.get("files", ""))})
			quests.append({"id": str(q.get("id", "?")), "name": _plain(str(q.get("name", "?"))),
				"exp": str(q.get("exp", "?")).strip_edges().get_slice(" ", 0), "status": _plain(st), "effects": effs,
				"n": str(q.get("exp", "0")).strip_edges().get_slice(" ", 0).to_int() + (100000 if st.contains("ACTIVE") else 0)})
		if quests.is_empty():
			continue
		quests.sort_custom(func(a, b): return int(a["n"]) > int(b["n"]))
		var wins: Array = []
		if td.get("wins") is Array:
			for w in (td["wins"] as Array).slice(0, 3):
				var txt := str(w)
				if txt.begins_with("["):
					txt = txt.substr(txt.find("]") + 1).strip_edges()
				wins.append(_plain(txt).left(90))
		var at := _num(td.get("at"))
		cards.append({"tab": str(tab), "when": ("saved " + _span_text(now - at) + " ago") if at > 0 else "",
			"next": _plain(str(td.get("next", ""))), "quests": quests.slice(0, 4), "wins": wins,
			"poison": poisoned, "active": active, "open": open_names.has(str(tab).to_lower()) or _board_sid(str(tab)) != "", "at": at})
	cards.sort_custom(func(a, b): return float(a["at"]) > float(b["at"]))
	m["cards"] = cards
	m["quests"] = flat
	m["cost"] = battles.costs()["quests"]
	m["counts"] = counts
	m["poison"] = poison
	m["doom"] = doom
	var lanes: Array = []
	for ln in BoardView.LANES:
		var rows: Array = []
		for eid in ln[1]:
			rows += lane_rows.get(eid, [])
		lanes.append([ln[0], ln[1], ln[2], rows])
	m["lanes"] = lanes
	var waiting_you := int(counts.get("confuse", 0)) + int(counts.get("blind", 0)) + int(counts.get("sleep", 0)) + int(counts.get("silence", 0))
	m["tiles"] = [
		{"value": str(n_open), "label": "open main quests", "color": Look.col("text")},
		{"value": str(n_active), "label": "active", "color": Look.col("teal")},
		{"value": str(int(counts.get("poison", 0))), "label": "poison: cure first", "color": Look.col("bad") if counts.get("poison", 0) else Look.dim(), "icon": "poison"},
		{"value": str(int(counts.get("doom", 0))), "label": "doom: 2+ weeks", "color": Color("A770FF"), "icon": "doom"},
		{"value": str(waiting_you), "label": "waiting on you", "color": Look.col("warn"), "icon": "confuse"},
		{"value": str(int(counts.get("databug", 0))), "label": "for Claude to do", "color": Look.col("teal"), "icon": "databug"},
	]
	if own_quests:   # your own list has no blockers: only show the counts it can have
		m["tiles"] = (m["tiles"] as Array).slice(0, 2) + (m["tiles"] as Array).slice(2).filter(func(t): return t["value"] != "0")
	m["synced"] = ("Hub board synced %s ago · %d tabs · built from each tab's last Gate out" % [_span_text(now - board_at), cards.size()]) if board_at > 0 else ""
	return m


## The open tab (session id) for a board tab name, through the tab-name pairing setting or the same name.
func _board_sid(board_tab: String) -> String:
	var want := [board_tab.to_lower()]
	for pair in str(Cfg.data.get("tab_quest_map", "")).split(";", false):
		var kv := pair.split("=", false, 1)
		if kv.size() == 2 and kv[1].strip_edges().to_lower() == board_tab.to_lower():
			want.append(kv[0].strip_edges().to_lower())
	for room in rooms:
		if room.visible and str(room.data.get("name", "")).to_lower() in want:
			return str(room._who)
	return ""


## Where a drawn page's panel is in the window, cut to the part you can see.
func _panel_spot(view: Control, id: String) -> Rect2:
	var rects: Dictionary = view.get("_rects")
	if not rects.has(id) or not view.is_visible_in_tree():
		return Rect2()
	var r: Rect2 = rects[id]
	return Rect2(view.global_position + r.position, r.size).intersection((view.get_parent() as Control).get_global_rect())


## Brings a panel to the middle of its page, once the page has laid itself out.
func _tour_scroll(view: Control, id: String) -> void:
	for i in 4:
		await get_tree().process_frame
	var rects: Dictionary = view.get("_rects")
	if rects.has(id):
		var sc := view.get_parent() as ScrollContainer
		sc.scroll_vertical = int((rects[id] as Rect2).get_center().y - sc.size.y * 0.5)


## Where our game mods may live: the folders from Settings, and "mods" inside any tab's own folder.
func _mod_dirs() -> Array:
	var out: Array = Array(str(Cfg.data.get("mods_folder", "")).replace("\\", "/").split(";", false)).map(func(x): return x.strip_edges().trim_suffix("/"))
	for k in gate_names:
		if not str(k).ends_with("/.claude") and _slug(str(k)) != _slug(_user_home()):
			out.append(str(k) + "/mods")
	return out


func _feed_script() -> String:
	if OS.has_feature("template"):
		return OS.get_executable_path().get_base_dir().path_join("hooks/grind-feed.js")
	var src := "res://hooks/grind-feed.js"   # the public source; ours keeps it under release/
	return ProjectSettings.globalize_path(src if FileAccess.file_exists(src) else "res://release/hooks/grind-feed.js")


func _connect_feed() -> void:
	if Cfg.read_only:
		wizard.info["feed_said"] = "(test: nothing was changed)"
		return
	var out: Array = []
	var was := OS.get_environment("CLAUDE_CONFIG_DIR")   # the feed connects the folder this names: the one from Settings, when you set one
	if str(Cfg.data.get("claude_folder", "")).strip_edges() != "":
		OS.set_environment("CLAUDE_CONFIG_DIR", home)
	var bad := OS.execute("node", [_feed_script(), "install"], out, true) != 0
	if was != "":
		OS.set_environment("CLAUDE_CONFIG_DIR", was)
	else:
		OS.unset_environment("CLAUDE_CONFIG_DIR")
	var why := str(out[0] if not out.is_empty() else "")
	wizard.info["feed_said"] = why.substr(why.find("Nothing was changed")).strip_edges().left(240) if bad and why.contains("Nothing was changed") else "Node.js is needed for this. Get it from nodejs.org, then run the setup again from Settings." if bad else "Connected. Open a new Claude tab and its moves show up here."
	if not bad and not str(out[0] if not out.is_empty() else "").contains("Connected"):
		wizard.info["feed_said"] = str(out[0]).strip_edges().left(240)
	elif not bad and str(out[0]).contains("Your own status line stays"):
		wizard.info["feed_said"] = "Connected. Your own status line stays as it is: GRIND reads HP, MP and the week on the way to it."
	elif not bad and str(out[0]).contains("could not be shared"):
		wizard.info["feed_said"] = "Connected, but your own status line couldn't be shared, so it was left alone. Fights will work; the HP, MP and week bars stay empty. The README's \"Usage numbers\" says what to do."
	wizard.info["can_connect"] = bad
	wizard.info["feed_ok"] = not bad and not out.is_empty() and str(out[0]).contains("Connected")


var _node_ok: Variant = null   # asked once, when the setup opens


func _has_node() -> bool:
	if _node_ok == null:
		var out: Array = []
		_node_ok = Cfg.read_only or OS.execute("node", ["--version"], out) == 0
	return _node_ok


## The setup's test: seconds since a Claude tab last sent a move (-1 = never), and whether its limits came along.
func _feed_heard() -> Dictionary:
	var out := {"ago": -1.0, "limits": false}
	if not allowed or demo:
		return out
	var now := Time.get_unix_time_from_system()
	for sub in ["tabs", "vitals"]:
		var dir: String = home + "/hud/party-window/" + str(sub)
		if not DirAccess.dir_exists_absolute(dir):
			continue
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".json"):
				var ago := maxf(0.0, now - FileAccess.get_modified_time(dir + "/" + f))
				if sub == "tabs" and (out["ago"] < 0.0 or ago < out["ago"]):
					out["ago"] = ago
				if sub == "vitals" and ago < 3600.0:
					out["limits"] = true
	return out


func _wizard_start() -> void:
	if mini_on:
		_set_mini(false)
	var cf := str(Cfg.data.get("claude_folder", "")).strip_edges().replace("\\", "/")
	var dir := cf if cf != "" else _default_claude_dir()
	_node_ok = null   # it may have been installed since the last look
	# Only whether these exist; nothing in them is opened here
	wizard.start({"first": not allowed, "claude": dir, "claude_ok": DirAccess.dir_exists_absolute(dir), "feed_ok": DirAccess.dir_exists_absolute(dir + "/hud/party-window/tabs"),
		"hub_ok": FileAccess.file_exists(hub_board), "codex_ok": DirAccess.dir_exists_absolute(_codex_dir()), "can_connect": FileAccess.file_exists(_feed_script()), "node_ok": _has_node(), "heard": _feed_heard, "meaning": MEANING})


func _wizard_done(how: String) -> void:
	if how == "demo" and DisplayServer.get_name() != "headless":   # a fresh start, so nothing opened before this can show
		var pid := Cfg.launch(OS.get_executable_path(), (PackedStringArray() if OS.has_feature("template") else PackedStringArray(["--path", ProjectSettings.globalize_path("res://")])) + PackedStringArray(["--", "--demo"]))
		if pid > 0:   # it did not start: the demo opens in this window instead of GRIND just closing
			get_tree().quit()
			return
	if how == "demo":
		Cfg.demo = true
		demo = true   # made-up tabs; nothing is saved, so the wizard asks again next time
		Cfg.read_only = true
		_make_demo()
		_show_page("battles")
		return
	if not allowed:
		return
	Cfg.hold = false
	Cfg.save_cfg()
	_label_nav()
	_build_settings()
	_show_page("home")
	if how == "tour":
		_tour_start()


func _tour_start() -> void:
	if mini_on:
		_set_mini(false)
	if plate_view.visible:
		_plate_show(false)
	for v in [home_view, usage_view, board_view, guild_view]:
		(v.get_parent() as ScrollContainer).scroll_vertical = 0
	var on := func(p: String) -> Callable: return func() -> Rect2: return (nav[p] as Control).get_global_rect()
	var list: Array = [
		{"page": "home", "title": "Welcome to GRIND", "text": "Your Claude tabs are a party on a quest. When a tab works, it fights. When it finishes, it wins. This takes about a minute. Arrow keys work too, and Esc leaves."},
		{"page": "home", "title": "Home: who needs you", "text": "Tabs that asked you something come first, then tabs waiting for a reply. Click one to open its card. An orange line means replying there will be expensive, because the whole chat has to be sent again.",
			"before": _tour_scroll.bind(home_view, "needs"), "at": func() -> Rect2: return _panel_spot(home_view, "needs")},
		{"page": "battles", "title": "Battles: every tab at work", "text": "One room per open tab. Edits, reads, tests and shell commands are done by different heroes, and errors are hits you take. HP is how much room the chat has left; MP and WK under it are your 5-hour and weekly limits. When it's over, the room shows what the fight cost; click that report to watch the fight again.", "at": func() -> Rect2: return battles_scroll.get_global_rect()},
		{"page": "map", "title": "Radar: the whole world", "text": "Every tab is a place on the map. Click a place to see its next step and its last battle.", "at": on.call("map")},
		{"page": "usage", "title": "Usage: will it last?", "text": "MP is your 5-hour limit. The graph shows where it's heading before it refills, and Do This says what to do about it. Below it: which tab used the most.", "at": func() -> Rect2: return _panel_spot(usage_view, "chart")},
		{"page": "board", "title": "Board: your quests", "text": "Everything you're working on, sorted by who has to move next. When some are waiting on you, a green Clear My Plate button here takes you through them one at a time: talk each one over with Claude, open its files, then send your answer." if not own_quests else "Your quest list. Type one at the top, press Start when you begin and Done when it's finished. Finished quests give EXP and loot.",
			"at": func() -> Rect2: return _panel_spot(board_view, "header") if not own_quests else own_bar.get_global_rect()},
		{"page": "party", "title": "Guild: what it all earns", "text": "Party has your heroes and their levels. Workshop turns loot into dice, potions and food. Collection keeps your dice, the table to roll them on, and the monsters you've beaten.", "at": func() -> Rect2: return guild_bar.get_global_rect()},
		{"page": "tavern", "title": "Comms: talk to your AIs", "text": "See who is doing what, send a crew of agents out on a job, or ask Claude and ChatGPT the same question side by side. Asking uses that AI's allowance.", "at": on.call("tavern")},
		{"page": "tavern", "title": "To review: read it right here", "text": "Notes and pictures your tabs mention collect on the right side of Comms. Press Read to open one inside GRIND. The first one is GRIND's own guide, for whenever you're stuck.", "at": func() -> Rect2: return tavern_view.review_rect() if tavern_view.review_rect().has_area() else (nav["tavern"] as Control).get_global_rect()},
		{"page": "home", "title": "Small enough to live beside your work", "text": "Mini shrinks GRIND to a list, one battle, a dock or a thin strip on the screen's edge. Press M to go there and back.", "at": func() -> Rect2: return mini_btn.get_global_rect()},
		{"title": "Make it yours", "text": "Drag any panel by its title and pull its edges to resize it. Themes, sounds and text size are in Settings, and so is this tour, under Files & tools.", "at": on.call("settings")},
	]
	tour.start(list.filter(func(x): return not x.has("page") or _page_on(str(x["page"]))))


## The Guild's tab buttons, then a jump button per panel on that tab.
func _guild_tabs() -> void:
	for ch in guild_bar.get_children():
		guild_bar.remove_child(ch)
		ch.queue_free()
	for x in GuildView.TABS:
		var b := Button.new()
		b.text = "  %s  " % x[1]
		b.tooltip_text = x[3]
		b.toggle_mode = true
		b.button_pressed = x[0] == guild_view.tab
		b.focus_mode = Control.FOCUS_NONE
		_size(b, "font_size", 14)
		if x[0] == guild_view.tab:
			for fc in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color"]:
				b.add_theme_color_override(fc, Color(GOLD))
		b.pressed.connect(func():
			b.set_pressed_no_signal(true)
			guild_view.show_tab(x[0]))
		guild_bar.add_child(b)
	if guild_view.tab != "party":   # Practice has a switch of its own: it changes the whole page, so it isn't one panel's button
		var pb := CheckButton.new()
		pb.text = "Practice mode: nothing is spent or saved" if guild_view.practice else "Practice mode"
		pb.tooltip_text = "Try every recipe with plenty of everything. Your own things stay as they are."
		pb.button_pressed = guild_view.practice
		pb.focus_mode = Control.FOCUS_NONE
		_size(pb, "font_size", 13)
		if guild_view.practice:
			for fc in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color"]:
				pb.add_theme_color_override(fc, Look.col("warn"))
		pb.pressed.connect(func():
			guild_view._row_clicked(["practice"])
			_guild_tabs.call_deferred())
		guild_bar.add_child(pb)
	if _has_town():
		var tw := Button.new()
		tw.text = "  Town  "
		tw.tooltip_text = _town_hint()
		tw.focus_mode = Control.FOCUS_NONE
		_size(tw, "font_size", 14)
		tw.pressed.connect(_open_town.bind("guild"))
		guild_bar.add_child(tw)
	var jl := Label.new()
	jl.text = "   Jump to:"
	jl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	jl.add_theme_color_override("font_color", Color(1, 1, 1, 0.45))
	_size(jl, "font_size", 11)
	guild_bar.add_child(jl)
	var names := {"party": "Heroes", "tools": "Tools", "armory": "Armory", "bestiary": "Bestiary", "log": "Collection log", "camp": "Campfire", "quick": "Quick Craft", "binder": "Binder", "loot": "Loot", "craft": "Custom Craft", "alchemy": "Alchemy", "kitchen": "Kitchen", "tower": "Dice Table", "dice": "Dice", "sprites": "Sprites"}
	for pid in guild_view._panel_ids():
		var jb := Button.new()
		jb.text = names[pid]
		jb.focus_mode = Control.FOCUS_NONE
		jb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_size(jb, "font_size", 11)
		jb.pressed.connect(func():
			var rects: Dictionary = guild_view.get("_rects")
			if rects.has(pid):
				(guild_view.get_parent() as ScrollContainer).scroll_vertical = int((rects[pid] as Rect2).position.y) - 4)
		guild_bar.add_child(jb)


## Streamer mode came on or went off: hide or bring back what it covers.
func _veil_sync() -> void:
	var want := bool(Cfg.data.get("streamer", false))
	if Veil.on == want:
		return
	Veil.on = want
	map_names = []
	if want:
		if card != null and card.visible:
			_close_card()
		if plate_view.visible:
			_plate_show(false)
		if tour != null:
			tour.finish()
	if nav_row == null or not is_inside_tree() or mini_on:
		return
	_label_nav()
	guild_view.set("_rects", {})
	_guild_tabs()
	_filter_settings()
	(func(): _show_page(page if _page_on(page) else "home")).call_deferred()


## The Board and "Clear my plate" take turns on the same page.
func _plate_show(on: bool) -> void:
	if on:
		plate_view.inbox_dir = _quest_log_dir() + "/Inbox"
		var dirs := {}
		for k in gate_names:
			dirs[gate_names[k]] = k
		for t in _load_tabs():
			if str(t.get("cwd", "")) != "":
				dirs[str(t["name"])] = str(t["cwd"]).replace("\\", "/")
		plate_view.folders = dirs
		plate_view.start(_board_model(_load_tabs()))
	for ch in page_nodes["board"].get_children():
		if ch == plate_view:
			ch.visible = on
		elif ch == board_view.get_parent() or ch is HFlowContainer:
			ch.visible = not on
	_refresh()


func _plate_answered() -> void:
	if sfx:
		sfx.call("play", "click", true, "")
	_refresh()


func _board_open_tab(board_tab: String) -> void:
	var sid := _board_sid(board_tab)
	if sid != "":
		_home_open_tab(sid)


## Comms link: on in Nightwatch Ops when the style is Auto, or always when chosen in Settings.
func _codec_on() -> bool:
	var st := str(Cfg.data.get("card_style", "auto"))
	return st == "codec"


func _mail_on() -> bool:
	var st := str(Cfg.data.get("card_style", "auto"))
	return st == "mail"


func _codec_start(sid: String) -> void:
	codec.visible = false
	codec.set_process(false)
	mail.visible = false
	mail.set_process(false)
	if _mail_on():
		for room in rooms:
			if room.visible and room._who == sid:
				var ex := _last_exchange(room.data)
				var said: String = str(ex.get("you", "")) if ex.get("ok", false) else str(room.quest)
				var tq := _tab_quest(room.data)
				var subj: String = ("%s %s" % [tq["id"], tq["name"]]) if tq.has("id") else ("Re: " + _clip(said, 40))
				var replied: String = "(%s is still replying… this mail updates when the turn ends.)" % _speaker(room.data) if room._mode() == "battle" else str(ex.get("aura", ""))
				var ms := _parse_iso_ms(str(ex.get("aura_at", "")))
				var date_t := Time.get_datetime_string_from_unix_time(int(ms / 1000.0) - _tz_offset_s(), true).left(16) if ms > 0 else "today"
				var mon: Dictionary = Monsters.for_prompt(str(room.quest), str(tq.get("name", "")), str(room.data.get("size", "solo")))
				mail.visible = true
				mail.open_mail(str(room.data.get("name", "?")), subj, date_t, said, replied, str(mon["name"]).replace(" ", "_") + ".dat", str(mon.get("art", "")))
				return
	if not _codec_on():
		return
	var n := 0
	for room in rooms:
		if not room.visible:
			continue
		n += 1
		if room._who == sid:
			var ex := _last_exchange(room.data)
			var said: String = str(ex.get("you", "")) if ex.get("ok", false) else str(room.quest)
			var replied: String = "…" if room._mode() == "battle" else str(ex.get("aura", ""))
			codec.visible = true
			codec.open_for(room, n, str(room.data.get("name", "?")), said, replied)
			return


## Mini mode: hides the pages and shrinks the window to a strip that stays on top; M or ⤢ brings it all back
## at the size and place it had. The strip's spot is remembered (mini_pos) for next time.
## Where the window was before mini mode, and each mini style's own spot (kept in settings: mini_spots).
var _full_mode := Window.MODE_WINDOWED


func _mini_toggle() -> void:
	if mini_on:
		_set_mini(false)
		return
	var last := str(Cfg.data.get("mini_style", "list"))
	mini.style = last if last in MiniView.STYLES else "list"
	_set_mini(true)


## Go to a mini style from anywhere: from the full window, or straight from another style.
func _mini_style(st: String) -> void:
	_turn_t = 0.0
	if not mini_on:
		mini.style = st
		_set_mini(true)
		return
	if st == mini.style:
		Cfg.data["mini_style"] = st   # it may have come round by itself: now it's your pick
		return
	_mini_keep_spot()
	mini.style = st
	Cfg.data["mini_style"] = st
	_save_cfg_quiet()
	_mini_resize()
	_mini_go_spot()


func _mini_keep_spot() -> void:
	var win := get_window()
	var d: Dictionary = Cfg.data.get("mini_spots", {}) if Cfg.data.get("mini_spots") is Dictionary else {}
	d = d.duplicate()
	d[str(Cfg.data.get("mini_style", mini.style))] = [win.position.x, win.position.y]   # your pick's spot, also when another layout came round by itself
	Cfg.data["mini_spots"] = d


## Back to where this style sat last time, if that's still on a screen; otherwise near the other styles' spot.
func _mini_go_spot() -> void:
	var d: Variant = Cfg.data.get("mini_spots", {})
	var p: Variant = d.get(mini.style) if d is Dictionary else null
	if not (p is Array and p.size() == 2):
		return
	var at := Vector2i(int(p[0]), int(p[1]))
	for i in DisplayServer.get_screen_count():
		if DisplayServer.screen_get_usable_rect(i).grow(-20).intersects(Rect2i(at, get_window().size)):
			get_window().position = at
			return


## Mini by itself (Settings > Window, both off by default): the layouts take turns, and in Scene the parties do. Both wait while the mouse
## is on it, a menu is open, you moved it or pressed something, or a tab is pinned. Strip stays out of it: it lives at the screen's edge.
const TURN_STYLES := ["list", "scene", "dock"]
var _turn_t := 0.0
var _turn_scene_t := 0.0
var _turn_at := Vector2i.ZERO
var _turn_home := Vector2i.ZERO   # where you left it: a wide layout near the edge moves aside, the next one comes back
var _mini_pop: PopupMenu
var pretend_mouse: Variant = null   # for tests: is the mouse on Mini?


func _mini_busy() -> bool:
	var win := get_window()
	var moved := win.position != _turn_at
	if moved:
		_turn_home = win.position
	_turn_at = win.position
	var over: bool = pretend_mouse if pretend_mouse != null else (DisplayServer.get_name() != "headless" and Rect2i(win.position, win.size).has_point(DisplayServer.mouse_get_position()))
	return moved or over or elapsed <= _awake_until or is_instance_valid(_mini_pop) or mini.pinned_sid != ""


func _mini_turns(delta: float) -> void:
	var every := float(Cfg.data.get("mini_turns", 0))
	var every_scene := float(Cfg.data.get("scene_turns", 0))
	if every_scene <= 0.0:
		mini.turn_sid = ""
	if every <= 0.0 and every_scene <= 0.0:
		return
	if _mini_busy() or _minimized():
		_turn_t = 0.0
		_turn_scene_t = 0.0
		return
	_turn_t += delta
	_turn_scene_t += delta
	if every_scene > 0.0 and mini.style == "scene" and _turn_scene_t >= every_scene:
		_turn_scene_t = 0.0
		mini.next_scene()
	if every > 0.0 and mini.style in TURN_STYLES and _turn_t >= every:
		_turn_t = 0.0
		_turn_scene_t = 0.0
		mini.style = TURN_STYLES[(TURN_STYLES.find(mini.style) + 1) % TURN_STYLES.size()]
		_mini_resize()
		var win := get_window()   # it stays where it is, only never over the screen's edge
		var scr := DisplayServer.screen_get_usable_rect(win.current_screen)
		win.position = _turn_home.clamp(scr.position, (scr.end - win.size).max(scr.position)) if scr.size.x > 0 and scr.intersects(Rect2i(_turn_home, win.size)) else _turn_home
		_turn_at = win.position


## The menu on the Mini button and on a right-click in mini mode.
func _mini_menu(at: Vector2i) -> void:
	var pm := PopupMenu.new()
	_mini_pop = pm
	add_child(pm)
	for i in MiniView.STYLES.size():
		var st: String = MiniView.STYLES[i]
		pm.add_radio_check_item("%d  %s: %s" % [i + 1, MiniView.STYLE_NAMES[st], MiniView.STYLE_HELP[st]], i)
		pm.set_item_checked(i, mini_on and mini.style == st)
	pm.add_separator()
	if mini_on:
		pm.add_item("Back to the full window (M or Esc)", 90)
		pm.add_separator()
		pm.add_item("Close GRIND", 91)
	else:
		pm.add_item("M: straight to the last one · Tab: next style", 92)
		pm.set_item_disabled(pm.item_count - 1, true)
	pm.add_separator()
	for x in [[93, "Change layout by itself", "mini_turns", 60], [94, "Scene: each party in turn", "scene_turns", 20]]:
		pm.add_check_item(x[1], x[0])
		pm.set_item_checked(pm.item_count - 1, float(Cfg.data.get(x[2], 0)) > 0.0)
	pm.id_pressed.connect(func(id: int):
		if id in [93, 94]:   # how often: Settings > Window
			var k: String = "mini_turns" if id == 93 else "scene_turns"
			_set_cfg(k, 0 if float(Cfg.data.get(k, 0)) > 0.0 else (60 if id == 93 else 20))
			_build_settings.call_deferred()
		elif id == 90:
			_set_mini(false)
		elif id == 91:
			_leave()
		elif id < MiniView.STYLES.size():
			_mini_style(MiniView.STYLES[id]))
	pm.popup_hide.connect(func(): pm.queue_free.call_deferred())
	pm.popup(Rect2i(at, Vector2i.ZERO))


const FULL_MIN := Vector2i(480, 360)   # below this, mini mode is the better fit


func _set_mini(on: bool) -> void:
	if on == mini_on:
		return
	var win := get_window()
	if on:
		_close_card()
		for c in get_children():   # a crafting picture left open would cover the little window, and who needs you (2026-12-28)
			if c.get_script() in [preload("res://craftfx.gd"), preload("res://packreveal.gd"), preload("res://campfx.gd"), preload("res://diceinspect.gd")]:
				c.queue_free()
		_full_mode = win.mode
		if win.mode != Window.MODE_WINDOWED:
			win.mode = Window.MODE_WINDOWED   # a maximized window can't shrink
		full_rect = Rect2i(win.position, win.size)
		get_viewport().gui_embed_subwindows = false   # menus may be bigger than the mini window
		Cfg.data["mini_style"] = mini.style
	else:
		_mini_keep_spot()
		_save_cfg_quiet()
		get_viewport().gui_embed_subwindows = true
	mini_on = on
	if sfx and Engine.get_process_frames() > 30:
		sfx.call("play", "mini", false, "")
	main_box.visible = not on
	skin_bg.visible = not on
	mini.visible = on
	win.always_on_top = on or bool(Cfg.data.get("on_top", false))
	if on:
		# Let the refresh size Mini once, without the full window minimum.
		win.min_size = Vector2i(200, 30)
		_refresh()
		_mini_go_spot()
	else:
		mini.set_process(false)
		if full_rect.size.x > 0:   # big first, then the title bar: the other way round Strip shrank to nothing for a moment
			win.size = full_rect.size
			win.position = full_rect.position
		if win.borderless:
			win.borderless = false
			if full_rect.size.x > 0:
				win.size = full_rect.size
				win.position = full_rect.position
		win.min_size = FULL_MIN
		if _full_mode != Window.MODE_WINDOWED:
			win.mode = _full_mode
		_show_page(page)


func _mini_update(tabs: Array, lv: Dictionary) -> void:
	var t := "Party Board" + ("  Lv %d" % lv["level"] if lv["level"] > 0 else "")
	var mv := _freshest_vitals(tabs)
	mini.limits = {"mp": _num(mv["v"].get("mp")), "wk": _num(mv["v"].get("wk")) if mv["v"].get("wk") != null else -1.0} if not mv.is_empty() and not Veil.on else {}
	mini.set_rows(t, tabs)
	if mini.room and mini.room.visible:
		mini.room.quest_name = str(_tab_quest(mini.room.data).get("name", ""))
	_mini_resize()


var _strip_seen := Vector2i(-99999, -99999)


## Size the window for the mini style and the number of tabs. List keeps the width you gave it.
func _mini_resize() -> void:
	var win := get_window()
	var want := MiniView.size_for(mini.style, maxi(1, (mini.rows as Array).size()))
	if mini.style == "list":
		want.x = win.size.x if win.size.x >= 220 and win.size.x <= 900 and mini._last_style == "list" else want.x
	mini._last_style = mini.style
	if win.borderless and mini.style != "strip" and win.size.y < 80:
		# Restore the content height before Windows adds the title bar.
		win.size = want
	if win.borderless != (mini.style == "strip"):
		win.borderless = mini.style == "strip"   # a title bar would sit between the strip and the screen's edge
	if mini.style == "strip":
		want.x = mini(want.x, DisplayServer.screen_get_usable_rect(win.current_screen).size.x)
	if win.size != want:
		win.size = want
	if mini.style == "strip":
		# Snap to the nearer edge once the window has stopped moving (never while you're dragging it)
		if win.position == _strip_seen:
			var spot := MiniView.strip_spot(win.position, want, DisplayServer.screen_get_usable_rect(win.current_screen))
			if spot != win.position:
				win.position = spot
		_strip_seen = win.position
	mini._update_room()
	mini.queue_redraw()


func _save_cfg_quiet() -> void:
	if not Cfg.read_only:
		Cfg.save_cfg()


func _selftest_mini() -> void:
	var fails := 0
	var check := func(label: String, ok: bool) -> int:
		print(("PASS " if ok else "FAIL ") + label)
		return 0 if ok else 1
	var key := func(k := KEY_M):
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.pressed = true
		_unhandled_input(ev)
	Cfg.data["mini_style"] = "list"
	key.call()
	fails += check.call("M opens the last style (List)", mini_on and mini.style == "list")
	key.call(KEY_TAB)
	fails += check.call("Tab: next style (Scene)", mini_on and mini.style == "scene")
	await get_tree().process_frame
	fails += check.call("Scene shows a live room", mini.room.visible and mini.scene_sid != "")
	fails += check.call("window fits Scene (%s)" % str(get_window().size), get_window().size == MiniView.size_for("scene", mini.rows.size()))
	key.call(KEY_3)
	fails += check.call("3 picks Dock", mini_on and mini.style == "dock" and not mini.room.visible)
	mini.open_tab.emit(MiniView.sid_of(mini.rows[0]))
	fails += check.call("clicking a tab opens its card in the full window", not mini_on and card.visible)
	_close_card()
	await get_tree().process_frame
	await get_tree().process_frame
	fails += check.call("closing the card drops back into Dock", mini_on and mini.style == "dock")
	key.call(KEY_4)
	fails += check.call("4 picks Strip", mini_on and mini.style == "strip")
	var scr := Rect2i(3440, 0, 2560, 1400)
	fails += check.call("Strip hugs the nearer edge and stays on its screen", MiniView.strip_spot(Vector2i(3500, 200), Vector2i(900, 32), scr) == Vector2i(3500, 0) \
		and MiniView.strip_spot(Vector2i(3000, 900), Vector2i(900, 32), scr) == Vector2i(3440, 1368) and MiniView.strip_spot(Vector2i(5800, 10), Vector2i(900, 32), scr) == Vector2i(5100, 0))
	mini.size = Vector2(MiniView.size_for("strip", mini.rows.size()))
	fails += check.call("Strip: a click lands on the right tab", mini._item_at(Vector2(MiniView.STRIP_HEAD + 5.0, 10)) == 0 and mini._item_at(Vector2(20, 10)) == -1 and mini._item_at(Vector2(mini.size.x - 60.0, 10)) == -1)
	key.call(KEY_TAB)
	fails += check.call("Tab after Strip wraps to List", mini.style == "list")
	mini.size = Vector2(400, 200)
	var sr: Array = mini._style_rects()
	fails += check.call("four style icons, clear of each other and of the way back", sr.size() == 4 and sr[3][0].end.x < mini._restore_rect().position.x and sr[0][0].end.x <= sr[1][0].position.x and mini._style_at(sr[1][0].get_center()) == "scene")
	key.call(KEY_ESCAPE)
	fails += check.call("Esc goes back to the full window", not mini_on)
	key.call()
	fails += check.call("M remembers List", mini_on and mini.style == "list")
	key.call()
	fails += check.call("M again goes back to the full window", not mini_on)
	print("SELFTEST mini: %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit()


## --selftest-credits. Works on a copy in memory: read_only keeps resets.json as it is.
## --selftest-dash: the movable-panel engine (dash.gd) on the Home page, at a wide and a narrow width.
func _selftest_dash() -> void:
	_show_page("home")
	var v: Control = home_view
	var fails := 0
	var check := func(label: String, ok: bool) -> int:
		print(("PASS " if ok else "FAIL ") + label)
		return 0 if ok else 1
	Cfg.data["dash_home"] = {"_join": true}  # the first checks use the one-bar layout
	var ids: Array = v.call("_panel_ids")
	var W := 1200.0
	var ents: Dictionary = v.call("_entries", ids, W)
	var lay: Dictionary = v.call("_layout", ids, ents, W)
	fails += check.call("wide: Top quests starts in the right column", (lay["quests"] as Rect2).position.x > W * 0.5)
	fails += check.call("wide: Needs you sits under the tiles", (lay["needs"] as Rect2).position.y > (lay["tiles"] as Rect2).end.y)
	var overlap := false
	for a1 in lay:
		for b1 in lay:
			if a1 != b1 and (lay[a1] as Rect2).grow(-1.0).intersects((lay[b1] as Rect2).grow(-1.0)):
				overlap = true
	fails += check.call("wide: no two panels overlap", not overlap)
	var lay_n: Dictionary = v.call("_layout", ids, ents, 500.0)
	fails += check.call("narrow: every panel is full width", lay_n.values().all(func(r): return absf((r as Rect2).size.x - 500.0) < 1.0))
	# Move Recent victories to the top of the left column
	v.set("_drag", "wins")
	v.set("_target", {"x": 0, "o": -0.5})
	v.call("_commit")
	v.set("_drag", "")
	var sv: Dictionary = Cfg.data["dash_home"]
	fails += check.call("move: every shown panel's spot is saved", ids.all(func(k): return sv.has(k)))
	fails += check.call("move: Recent victories comes first", float(sv["wins"]["o"]) == 0.0 and int(sv["wins"]["x"]) == 0)
	Cfg.data["dash_home"]["quests"]["w"] = 5
	Cfg.data["dash_home"]["quests"]["x"] = 7
	v.call("_fill", "quests")
	fails += check.call("fill: Top quests fills the width", int(Cfg.data["dash_home"]["quests"]["w"]) == 12)
	v.call("_fill", "quests")
	fails += check.call("fill again: back to its old width and column", int(Cfg.data["dash_home"]["quests"]["w"]) == 5 and int(Cfg.data["dash_home"]["quests"]["x"]) == 7)
	v.call("_toggle_lock", "needs")
	fails += check.call("lock: Needs you is locked", bool(v.call("is_locked", "needs")))
	v.call("reset_all")
	var after: Dictionary = Cfg.data["dash_home"]
	fails += check.call("reset all: only the locked panel keeps a saved spot (the tiles switch stays)", after.keys().filter(func(k): return not str(k).begins_with("_")) == ["needs"] and after.has("_join"))
	v.call("undo")
	fails += check.call("undo: the moved layout is back", (Cfg.data["dash_home"] as Dictionary).has("wins"))
	# The number tiles: a panel each by default, one bar when joined
	Cfg.data["dash_home"] = {}
	v.call("set_model", {"tiles": [{"id": "open", "value": "3", "label": "tabs open"}, {"id": "battle", "value": "1", "label": "in battle"},
		{"id": "waiting", "value": "1", "label": "waiting"}, {"id": "asking", "value": "0", "label": "need you"},
		{"id": "mp", "value": "60%", "label": "MP"}, {"id": "wk", "value": "70%", "label": "week"}]})
	var tids: Array = v.call("_panel_ids")
	fails += check.call("tiles: each tile is its own panel by default", tids.has("tile_open") and tids.has("tile_wk") and not tids.has("tiles"))
	var tl: Dictionary = v.call("_layout", tids, v.call("_entries", tids, W), W)
	var tops := {}
	for k in tl:
		if str(k).begins_with("tile_"):
			tops[(tl[k] as Rect2).position.y] = true
	fails += check.call("tiles: on a wide page all six sit in one row", tops.size() == 1)
	var tl_n: Dictionary = v.call("_layout", tids, v.call("_entries", tids, 500.0), 500.0)
	fails += check.call("tiles: in a narrow window three to a row", absf((tl_n["tile_open"] as Rect2).size.x - (500.0 + 12.0) / 3.0 + 12.0) < 1.0)
	v.set("_drag", "tile_mp")
	v.set("_target", {"x": 0, "o": 50.0})
	v.call("_commit")
	v.set("_drag", "")
	fails += check.call("tiles: one tile moves on its own", int(Cfg.data["dash_home"]["tile_mp"]["x"]) == 0 and int(Cfg.data["dash_home"]["tile_open"]["x"]) == 0 and float(Cfg.data["dash_home"]["tile_mp"]["o"]) > float(Cfg.data["dash_home"]["tile_open"]["o"]))
	fails += check.call("tiles: the helper id is never saved", not (Cfg.data["dash_home"]["tile_mp"] as Dictionary).has("id"))
	v.call("join_tiles", true)
	var jids: Array = v.call("_panel_ids")
	fails += check.call("join: one bar instead of six panels", jids.has("tiles") and not jids.has("tile_open"))
	v.call("reset_all")
	fails += check.call("reset all keeps the tiles joined", bool(v.call("tiles_joined")))
	v.call("undo")
	v.call("undo")
	fails += check.call("undo: the tiles are split again", not bool(v.call("tiles_joined")))
	# The Board (makeover 2026-12-03): each quest in one lane, and the layout setting
	var bq := [{"id": "T-1", "name": "a", "tab": "T", "exp": 100, "active": true, "fx": []},
		{"id": "T-2", "name": "b", "tab": "T", "exp": 100, "active": false, "fx": []},
		{"id": "T-3", "name": "c", "tab": "T", "exp": 100, "active": false, "fx": [["doom", ""], ["confuse", "pick one"]]},
		{"id": "T-4", "name": "d", "tab": "U", "exp": 100, "active": false, "fx": [["stop", "a date"], ["blind", "a fact"]]},
		{"id": "T-5", "name": "e", "tab": "U", "exp": 100, "active": false, "fx": [["poison", "temp files"], ["sleep", ""]]}]
	fails += check.call("board: no blocker + active = Moving now", BoardView.lane_of(bq[0]) == "moving")
	fails += check.call("board: no blocker + queued = Up next", BoardView.lane_of(bq[1]) == "next")
	fails += check.call("board: Doom + Confuse = Your answer", BoardView.lane_of(bq[2]) == "answer")
	fails += check.call("board: Stop comes before Blind (cause order)", BoardView.lane_of(bq[3]) == "blocked")
	fails += check.call("board: Poison sits in Cure first only", BoardView.lane_of(bq[4]) == "")
	board_view.set_model({"ok": true, "quests": bq, "cards": [{"tab": "T"}, {"tab": "U"}]})
	Cfg.data["board_legend"] = false
	var mode_ids := func(mode: String) -> Array:
		Cfg.data["board_layout"] = mode
		return board_view.call("_panel_ids")
	var both: Array = mode_ids.call("both")
	fails += check.call("board both: lanes, then the TABS strip and a card per tab", both.has("lane:answer") and both.has("tabs_head") and both.has("tab:U") and both.find("tabs_head") > both.find("lane:next"))
	var mv: Array = mode_ids.call("move")
	fails += check.call("board move: lanes only", mv.has("lane:answer") and not mv.has("tab:T") and not mv.has("tabs_head"))
	var tb: Array = mode_ids.call("tabs")
	fails += check.call("board tabs: tab cards only, still Cure first", tb.has("tab:T") and tb.has("cure") and not tb.has("lane:answer"))
	fails += check.call("board: legend panel only when it's on", not tb.has("legend"))
	# Minimize
	Cfg.data["board_layout"] = "both"
	Cfg.data["dash_board"] = {}
	board_view.call("set_min", "cure", true)
	fails += check.call("minimize: Cure first folds to its title bar", bool(board_view.call("is_min", "cure")))
	board_view.call("set_min_all", true)
	fails += check.call("minimize all: every panel folds", bool(board_view.call("is_min", "lane:answer")) and bool(board_view.call("is_min", "tab:U")))
	board_view.call("set_min_all", false)
	fails += check.call("expand all: every panel opens", not bool(board_view.call("is_min", "cure")))
	board_view.call("undo")
	fails += check.call("undo: folded again", bool(board_view.call("is_min", "header")))
	# Home: every card minimizes, heights can be set, tiles never leave a hole
	Cfg.data["dash_home"] = {}
	home_view.call("set_min", "needs", true)
	fails += check.call("home: Needs you minimizes", bool(home_view.call("is_min", "needs")))
	home_view.call("set_min", "needs", false)
	for n in range(1, 13):
		for per in [3, 6]:
			var rows := {}
			for i in n:
				var c: Vector2i = HomeView.tile_cols(i, n, per)
				var at := 0
				for j in i:
					at += 1 if (HomeView.tile_cols(j, n, per).x == 0) else 0
				var rk := at + (1 if c.x == 0 else 0)
				rows[rk] = int(rows.get(rk, 0)) + c.y
			fails += 0 if rows.values().all(func(x): return x == 12) else check.call("home: %d tiles, %d to a row, fill every row %s" % [n, per, rows], false)
	fails += check.call("home: tiles checked for 1 to 12 tiles", true)
	home_view.set("_rects", {"needs": Rect2(0, 0, 400, 200)})
	home_view.set("_drag", "needs")
	home_view.set("_drag_mode", "b")
	home_view.set("_start", Rect2(0, 0, 400, 200))
	home_view.set("_press", Vector2(100, 200))
	home_view.set("_drag_at", Vector2(100, 150))
	home_view.call("_update_target")
	home_view.call("_commit")
	home_view.set("_drag", "")
	fails += check.call("home: dragging the bottom edge sets the height", absf(float(home_view.call("set_h_of", "needs")) - 150.0) < 1.0)
	home_view.call("auto_h", "needs")
	fails += check.call("home: double-click makes it automatic again", float(home_view.call("set_h_of", "needs")) == 0.0)
	print("SELFTEST dash: %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit()


func _selftest_names() -> void:
	var fails := 0
	var check := func(label: String, ok: bool) -> int:
		print(("PASS " if ok else "FAIL ") + label)
		return 0 if ok else 1
	var samples := [["build the seven-track recording setup in OBS", "Seven-track build"], ["fix the sprite clipping on the board page", "Party Window"],
		["check the CPU usage again", "GPU driver resets fix"], ["research 3d dice in godot", ""], ["sort my downloads folder", "Sort Downloads"],
		["write the session notes for Saturday", "Record the 10-15 session"], ["", ""], ["okay sounds good", "Duplicate rule"],
		["run the game and test the shop", "Playtest 6 backlog"], ["update the character sheet spells", "Prepared spells"]]
	for smp in samples:
		print("  %-50s | %-26s | %s | %s | %s" % [str(smp[0]).left(50), str(smp[1]).left(26), Monsters.for_prompt(smp[0], smp[1], "solo")["name"],
			Monsters.for_prompt(smp[0], smp[1], "party")["name"], Monsters.for_prompt(smp[0], smp[1], "boss")["name"]])
	_top_quests(0)
	var qn := 0
	if board_state.get("tabs") is Dictionary:
		for tab in board_state["tabs"]:
			var td: Variant = board_state["tabs"][tab]
			if td is Dictionary and td.get("main") is Array:
				for q in td["main"]:
					if q is Dictionary and qn < 14:
						qn += 1
						print("  quest %-36s -> %s" % [str(q.get("name", "")).left(36), Monsters.for_prompt("", str(q.get("name", "")), "solo")["name"]])
	var all_ok := true
	var boss_ok := true
	var party_ok := true
	# The naming rules below are checked with the classic species; Tonzoffun's art (one species pool per fight
	# size, 2026-12-14) is checked after them.
	var art_was: Variant = Cfg.data.get("hero_art", "tonzoffun")
	Cfg.data["hero_art"] = "classic"
	for smp in samples:
		var n1 := str(Monsters.for_prompt(smp[0], smp[1], "solo")["name"])
		if n1 != str(Monsters.for_prompt(smp[0], smp[1], "solo")["name"]) or n1.contains(" of ") or RegEx.create_from_string("[0-9]").search(n1) or n1 == "Blob":
			all_ok = false
		if not str(Monsters.for_prompt(smp[0], smp[1], "boss")["name"]).contains(" the " + n1):
			boss_ok = false
		if not str(Monsters.for_prompt(smp[0], smp[1], "party")["name"]).ends_with(n1):
			party_ok = false
	fails += check.call("names are stable, never 'Blob', no numbers, no 'X of quest'", all_ok)
	fails += check.call("a boss is '<Name> the <monster>'", boss_ok)
	fails += check.call("a party fight adds a rank word", party_ok)
	Cfg.data["hero_art"] = "tonzoffun"
	var tonzoffun_ok := true
	for smp in samples:
		for fs in ["solo", "party", "boss"]:
			var mn: Dictionary = Monsters.for_prompt(smp[0], smp[1], fs)
			var ids: Array = (Monsters.ORIGINALS[fs] as Array).map(func(x): return x[0])
			if not str(mn["art"]) in ids or Monsters.art_of(str(mn["name"])) != str(mn["art"]):
				tonzoffun_ok = false
	fails += check.call("Tonzoffun's art: each fight size draws from its own three species", tonzoffun_ok)
	Cfg.data["hero_art"] = art_was
	fails += check.call("sound work gets a sound adjective", Monsters.for_prompt("build the seven-track recording setup in OBS", "", "solo")["theme"] == "sound")
	fails += check.call("an empty prompt still gets a real name", str(Monsters.for_prompt("", "", "solo")["name"]).split(" ").size() >= 2)
	print("SELFTEST names: %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit()


func _selftest_guild() -> void:
	var fails := 0
	var check := func(label: String, ok: bool) -> int:
		print(("PASS " if ok else "FAIL ") + label)
		return 0 if ok else 1
	var before := FileAccess.get_file_as_string(GuildView.SAVE_PATH) if FileAccess.file_exists(GuildView.SAVE_PATH) else "<none>"
	var q := {"tab": "Games", "id": "G-1", "date": "2026-11-01", "exp": 500}
	fails += check.call("the same quest always drops the same loot", GuildView.drops_for(q, false) == GuildView.drops_for(q, false))
	fails += check.call("rolls: 1 at 0 EXP, 2 at 250, 3 at 500", GuildView.rolls_for(0) == 1 and GuildView.rolls_for(250) == 2 and GuildView.rolls_for(500) == 3)
	var many: Array = []
	for i in 300:
		many.append({"tab": "T", "id": "Q-%d" % i, "date": "2026-11-%02d" % (i % 28 + 1), "exp": [0, 100, 250, 500, 1000][i % 5]})
	var off := GuildView.earned(many, false)
	var on := GuildView.earned(many, true)
	fails += check.call("Personal pack off: no pies or Coins", not off.has("pie") and not off.has("moolah"))
	fails += check.call("Personal pack on: pies and Coins drop", on.has("pie") and on.has("moolah"))
	fails += check.call("300 quests drop every tier", on.has("resin") and on.has("crimson") and on.has("goldleaf") and (on.has("watermelon") or on.has("starlight")) and on.has("d20gold"))
	var bigger := 0.0
	var smaller := 0.0
	for i in 300:
		var rare_n := GuildView.drops_for(many[i], false).filter(func(id): return str(GuildView.ITEMS[id][1]) in ["rare", "epic", "legendary"]).size()
		if int(many[i]["exp"]) >= 500:
			bigger += rare_n
		elif int(many[i]["exp"]) == 0:
			smaller += rare_n
	fails += check.call("big quests find more rare loot than small ones", bigger > smaller)
	var g: Control = guild_view
	g.set("state", {"spent": {}, "dice": [], "potions": 0})
	g.call("set_model", {"level": {"level": 12}, "heroes": [], "done": many, "since": "test"})
	var have: Dictionary = g.call("owned")
	var pig := "crimson" if int(have.get("crimson", 0)) > 0 else "azure"
	g.set("state", {"spent": {}, "dice": [], "potions": 0, "got": {"resin": 40, pig: 20, "herb": 2, "mushroom": 2}})
	have = g.call("owned")
	var d8 := int(have.get("mold_d8", 0))
	fails += check.call("quests drop molds", int(have.get("mold_d4", 0)) + int(have.get("mold_d6", 0)) + d8 > 0)
	g.set("state", {"spent": {"mold_d20": int(have.get("mold_d20", 0))}, "dice": [], "potions": 0, "got": {"resin": 40, pig: 20, "herb": 2, "mushroom": 2}})
	fails += check.call("no d20 mold: no d20", not bool(g.call("craft_die", "d20", pig)))
	g.call("_gain", "mold_d8")
	have = g.call("owned")
	var resin0 := int(have.get("resin", 0))
	var pig0 := int(have.get(pig, 0))
	var m8 := int(have.get("mold_d8", 0))
	fails += check.call("crafting a d8 works with a d8 mold", bool(g.call("craft_die", "d8", pig)))
	have = g.call("owned")
	fails += check.call("a d8 used its mold, 3 Resin and 3 pigment", int(have.get("mold_d8", 0)) == m8 - 1 and int(have.get("resin", 0)) == resin0 - 3 and int(have.get(pig, 0)) == pig0 - 3)
	fails += check.call("the new die is in the tray, charged", (g.call("tray") as Array).any(func(d): return d["mold"] == "d8" and d["pig"] == pig and d.get("charged", false)))
	fails += check.call("a herb is not a pigment", not bool(g.call("craft_die", "d6", "herb")))
	var bonus_sum := func(d: Dictionary) -> int:   # every item a first roll can pay (potion and kitchen ingredients)
		var n := 0
		for id in GuildView.BONUS_ITEMS:
			n += int(d.get(id, 0))
		return n
	var h0: int = bonus_sum.call(have)
	var paid: Dictionary = g.call("pay_first_roll", 0, 8)
	var h1: int = bonus_sum.call(g.call("owned"))
	fails += check.call("a top first roll on a d8 pays double (12)", h1 - h0 == 12 and paid.values().reduce(func(a, b): return a + b, 0) == 12)
	fails += check.call("the second roll pays nothing", (g.call("pay_first_roll", 0, 8) as Dictionary).is_empty())
	fails += check.call("first-roll bonus: d4 low 1, d20 high 14, d% 00 36", GuildView.bonus_for("d4", 1) == 1 and GuildView.bonus_for("d20", 11) == 14 and GuildView.bonus_for("d%", 0) == 36 and GuildView.bonus_for("d10", 5) == 4)
	var r0 := int((g.call("owned") as Dictionary).get("resin", 0))
	var d6 := int((g.call("owned") as Dictionary).get("mold_d6", 0))
	fails += check.call("pouring a d6 mold costs 3 Resin", bool(g.call("make_basic_mold")) and int((g.call("owned") as Dictionary).get("resin", 0)) == r0 - 3 and int((g.call("owned") as Dictionary).get("mold_d6", 0)) == d6 + 1)
	g.call("_gain", "mold_d10", 3)
	var m12 := int((g.call("owned") as Dictionary).get("mold_d12", 0))
	var m10 := int((g.call("owned") as Dictionary).get("mold_d10", 0))
	fails += check.call("3 d10 molds fuse into 1 d12 mold", bool(g.call("fuse", "d10")) and int((g.call("owned") as Dictionary).get("mold_d12", 0)) == m12 + 1 and int((g.call("owned") as Dictionary).get("mold_d10", 0)) == m10 - 3)
	fails += check.call("a d% mold can't fuse", not bool(g.call("fuse", "d%")))
	var m0 := int((g.call("owned") as Dictionary).get("mushroom", 0))
	fails += check.call("brewing a potion works", bool(g.call("brew")) and int((g.call("owned") as Dictionary).get("mushroom", 0)) == m0 - 1 and int(g.get("state")["potions"]) == 1)
	g.set("state", {"spent": {"resin": 99999}, "dice": [], "potions": 0, "got": {"mold_d6": 1}})
	fails += check.call("no Dice Resin: no die", not bool(g.call("craft_die", "d6", pig)))
	var after := FileAccess.get_file_as_string(GuildView.SAVE_PATH) if FileAccess.file_exists(GuildView.SAVE_PATH) else "<none>"
	g.set("state", {"spent": {}, "dice": [{"mold": "d20", "pig": "azure"}, {"mold": "d%", "pig": "ink"}], "potions": 0})
	(g.get("picked") as Dictionary).clear()
	fails += check.call("nothing ticked: nothing rolls", (g.call("tower_set", true) as Array).is_empty())
	g.call("pick_set", "d20|azure|used")
	g.call("pick_set", "d%|ink|used")
	var ts: Array = g.call("tower_set", true)
	fails += check.call("the tower rolls only your ticked dice", ts.size() == 2 and ts.map(func(x): return int(x["sides"])).has(20) and ts.map(func(x): return int(x["sides"])).has(100))
	(g.get("picked") as Dictionary).clear()
	fails += check.call("the practice set has all 7 dice", (g.call("tower_set", false) as Array).size() == 7)
	# Batch 9: a colour tag ticks every set of that pigment, and a second click unticks them
	g.set("state", {"spent": {}, "dice": [{"mold": "d6", "pig": "azure"}, {"mold": "d6", "pig": "azure"}, {"mold": "d20", "pig": "azure"}, {"mold": "d8", "pig": "ink"}], "potions": 0})
	(g.get("picked") as Dictionary).clear()
	g.call("pick_colour", "azure")
	fails += check.call("a colour tag ticks every set of that colour", int(g.call("picked_total")) == 3 and not (g.get("picked") as Dictionary).has("d8|ink|used"))
	g.call("pick_colour", "azure")
	fails += check.call("a second click on the tag unticks them", int(g.call("picked_total")) == 0)
	(g.get("picked") as Dictionary).clear()
	fails += check.call("the test saved nothing", before == after)
	var seen: Array = []
	for x in GuildView.TABS:
		seen.append_array(x[2])
	fails += check.call("three tabs hold all 15 panels once", seen.size() == 15 and seen.all(func(p): return seen.count(p) == 1))
	Cfg.data["dash_guild"] = {"party": {"x": 0, "w": 6, "o": 0}, "kitchen": {"x": 0, "w": 4, "o": 1}, "loot": {"x": 0, "w": 4, "o": 0, "lock": true}}
	g.call("show_tab", "workshop")
	g.call("reset_all")
	var kept: Dictionary = Cfg.data["dash_guild"]
	fails += check.call("Reset all only touches the tab you're on", kept.has("party") and kept.has("loot") and not kept.has("kitchen"))
	g.call("show_tab", "nonsense")
	fails += check.call("an unknown tab changes nothing", g.tab == "workshop")
	fails += check.call("the page is called Guild", str(Cfg.PAGE_NAMES["party"]) == "Guild")
	print("SELFTEST guild: %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit()


func _selftest_credits() -> void:
	var fails := 0
	var check := func(label: String, ok: bool) -> int:
		print(("PASS " if ok else "FAIL ") + label)
		return 0 if ok else 1
	var want := _local_ms(2026, 12, 10, 14, 0)
	for t in ["2026-12-10 14:00", "2026-12-10 02:00 PM PST", "Dec 10, 2026, 2:00 PM", "Wed, Dec 10, 2026 at 2:00 PM", "12/10/2026 2pm", "12/10/26 14:00", "december 10 2026 2:00 p.m."]:
		fails += check.call("reads \"%s\"" % t, _parse_when(t) == want)
	fails += check.call("no time = the end of that day", _parse_when("2026-12-10") == _local_ms(2026, 12, 10, 23, 59))
	fails += check.call("no year = the next one", _parse_when("Jan 3 9:00 AM") > _now_ms())
	fails += check.call("PST after the time is not read as PM", _parse_when("12/10/2026 9:00 PST") == _local_ms(2026, 12, 10, 9, 0))
	for t in ["soon", "13/40", "Dec 10 25:00", "Foo 10"]:
		fails += check.call("rejects \"%s\"" % t, _parse_when(t) == 0.0)
	_load_resets()
	resets["credits"] = []
	var log_n := (resets["log"] as Array).size()
	var le := LineEdit.new()
	var sp := SpinBox.new()
	sp.min_value = 1
	sp.max_value = 10
	# Sample dates a few days ahead of today (they were fixed dates, which broke once those dates passed)
	var md := func(days: float) -> String:
		var d := Time.get_datetime_dict_from_unix_time(int(_now_ms() / 1000.0) + _local_offset_s() + int(days * 86400.0))
		return "%d/%d" % [int(d["month"]), int(d["day"])]
	le.text = md.call(2.0) + " 2:00 PM"
	sp.value = 3
	_credit_add("full", le, sp)
	fails += check.call("Enter adds 3 and clears the box", (resets["credits"] as Array).size() == 3 and le.text == "" and int(sp.value) == 1)
	le.text = md.call(6.0) + " 9am"
	_credit_add("weekly", le, sp)
	le.text = "nonsense"
	_credit_add("full", le, sp)
	fails += check.call("an unreadable date adds nothing and keeps the text", (resets["credits"] as Array).size() == 4 and le.text == "nonsense")
	le.text = "2020-01-01 10:00"
	_credit_add("full", le, sp)
	fails += check.call("a date already past adds nothing", (resets["credits"] as Array).size() == 4)
	var list := _credits()
	fails += check.call("sorted soonest first", list.size() == 4 and list[0]["kind"] == "full" and list[3]["kind"] == "weekly")
	var now := _now_ms()
	var bb := _credit_bbcode(80.0, 60.0, now + 3600000.0, now + 3.0 * 86400000.0, now)
	print(bb)
	fails += check.call("the 3 alike share one row (×3)", bb.contains("Full reset ×3") and bb.contains("I used one"))
	fails += check.call("a use-by plan for the 4", bb.contains("Use-by plan"))
	_usage_meta("credit_used:" + str(list[0]["id"]))
	fails += check.call("I used one: one fewer, and logged", _credits().size() == 3 and str(resets["log"][-1]["kind"]) == "credit_full")
	_usage_meta("credit_remove:" + str(list[3]["id"]))
	fails += check.call("remove: one fewer, not logged", _credits().size() == 2 and str(resets["log"][-1]["kind"]) == "credit_full")  # the log keeps 40, so check the last line, not the count
	(resets["credits"] as Array).append({"id": "old", "kind": "full", "expires": _when_text(now - 120000.0)})
	fails += check.call("an expired one leaves the list and is logged", _credits().size() == 2 and str(resets["log"][-1]["kind"]) == "credit_expired")
	var day := 86400000.0
	var wk3 := now + 3.0 * day
	var one := func(exp_ms: float) -> Array: return [{"id": "a", "kind": "full", "exp": exp_ms}]
	var adv := _credit_advice(one.call(now + 5.0 * day), 90.0, 10.0, now + 3600000.0, wk3, now)
	fails += check.call("week at the reserve, 3 days to go: use one now", str(adv["lines"][0][0]).begins_with("Use one now"))
	adv = _credit_advice(one.call(now + 5.0 * day), 90.0, 10.0, now + 3600000.0, now + 6.0 * 3600000.0, now)
	fails += check.call("week at the reserve, resets in 6 h: wait", str(adv["lines"][0][0]).begins_with("Wait"))
	adv = _credit_advice(one.call(now + 10.0 * day), 90.0, 95.0, now + 3600000.0, wk3, now)
	fails += check.call("one far off: save it", str(adv["lines"][0][0]).begins_with("Save it") and not adv["lines"][0][2])
	adv = _credit_advice(one.call(now + 12.0 * 3600000.0), 90.0, 95.0, now + 3600000.0, wk3, now)
	fails += check.call("one expiring in 12 h: use it today (urgent)", str(adv["lines"][0][0]).begins_with("Use it today") and adv["lines"][0][2])
	var three: Array = []
	for i in 3:
		three.append({"id": str(i), "kind": "full", "exp": now + 4.0 * day})
	adv = _credit_advice(three, 90.0, 50.0, now + 3600000.0, wk3, now)
	print("  3 in 4 days at half a week used in 4 days: ", adv["lines"][0][0], " / ", adv["plan"])
	fails += check.call("3 expiring in 4 days: due soon (urgent), and the plan says the pace is too slow", str(adv["lines"][0][0]).begins_with("Due soon") and adv["lines"][0][2] and str(adv["plan"]).contains("faster"))
	for c in three:
		c["exp"] = now + 12.0 * day
	adv = _credit_advice(three, 90.0, 99.0, now + 3600000.0, now + 6.9 * day, now)
	print("  3 in 12 days, no pace yet: ", adv["lines"][0][0], " / ", adv["plan"])
	fails += check.call("3 in 12 days, no pace yet: next one due in about 4 days", str(adv["lines"][0][0]).begins_with("Next one due") and str(adv["plan"]).contains("one every 4d 0h"))
	adv = _credit_advice(three, 90.0, 99.0, now + 3600000.0, now + 6.9 * day, now + 11.5 * day)
	fails += check.call("the same 3, half a day before they expire: use one today", str(adv["lines"][0][0]).begins_with("Use one today") and adv["lines"][0][2])
	var s5 := [{"id": "s", "kind": "session", "exp": now + 5.0 * day}, {"id": "f", "kind": "full", "exp": now + 9.0 * day}]
	adv = _credit_advice(s5, 90.0, 95.0, now + 3600000.0, wk3, now)
	fails += check.call("a 5-hour and a full credit get a line each", (adv["lines"] as Array).size() == 2)
	fails += check.call("Home always shows the count and the next expiry", _credit_tag(three, []) == "3 reset credits, next expires " + _day_text(now + 12.0 * day))
	fails += check.call("Home: urgent advice replaces the expiry", _credit_tag(s5, [["Use one today to fit all 3 in before Dec 10.", RED, true]]) == "2 reset credits: use one today (Usage page)")
	fails += check.call("Home: one credit with no expiry noted", _credit_tag([{"id": "u", "kind": "full", "exp": 0.0}], []) == "1 reset credit")
	fails += check.call("Home: none noted, nothing shown", _credit_tag([], []) == "")
	var home_m := _home_model([], {}, {})
	var home_tag := str(home_m["credits_note"])
	print("  Home credits box with no usage data yet: ", home_tag)
	fails += check.call("Home's credits box shows the count even with no usage data yet", home_tag.begins_with("2 reset credits, next expires "))  # the sample dates move with today
	fails += check.call("Home's credits box has a row per credit", (home_m["credits"] as Array).size() >= 2)
	print("SELFTEST credits: %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit()
