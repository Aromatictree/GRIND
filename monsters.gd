extends RefCounted
## Monsters named after the task (A-12, 2026-11-23; names redone 2026-12-03: "Blob" and "Golem of Seven-track
## build" were "just awful", user). The prompt's verbs pick a species (fix -> a bug, test -> a gremlin, ...); the
## words of the prompt and the tab's quest pick a theme, and the theme gives an adjective ("Reverb", "Overclocked",
## "Uncharted"). Raw task words are never pasted into the name. The fight size sets the rank:
##   solo  "Reverb Golem"      party  "Dire Reverb Golem"      boss  "Vorgath the Reverb Golem"
## With no theme or no verb, generic adjectives and species are the fallback, so nothing is ever a plain "Blob".
## Picks are seeded by the prompt and quest, so a monster keeps its name for the whole fight.
## Original names only (the release plan: nothing borrowed from other games; a personal pack can add more later).

## The species of the earliest matching verb in the prompt wins (ties go to the first in this list).
## "names": the nouns it can be called, picked by the seed.
const SPECIES := [
	{"id": "crystal", "name": "Save Crystal", "color": "6FE3E8", "about": "a save point: Gate in or Gate out",
		"words": ["gate", "savepoint", "loadpoint", "handoff", "checkpoint"],
		"names": ["Save Crystal", "Memory Shard", "Waypoint Sentinel", "Log Keeper", "Rune Shard"]},
	{"id": "bug", "name": "Bug", "color": "E0533A", "about": "a broken thing to fix",
		"words": ["fix", "bug", "error", "crash", "broke", "wrong", "issue", "glitch", "fail", "garbl", "missing"],
		"names": ["Glitchmite", "Byte Beetle", "Crashwing", "Error Imp", "Fault Crawler", "Snag Spider"]},
	{"id": "gremlin", "name": "Gremlin", "color": "C7D44A", "about": "a test, check or audit",
		"words": ["test", "check", "verify", "audit", "review", "measure", "cpu", "benchmark"],
		"names": ["Gremlin", "Checkling", "Audit Imp", "Probe Sprite", "Nitpick Goblin"]},
	{"id": "gate", "name": "Gatekeeper", "color": "7C93B8", "about": "a launch, run or install",
		"words": ["run", "launch", "open", "restart", "reopen", "install", "boot"],
		"names": ["Gatekeeper", "Bootwarden", "Portal Hound", "Launch Drake", "Threshold Knight"]},
	{"id": "wisp", "name": "Riddle Wisp", "color": "7FB2FF", "about": "research or a question",
		"words": ["research", "compare", "find", "search", "look", "why", "what", "how", "explore", "explain", "where"],
		"names": ["Riddle Wisp", "Lore Wisp", "Question Moth", "Seeker Shade", "Rumor Owl"]},
	{"id": "scroll", "name": "Scroll Mimic", "color": "D9C59A", "about": "writing: a doc, note or post",
		"words": ["write", "doc", "note", "readme", "draft", "post", "summar", "letter", "list", "plan", "npc"],
		"names": ["Scroll Mimic", "Ink Wraith", "Quill Fiend", "Tome Mimic", "Parchment Golem"]},
	{"id": "slime", "name": "Clutter Slime", "color": "9A6BFF", "about": "sorting, moving or cleanup",
		"words": ["rename", "move", "organiz", "clean", "sort", "merge", "tidy", "delete", "backup"],
		"names": ["Clutter Slime", "Hoard Ooze", "Dust Slime", "Pile Gobbler", "Junk Jelly"]},
	{"id": "golem", "name": "Golem", "color": "C08552", "about": "something to build",
		"words": ["build", "add", "make", "create", "implement", "start", "design", "animat", "next", "improve", "update"],
		"names": ["Golem", "Forge Golem", "Brick Brute", "Scaffold Titan", "Anvil Troll"]},
]
## No verb matched: a generic species (the colour stays the default's).
const DEFAULT := {"id": "blob", "name": "Wanderer", "color": "4FC3A1", "about": "a task", "words": [],
	"names": ["Wandering Shade", "Kobold", "Moss Imp", "Cave Goblin", "Marsh Slime", "Lurker", "Hobgoblin", "Bog Wight"]}

## Themes: word stems in the prompt or the quest -> adjectives. The first theme with the most hits wins.
const THEMES := [
	["sound", ["sound", "audio", "track", "obs", "record", "stream", "voice", "music", "sfx", "mic", "volume", "spotify", "webcam"],
		["Reverb", "Static", "Echoing", "Humming", "Feedback", "Muffled"]],
	["art", ["sprite", "art", "image", "png", "pixel", "icon", "colou", "color", "theme", "font", "draw", "animat", "shader", "visual", "look"],
		["Pixel", "Prismatic", "Painted", "Shimmering", "Inkblot", "Palette"]],
	["files", ["file", "folder", "download", "picture", "onedrive", "disk", "zip", "desktop", "duplicate", "vault"],
		["Hoarding", "Dusty", "Archive", "Cluttered", "Forgotten", "Misfiled"]],
	["hardware", ["cpu", "gpu", "psu", "driver", "monitor", "ram", "ups", "cable", "hdmi", "bios", "fan", "thermal", "power", "freeze"],
		["Overclocked", "Silicon", "Overheated", "Voltage", "Brownout", "Thermal"]],
	["code", ["godot", "script", "code", "scene", "node", "function", "mod", "plugin", "hook", "json", "regex", "selftest", "commit", "git"],
		["Recursive", "Null", "Looping", "Compiled", "Stacked", "Off-by-One"]],
	["dnd", ["d&d", "dnd", "spell", "character", "sheet", "campaign", "session", "roll20", "dice", "class", "race", "subclass", "sourcebook", "homebrew", "mace"],
		["Arcane", "Dungeon", "Tabletop", "Rune-Etched", "Critical", "Natural-One"]],
	["ui", ["page", "panel", "button", "menu", "settings", "layout", "window", "mini", "tab", "tile", "legend", "scroll"],
		["Misaligned", "Flickering", "Clipped", "Overlapping", "Pane", "Tooltip"]],
	["usage", ["usage", "limit", "credit", "token", "cache", "weekly", "reset", "pace", "quota"],
		["Hungry", "Draining", "Mana-Starved", "Ticking", "Overdrawn"]],
	["quest", ["quest", "hub", "board", "exp", "level", "loot", "craft", "guild", "reward"],
		["Questing", "Ledger", "Guildbound", "Bounty", "Treasure"]],
	["web", ["github", "web", "site", "chrome", "browser", "api", "url", "link", "online", "gmail", "chatgpt", "pin"],
		["Webbed", "Linkbound", "Phishing", "Tangled", "Cached"]],
	["writing", ["doc", "note", "obsidian", "readme", "write", "guide", "letter", "draft", "summary", "handoff"],
		["Scribbling", "Footnote", "Margin", "Ink-Stained", "Run-On"]],
	["paper", ["job", "resume", "résumé", "application", "price", "buy", "purchase", "money", "license", "legal", "warranty"],
		["Bureaucratic", "Paperwork", "Coin-Hungry", "Red-Tape", "Notarized"]],
	["maps", ["map", "dungeondraft", "wonderdraft", "castle", "world", "terrain", "door", "wall", "token"],
		["Uncharted", "Cartographer's", "Wild", "Terrain", "Gridlocked"]],
	["games", ["game", "noita", "ps4", "emulator", "coop", "co-op", "steam", "switch", "minecraft", "playtest", "mimic"],
		["Respawning", "Speedrunning", "Co-op", "Lag-Spiked", "Save-Scumming"]],
]
## No theme matched.
const GENERIC := ["Restless", "Feral", "Hollow", "Grumbling", "Sly", "Murky", "Twitching", "Lurking", "Ornery", "Moss-Covered", "Wandering", "Sulking"]
## A party-sized fight's monster gets a rank word.
const RANKS := ["Dire", "Greater", "Elder", "Hulking", "Savage"]
## A boss gets a name: a start, a middle and an ending.
const SYL_A := ["Vor", "Gra", "Zul", "Mor", "Kra", "Thal", "Skor", "Bal", "Xer", "Dro", "Nyx", "Vel", "Ur", "Gor", "Sel"]
const SYL_B := ["a", "o", "u", "e", "i", "ae", "y"]
const SYL_C := ["gath", "rak", "mox", "zul", "nir", "dros", "thar", "vex", "gorn", "lith", "rok", "sha"]

const DETERMINERS := ["the", "my", "our", "your", "this", "that", "a", "an", "these", "those", "some"]

## Tonzoffun's original monsters (delivered 2026-12-11), three per fight size. With Character art = Originals the
## species noun and the sprite sheet come from here (seeded, so a fight keeps its monster); the verb still sets
## what the fight is "about". Sheets: sprites/tonzoffun/<id>.png, rows idle 4 · hit 2 · defeat 6 · attack 4, facing left.
## 2026-12-25 (v2): Cache Rat replaced Null Pointer, Legacy replaced Merge Conflict.
const ORIGINALS := {
	"solo": [["glitchmite", "Glitchmite", "FF4FB0"], ["cache-rat", "Cache Rat", "B08A78"], ["off-by-one", "Off-by-One", "5FE08A"]],
	"party": [["memory-leak", "Memory Leak", "A06BE0"], ["race-condition", "Race Condition", "E0533A"], ["spaghetti-hydra", "Spaghetti Hydra", "E0B060"]],
	"boss": [["infinite-loop", "Infinite Loop", "9A6BFF"], ["legacy", "Legacy", "D08A3C"], ["blue-screen-wraith", "Blue Screen Wraith", "4F86F7"]],
}
## Names with a story. A small monster has a name of its
## own ("Crumbs the Cache Rat"), a middle one a deed ("Memory Leak, Drinker of Buckets"), a boss both ("Old Faithful,
## the Legacy Nobody Unplugs"). About half the time a middle one or a boss is named after what the work is about.
const OWN := {
	"glitchmite": ["Blip", "Fizz", "Twitch", "Snag", "Zapkin", "Hiccup", "Static Steve", "Kernel", "Pixel Pete", "Skitter"],
	"cache-rat": ["Crumbs", "Old Stale", "Gnaw", "Mister Hoard", "Scabby Pat", "Leftovers", "Moldy Joe", "Nibbles", "Third Copy", "Whiskerless Will"],
	"off-by-one": ["Almost", "Nearly", "One-Too-Many", "Shorty", "Plus-One", "Miscount Molly", "Close Enough", "The Extra Guest", "Fencepost", "Zeroth"],
	"memory-leak": ["Drinker of Buckets", "Who Never Gives Back", "the Slow Swelling", "Keeper of Lost Keys", "the Unforgetting", "Bloat of the Lower Deep", "Swallower of Afternoons"],
	"race-condition": ["Two Heads, No Plan", "the Photo Finish", "First and Also First", "the Quarrel at the Door", "Who Arrived Before It Left", "Winner of the Wrong Race"],
	"spaghetti-hydra": ["the Knot That Bites", "Nine Necks, One Bug", "Al Dente Terror", "the Untangled Never", "Mother of Loose Ends", "Whose Tail Is a Head"],
	"infinite-loop": ["the Loop That Ate Its Ending", "the Loop of One More Try", "Who Begins Where It Ends", "the Last Lap, Again", "the Wheel Without a Brake"],
	"legacy": ["the Legacy Nobody Unplugs", "Load-Bearing Since Forever", "Whom No Manual Remembers", "Keeper of the Last Fax", "Older Than Its Own Warranty", "Held Up by One Comment"],
	"blue-screen-wraith": ["Who Collects Unsaved Work", "the Sad Face at the End", "Your Work Was Not Saved", "the Cold Blue Hour", "Haunter of the Nearly Done"],
}
const BOSS_NAME := {"infinite-loop": ["Ourobyte", "Everturn", "Rondo", "Recursa", "Old Roundabout"], "legacy": ["Old Faithful", "Granduke Cobol", "Mainframe Maude", "Rustmother", "The Incumbent"],
	"blue-screen-wraith": ["Fatalis Blue", "Lady Stopcode", "Hexameron", "The Pale Halt", "Dumpwraith"]}
const DEEDS := {"sound": ["of the Muted Mic", "Who Hums Off-Key"], "art": ["of the Missing Pixel", "Painter of Wrong Colours"], "files": ["of the Final_Final_v7", "Sleeper in the Downloads"],
	"hardware": ["of the Screaming Fan", "Who Warms the Room"], "code": ["of the Lost Semicolon", "Breaker of Builds"], "dnd": ["Roller of Natural Ones", "of the Forgotten Rule"],
	"ui": ["of the Misplaced Button", "Who Hides Behind the Panel"], "usage": ["Devourer of Tokens", "of the Empty Purse"], "quest": ["of the Unfinished Quest", "Stealer of EXP"],
	"web": ["of the Dead Link", "Keeper of Expired Cookies"], "writing": ["of the Blank Page", "Eater of First Drafts"], "paper": ["of the Ninth Form", "Who Needs Two Signatures"],
	"maps": ["of the Unmapped Corner", "Who Moved the Door"], "games": ["of the Second Phase", "Who Pauses for No One"]}
const LookM := preload("res://skin.gd")

static var _cache := {}
## A replay's monster: prompt "replay:<start>" -> the name kept in that fight's report.
static var fixed := {}


## {name, species, color: Color, about, theme} for a prompt, the tab's quest name and the fight size
## ("solo", "party", "boss"; "" counts as solo).
static func for_prompt(text: String, quest_name := "", fight := "") -> Dictionary:
	var tonzoffun := LookM.originals()
	if fixed.has(text):
		var fa := art_of(fixed[text]) if tonzoffun else ""
		var fc := Color(str(DEFAULT["color"]))
		for fs in ORIGINALS:
			for fm in ORIGINALS[fs]:
				if fm[0] == fa:
					fc = Color(str(fm[2]))
		return {"name": fixed[text], "species": fixed[text], "color": fc, "about": "a fight from before", "theme": "", "topic": "", "art": fa}
	var ck := text + "\u0001" + quest_name + "\u0001" + fight + ("\u0001n" if tonzoffun else "")
	if _cache.has(ck):
		return _cache[ck]
	var words := _words(text.substr(0, 400))
	# Species: the earliest verb in the prompt
	var sp: Dictionary = DEFAULT
	for w in words:
		for s in SPECIES:
			if _starts(w, s["words"]):
				sp = s
				break
		if sp != DEFAULT:
			break
	# Theme: the prompt's words count double, the quest's once
	var hits := {}
	for w in words:
		_theme_hits(w, hits, 2)
	for w in _words(quest_name):
		_theme_hits(w, hits, 1)
	var theme := ""
	var best := 0
	for th in THEMES:
		var n := int(hits.get(th[0], 0))
		if n > best:
			best = n
			theme = str(th[0])
	var seed_key := text.substr(0, 400) + "|" + quest_name
	var adjs: Array = GENERIC
	for th in THEMES:
		if str(th[0]) == theme:
			adjs = th[2]
	var adj: String = adjs[_pick(seed_key + "|adj", adjs.size())]
	var noun: String = sp["names"][_pick(seed_key + "|noun", (sp["names"] as Array).size())]
	var color := Color(str(sp["color"]))
	var art := ""
	if tonzoffun:
		var pool: Array = ORIGINALS.get(fight if fight in ORIGINALS else "solo")
		var m: Array = pool[_pick(seed_key + "|tonzoffun", pool.size())]
		art = str(m[0])
		noun = str(m[1])
		color = Color(str(m[2]))
	var nm := adj + " " + noun
	if tonzoffun and OWN.has(art):
		var own: Array = OWN[art]
		var it: String = own[_pick(seed_key + "|own", own.size())]
		if DEEDS.has(theme) and fight in ["party", "boss"] and _pick(seed_key + "|deed", 2) == 0:
			it = DEEDS[theme][_pick(seed_key + "|which", (DEEDS[theme] as Array).size())]
		if fight == "boss":
			var bn: Array = BOSS_NAME[art]
			nm = "%s%s%s" % [bn[_pick(seed_key + "|a", bn.size())], " " if it.begins_with("of ") else ", ", it]
		elif fight == "party":
			nm = "%s%s%s" % [noun, " " if it.begins_with("of ") else ", ", it]
		else:
			nm = "%s the %s" % [it.trim_prefix("The "), noun]
	elif fight == "party":
		nm = str(RANKS[_pick(seed_key + "|rank", RANKS.size())]) + " " + nm
	elif fight == "boss":
		nm = boss_name(seed_key) + " the " + nm
	var out := {"name": nm, "species": noun, "color": color, "about": sp["about"], "theme": theme, "topic": adj, "art": art}
	if _cache.size() > 300:
		_cache.clear()
	_cache[ck] = out
	return out


## Whose portrait goes with a name kept in an old report, "" when unknown.
static func art_of(name: String) -> String:
	for fs in ORIGINALS:
		for m in ORIGINALS[fs]:
			if name.contains(str(m[1])):
				return str(m[0])
	for id in OWN:
		for bn in BOSS_NAME.get(id, []):
			if name.begins_with(str(bn) + ",") or name.begins_with(str(bn) + " of "):
				return id
	return {"Null Pointer": "cache-rat", "Merge Conflict": "legacy"}.get(" ".join(name.split(" ").slice(-2)), "")


## A boss's own name, e.g. "Vorgath", "Xenir", "Thaldros".
static func boss_name(seed_key: String) -> String:
	return str(SYL_A[_pick(seed_key + "|a", SYL_A.size())]) + str(SYL_B[_pick(seed_key + "|b", SYL_B.size())]) + str(SYL_C[_pick(seed_key + "|c", SYL_C.size())])


static func _pick(key: String, n: int) -> int:
	var g := RandomNumberGenerator.new()
	g.seed = key.hash()
	return g.randi_range(0, n - 1)


static func _words(text: String) -> Array:
	var out: Array = []
	var cur := ""
	for ch in (text + " "):
		if ch.to_lower() != ch.to_upper() or (ch >= "0" and ch <= "9") or ch in ["'", "&", "-"]:
			cur += ch
		elif cur != "":
			out.append(cur.to_lower())
			cur = ""
	return out


static func _theme_hits(w: String, hits: Dictionary, add: int) -> void:
	if w.length() < 2 or w in DETERMINERS:
		return
	for th in THEMES:
		for stem in th[1]:
			# Short stems (obs, mic, ram, ups, pin) must match the whole word; longer ones may start it
			if (str(stem).length() <= 3 and w == stem) or (str(stem).length() > 3 and w.begins_with(stem)):
				hits[th[0]] = int(hits.get(th[0], 0)) + add
				return


static func _starts(w: String, keys: Array) -> bool:
	for k in keys:
		if w.begins_with(k):
			return true
	return false
