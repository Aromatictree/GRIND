extends RefCounted
## What the party is eating or drinking at camp (Guild page › Kitchen › Serve at camp), read by every battle room:
## {"what": "tea", "until": unix seconds}. Kept in guild.json; set again when the Guild page loads.
static var camp_meal := {}
## The potion just drunk, for the battle rooms (Settings › Potion effect = rooms or both): {"kind", "at": seconds}.
static var potion := {}
## Settings for the Party Window (A-12, page 7). Kept in Godot's user:// folder as settings.json.
## Every page and room reads Cfg.data; the Settings page writes it and calls apply().

static var PATH: String:
	get: return at("user://settings.json")

## [key, label, kind, options or range, default]. kind: section, choice, bool, int, text, color ("" = the theme's,
## "rainbow", or a hex).
## Every hero sprite in the collection: any of them can fill any job.
const HERO_CHOICES := [["Redline", "redline"], ["Patch Knight", "patch-knight"], ["Query", "query"], ["Ping", "ping"], ["Voidcast", "voidcast"], ["Saint Failsafe", "saint-failsafe"], ["Lady Latency", "lady-latency"], ["Tether", "tether"], ["Rubber Duck", "rubber-duck"], ["Restore Point", "restore-point"], ["Ranger (classic)", "stranger"], ["Attacker (classic)", "kite"], ["Healer (classic)", "abe"]]

const SCHEMA := [
	["", "Performance", "section"],
	["preset", "Performance preset (adjust any setting to make it Custom)", "choice", [["Custom", "custom"], ["Eco", "eco"], ["Balanced", "balanced"], ["Quality", "quality"]], "quality"],
	["fps", "Frames per second while you use GRIND (higher is smoother, lower is lighter)", "choice", [["30", 30], ["60", 60], ["120", 120], ["144", 144]], 60],
	["engine", "Drawing engine (Light uses less memory and is best with 2D battles. Standard is best for 3D. Changes when GRIND restarts)", "choice", [["Standard (Vulkan)", "vulkan"], ["Light (OpenGL)", "gl"]], "vulkan"],
	["idle_fps", "Frames per second while you do something else (with the Standard engine this slows the 3D pictures, not the whole window)", "choice", [["15", 15], ["20", 20], ["30", 30]], 30],
	["sleep_hidden", "Pause drawing when minimized (experimental: on some graphics cards it uses more CPU, not less)", "bool", null, false],
	["", "Town and battles", "section"],
	["battle_view", "Battle style: 2D or 3D (Classic uses 2D sprites)", "choice", [["2D (Classic)", "classic"], ["3D", "3d"]], "classic"],
	["town_view", "Town style (2D opens a shortcut square. Walk around in 3D)", "choice", [["Match battles", "auto"], ["2D", "2d"], ["3D", "3d"]], "auto"],
	["rooms3d", "3D battle limit (extra rooms use sprites)", "choice", [["One", 1], ["Up to 2", 2], ["Up to 4", 4], ["Up to 8", 8]], 8],
	["render3d", "3D detail (battles, camp and town)", "choice", [["Clear", "clear"], ["Balanced", "balanced"], ["Retro pixels", "retro"]], "clear"],
	["", "Look", "section"],
	["theme", "Theme", "theme", null, "frostline"],
	["bg_effect", "Background", "choice", [["From the theme", "theme"], ["Plain", "none"], ["Gradient", "gradient"], ["Scanlines", "scanlines"], ["Grid", "grid"], ["Waves", "wave"], ["Circuit traces", "circuit"], ["Aurora", "aurora"], ["Stars", "stars"], ["Wood planks", "wood"], ["Phosphor", "phosphor"], ["Radar", "radar"], ["Code rain", "rain"]], "theme"],
	["screen_fx", "Screen overlay (CRT scanlines)", "choice", [["From the theme", "theme"], ["Off", "off"], ["On", "crt"]], "theme"],
	["bg_anim", "Animated background (waves move)", "bool", null, true],
	["calm", "Calm mode (one switch: no moving background, page wipes, screen glitches, shaking or shifting colours; the heroes still move)", "bool", null, false],
	["preview", "Preview rooms at the top of this page", "choice", [["Moving", "moving"], ["Still", "still"], ["Off", "off"]], "moving"],
	["", "Text", "section"],
	["text_size", "Text size", "choice", [["Small", 1.0], ["Normal", 1.2], ["Large", 1.4], ["Huge", 1.7], ["Giant", 2.0]], 1.4],
	["font", "Font", "choice", [["Readable (Atkinson Hyperlegible)", "readable"], ["Modern (Inter)", "inter"], ["Rounded (Nunito)", "nunito"], ["Tech (Rajdhani)", "rajdhani"], ["Clean (Godot default)", "clean"], ["Retro terminal (VT323)", "retro"], ["Ops terminal (Share Tech Mono)", "techmono"]], "inter"],
	["heading_font", "Headings", "choice", [["Pixel (Silkscreen)", "pixel"], ["Same as the text", "same"], ["Tech (Rajdhani)", "rajdhani"], ["Classic serif (Cinzel)", "cinzel"], ["Data (Exo 2)", "exo"], ["Brush serif (Shippori Mincho)", "mincho"], ["Modern (Inter)", "inter"]], "same"],
	["contrast", "Contrast", "choice", [["Normal", "normal"], ["High", "high"]], "high"],
	["settings_stripes", "Striped rows on this page (easier to follow across)", "bool", null, true],
	["", "Battle layout", "section"],
	["room_layout", "Battle layout", "choice", [["Grid of boxes", "grid"], ["Bars (one line per tab)", "bars"], ["Free (drag to move and resize)", "free"]], "grid"],
	["room_size", "Battle room size", "choice", [["Fit the window", "fit"], ["Small", "small"], ["Medium", "medium"], ["Large", "large"], ["Huge", "huge"]], "fit"],
	["columns", "Battle columns", "choice", [["Auto (fit the window)", 0], ["1", 1], ["2", 2], ["3", 3], ["4", 4], ["5", 5]], 0],
	["bar_columns", "Bars columns", "choice", [["1 column", 1], ["2 columns", 2]], 2],
	["bar_height", "Bar height in px (0 = fit; drag a bar's bottom edge to set it)", "int", [0, 900], 0],
	["free_snap", "Free layout snapping", "choice", [["Grid: 12 columns, no holes", "grid"], ["Edges: any width, no holes", "edges"], ["Off: anywhere", "off"]], "grid"],
	["free_overlap", "Free rooms may overlap (off: rooms slide out of the way)", "bool", null, false],
	["room_text_grow", "Room text grows with the room", "bool", null, true],
	["card_style", "Info card style", "choice", [["New (one design, your theme's colours)", "auto"], ["Classic (text)", "classic"], ["Comms link (always)", "codec"], ["Mail (always)", "mail"]], "auto"],
	["", "Heroes", "section"],
	["sprites", "Hero sprites", "bool", null, true],
	["anim_speed", "How fast heroes move while they stand, walk and rest", "choice", [["Calm", 0.4], ["Relaxed", 0.6], ["Lively", 1.0]], 0.6],
	["hero_art", "Character art", "choice", [["Originals (by Tonzoffun)", "tonzoffun"]], "tonzoffun"],
	["hero_attacker", "Attacker (edits)", "choice", HERO_CHOICES, "patch-knight"],
	["hero_ranger", "Ranger (reads and searches)", "choice", HERO_CHOICES, "ping"],
	["hero_healer", "Healer (tests, fixes, other allies)", "choice", HERO_CHOICES, "rubber-duck"],
	["hero_mage", "Mage (shell commands)", "choice", HERO_CHOICES, "voidcast"],
	["hero_summoner", "Summoner (agent calls)", "choice", HERO_CHOICES, "lady-latency"],
	["summon_art", "Summons in the fight", "choice", [["Originals (by Tonzoffun)", "tonzoffun"]], "tonzoffun"],
	["", "In the fight", "section"],
	["monster", "Monsters", "bool", null, true],
	["time_left", "Monster HP shows the time left (from how long that tab's fights usually take; it heals when a fight runs long)", "bool", null, true],
	["ring", "Lot-map ring in each room", "bool", null, true],
	["size_borders", "Border color by fight size", "bool", null, true],
	["banners", "ENCOUNTER / VICTORY banners", "bool", null, true],
	["navi", "Low-HP helper (a little light flies in at HP 50% and 20%)", "bool", null, true],
	["spawn_fx", "Monsters come through a Rift Gate", "bool", null, true],
	["gate_fx", "Gate rings: the party gates in on ENCOUNTER, summons warp in and out (off: they walk in)", "bool", null, true],
	["drain_fx", "Data Siphon when a monster falls (and a glitch when a tab hits an error)", "bool", null, true],
	["room_limits", "MP and weekly bars under HP in each battle", "bool", null, true],
	["shake", "Shake on a hit", "bool", null, true],
	["", "Resting and reports", "section"],
	["battle_report", "After-battle report (what the last fight cost: tokens, MP, week and HP)", "bool", null, true],
	["battle_grade", "Grade each fight (a letter and a remark; errors, tests and cost move the letter)", "bool", null, true],
	["cold_warn", "Warn when replying to a resting tab will be expensive (its cache went cold, so the whole chat is sent again)", "choice", [["Off", 0], ["From 50k tokens", 50], ["From 100k tokens", 100], ["From 200k tokens", 200]], 100],
	["cold_ping", "Say so at the top, and flash the taskbar once, 10 minutes before a big chat (200k tokens or more) goes cold", "bool", null, true],
	["idle_view", "Resting tabs show", "choice", [["Camp, then the HP circle", "both"], ["Camp only", "camp"], ["HP circle only", "hp"]], "both"],
	["camp_min", "Time at camp before the HP circle", "choice", [["5 minutes", 5], ["15 minutes", 15], ["30 minutes", 30], ["1 hour", 60], ["2 hours", 120]], 30],
	["campfire", "Campfire for resting tabs", "bool", null, true],
	["camp_sky", "Sky over the camp (follows your clock: dawn, day, dusk, stars and fireflies)", "bool", null, true],
	["", "ChatGPT rooms", "section"],
	["ai_rooms", "ChatGPT desktop chats as battle rooms (its Work/Codex chats; plain chats leave nothing on this PC to follow)", "bool", null, false],
	["ai_rooms_min", "Keep a finished ChatGPT room for (minutes; the newest one always stays for a week)", "int", [5, 2880], 720],
	["ai_exp", "ChatGPT's fights earn hero EXP (on since 2026-12-24)", "bool", null, true],
	["", "Home", "section"],
	["level_color", "Level and EXP bar color", "color", null, ""],
	["tile_color", "Number tiles color (warnings keep their red and yellow)", "color", null, ""],
	["ai_tiles", "Limit tiles for other AIs too (ChatGPT 5-hour and week, from Codex)", "bool", null, true],
	["bounties", "Spare MP bounties (small quests to do when a limit is about to refill with plenty left)", "bool", null, true],
	["", "Board page", "section"],
	["board_layout", "Board layout", "choice", [["Whose move, then the tab cards", "both"], ["Whose move only", "move"], ["By tab only", "tabs"]], "both"],
	["card_width", "Board card width", "choice", [["Narrow", 300], ["Normal", 370], ["Wide", 460]], 370],
	["board_legend", "Show the status effects legend", "bool", null, true],
	["", "Guild page", "section"],
	["rules", "How fast levels and loot come (loot changes from the next day's quests; nothing you have goes away)", "choice", [["Relaxed", "relaxed"], ["Normal", "normal"], ["Grindy", "grindy"]], "normal"],
	["forage", "Foraging (the party brings back 1 ingredient per 8 idle hours, 3 at most)", "bool", null, true],
	["craft_anim", "Crafting animations", "choice", [["Full", "full"], ["Quick (just the result)", "quick"], ["Instant (no animation)", "instant"]], "full"],
	["loot_personal", "More loot and dishes (Crab Pie, coin pouches)", "bool", null, true],
	["dice_limit", "Dice per roll (1 to 20)", "int", [1, 20], 10],
	["potion_fx", "Potion effect when you drink one", "choice", [["Round the whole window", "window"], ["In every battle room", "rooms"], ["Both", "both"]], "window"],
	["", "Radar page", "section"],
	["map_start", "Radar opens on", "choice", [["The world map", "world"], ["The busiest tab's ring", "ring"]], "world"],
	["feed_rows", "Rows under the map (fewer = bigger map)", "choice", [["None (map fills the page)", 0], ["8", 8], ["16", 16], ["24", 24]], 8],
	["", "Comms page", "section"],
	["ai_claude", "Claude's colour (its name tags, cards and chats)", "color", null, ""],
	["ai_chatgpt", "ChatGPT's colour (its name tags, cards and chats)", "color", null, ""],
	["dock_on", "Windows view (your real windows inside GRIND, with a sidebar to flip between them)", "bool", null, true],
	["dock_claude", "Sidebar: Claude windows", "bool", null, true],
	["dock_chatgpt", "Sidebar: ChatGPT windows", "bool", null, true],
	["dock_terminal", "Sidebar: terminals and command prompts", "bool", null, true],
	["dock_browser", "Sidebar: web browsers", "bool", null, false],
	["dock_game", "Sidebar: Godot and its games", "bool", null, false],
	["dock_other", "Sidebar: everything else (folders, notes, Discord…)", "bool", null, false],
	["review_auto", "Find things to review by itself (links and files named in each tab's last reply)", "bool", null, false],
	["", "Window", "section"],
	["mini_turns", "Mini: change layout by itself (List, Scene, Dock in turn. Waits while you use it or have a tab pinned)", "choice", [["Off", 0], ["Every 30 seconds", 30], ["Every minute", 60], ["Every 5 minutes", 300]], 0],
	["scene_turns", "Mini Scene: show each party in turn (tabs at work or waiting for you. Waits while you use it or have a tab pinned)", "choice", [["Off", 0], ["Every 10 seconds", 10], ["Every 20 seconds", 20], ["Every minute", 60]], 0],
	["guild_page", "Guild page (heroes, tools, loot, dice, kitchen)", "bool", null, true],
	["tavern_page", "Comms page (talk to your AIs, and the jobs they pass each other)", "bool", null, true],
	["comms_model", "Which Claude answers on the Comms page (bigger ones think harder and cost more)", "choice", [["Haiku (light)", "haiku"], ["Sonnet (balanced)", "sonnet"], ["Opus (deep)", "opus"]], "sonnet"],
	["start_page", "Open on page", "choice", [["Home", "home"], ["Battles", "battles"], ["Radar", "map"], ["Usage", "usage"], ["Board", "board"], ["Guild", "party"], ["Comms", "tavern"]], "home"],
	["scroll_speed", "Scroll speed", "choice", [["Slow", 90], ["Normal", 180], ["Fast", 300], ["Very fast", 480]], 180],
	["page_fx", "Page change animation", "choice", [["Wipe (sweeps across)", "wipe"], ["Gate (opens from the center)", "gate"], ["Fade", "fade"], ["Off", "off"]], "wipe"],
	["streamer", "Streamer mode (F8): hides tab and quest names, paths, messages and usage numbers from viewers", "bool", null, false],
	["on_top", "Keep the window on top", "bool", null, false],
	["", "Sound", "section"],
	["sound_on", "Sounds", "bool", null, true],
	["sound_volume", "Volume %", "int", [0, 100], 50],
	["sound_pack", "Sound pack", "choice", [["Original (made by the window)", "synth"], ["Personal (your own clips)", "personal"]], "synth"],
	["sound_moves", "Battle moves (only the busiest tab, or the one picked in mini Scene)", "bool", null, true],
	["sound_big", "Big moments from every tab (encounter, victory, level up, restored)", "bool", null, true],
	["sound_needs", "Needs-you ping (again at 5 min, more urgent at 15)", "bool", null, true],
	["sound_ui", "Clicks when you flip pages or switch mini mode", "bool", null, true],
	["sound_ambience", "Campfire crackle while a tab rests at camp", "bool", null, false],
	["", "Limits", "section"],
	["mp_reserve", "MP reserve %", "int", [0, 50], 10],
	["wk_reserve", "Weekly reserve %", "int", [0, 50], 20],
	["gpt_mp_reserve", "ChatGPT 5-hour reserve %", "int", [0, 50], 10],
	["gpt_wk_reserve", "ChatGPT weekly reserve %", "int", [0, 50], 20],
	["cache_ttl", "Prompt cache minutes", "int", [5, 120], 60],
	["", "Add reset credits (claude.ai: Settings > Usage > Limit resets)", "credit_add", null, null],
	["", "Data", "section"],
	["claude_folder", "Claude folder (blank = CLAUDE_CONFIG_DIR, else ~/.claude)", "text", null, ""],
	["track_codex", "Track ChatGPT limits (read from Codex's session logs and may ask Codex's account service)", "bool", null, false],
	["codex_folder", "Codex folder (blank = CODEX_HOME, else ~/.codex)", "text", null, ""],
	["quest_log_folder", "Quest Log folder (blank = Desktop/Claude/Quest Log)", "text", null, ""],
	["handoff_folder", "Hand-off folder for Comms (blank = every project in Documents/ChatGPT)", "text", null, ""],
	["tips", "Tips in the corner while you explore (the guide is in Comms, under To review)", "bool", null, true],
	["update_check", "Look for AI updates once a day, and say on Home when one changed something GRIND uses (asks npm and GitHub for version numbers)", "bool", null, false],
	["user_name", "What the AIs on Comms call you (blank = no name)", "text", null, ""],
	["crew_projects", "More projects for Comms > Crew (Name=folder; Name=folder)", "text", null, ""],
	["mods_folder", "Folders of game mods for the Armory, one mod per subfolder (a;b). A \"mods\" folder inside a tab's own folder is found by itself", "text", null, ""],
	["themes_folder", "Themes folder (blank = the window's own)", "text", null, ""],
	["board_file", "Hub board file (blank = Desktop/Claude/Hub, or GRIND's own quest list when there is none)", "text", null, ""],
	["tab_quest_map", "Tab names on the Hub board (tab=board; tab=board)", "text", null, ""],
]

## Boxes are wider than tall; each step is clearly bigger than the last.
const ROOM_SIZES := {"small": Vector2(330, 230), "medium": Vector2(460, 300), "large": Vector2(600, 360), "huge": Vector2(760, 440)}
const BAR_HEIGHTS := {"small": 150.0, "medium": 190.0, "large": 240.0, "huge": 300.0}
const PAGE_NAMES := {"home": "Home", "battles": "Battles", "map": "Radar", "usage": "Usage", "board": "Board", "party": "Guild", "tavern": "Comms", "settings": "Settings"}
## Not on the Settings list; changed by dragging the page buttons.
const HIDDEN := {"engine_ok": false, "engine_try": false, "render3d_auto": false, "render3d_own": false, "text_steps": 2, "wardrobe": {}, "crew_opts": {}, "updates_seen": "", "tips_seen": [], "dock_names": [], "page_order": ["home", "battles", "map", "usage", "board", "party", "tavern", "settings"], "room_order": [], "mini_style": "list", "guild_tab": "party", "dock_all": false, "dock_last": [], "preview_min": false, "mon_skin": {}, "rebirths": [], "rules_log": [], "mini_spots": {}, "comms_split": 0, "free_rooms": {}, "free_v2": {}, "dash_home": {}, "dash_usage": {}, "dash_board": {}, "dash_guild": {}, "dash_tavern": {}}
## Older saves used other text sizes; map them onto the new steps.
const OLD_TEXT := {0.9: 1.0, 1.0: 1.2, 1.15: 1.4, 1.3: 1.7, 1.5: 2.0}

static var data: Dictionary = {}

## The demo ("GRIND demo", --demo) reads and saves nothing of yours (2026-12-27, after an outside review found it listing real
## hand-off notes). Not by guarding each reader, which misses the next one, but here: every saved file goes through at() and
## every folder outside through folder(), and in the demo both lead to a place that doesn't exist. test_demo.gd plants
## markers in all of them and looks for them on every page.
static var demo: bool = "--demo" in OS.get_cmdline_user_args()
const NOWHERE := "user://the-demo-reads-nothing"


static func at(path: String) -> String:
	return NOWHERE + "/" + path.trim_prefix("user://") if demo else path


static func folder(path: String) -> String:
	return "the-demo-reads-nothing" if demo else path   # no real folder: a full path would show your Windows name in a recording


## The only doors out of GRIND: opening a file or web page, showing a file in Explorer, starting a program. The break-it tests
## lock them (GRIND_SEALED=1), because a random click once opened a real browser (2026-12-27). The demo opens web pages you click
## and nothing else.
static var sealed: bool = OS.get_environment("GRIND_SEALED") == "1"


static func _shut(what: String, target: String) -> bool:
	if sealed:
		print("DOOR ", what, " ", target.left(160))
	return sealed or demo and not (what == "open" and target.begins_with("https://"))


## Deliberately local only. Reject explicit UNC/device paths, schemes, ADS and control characters.
## This is a lexical guard; mapped drives, reparse points and document handlers still need isolation tests.
static func local_ref(target: String) -> bool:
	var p := target.replace("\\", "/")
	for c in p:
		if c.unicode_at(0) < 32:
			return false
	if p.begins_with("//") or p.begins_with("/"):
		return false
	if p.begins_with("res://") or p.begins_with("user://"):
		return not p.substr(p.find(":") + 3).contains(":")
	if p.contains(":"):
		return RegEx.create_from_string("^[A-Za-z]:/[^:]*$").search(p) != null
	return true


static func local_absolute(target: String) -> bool:
	return local_ref(target) and RegEx.create_from_string("^[A-Za-z]:/").search(target.replace("\\", "/")) != null


static func web_link(target: String) -> bool:
	if not (target.begins_with("https://") or target.begins_with("http://")) or target.contains("\\"):
		return false
	for c in target:
		if c.unicode_at(0) <= 32:
			return false
	return not target.get_slice("://", 1).get_slice("/", 0).get_slice("?", 0).get_slice("#", 0).is_empty()


const DOCUMENT_EXT := ["html", "htm", "md", "txt", "pdf", "docx", "xlsx", "pptx", "csv", "mp4", "webm", "mov", "mp3", "wav", "gif", "svg", "png", "jpg", "jpeg", "webp", "bmp"]
static func open(target: String) -> void:
	if web_link(target) or (local_absolute(target) and (DirAccess.dir_exists_absolute(target) or target.get_extension().to_lower() in DOCUMENT_EXT)):
		if not _shut("open", target):
			OS.shell_open(target)
	elif local_absolute(target):
		reveal(target)


static func mail_subject(subject: String) -> void:
	var target := "mailto:?subject=" + subject.uri_encode()
	if not _shut("open", target):
		OS.shell_open(target)


static func reveal(path: String) -> void:
	if local_absolute(path) and not _shut("reveal", path):
		OS.shell_show_in_file_manager(path)


## The new process's number, or -1 when it didn't start.
static func launch(exe: String, args: PackedStringArray, console := false) -> int:
	return -1 if _shut("start", exe + " " + " ".join(args)) else OS.create_process(exe, args, console)


## Documents, asked from Windows itself (it isn't always in the home folder).
static func documents() -> String:
	if sealed and OS.has_environment("DEMO_HOME"):
		return folder(OS.get_environment("DEMO_HOME").path_join("Documents"))
	return folder(OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).replace("\\", "/"))

## Settings used to hold one reset credit (reset_credit + reset_credit_expires, until 2026-11-30). The credits now
## live in resets.json; main.gd moves this one over the first time it loads them.
static var legacy_credit: Dictionary = {}
static var _fonts: Dictionary = {}


static func defaults() -> Dictionary:
	var d := HIDDEN.duplicate(true)
	for row in SCHEMA:
		if row[0] != "":  # sections and the reset-credit adder hold no setting
			d[row[0]] = row[4]
	return d


## The rules in force on a day: [[from which date, rules], ...] is kept so old quests keep the loot they gave.
static func rules_on(date: String) -> String:
	var r := "normal"
	for x in data.get("rules_log", []):
		if x is Array and x.size() == 2 and date > str(x[0]):
			r = str(x[1])
	return r


static func curve(total: int) -> Dictionary:
	var c: Array = {"relaxed": [60, 15], "grindy": [160, 40]}.get(str(data.get("rules", "normal")), [100, 25])
	var rest := total
	var level := 1
	if total > 100000:   # jump close to the level first: a damaged save with 10^18 EXP counted for 25 seconds (chaos seed 5700)
		var b: float = c[0] - c[1] / 2.0
		var n := maxi(0, int((sqrt(b * b + 2.0 * c[1] * total) - b) / c[1]) - 2)
		rest -= n * c[0] + c[1] * (n * (n - 1) / 2)
		level += n
	while rest >= c[0] + c[1] * (level - 1):
		rest -= c[0] + c[1] * (level - 1)
		level += 1
	return {"level": level, "into": rest, "need": c[0] + c[1] * (level - 1)}


## Rebirth: from REBIRTH_AT your level can start over with a star and a title, and what you earn after it
## counts 5% more per star. Total EXP, loot and Workshop tokens never go down ("life" is the level without rebirths).
const REBIRTH_AT := 50
const TITLES := ["New Game Plus", "Twice-Forged", "Third Save File", "The Unpatched", "Legacy Code"]


static func reborn(total: int) -> Dictionary:
	var rb: Array = (data.get("rebirths", []) as Array).filter(func(x): return x is Dictionary and (x.get("at") is float or x.get("at") is int) and int(x["at"]) <= total)
	var from := 0 if rb.is_empty() else int(rb[-1]["at"])
	var c := curve(int((total - from) * (1.0 + 0.05 * rb.size())))
	c["total"] = total
	c["stars"] = rb.size()
	c["title"] = "" if rb.is_empty() else TITLES[mini(rb.size(), TITLES.size()) - 1]
	c["life"] = curve(total)["level"]
	return c


static var first_run := false   # no settings file yet: main.gd offers the tour


static func load_cfg() -> void:
	data = defaults()
	var parsed: Variant = preload("res://savefile.gd").read(PATH)
	first_run = not (parsed is Dictionary)   # also when the file is there but can't be read, with no good copy: ask again, never assume a yes
	if parsed != null:
		if parsed is Dictionary:
			for k in parsed:
				if data.has(k) and _sound(k, parsed[k]):
					data[k] = parsed[k]
			var Sh := preload("res://shape.gd")
			for k in data:   # layouts: keep the panels that make sense
				if str(k).begins_with("dash_") or k == "free_v2":
					var keep := {}
					for id in data[k]:
						if data[k][id] is Dictionary:
							keep[id] = Sh.file(data[k][id], Sh.ROOM if k == "free_v2" else Sh.PANEL)
						elif str(id).begins_with("_") and data[k][id] is bool:
							keep[id] = data[k][id]
					data[k] = keep
			var old_kind := str(parsed.get("reset_credit", "none"))
			if old_kind in ["full", "weekly", "session"]:
				legacy_credit = {"kind": old_kind, "expires": str(parsed.get("reset_credit_expires", ""))}
	# A preset picked before "frames while you do something else" existed keeps its name and gets its value (the rest is checked by main.gd)
	if parsed is Dictionary and not parsed.has("idle_fps") and str(data["preset"]) == "eco":
		data["idle_fps"] = 15
	var ts := float(data.get("text_size", 1.4))
	# Only a save from before the new steps: Small is 1.0 now, and came back as Normal after every start (2026-12-28)
	for old in OLD_TEXT if parsed is Dictionary and not parsed.has("text_steps") else {}:
		if is_equal_approx(ts, float(old)):
			data["text_size"] = OLD_TEXT[old]
	# A saved page order must hold every page exactly once; pages added since it was saved go before the last one
	var order: Array = data.get("page_order", [])
	var want: Array = HIDDEN["page_order"]
	if order.size() > 1 and order.size() < want.size() and order.all(func(x): return x in want):
		order = order.duplicate()
		for p in want:
			if not p in order:
				order.insert(order.size() - 1, p)
		data["page_order"] = order
	if order.size() != want.size() or want.any(func(x): return not x in order):
		data["page_order"] = want.duplicate()


## A saved value this version can use: the right type, and one of the choices where there are choices.
static func _sound(key: String, v: Variant) -> bool:
	var Sh := preload("res://shape.gd")
	for row in SCHEMA:
		if row[0] != key:
			continue
		if row[2] == "choice":
			return (v is String and v.begins_with("file:")) or (row[3] as Array).any(func(o): return Sh.ok(v, o[1]) and (v == o[1] or (o[1] is float and is_equal_approx(float(v), o[1])))) or key == "text_size" and Sh.ok(v, 0.0)
		if row[2] == "int":
			return Sh.ok(v, 0.0) and float(v) >= row[3][0] and float(v) <= row[3][1]
		return Sh.ok(v, row[4])
	return Sh.ok(v, HIDDEN.get(key))


static var read_only := false  # test runs (--layout=...) never write your settings


## A kind of movement is on: its own setting, unless Calm mode is.
static func moving(key: String) -> bool:
	return bool(data.get(key, true)) and not bool(data.get("calm", false))


## How fast sprites loop (1 = the old speed, which looked hasted: user 2026-12-24).
static func pace() -> float:
	return float(data.get("anim_speed", 0.6))


static var hold := false   # the first-run wizard is still open: save when it's done


static func save_cfg() -> void:
	if read_only or hold:
		return
	preload("res://savefile.gd").write(PATH, JSON.stringify(data, "  "))


static func scale() -> float:
	return float(data.get("text_size", 1.15))


static func fs(n: float) -> int:
	return maxi(8, int(round(n * scale() * font_boost())))


static func high() -> bool:
	return data.get("contrast", "high") == "high"


## The dim text color: brighter under high contrast.
static func dim_hex() -> String:
	return "B4BBCB" if high() else "8A8F9C"


static func dim_alpha() -> float:
	return 0.7 if high() else 0.4


static func _load_font(file: String) -> Font:
	if _fonts.has(file):
		return _fonts[file]
	var f: Font = ThemeDB.fallback_font
	var path := file if (file.contains(":") or file.begins_with("/")) else "res://fonts/" + file
	if FileAccess.file_exists(path):
		var ff := FontFile.new()
		if ff.load_dynamic_font(path) == OK:
			f = ff
	elif ResourceLoader.exists(path):
		var lf: Variant = load(path)   # exported: the font was imported
		if lf is Font:
			f = lf
	_fonts[file] = f
	return f


## Built-in fonts: id -> [regular file, bold file or "" (bold is drawn heavier), size boost].
## All are SIL Open Font License; the license texts are in fonts/.
const FONTS := {
	"readable": ["AtkinsonHyperlegible-Regular.ttf", "AtkinsonHyperlegible-Bold.ttf", 1.0],
	"inter": ["Inter.ttf", "", 0.95],
	"nunito": ["Nunito.ttf", "", 1.0],
	"rajdhani": ["Rajdhani-Medium.ttf", "Rajdhani-Bold.ttf", 1.12],
	"cinzel": ["Cinzel.ttf", "", 0.95],
	"exo": ["Exo2.ttf", "", 1.0],
	"mincho": ["ShipporiMincho-Bold.ttf", "", 1.0],
	"techmono": ["ShareTechMono-Regular.ttf", "", 1.0],
	"retro": ["VT323-Regular.ttf", "", 1.3],
	"pixel": ["Silkscreen-Regular.ttf", "", 1.0],
}


## A font by id, or "file:<path>" for a theme's own font file.
static func _font_by(id: String) -> Font:
	if id.begins_with("file:"):
		return _load_font(id.substr(5))
	if FONTS.has(id):
		return _load_font(FONTS[id][0])
	return ThemeDB.fallback_font


static func font() -> Font:
	return _font_by(str(data.get("font", "readable")))


static func bold_font() -> Font:
	var id := str(data.get("font", "readable"))
	if FONTS.has(id) and str(FONTS[id][1]) != "":
		return _load_font(FONTS[id][1])
	var key := "bold:" + id
	if not _fonts.has(key):
		var fv := FontVariation.new()
		fv.base_font = font()
		fv.variation_embolden = 0.7
		_fonts[key] = fv
	return _fonts[key]


static func heading_font() -> Font:
	var id := str(data.get("heading_font", "pixel"))
	if id == "same":
		return font()
	return _font_by(id)


## Some fonts draw small for their point size (VT323 most of all); this evens them out.
static func font_boost() -> float:
	var id := str(data.get("font", ""))
	return float(FONTS[id][2]) if FONTS.has(id) else 1.0
