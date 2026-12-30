extends "res://dash.gd"
## Guild page (was "Party"; built 2026-12-03 from the decisions of 2026-12-02): movable panels (dash.gd).
##   The party       Claude's level, then each hero idling with its level, EXP bar and what earns it.
##   Sprites in use  one slot per hero sprite: a thumbnail, where it loads from (built-in or the theme's file),
##                   the sheet size check, and which allies borrow it. Handy when importing or swapping sprites.
##   Loot shelf      what the cleared quests dropped, by rarity, minus what crafting used; the latest drops.
##   Crafting        dice (a mold + Dice Resin + one pigment; bigger dice cost more, see COST) and Healing Potions
##                   (Red Mushroom + Healing Herb). Molds drop from quests, are used up, and 3 fuse into the next
##                   size up. A new die's first roll pays a bonus (bonus_for). Show only: nothing touches real usage.
##   Dice table      towers, trays or an open table that roll your dice in 3D (towerview.gd); Pop out covers the
##                   whole app window (diceoverlay.gd).
##   Dice tray       every die you've made (and any Gold d20 you found); click one to roll it.
## Loot is rolled from the Hub board's cleared quests, the same every time (seeded by tab, ID and date), so it
## needs no save; only what crafting used and made is saved, in user://guild.json.

signal changed   # crafting changed the shelf
## Sprites in use: a hero picked from the name's drop-down. main.gd saves it like a setting.
signal look_closer(id: String)   # a close-up (lookcloser.gd)
signal hero_set(key: String, value: String)
var _pick_rects := {}   # slot -> the clickable name (with its ▾) on the Sprites in use card
var _pick_menu: PopupMenu
var _pick_slot := ""

const TowerView := preload("res://towerview.gd")
const Work := preload("res://workshop.gd")   # Quick Craft, loot pack and treats: the rules
const Pack := preload("res://packreveal.gd")
static var SAVE_PATH: String:
	get: return preload("res://cfg.gd").at("user://guild.json")
const FW := 96
const FH := 104
const TIERS := [
	["common", "Common", "B0B7C3", 55.0],
	["uncommon", "Uncommon", "3DDC84", 27.0],
	["rare", "Rare", "4AA3FF", 12.0],
	["epic", "Epic", "B36BFF", 5.0],
	["legendary", "Legendary", "FFB13B", 1.0],
]
## id: [name, tier, kind, colour, pack]. kind: material, pigment, potion, treasure. pack "" = everyone's,
## "personal" = the Personal loot pack (Settings › Guild page).
const ITEMS := {
	"resin": ["Dice Resin", "common", "material", "D9D2B6", ""],
	"herb": ["Healing Herb", "common", "material", "6FCF6F", ""],
	"mushroom": ["Red Mushroom", "common", "material", "E04848", ""],
	"ink": ["Ink Black pigment", "common", "pigment", "2B2B33", ""],
	"bone": ["Bone White pigment", "common", "pigment", "EDE6D6", ""],
	"pie": ["Crab Pie", "common", "treasure", "C9925A", "personal"],
	"crimson": ["Crimson pigment", "uncommon", "pigment", "C8323C", ""],
	"azure": ["Azure pigment", "uncommon", "pigment", "2F7DE1", ""],
	"verdant": ["Verdant pigment", "uncommon", "pigment", "2EAA5C", ""],
	"potion": ["Health Potion", "uncommon", "potion", "E05A7A", ""],
	"moolah": ["Coin pouch", "uncommon", "treasure", "D8B45A", "personal"],
	"goldleaf": ["Gold Leaf pigment", "rare", "pigment", "E9C46A", ""],
	"amethyst": ["Amethyst pigment", "rare", "pigment", "9B5DE5", ""],
	"gem": ["Spirit Gem", "rare", "treasure", "7FE7FF", ""],
	"watermelon": ["Watermelon pigment", "epic", "pigment", "E8414F", ""],
	"starlight": ["Starlight pigment", "epic", "pigment", "B9E6FF", ""],
	"eye": ["Amber Eye pigment", "epic", "pigment", "F2B640", ""],
	"blueleaf": ["Blue Leaf", "common", "material", "4F8FE0", ""],
	"skin1": ["Custom Skin 1", "epic", "pigment", "C0C4CC", "skin"],
	"skin2": ["Custom Skin 2", "epic", "pigment", "D9C08A", "skin"],
	"skin3": ["Custom Skin 3", "epic", "pigment", "8AB0D9", "skin"],
	"water": ["Spring Water", "common", "material", "8FD3FF", ""],
	"ember": ["Ember Pepper", "common", "material", "E0482A", ""],
	"ribs": ["Rack of Ribs", "common", "material", "A8553A", ""],
	"flour": ["Flour Sack", "common", "material", "E8DCC0", ""],
	"sugar": ["Sugar", "common", "material", "F6F2EA", ""],
	"crumbs": ["Burnt Crumbs", "common", "material", "4A3420", ""],
	"glowcap": ["Glowcap", "uncommon", "material", "7CF0C8", ""],
	"honey": ["Wild Honey", "uncommon", "material", "F0B030", ""],
	"frostberry": ["Frost Berry", "uncommon", "material", "9FD8FF", ""],
	"amdust": ["Amethyst Dust", "uncommon", "material", "B07AF0", ""],
	"melon": ["Melon Rind", "uncommon", "material", "3FAE5A", ""],
	"salt": ["Smoked Salt", "uncommon", "material", "B8A89A", ""],
	"stardust": ["Stardust", "rare", "material", "DDEBFF", ""],
	"cordyceps": ["Cordyceps", "uncommon", "material", "D89040", "personal"],
	"rootveg": ["Root Vegetable", "common", "material", "C07A3A", "personal"],
	"mandragora": ["Mandragora", "rare", "material", "8A6A4A", "personal"],
	"sky": ["Cloud Wisp pigment", "epic", "pigment", "7FC4F5", ""],
	"d20gold": ["Gold d20", "legendary", "treasure", "FFC94A", ""],
	"mold_d4": ["d4 mold", "common", "mold", "A89A86", ""],
	"mold_d6": ["d6 mold", "common", "mold", "A89A86", ""],
	"mold_d8": ["d8 mold", "uncommon", "mold", "A89A86", ""],
	"mold_d10": ["d10 mold", "uncommon", "mold", "A89A86", ""],
	"mold_d12": ["d12 mold", "rare", "mold", "A89A86", ""],
	"mold_d20": ["d20 mold", "epic", "mold", "A89A86", ""],
	"mold_d%": ["d% mold", "legendary", "mold", "A89A86", ""],
}
## Crafting cost per die: [Dice Resin, pigment]. Totals follow the Blacksmith Guide's ingots by damage die
## (dagger d4 2, mace d6 4, longsword d8 6, battleaxe d10 7, greataxe d12 10); d20 14 and d% 18 are Claude's
## extension.
const COST := {"d4": [1, 1], "d6": [2, 2], "d8": [3, 3], "d10": [3, 4], "d12": [5, 5], "d20": [7, 7], "d%": [9, 9]}
## A cleared quest's extra roll for a mold (its own seed, so the other drops never change): chance, then sizes.
const MOLD_CHANCE := 0.4
## Rules added 2026-12-05 count only for quests cleared from that day on, so older drops never change:
## a quest worth GOLD_EXP or more always drops a Gold d20 (a legendary as a solid reward), and the new pigments
## (Amber Eye, Cloud Wisp) join the Epic pool.
const RULES_SINCE := "2026-12-05"
const GOLD_EXP := 500.0
const DIE_EXP := 250.0      # ready-made dice: quests worth this much or more ...
const DIE_CHANCE := 0.15    # ... drop a finished die this often
const NEW_ITEMS := ["eye", "sky", "blueleaf", "water", "ember", "ribs", "flour", "sugar", "crumbs", "glowcap", "honey", "frostberry", "amdust", "melon", "salt", "stardust", "cordyceps", "rootveg", "mandragora"]   # Kitchen items too (2026-12-05)
const MOLD_ODDS := [["d4", 30.0], ["d6", 25.0], ["d8", 18.0], ["d10", 12.0], ["d12", 8.0], ["d20", 5.0], ["d%", 2.0]]
const FUSE_N := 3          # molds of one size that fuse into one of the next size
const BASIC_MOLD := 3      # Dice Resin for a d6 mold
const BONUS_ITEMS := ["herb", "mushroom", "blueleaf", "water", "ember", "flour", "sugar", "honey"]   # what a first roll pays: potion and kitchen ingredients
## Molds, and the Claude level that unlocks each (the d6 is there from the start).
## How often an item comes up inside its tier (default 1).
const ITEM_WEIGHT := {"resin": 4.0, "herb": 2.0, "mushroom": 2.0}
const MOLDS := [["d4", 5], ["d6", 1], ["d8", 10], ["d10", 15], ["d12", 20], ["d20", 30], ["d%", 45]]   # sizes in order (the levels are no longer used)
const ROLL_S := 1.1
const TOWER_MAX := 10   # default dice per table roll (Settings › Guild page: 1 to 20)
const MOLD_SHOW := ["d4", "d6", "d8", "d10", "d%", "d12", "d20"]   # display order: d% beside the d10
const FELTS := [["Green", "1f5a3a"], ["Wine", "6a1b2d"], ["Royal blue", "1f3d7a"], ["Purple", "4a2470"], ["Teal", "14605f"], ["Charcoal", "2b2e36"], ["Tan", "8a6a42"], ["Rose", "a04a68"]]
const DiceOverlay := preload("res://diceoverlay.gd")
const CraftFX := preload("res://craftfx.gd")
const CampScene := preload("res://campscene.gd")
const DiceLook := preload("res://dicelook.gd")
const Dice3D := preload("res://dice3d.gd")

var model: Dictionary = {}   # {level: {level, into, need, total}, heroes: [[key, name, hex, role, total]], done: [...], since}
var state: Dictionary = {}   # {spent: {item: n}, dice: [{mold, pig}], potions: n}
var pick_mold := "d6"
var pick_pig := ""
var _tex := {}
var _tex_ver := -1
var _t := 0.0
var _since := 0.0
var _rolls := {}             # die index -> {at, result}
var _last: Array = []        # the last roll's [label, result]
var _shown := {}             # die index -> the face it landed on (kept until the next roll)
var tower_view: Control       # made the first time the panel is shown
var _tower_rect := Rect2()
var _tower_res: Array = []
var fuse_n := 1              # how many fusions at once (3 molds each)
var forge_n := 1             # how many dice the Forge casts at once
var _tips: Array = []         # [Rect2, text]: where an item comes from, shown on hover
var _tip_at := Vector2(-1, -1)   # the mouse, for the drawn hover card (2026-12-08: Godot's popup tooltip didn't show live)
var _tip_txt := ""            # the tip under the mouse
var _tip_since := 0.0         # when the mouse settled on it (_t time)
var _camp_glow := -99.0       # when food was last served: the Campfire panel glows for a moment (2026-12-08)
var _prac_meal := {}          # a Practice serve: shown at the campfire for a short while, never saved
var practice := false        # Practice workshop (2026-12-05, user): every recipe unlocked, crafting only plays the scene
var tower_mine := true        # roll your own dice, or the practice set
var overlay: Control          # the pop-out, while it is open
var picked := {}              # Dice Collection: set key -> how many to roll (0 or missing = not ticked)
var _tower_spec: Array = []   # the dice of the last table roll (colour, which crafted die)
var _bonus: Dictionary = {}   # what the last roll's first-roll bonuses paid: {item: n}
var _bonus_dice := 0
var _font: Font
var _bold: Font
var _head: Font


func _ready() -> void:
	dash_key = "guild"
	DiceLook.load_skins()   # your own dice skins, so their names show
	mouse_filter = Control.MOUSE_FILTER_PASS
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	load_state()
	_heroes.paint = _paint_heroes
	_fire.paint = _paint_fire
	_tip_layer.paint = _paint_tip
	for l in [_heroes, _fire, _tip_layer]:
		l.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(l)
	_tip_layer.z_index = 1   # also over the 3D table
	_keys.spots = func() -> Array: return _rows + _pick_rects.keys().map(func(k): return [_pick_rects[k], ["pick", k]])
	_keys.press = func(a: Array) -> void:
		if a[0] == "pick":
			_open_pick(str(a[1]), (_pick_rects[a[1]] as Rect2).end)
		else:
			_row_clicked(a)
	add_child(_keys)


var _keys := preload("res://pagekeys.gd").new()
## What moves by itself has its own layer, so the page's text and cards aren't drawn again for it (pagelive.gd).
var _heroes := preload("res://pagelive.gd").new()
var _fire := preload("res://pagelive.gd").new()
var _tip_layer := preload("res://pagelive.gd").new()
var _hero_spots: Array = []   # [hero, where, which frame it starts on]
var _fire_at := [Rect2(), {}, Rect2()]   # the scene, the meal, the whole card
var _tip_shown := false
var _slow := 0.0
var _slow_key := 0


func set_model(m: Dictionary) -> void:
	if m.hash() != model.hash():
		model = m
		_claim_found()
		_first_look()
		queue_redraw()


## Ready-made dice: a quest worth DIE_EXP or more, cleared from RULES_SINCE on, has a
## DIE_CHANCE chance to drop a finished die (size by MOLD_ODDS, any pigment), charged like a crafted one. Rolled the
## same every time from the quest; the first time the page sees one it joins your dice, and state.found remembers it.
static func found_die(q: Dictionary) -> Dictionary:
	var exp_n := float(str(q.get("exp", "0")).get_slice(" ", 0).to_float())
	if exp_n < DIE_EXP or str(q.get("date", "")) < RULES_SINCE:
		return {}
	var key := "%s|%s|%s" % [q.get("tab", ""), q.get("id", ""), q.get("date", "")]
	if _rnd(key + "|die") >= DIE_CHANCE * float({"relaxed": 1.6, "grindy": 0.5}.get(Cfg.rules_on(str(q.get("date", ""))), 1.0)):
		return {}
	var mr := _rnd(key + "|die size") * 100.0
	var mold := "d6"
	for m in MOLD_ODDS:
		mr -= float(m[1])
		if mr < 0.0:
			mold = str(m[0])
			break
	var pigs: Array = ITEMS.keys().filter(func(id): return str(ITEMS[id][2]) == "pigment")
	return {"key": key, "mold": mold, "pig": str(pigs[int(_rnd(key + "|die pig") * pigs.size()) % pigs.size()])}


func _claim_found() -> void:
	if Cfg.read_only or str(model.get("since", "")) == "test":
		return
	if not (state.get("found") is Array):
		state["found"] = []
	var added := false
	for q in model.get("done", []):
		if q is Dictionary:
			var f := found_die(q)
			if not f.is_empty() and not (state["found"] as Array).has(f["key"]):
				(state["found"] as Array).append(f["key"])
				(state["dice"] as Array).append({"mold": f["mold"], "pig": f["pig"], "charged": true, "found": f["key"]})
				added = true
	if added:
		save_state()
		changed.emit()


func _process(delta: float) -> void:
	# Heroes idle at 6 frames a second; dice tumble smoothly while rolling
	if not is_visible_in_tree():
		return
	_t += delta
	_since += delta
	if not _rolls.is_empty() or _since >= (0.05 if _fire.visible else 0.16):   # the campfire moves smoothly
		_since = 0.0
		if not _rolls.is_empty():
			queue_redraw()
		for l in [[_heroes, "party"], [_fire, "camp"]]:
			if l[0].visible and _on_screen(l[1]):
				l[0].queue_redraw()
	if _tip_txt != "" and not _tip_shown and _t - _tip_since >= 0.25:
		_tip_shown = true
		_tip_layer.queue_redraw()
	_slow += delta
	if _slow >= 0.5:   # what changes with the clock: a meal's minutes, a message that has had its time
		_slow = 0.0
		var k := [notice_text(), ceili((float(_meal().get("until", 0.0)) - Time.get_unix_time_from_system()) / 60.0) if not _meal().is_empty() else 0].hash()
		if k != _slow_key:
			_slow_key = k
			queue_redraw()


func _on_screen(id: String) -> bool:
	var w := _window()
	var r: Rect2 = _rects.get(id, Rect2())
	return r.end.y > w.x and r.position.y < w.y


## The meal the party is having, or {}.
func _meal() -> Dictionary:
	var now := Time.get_unix_time_from_system()
	for m in [_prac_meal if practice else {}, Cfg.camp_meal]:
		if not m.is_empty() and float(m.get("until", 0.0)) > now:
			return m
	return {}


# ---------- saved crafting ----------

func load_state() -> void:
	var j: Variant = preload("res://savefile.gd").read(SAVE_PATH)
	state = preload("res://shape.gd").file(j, preload("res://shape.gd").GUILD)
	if state.has("dice"):
		state["dice"] = (state["dice"] as Array).filter(func(d): return COST.has(d["mold"]))
	if not (state.get("spent") is Dictionary):
		state["spent"] = {}
	if not (state.get("dice") is Array):
		state["dice"] = []
	if not (state.get("got") is Dictionary):
		state["got"] = {}   # items gained from crafting: fused molds, basic molds, first-roll bonuses
	state["potions"] = int(state.get("potions", 0))
	Cfg.camp_meal = state.get("meal", {}) if state.get("meal") is Dictionary else {}


func save_state() -> bool:
	if Cfg.read_only:
		return true
	return preload("res://savefile.gd").write(SAVE_PATH, JSON.stringify(state, "  "))


# ---------- loot ----------

static func personal_on() -> bool:
	return bool(Cfg.data.get("loot_personal", true))


## How many rolls a cleared quest gets: 1, a 2nd at 250 EXP, a 3rd at 500.
static func rolls_for(exp_n: float) -> int:
	return 1 + (1 if exp_n >= 250.0 else 0) + (1 if exp_n >= 500.0 else 0)


## A number in [0, 1) from a text key, the same every run (a seeded generator: the raw text hash clumps).
static func _rnd(key: String) -> float:
	var g := RandomNumberGenerator.new()
	g.seed = key.hash()
	return g.randf()


## What one cleared quest dropped (item ids). Bigger quests roll more often and lean toward rarer tiers.
static func drops_for(q: Dictionary, personal: bool) -> Array:
	var exp_n := float(str(q.get("exp", "0")).get_slice(" ", 0).to_float())
	var key := "%s|%s|%s" % [q.get("tab", ""), q.get("id", ""), q.get("date", "")]
	var lean := 1.0 + minf(exp_n, 1000.0) / 1000.0  # rare and up weigh up to 2x more
	var out: Array = []
	for k in rolls_for(exp_n):
		var weights: Array = []
		var total := 0.0
		for t in TIERS:
			var w: float = float(t[3]) * (lean if str(t[0]) in ["rare", "epic", "legendary"] else 1.0)
			weights.append(w)
			total += w
		var r := _rnd(key + "|tier|" + str(k)) * total
		var tier := "common"
		for i in TIERS.size():
			if r < float(weights[i]):
				tier = str(TIERS[i][0])
				break
			r -= float(weights[i])
		var pool: Array = []
		var pool_w := 0.0
		for id in ITEMS:
			var it: Array = ITEMS[id]
			if id in NEW_ITEMS and str(q.get("date", "")) < RULES_SINCE:
				continue
			if str(it[4]) == "skin":   # your own dice skins never drop: they're always there
				continue
			if str(it[1]) == tier and str(it[2]) != "mold" and (str(it[4]) == "" or (personal and str(it[4]) == "personal")):
				pool.append(id)
				pool_w += float(ITEM_WEIGHT.get(id, 1.0))
		if pool.is_empty():
			continue
		var pr := _rnd(key + "|item|" + str(k)) * pool_w
		var pick: String = pool[pool.size() - 1]
		for id in pool:
			pr -= float(ITEM_WEIGHT.get(id, 1.0))
			if pr < 0.0:
				pick = id
				break
		out.append(pick)
	if exp_n >= GOLD_EXP and str(q.get("date", "")) >= RULES_SINCE:
		out.append("d20gold")
	if _rnd(key + "|mold") < MOLD_CHANCE * float({"relaxed": 1.5, "grindy": 0.6}.get(Cfg.rules_on(str(q.get("date", ""))), 1.0)):
		var mr := _rnd(key + "|mold size") * 100.0
		for m in MOLD_ODDS:
			mr -= float(m[1])
			if mr < 0.0:
				out.append("mold_" + str(m[0]))
				break
	return out


## Everything the cleared quests dropped: {item id: count}.
## Rolling every cleared quest's loot takes about 5 ms, and one drawing of the page asks dozens of times (139 ms a frame,
## 2026-12-24), so the answer is kept until the quests, the pack or the day change.
static var _earned_key := ""
static var _earned := {}


static func earned(done: Array, personal: bool) -> Dictionary:
	var key := "%d|%s|%d" % [done.size(), personal, done.hash() if done.size() < 40 else str(done[0]).hash() ^ str(done[-1]).hash()]
	if key != _earned_key:
		_earned_key = key
		_earned = _earned_now(done, personal)
	return _earned.duplicate()


static func _earned_now(done: Array, personal: bool) -> Dictionary:
	var n := {}
	for q in done:
		if q is Dictionary:
			for id in drops_for(q, personal):
				n[id] = int(n.get(id, 0)) + 1
	return n


## On the shelf now: earned minus what crafting used.
func owned() -> Dictionary:
	var out := _owned()
	for id in DiceLook.SKINS:   # your own dice skins: always available, they use no pigment
		out[id] = 99
	return out


func _owned() -> Dictionary:
	if practice:   # the Practice workshop: plenty of everything, nothing is used or saved
		var all := {}
		for id in ITEMS:
			all[id] = 0 if id == "d20gold" else 99
		return all
	var n := earned(model.get("done", []), personal_on())
	for id in (state["spent"] as Dictionary):
		n[id] = int(n.get(id, 0)) - int(state["spent"][id])
	for id in (state.get("got", {}) as Dictionary):
		n[id] = int(n.get(id, 0)) + int(state["got"][id])
	return n


func level() -> int:
	return int((model.get("level", {}) as Dictionary).get("level", 0))


func mold_open(mold: String) -> bool:
	return int(owned().get("mold_" + mold, 0)) > 0


func cost_total(mold: String) -> int:
	return int(COST[mold][0]) + int(COST[mold][1])


## Craft a die: uses up one mold of its size, plus COST Dice Resin and pigment. Returns false (and changes
## nothing) if something is missing. A new die is charged: its first roll pays a bonus.
func craft_die(mold: String, pig: String) -> bool:
	var have := owned()
	var skin := pig in DiceLook.SKINS
	if not COST.has(mold) or not mold_open(mold) or not ITEMS.has(pig) or str(ITEMS[pig][2]) != "pigment":
		return false
	if int(have.get("resin", 0)) < int(COST[mold][0]) or int(have.get(pig, 0)) < int(COST[mold][1]):
		return false
	_spend("mold_" + mold)
	_spend("resin", int(COST[mold][0]))
	if not skin:
		_spend(pig, int(COST[mold][1]))
	(state["dice"] as Array).append({"mold": mold, "pig": pig, "charged": true})
	save_state()
	changed.emit()
	queue_redraw()
	return true


## Brew a Healing Potion: Red Mushroom + Healing Herb.
func brew() -> bool:
	var have := owned()
	if int(have.get("mushroom", 0)) < 1 or int(have.get("herb", 0)) < 1:
		return false
	_spend("mushroom")
	_spend("herb")
	state["potions"] = int(state.get("potions", 0)) + 1
	save_state()
	changed.emit()
	queue_redraw()
	return true


func _spend(id: String, n := 1) -> void:
	state["spent"][id] = int(state["spent"].get(id, 0)) + n


func _gain(id: String, n := 1) -> void:
	if not (state.get("got") is Dictionary):
		state["got"] = {}
	state["got"][id] = int(state["got"].get(id, 0)) + n


## Idle foraging: while no tab works, the party finds 1 ingredient per 8 hours, 3 at most, handed
## over when you're back at work. `last` is the newest sign of work anywhere, so working with GRIND closed never
## counts as idle time. Returns what was found ([] mostly).
const FORAGE_MS := 8.0 * 3600000.0
var _forage_saved := 0.0


func forage_tick(working: bool, last: float, now: float) -> Array:
	var seen := maxf(float(state.get("active_at", 0.0)), minf(last, now))
	var found: Array = []
	if working:
		var idle := now - seen
		if seen > 0.0 and idle >= FORAGE_MS and bool(Cfg.data.get("forage", true)):
			for i in mini(3, int(idle / FORAGE_MS)):
				var id := _bonus_pick()
				_gain(id)
				found.append(id)
			state["haul"] = {"items": found, "hours": int(idle / 3600000.0), "at": now}
		seen = now
	state["active_at"] = seen
	if not found.is_empty() or now - _forage_saved > 300000.0:
		_forage_saved = now
		save_state()
	if not found.is_empty():
		queue_redraw()
	return found


## "Healing Herb ×2, Honey": the last haul, until it's clicked away on Home.
func haul_text() -> String:
	var h: Variant = state.get("haul")
	if not (h is Dictionary) or not (h.get("items") is Array):
		return ""
	var n := {}
	for id in h["items"]:
		n[id] = int(n.get(id, 0)) + 1
	var bits: Array = []
	for id in n:
		var nm: String = str(ITEMS[id][0]) if ITEMS.has(id) else str(id)
		bits.append(nm + (" ×%d" % n[id] if n[id] > 1 else ""))
	return ", ".join(bits)


func dismiss_haul() -> void:
	state.erase("haul")
	save_state()


static func next_mold(mold: String) -> String:
	for i in MOLDS.size() - 1:
		if str(MOLDS[i][0]) == mold:
			return str(MOLDS[i + 1][0])
	return ""


## Fuse FUSE_N molds of one size into one of the next size up.
func fuse(mold: String) -> bool:
	var up := next_mold(mold)
	if up == "" or int(owned().get("mold_" + mold, 0)) < FUSE_N:
		return false
	_spend("mold_" + mold, FUSE_N)
	_gain("mold_" + up)
	save_state()
	changed.emit()
	queue_redraw()
	return true


## Pour a basic d6 mold from BASIC_MOLD Dice Resin.
func make_basic_mold() -> bool:
	if int(owned().get("resin", 0)) < BASIC_MOLD:
		return false
	_spend("resin", BASIC_MOLD)
	_gain("mold_d6")
	save_state()
	changed.emit()
	queue_redraw()
	return true


## What a charged die's first roll pays, in items: the low half of the die pays half its cost (rounded up),
## the high half the full cost, the top number double. Never nothing.
static func bonus_for(mold: String, value: int) -> int:
	var n := faces(mold)
	var v := value
	if mold == "d%":
		n = 10
		v = 10 if value == 0 else value / 10   # 00 is the top
	var c: int = int(COST[mold][0]) + int(COST[mold][1])
	if v >= n:
		return c * 2
	return c if v > n / 2 else ceili(c / 2.0)


## A first-roll bonus item, weighted toward what your recipes are short of: each item
## counts 1, plus 2 for every potion or dish that needs more of it than you have.
func _bonus_pick() -> String:
	var have := owned()
	var w := {}
	var total := 0.0
	for id in BONUS_ITEMS:
		var n := 1.0
		for rec in POTIONS + DISHES:
			if str(rec[3]) == "personal" and not personal_on():
				continue
			if int((rec[1] as Dictionary).get(id, 0)) > int(have.get(id, 0)):
				n += 2.0
		w[id] = n
		total += n
	var r := randf() * total
	for id in BONUS_ITEMS:
		r -= float(w[id])
		if r < 0.0:
			return id
	return str(BONUS_ITEMS[0])


## Pay a crafted die's first roll (once). Returns the items paid, {} if it was already spent.
func pay_first_roll(i: int, value: int) -> Dictionary:
	var dice: Array = state["dice"]
	if i < 0 or i >= dice.size() or not bool(dice[i].get("charged", false)):
		return {}
	dice[i]["charged"] = false
	var out := {}
	for k in bonus_for(str(dice[i]["mold"]), value):
		var id := _bonus_pick()
		out[id] = int(out.get(id, 0)) + 1
		_gain(id)
	save_state()
	changed.emit()
	return out


## The dice in the tray: every crafted one, then any Gold d20 found on the shelf. "idx" = its place in state.dice.
func tray() -> Array:
	var out: Array = []
	if practice:   # practice dice: one in every colour at the Forge's picked size, never charged, never saved
		for id in ITEMS:
			if str(ITEMS[id][2]) == "pigment":
				out.append({"mold": pick_mold, "pig": id, "charged": false, "idx": -1, "practice": true})
		out.append({"mold": "d20", "pig": "d20gold", "charged": false, "idx": -1, "practice": true})
		return out
	for i in (state["dice"] as Array).size():
		var d: Dictionary = (state["dice"][i] as Dictionary).duplicate()
		d["idx"] = i
		out.append(d)
	for i in maxi(0, int(owned().get("d20gold", 0))):
		out.append({"mold": "d20", "pig": "d20gold"})
	return out


static func faces(mold: String) -> int:
	return 100 if mold == "d%" else mold.substr(1).to_int()


## Roll die i of the tray on the Dice Table.
func roll(i: int) -> void:
	var tr := tray()
	if i >= 0 and i < tr.size():
		tower_start(_table_for_roll(), _specs([tr[i]]))


# ---------- dash.gd: the panels ----------

func _panel_ids() -> Array:
	return tab_panels(tab).filter(func(p): return not (Veil.on and p == "armory") and not (p == "craft" and not bool(prefs()["custom"])))


## The 13 panels in three tabs (2026-12-24, user pick B). The Campfire sits with the Kitchen: serving food jumps there.
const Veil := preload("res://veil.gd")
const TABS := [
	["party", "Party", ["party", "tools", "armory", "sprites"], "The heroes, their tools and what they've built"],
	["workshop", "Workshop", ["quick", "loot", "craft", "alchemy", "kitchen", "camp"], "Loot, and what to make from it"],
	["collection", "Collection", ["tower", "binder", "dice", "bestiary", "log"], "Your dice, the monsters you've beaten, and what you've found"],
]
signal tab_changed
signal rebirth(undo: bool)
var tab := "party"
var _tab_scroll := {}        # tab -> how far down it was


static func tab_panels(t: String) -> Array:
	for x in TABS:
		if x[0] == t:
			return x[2]
	return TABS[0][2]


static func tab_of(panel: String) -> String:
	for x in TABS:
		if panel in x[2]:
			return x[0]
	return ""


func show_tab(t: String) -> void:
	if t == tab or tab_of(tab_panels(t)[0]) != t:
		return
	var sc := get_parent() as ScrollContainer
	if sc:
		_tab_scroll[tab] = sc.scroll_vertical
	tab = t
	Cfg.data["guild_tab"] = t
	Cfg.save_cfg()
	# Everything remembered about where things are belongs to the tab you left
	_rects = {}
	_rows = []
	_tips = []
	_tip_txt = ""
	_pick_rects.clear()
	_hover = -1
	_hover_panel = ""
	_grip = []
	queue_redraw()
	tab_changed.emit()
	if sc:
		await get_tree().process_frame
		await get_tree().process_frame
		sc.scroll_vertical = int(_tab_scroll.get(t, 0))


## Reset all works on the tab you're looking at; the other two keep their layout.
func _reset_keeps(id: String) -> bool:
	return tab_of(id) != "" and tab_of(id) != tab


func _default_cols(id: String, wide: bool) -> Vector2i:
	if not wide or id == "party":
		return Vector2i(0, COLS)
	if id in ["bestiary", "log", "sprites", "alchemy", "kitchen", "camp"]:
		return Vector2i(7, 5)
	return Vector2i(0, 7)


func _min_cols(id: String) -> int:
	return 5 if id == "tower" else super._min_cols(id)


func _can_min(_id: String) -> bool:
	return true


func _min_label(id: String) -> Array:
	match id:
		"party":
			return ["THE PARTY", "Claude Lv %d · minimized" % level()]
		"tools":
			var tl: Array = model.get("tools", [])
			return ["TOOLS", "%d tools%s · minimized" % [tl.size(), ", best: %s Lv %d" % [tl[0][0], int(tl[0][1]["level"])] if not tl.is_empty() else ""]]
		"armory":
			return ["ARMORY", "%d things we built · minimized" % (model.get("armory", []) as Array).size()]
		"log":
			var lc := _log_count()
			return ["COLLECTION LOG", "%d of %d · minimized" % [lc[0], lc[1]]]
		"bestiary":
			return ["BESTIARY", "%d of %d species · minimized" % [_beasts_seen(), _species().size()]]
		"sprites":
			return ["SPRITES IN USE", "minimized"]
		"loot":
			var n := 0
			for v in owned().values():
				n += maxi(0, int(v))
			return ["LOOT SHELF", "%d items · minimized" % n]
		"craft":
			return ["CUSTOM CRAFT", "minimized"]
		"quick":
			return ["QUICK CRAFT", "minimized"]
		"binder":
			return ["DICE BINDER", "%d of %d · minimized" % _binder_count()]
		"alchemy":
			return ["ALCHEMY", "minimized"]
		"kitchen":
			return ["KITCHEN", "minimized"]
		"camp":
			return ["CAMPFIRE", "minimized"]
		"tower":
			return ["DICE TABLE", "%s · minimized" % TowerView.table_name(_tower_i())]
		"dice":
			return ["DICE COLLECTION", "%d dice · minimized" % tray().size()]
	return super._min_label(id)


func _before_draw() -> void:
	_tips = []
	_heroes.visible = false   # the cards that are drawn show them again
	_fire.visible = false
	_hero_spots = []
	if _tex_ver != Look.version:
		_tex_ver = Look.version
		for k in Look.SLOTS:
			var img := Look.sprite(k)
			_tex[k] = ImageTexture.create_from_image(img) if img else null
	_font = Cfg.font()
	_bold = Cfg.bold_font()
	_head = Cfg.heading_font()
	_tower_rect = Rect2()
	_place_tower.call_deferred()   # after this redraw: show the 3D view where its panel was drawn, or hide it


func _draw_panel(id: String, r: Rect2) -> float:
	match id:
		"party":
			return _draw_party(r)
		"tools":
			return _draw_tools(r)
		"armory":
			return _draw_armory(r)
		"bestiary":
			return _draw_bestiary(r)
		"log":
			return _draw_log(r)
		"sprites":
			return _draw_sprites(r)
		"loot":
			return _draw_loot(r)
		"craft":
			return _draw_craft(r)
		"quick":
			return _draw_quick(r)
		"binder":
			return _draw_binder(r)
		"tower":
			return _draw_tower(r)
		"alchemy":
			return _draw_alchemy(r)
		"kitchen":
			return _draw_kitchen(r)
		"camp":
			return _draw_camp(r)
		"dice":
			return _draw_dice(r)
	return r.position.y


func _row_clicked(act: Array) -> void:
	if act[0] == "arm_shelf":
		arm_shelf = str(act[1])
		queue_redraw()
		return
	if act[0] == "arm_remove" and _arm_sure != str(act[1]):   # the first press asks
		_arm_sure = str(act[1])
		queue_redraw()
		return
	_arm_sure = ""
	if act[0] != "tower":
		_unlock_ask = -1
	if act[0] in ["arm_open", "arm_add", "arm_remove"]:
		armory_act.emit(str(act[0]), str(act[1]))
		return
	if practice and str(act[0]) in ["serve", "serve_dish"]:   # a practice break: nothing is eaten
		var d: Array = DISHES[0] if act[0] == "serve" else DISHES[int(act[1])]
		_prac_meal = {"what": "tea" if act[0] == "serve" else str(d[0]), "until": Time.get_unix_time_from_system() + PRAC_MEAL_S}
		_served({"what": "tea" if d[4] == "tea" else "food", "name": d[0], "col": str(d[2])})
		return
	if practice and str(act[0]) in ["craft", "brew", "fuse", "basic_mold", "tea", "make"]:
		_practice_fx(act)
		queue_redraw()
		return
	match str(act[0]):
		"closer":
			look_closer.emit(str(act[1]))
		"skin_menu":
			_skin_menu(str(act[1]))
		"rebirth":
			rebirth.emit(bool(act[1]))
		"quick", "quick_go", "quick_no", "quick_n", "pref", "reserve", "fold", "item_menu", "find", "bench", "pack", "treat", "custom", "fav", "missing", "seen_all", "dice_show", "sort", "melt", "melt_go", "melt_no":
			_work_clicked(act)
		"camp_popout":   # the Campfire card's switch
			state["camp_popout"] = not camp_popout()
			save_state()
		"practice":
			practice = not practice
			batch = {}   # a batch belongs to the stock it was made from
			melt_offer = {}
			melt_said = ""
			picked.clear()   # ticks belong to one world: practice dice or your own
		"serve":
			if serve_at_camp():
				_served({"what": "tea", "name": "Blue Leaf Tea", "col": "3e8fc0"})
		"serve_dish":
			var d: Array = DISHES[int(act[1])]
			var made: Dictionary = state.get("made", {}) if state.get("made") is Dictionary else {}
			if int(made.get(d[0], 0)) > 0:
				made[d[0]] = int(made[d[0]]) - 1
				state["meal"] = {"what": d[0], "until": Time.get_unix_time_from_system() + MEAL_MIN * 60.0}
				Cfg.camp_meal = state["meal"]
				save_state()
				_served({"what": "food", "name": d[0], "col": str(d[2])})
		"mold":
			pick_mold = str(act[1])
		"pig":
			pick_pig = str(act[1])
		"make":
			var rec: Array = (POTIONS if act[1] == "potion" else DISHES)[int(act[2])]
			if make_recipe(str(rec[0]), rec[1]):
				_recipe_fx(act, rec, false)
		"drink":
			var pot: Array = POTIONS[int(act[1])]
			if not practice:
				if pot[0] == "Healing Potion":
					state["potions"] = maxi(0, int(state.get("potions", 0)) - 1)
				else:
					var md: Dictionary = state.get("made", {})
					md[pot[0]] = maxi(0, int(md.get(pot[0], 0)) - 1)
				save_state()
			var host: Control = self
			while host.get_parent() is Control:
				host = host.get_parent()
			preload("res://potionfx.gd").drink(host, str(pot[0]))   # window, rooms or both (Settings)
		"skins_open":
			DiceLook.load_skins()
			Cfg.open(ProjectSettings.globalize_path(DiceLook.SKIN_DIR))
		"skins_reload":
			DiceLook.custom.clear()
			DiceLook.load_skins()
		"forge_n":
			forge_n = clampi(forge_n + int(act[1]), 1, maxi(1, forge_max(owned())))
		"craft":
			var made := 0
			for k in forge_n:
				if craft_die(pick_mold, pick_pig):
					made += 1
			if made > 0:
				var what := "A new %s %s!" % [_pig_name(pick_pig), pick_mold] if made == 1 else "%d new %s %ss!" % [made, _pig_name(pick_pig), pick_mold]
				_fx("die", {"mold": pick_mold, "pig": pick_pig, "count": made, "line": what, "note": "Each one's first roll pays %d to %d ingredients" % [bonus_for(pick_mold, 1), bonus_for(pick_mold, faces(pick_mold) if pick_mold != "d%" else 0)]})
			forge_n = 1
		"tea":
			if brew_tea():
				_fx("tea", {"line": "Blue Leaf Tea for the party", "note": "Three cups poured · %d so far" % int(state.get("tea", 0))})
		"brew":
			if brew():
				_fx("brew", {"line": "A Healing Potion", "note": "Brewed so far: %d" % int(state.get("potions", 0))})
		"fuse_n":
			fuse_n = maxi(1, fuse_n + int(act[1]))
		"fuse":
			var times := 0
			for k in fuse_n:
				if fuse(str(act[1])):
					times += 1
			fuse_n = 1
			if times > 0:
				var left := owned()
				var up := next_mold(str(act[1]))
				_fx("fuse", {"from": str(act[1]), "to": up, "count": times, "line": ("A %s mold" % up) if times == 1 else ("%d %s molds" % [times, up]), "note": "%d %s molds fused · you now have %d %s and %d %s molds" % [FUSE_N * times, act[1], int(left.get("mold_" + str(act[1]), 0)), act[1], int(left.get("mold_" + up, 0)), up]})
		"basic_mold":
			if make_basic_mold():
				_fx("mold", {"line": "A d6 mold", "note": "Poured from %d Dice Resin" % BASIC_MOLD})
		"drop":
			roll_group(str(act[1]))
		"drop_all":
			roll_group(str(act[1]), true)
		"inspect":
			inspect(str(act[1]))
		"pick_set":
			pick_set(str(act[1]))
		"cnt":
			pick_set(str(act[1]), int(act[2]))
		"roll_picked":
			roll_picked()
		"clear_picks":
			picked.clear()
		"pick_colour":
			pick_colour(str(act[1]))
		"roll":
			roll(int(act[1]))
		"tower":
			var ti := int(act[1])
			if not table_open(ti):
				if tokens_left() > 0:   # spend a Workshop token on it, after a second press: it can't be taken back
					if _unlock_ask != ti:
						_unlock_ask = ti
						notice = "Unlock %s for 1 of your %d Workshop tokens? Press it again to do it." % [TowerView.table_name(ti), tokens_left()]
						_notice_until = Time.get_ticks_msec() / 1000.0 + 8.0
						queue_redraw()
						return
					_unlock_ask = -1
					notice = ""
					(state["unlocked"] as Array).append(ti)
				else:
					notice = "Locked. Earn a Workshop token: one every 10 Claude levels and every 25 cleared quests."
					_notice_until = Time.get_ticks_msec() / 1000.0 + 5.0
					queue_redraw()
					return
			state["tower"] = ti
			_tower_res = []
			save_state()
		"tower_roll":
			tower_roll(str(act[1]) == "mine")
		"felt":
			state["felt"] = (int(state.get("felt", 0)) + 1) % FELTS.size()
			if tower_view:
				tower_view.call("set_felt", felt_color())
			save_state()
		"tower_pop":
			if is_instance_valid(overlay):
				overlay.call("close")
			var host: Control = self
			while host.get_parent() is Control:   # the app's top control: the overlay covers every page
				host = host.get_parent()
			overlay = DiceOverlay.new()
			overlay.call("open", self, host)
		"tower_reset":
			if tower_view:
				tower_view.call("reset_view")
				_keep_view()
		"roll_all":
			tower_start(_table_for_roll(), tower_set(true))
	queue_redraw()


var _unlock_ask := -1    # the locked table that waits for a second press
var _arm_sure := ""      # the Armory entry that waits for a second press


# ---------- the party ----------

func _draw_party(r: Rect2) -> float:
	var lv: Dictionary = model.get("level", {})
	var heroes: Array = model.get("heroes", [])
	var f1 := Cfg.fs(14)
	var f2 := Cfg.fs(12)
	var per := clampi(int(r.size.x / 300.0), 1, 3)
	var cw := (r.size.x - 28.0 - 10.0 * (per - 1)) / per
	var s := 1.0
	var ch := maxf(FH * s + 16.0, 52.0 + 2.0 * f1 + 2.0 * f2 + 16.0)
	var rows := ceili(float(heroes.size()) / per)
	var top := float(Cfg.fs(14)) + 32.0 + float(Cfg.fs(22)) + 34.0
	var foot := "They earn EXP while your tabs work: reading 1, editing 2, a test run 3, a helper coming back 10."
	r.size.y = top + rows * (ch + 10.0) + _font.get_multiline_string_size(foot, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 28.0, f2).y + 14.0
	var y := _card(r, "THE PARTY", "guild Lv %d (average of %d heroes and tools) · battle EXP since %s" % [int(model.get("guild", 1)), int(model.get("members", 5)), str(model.get("since", "today"))], _head, _font)
	# Claude: the guild master's level
	var gold := Look.col("gold")
	var x := r.position.x + 14.0
	var lvt := "CLAUDE  Lv %d%s" % [int(lv.get("level", 0)), "  " + "★".repeat(mini(5, int(lv["stars"]))) if int(lv.get("stars", 0)) > 0 else ""] if int(lv.get("level", 0)) > 0 else "CLAUDE"
	var rb: Array = Cfg.data.get("rebirths", [])
	var undo: bool = not rb.is_empty() and str(rb[-1].get("date", "")) == Time.get_date_string_from_system()
	if int(lv.get("level", 0)) >= Cfg.REBIRTH_AT or undo:
		var rt := "Take the Rebirth back" if undo else "Rebirth"
		_chip(Vector2(r.end.x - _font.get_string_size(rt, HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(12)).x - 76.0, r.position.y + 8.0), rt, ["rebirth", undo], _font, Cfg.fs(12), Look.col("gold"))
	Look.title(self, _head, Vector2(x, y + Cfg.fs(22)), lvt, HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(22), gold)
	var tw := _head.get_string_size(lvt, HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(22)).x
	var bw := minf(360.0, r.size.x - tw - 60.0)
	if int(lv.get("level", 0)) > 0 and bw > 60.0:
		var frac := clampf(float(lv.get("into", 0)) / maxf(1.0, float(lv.get("need", 1))), 0.0, 1.0)
		var br := Rect2(x + tw + 18.0, y + Cfg.fs(22) * 0.45, bw, 10)
		draw_rect(br, Color(1, 1, 1, 0.08), true)
		draw_rect(Rect2(br.position, Vector2(bw * frac, 10)), gold, true)
		draw_string(_font, Vector2(br.position.x, br.end.y + 4 + f2), _fit(_font, "%d / %d EXP to Lv %d · from finished quests" % [int(lv.get("into", 0)), int(lv.get("need", 0)), int(lv["level"]) + 1], bw, f2), HORIZONTAL_ALIGNMENT_LEFT, -1, f2, Look.dim())
	y += float(Cfg.fs(22)) + 34.0
	# The heroes
	for i in heroes.size():
		var h: Array = heroes[i]
		var cr := Rect2(x + (i % per) * (cw + 10.0), y + floori(float(i) / per) * (ch + 10.0), cw, ch)
		var hc := Color(str(h[2]))
		draw_rect(cr, Color(Look.col("panel_alt"), 0.7), true)
		var close_id := Look.hero_pick(str(h[0])) if Look.hero_pick(str(h[0])) != "" else str(h[0])
		if _hover == _add_row(cr, ["closer", close_id]):
			draw_rect(cr, Color(1, 1, 1, 0.06), true)
		draw_rect(Rect2(cr.position, Vector2(4, ch)), hc, true)
		_hero_spots.append([str(h[0]), Rect2(cr.position + Vector2(10, 8), Vector2(FW, FH) * s), i * 2])
		var tx := cr.position.x + 10.0 + FW * s + 12.0
		var tww := cr.end.x - tx - 10.0
		var c: Dictionary = h[4]
		Look.title(self, _head, Vector2(tx, cr.position.y + 12 + f1), str(h[1]), HORIZONTAL_ALIGNMENT_LEFT, tww, f1 + 2, hc)
		draw_string(_bold, Vector2(tx, cr.position.y + 22 + f1 * 2), "Lv %d" % int(c["level"]), HORIZONTAL_ALIGNMENT_LEFT, -1, f1, Look.col("text"))
		var hb := Rect2(tx, cr.position.y + 32 + f1 * 2, tww, 8)
		draw_rect(hb, Color(1, 1, 1, 0.08), true)
		draw_rect(Rect2(hb.position, Vector2(tww * clampf(float(c["into"]) / maxf(1.0, float(c["need"])), 0.0, 1.0), 8)), hc, true)
		draw_string(_font, Vector2(tx, hb.end.y + 4 + f2), _fit(_font, "%d / %d EXP" % [int(c["into"]), int(c["need"])], tww, f2), HORIZONTAL_ALIGNMENT_LEFT, -1, f2, Look.dim())
		var fj := f2
		while fj > int(f2 * 0.8) and _font.get_string_size(str(h[3]), HORIZONTAL_ALIGNMENT_LEFT, -1, fj).x > tww:
			fj -= 1   # a little smaller rather than cut
		draw_string(_font, Vector2(tx, hb.end.y + 10 + f2 * 2), _fit(_font, str(h[3]), tww, fj), HORIZONTAL_ALIGNMENT_LEFT, -1, fj, hc.lightened(0.15))
	y += rows * (ch + 10.0)
	var foot_h := _wrap(_font, Vector2(x, y), foot, r.size.x - 28.0, f2, Look.dim())
	_tips.append([Rect2(x, y, r.size.x - 28.0, foot_h), "Who earns what\nAzure Attacker and Twin count for Attacker. Wildcard is a guest and carries the loot."])
	if _drag == "":
		_heroes.visible = true
		_heroes.queue_redraw()
	else:
		_paint_heroes(self)
	return r.end.y


func _paint_heroes(ci: CanvasItem) -> void:
	if not bool(Cfg.data.get("sprites", true)):
		return
	for h in _hero_spots:
		var tex: Texture2D = _tex.get(h[0])
		if tex:
			ci.draw_texture_rect_region(tex, h[1], Rect2((int(_t * 6.0 * Cfg.pace()) + int(h[2])) % 6 * FW, 0, FW, FH))


# ---------- tools and the Bestiary (2026-12-24) ----------

## Claude's own tools, each with a level from how much it did (battlelog.gd counts them from the chat logs).
func _draw_tools(r: Rect2) -> float:
	var tl: Array = model.get("tools", [])
	var f1 := Cfg.fs(13)
	var f2 := Cfg.fs(11)
	var inner := r.size.x - 28.0
	var per := clampi(int((inner + 10.0) / (150.0 * Cfg.scale() + 10.0)), 1, 6)
	var cw := (inner - 10.0 * (per - 1)) / per
	var ch := float(f1 + f2) + 32.0
	var shown := tl.slice(0, per * 4)
	var rows := maxi(1, ceili(float(shown.size()) / per))
	var tail := "Edits pay 2, a skill 3, a summon 5, anything else 1. In one battle the first 10 uses pay full, the next 20 half, the rest a fifth."
	var tail_h := _font.get_multiline_string_size(tail, HORIZONTAL_ALIGNMENT_LEFT, inner, f2).y
	r.size.y = float(Cfg.fs(14)) + 32.0 + rows * (ch + 8.0) + tail_h + 12.0
	var y := _card(r, "TOOLS", "Claude's own tools · counting since %s%s" % [str(model.get("logged", "today")), " · top %d of %d" % [shown.size(), tl.size()] if tl.size() > shown.size() else ""], _head, _font)
	var x := r.position.x + 14.0
	if shown.is_empty():
		draw_string(_font, Vector2(x, y + f1), _fit(_font, "Nothing yet. Each tool Claude uses gets its own level here after the first finished battle.", inner, f1), HORIZONTAL_ALIGNMENT_LEFT, -1, f1, Look.dim())
	for i in shown.size():
		var t: Array = shown[i]
		var c: Dictionary = t[1]
		var cr := Rect2(x + (i % per) * (cw + 10.0), y + floori(float(i) / per) * (ch + 8.0), cw, ch)
		draw_rect(cr, Color(Look.col("panel_alt"), 0.7), true)
		var lvt := "Lv %d" % int(c["level"])
		var lw := _bold.get_string_size(lvt, HORIZONTAL_ALIGNMENT_LEFT, -1, f1).x
		draw_string(_bold, Vector2(cr.end.x - lw - 8.0, cr.position.y + 6 + f1), lvt, HORIZONTAL_ALIGNMENT_LEFT, -1, f1, Look.col("gold"))
		draw_string(_font, Vector2(cr.position.x + 8, cr.position.y + 6 + f1), _fit(_font, str(t[0]), cw - lw - 24.0, f1), HORIZONTAL_ALIGNMENT_LEFT, -1, f1, Look.col("text"))
		var hb := Rect2(cr.position.x + 8, cr.position.y + 13 + f1, cw - 16.0, 5)
		draw_rect(hb, Color(1, 1, 1, 0.08), true)
		draw_rect(Rect2(hb.position, Vector2(hb.size.x * clampf(float(c["into"]) / maxf(1.0, float(c["need"])), 0.0, 1.0), 5)), Look.col("accent"), true)
		draw_string(_font, Vector2(cr.position.x + 8, hb.end.y + 4 + f2), _fit(_font, "%d use%s · %d / %d" % [int(t[2]), "" if int(t[2]) == 1 else "s", int(c["into"]), int(c["need"])], cw - 16.0, f2), HORIZONTAL_ALIGNMENT_LEFT, -1, f2, Look.dim())
	y += rows * (ch + 8.0)
	_wrap(_font, Vector2(x, y), tail, inner, f2, Look.dim())
	return r.end.y


const Monsters := preload("res://monsters.gd")
var _beast_tex := {}


## Every species with its own art: [id, name, colour, size].
static func _species() -> Array:
	var out: Array = []
	for sz in ["solo", "party", "boss"]:
		for m in Monsters.ORIGINALS[sz]:
			out.append([str(m[0]), str(m[1]), str(m[2]), sz])
	return out


func _beasts_seen() -> int:
	var b: Dictionary = model.get("beasts", {})
	return _species().filter(func(s): return b.has(s[0])).size()


## One entry per species: a dark shape until you beat it once, then its portrait, tally and toughest fight.
## Wear a beaten species' look in fights of one size (#39). Only the picture changes: names, levels and the tally stay.
func wear(size_name: String, id: String) -> void:
	var skins: Dictionary = (Cfg.data.get("mon_skin", {}) as Dictionary).duplicate()
	if str(skins.get(size_name, "")) == id or id == "":
		skins.erase(size_name)
	else:
		skins[size_name] = id
	Cfg.data["mon_skin"] = skins
	Cfg.save_cfg()
	queue_redraw()


func _skin_menu(id: String) -> void:
	var pm := PopupMenu.new()
	add_child(pm)
	var skins: Dictionary = Cfg.data.get("mon_skin", {})
	for k in ["solo", "party", "boss"]:
		pm.add_check_item("Use this look in %s fights" % k)
		pm.set_item_checked(pm.item_count - 1, str(skins.get(k, "")) == id)
	pm.add_separator()
	pm.add_item("Usual monsters everywhere")
	pm.add_item("Look closer")
	pm.index_pressed.connect(func(i):
		if i == 5:
			look_closer.emit(id)
		elif i < 3:
			wear(["solo", "party", "boss"][i], id)
		else:
			Cfg.data["mon_skin"] = {}
			Cfg.save_cfg()
			queue_redraw())
	pm.popup_hide.connect(pm.queue_free, CONNECT_DEFERRED)
	pm.position = Vector2i(get_window().position) * (0 if get_viewport().gui_embed_subwindows else 1) + Vector2i(get_viewport().get_mouse_position())
	pm.popup()


func _draw_bestiary(r: Rect2) -> float:
	var sp := _species()
	var got: Dictionary = model.get("beasts", {})
	var f1 := Cfg.fs(12)
	var f2 := Cfg.fs(11)
	var inner := r.size.x - 28.0
	var pic := 60.0
	var per := clampi(int((inner + 10.0) / (190.0 * Cfg.scale() + 10.0)), 1, 3)
	var cw := (inner - 10.0 * (per - 1)) / per
	var ch := maxf(pic + 12.0, float(f1 + f2 * 2) + 26.0)
	var rows := ceili(float(sp.size()) / per)
	r.size.y = float(Cfg.fs(14)) + 32.0 + rows * (ch + 8.0) + 6.0
	var y := _card(r, "BESTIARY", "%d of %d species beaten · click one to use its look in your fights" % [_beasts_seen(), sp.size()], _head, _font)
	for i in sp.size():
		var s: Array = sp[i]
		var b: Dictionary = got.get(s[0], {})
		var cr := Rect2(r.position.x + 14.0 + (i % per) * (cw + 10.0), y + floori(float(i) / per) * (ch + 8.0), cw, ch)
		var sc: Color = {"solo": Color("2EC4A0"), "party": Color("3399FF"), "boss": Color("D2283C")}[s[3]]
		draw_rect(cr, Color(Look.col("panel_alt"), 0.7), true)
		draw_rect(Rect2(cr.position, Vector2(3, ch)), sc if not b.is_empty() else Color(sc, 0.35), true)
		if not _beast_tex.has(s[0]):
			var img := Look.load_image("res://sprites/tonzoffun/portraits/%s-portrait.png" % s[0])
			_beast_tex[s[0]] = ImageTexture.create_from_image(img) if img else null
		var tex: Texture2D = _beast_tex[s[0]]
		if tex:
			draw_texture_rect(tex, Rect2(cr.position + Vector2(9, (ch - pic) * 0.5), Vector2(pic, pic)), false, Color.WHITE if not b.is_empty() else Color(0, 0, 0, 0.75))
		var tx := cr.position.x + pic + 18.0
		var tw := cr.end.x - tx - 6.0
		var ty := cr.position.y + 8.0 + f1
		if b.is_empty():
			draw_string(_font, Vector2(tx, ty), "???", HORIZONTAL_ALIGNMENT_LEFT, -1, f1, Look.dim())
			draw_string(_font, Vector2(tx, ty + 6 + f2), _fit(_font, "%s fights" % str(s[3]).capitalize(), tw, f2), HORIZONTAL_ALIGNMENT_LEFT, -1, f2, Color(Look.dim(), 0.7))
			continue
		var skins: Dictionary = Cfg.data.get("mon_skin", {})
		var where := ["solo", "party", "boss"].filter(func(k): return str(skins.get(k, "")) == str(s[0]))
		if _hover == _add_row(cr, ["skin_menu", str(s[0])]):
			draw_rect(cr, Color(1, 1, 1, 0.06), true)
		if not where.is_empty():
			draw_rect(cr, Look.col("gold"), false, 1.5)
		draw_string(_bold, Vector2(tx, ty), _fit(_bold, str(s[1]), tw, f1), HORIZONTAL_ALIGNMENT_LEFT, -1, f1, Color(str(s[2])).lightened(0.25))
		draw_string(_font, Vector2(tx, ty + 6 + f2), _fit(_font, "beaten %d time%s" % [int(b.get("n", 0)), "" if int(b.get("n", 0)) == 1 else "s"], tw, f2), HORIZONTAL_ALIGNMENT_LEFT, -1, f2, Look.col("text"))
		draw_string(_font, Vector2(tx, ty + 11 + f2 * 2), _fit(_font, "toughest: %d calls" % int(b.get("best", 0)) if where.is_empty() else "worn in %s fights" % " and ".join(where), tw, f2), HORIZONTAL_ALIGNMENT_LEFT, -1, f2, Look.dim() if where.is_empty() else Look.col("gold"))
	return r.end.y


# ---------- the Armory: what we built ourselves (2026-12-24) ----------

signal armory_act(what: String, value: String)   # arm_open: show the file · arm_add · arm_remove
const ArmoryFeed := preload("res://armoryfeed.gd")
var arm_shelf := "skill"
const ARM_COL := {"skill": "FFB13B", "mod": "B36BFF", "script": "4AA3FF", "gpt": "3DDC84", "mine": "FF7FB0", "game": "FF8A3C"}


func _draw_armory(r: Rect2) -> float:
	var all: Array = model.get("armory", [])
	var uses: Dictionary = model.get("skill_uses", {})
	var f1 := Cfg.fs(13)
	var f2 := Cfg.fs(11)
	var inner := r.size.x - 28.0
	var x0 := r.position.x + 14.0
	var list := all.filter(func(i): return i["kind"] == arm_shelf)
	var per := clampi(int((inner + 10.0) / (230.0 * Cfg.scale() + 10.0)), 1, 6)
	var cw := (inner - 10.0 * (per - 1)) / per
	var ch := float(f1) + float(f2) * 2.0 + 34.0
	var rows := maxi(1, ceili(float(list.size()) / per))
	# Shelf buttons wrap when the panel is narrow: measure them first
	var chips: Array = []
	for k in ArmoryFeed.KINDS:
		chips.append(["%s (%d)" % [k[1], all.filter(func(i): return i["kind"] == k[0]).size()], ["arm_shelf", k[0]], k[0] == arm_shelf])
	chips.append(["+ Add one", ["arm_add", ""], false])
	var lines := 1
	var cx := 0.0
	for c in chips:
		var w := _font.get_string_size(c[0], HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(12)).x + 32.0
		if cx + w > inner and cx > 0.0:
			cx = 0.0
			lines += 1
		cx += w
	r.size.y = float(Cfg.fs(14)) + 32.0 + lines * (_chip_h() + 6.0) + 6.0 + rows * (ch + 8.0) + 6.0
	var y := _card(r, "ARMORY", "%d of your own tools · GRIND finds them by itself · click one to see its file" % all.size(), _head, _font)
	cx = 0.0
	for c in chips:
		var w2 := _font.get_string_size(c[0], HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(12)).x + 32.0
		if cx + w2 > inner and cx > 0.0:
			cx = 0.0
			y += _chip_h() + 6.0
		_opt_chip(Vector2(x0 + cx, y), c[0], c[1], true, c[2], Look.col("good") if c[1][0] == "arm_add" else Look.col("accent"))
		cx += w2
	y += _chip_h() + 12.0
	if list.is_empty():
		draw_string(_font, Vector2(x0, y + f1), "Nothing here yet. \"+ Add one\" puts anything on this shelf." if arm_shelf == "mine" else ("None found. Put each mod in its own folder inside a \"mods\" folder in a tab's folder, or name your mods folder in Settings › Files & tools." if arm_shelf == "game" else "None found on this PC. What you add to Claude or ChatGPT shows up here by itself."), HORIZONTAL_ALIGNMENT_LEFT, inner, f1, Look.dim())
	for i in list.size():
		var it: Dictionary = list[i]
		var cr := Rect2(x0 + (i % per) * (cw + 10.0), y + floori(float(i) / per) * (ch + 8.0), cw, ch)
		var col := Color(str(ARM_COL[it["kind"]]))
		var ri := _add_row(cr, ["arm_open", it["path"]])
		draw_rect(cr, Color(Look.col("panel_alt"), 0.95 if _hover == ri else 0.7), true)
		draw_rect(Rect2(cr.position, Vector2(4, ch)), col, true)
		if _hover == ri:
			draw_rect(cr, Color(col, 0.8), false, 1.0)
		var right := "%d×" % int(uses.get(it["name"], 0)) if int(uses.get(it["name"], 0)) > 0 else ""
		var rw := _font.get_string_size(right, HORIZONTAL_ALIGNMENT_LEFT, -1, f2).x
		if it["kind"] == "mine":   # its own small remove button
			var sure: bool = _arm_sure == str(it["name"])
			var xw := _font.get_string_size("Remove?", HORIZONTAL_ALIGNMENT_LEFT, -1, f2).x + 10.0 if sure else 19.0
			var xr := Rect2(cr.end.x - xw - 5.0, cr.position.y + 5.0, xw, 19)
			_add_row(xr, ["arm_remove", it["name"]])
			_rows.insert(0, _rows.pop_back())   # checked before the card under it
			draw_string(_font, xr.position + Vector2(4, 15), "Remove?" if sure else "×", HORIZONTAL_ALIGNMENT_LEFT, -1, f2 if sure else 15, Look.col("bad").lightened(0.2) if sure else Look.dim())
			rw = xw + 1.0
		elif right != "":
			draw_string(_font, Vector2(cr.end.x - rw - 8.0, cr.position.y + 8.0 + f1), right, HORIZONTAL_ALIGNMENT_LEFT, -1, f2, Look.dim())
		var nm := ("/" if it["kind"] == "skill" else "") + str(it["name"])
		draw_string(_bold, Vector2(cr.position.x + 12, cr.position.y + 8 + f1), _fit(_bold, nm, cw - rw - 28.0, f1), HORIZONTAL_ALIGNMENT_LEFT, -1, f1, col.lightened(0.2))
		draw_multiline_string(_font, Vector2(cr.position.x + 12, cr.position.y + 16 + f1 + _font.get_ascent(f2)), str(it["about"]), HORIZONTAL_ALIGNMENT_LEFT, cw - 22.0, f2, 2, Color(Look.col("text"), 0.8))
	return r.end.y


# ---------- the collection log (2026-12-24; user yes 2026-12-10) ----------

## Everything there is to collect: [shelf, [[key, name, colour], ...]]. The Bestiary keeps the monsters.
func _log_shelves() -> Array:
	var out: Array = []
	var pigs: Array = []
	for id in ITEMS:
		if str(ITEMS[id][2]) == "pigment" and str(ITEMS[id][4]) != "skin" and (str(ITEMS[id][4]) != "personal" or personal_on()):
			pigs.append(["pig:" + id, str(ITEMS[id][0]).replace(" pigment", ""), str(ITEMS[id][3])])
	out.append(["DICE COLOURS", pigs])
	out.append(["DICE SIZES", MOLDS.map(func(m): return ["die:" + str(m[0]), str(m[0]), "FFB13B"])])
	for sh in [["POTIONS", POTIONS], ["DISHES", DISHES]]:
		var rows: Array = []
		for rec in sh[1]:
			if str(rec[3]) != "personal" or personal_on():
				rows.append(["made:" + str(rec[0]), str(rec[0]), str(rec[2])])
		out.append([sh[0], rows])
	return out


## What you've ever had. Once found it stays found, even after it's used up, so finds are kept in guild.json.
func _log_update() -> void:
	if practice:
		return
	var found: Dictionary = state.get("log", {}) if state.get("log") is Dictionary else {}
	var before := found.size()
	var have := earned(model.get("done", []), personal_on())
	for id in (state.get("got", {}) as Dictionary):
		have[id] = int(have.get(id, 0)) + int(state["got"][id])
	for id in have:
		if int(have[id]) > 0 and ITEMS.has(id) and str(ITEMS[id][2]) == "pigment":
			found["pig:" + str(id)] = true
	for d in state.get("dice", []):
		found["die:" + str(d.get("mold", ""))] = true
		found["pig:" + str(d.get("pig", ""))] = true
	for nm in (state.get("made", {}) if state.get("made") is Dictionary else {}):
		found["made:" + str(nm)] = true
	if int(state.get("potions", 0)) > 0:
		found["made:Healing Potion"] = true
	if int(state.get("tea", 0)) > 0 or str(Cfg.camp_meal.get("what", "")) == "tea":
		found["made:Blue Leaf Tea"] = true
	state["log"] = found
	if found.size() != before:
		save_state()


func _log_count() -> Array:
	var found: Dictionary = state.get("log", {}) if state.get("log") is Dictionary else {}
	var n := 0
	var all := 0
	for sh in _log_shelves():
		for e in sh[1]:
			all += 1
			n += 1 if found.has(e[0]) else 0
	return [n, all]


func _draw_log(r: Rect2) -> float:
	_log_update()
	var found: Dictionary = (state.get("log", {}) if state.get("log") is Dictionary else {})
	var f := Cfg.fs(12)
	var ch := float(f) + 10.0
	var x0 := r.position.x + 14.0
	var cnt := _log_count()
	# Measure first (nothing painted), then draw
	for paint in [false, true]:
		var y := r.position.y + float(Cfg.fs(14)) + 22.0
		if paint:
			_card(r, "COLLECTION LOG", "%d of %d found so far · ??? = not yet · monsters are in the Bestiary" % cnt, _head, _font)
		for sh in _log_shelves():
			var got: int = (sh[1] as Array).filter(func(e): return found.has(e[0])).size()
			if paint:
				draw_string(_bold, Vector2(x0, y + f), "%s  %d/%d" % [sh[0], got, (sh[1] as Array).size()], HORIZONTAL_ALIGNMENT_LEFT, -1, f, Look.col("gold") if got == (sh[1] as Array).size() else Look.col("text"))
			y += float(f) + 8.0
			var x := x0
			for e in sh[1]:
				var on: bool = found.has(e[0])
				var tx: String = e[1] if on else "???"
				var w := _font.get_string_size(tx, HORIZONTAL_ALIGNMENT_LEFT, -1, f).x + 28.0
				if x + w > r.end.x - 14.0 and x > x0:
					x = x0
					y += ch + 5.0
				if paint:
					var cr := Rect2(x, y, w, ch)
					var c := Color(str(e[2])) if on else Color(1, 1, 1, 0.25)
					draw_rect(cr, Color(c, 0.12 if on else 0.04), true)
					draw_rect(cr, Color(c, 0.6 if on else 0.2), false, 1.0)
					draw_circle(Vector2(x + 11.0, y + ch * 0.5), 4.5, c)
					draw_string(_font, Vector2(x + 20.0, y + 4.0 + _font.get_ascent(f)), tx, HORIZONTAL_ALIGNMENT_LEFT, -1, f, Look.col("text") if on else Look.dim())
				x += w + 5.0
			y += ch + 10.0
		r.size.y = y - r.position.y + 4.0
	return r.end.y


# ---------- sprites in use ----------

const SLOTS := [["stranger", "Ranger", "reads and searches"], ["kite", "Attacker", "file edits"], ["abe", "Healer", "test runs"],
	["mage", "Mage", "shell commands (Bash, PowerShell)"], ["summoner", "Summoner", "agent calls (summons going out)"]]


## The drop-down of every hero sprite; the pick fills that job (any sprite can do any job).
func _open_pick(slot: String, at: Vector2) -> void:
	if _pick_menu == null:
		_pick_menu = PopupMenu.new()
		add_child(_pick_menu)
		_pick_menu.id_pressed.connect(func(id: int):
			var ch: Array = Cfg.HERO_CHOICES[id]
			var key: String = Look.HERO_SLOT_KEY[_pick_slot][0]
			hero_set.emit(key, str(ch[1])))
	_pick_slot = slot
	_pick_menu.clear()
	var cur := Look.hero_pick(slot)
	for i in (Cfg.HERO_CHOICES as Array).size():
		var ch: Array = Cfg.HERO_CHOICES[i]
		_pick_menu.add_radio_check_item(str(ch[0]), i)
		_pick_menu.set_item_checked(i, str(ch[1]) == cur)
	_pick_menu.position = Vector2i(get_screen_position() + at)
	_pick_menu.popup()


func _draw_sprites(r: Rect2) -> float:
	var f1 := Cfg.fs(13)
	var f2 := Cfg.fs(11)
	var s := 0.62
	var sh := FH * s + 12.0
	var line_h := float(f2) + 5.0
	var slot_h := maxf(sh, float(f1) + 10.0 + line_h * 3.0 + 6.0)
	var foot := "Your own art: put a PNG sheet in your theme's folder and list it under \"sprites\" in its theme.json."
	r.size.y = float(Cfg.fs(14)) + 32.0 + SLOTS.size() * (slot_h + 8.0) + _font.get_multiline_string_size(foot, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 28.0, f2).y + 12.0
	_pick_rects.clear()
	var y := _card(r, "SPRITES IN USE", "who plays each part · click a name to swap it, a picture for a close-up", _head, _font)
	var x := r.position.x + 14.0
	for sl in SLOTS:
		var k := str(sl[0])
		var box := Rect2(x, y, FW * s + 8.0, FH * s + 8.0)
		draw_rect(box, Color(0, 0, 0, 0.25), true)
		draw_rect(box, Color(Look.col("border"), 0.8), false, 1.0)
		var close_id := Look.hero_pick(k) if Look.hero_pick(k) != "" else k
		if _hover == _add_row(box, ["closer", close_id]):
			draw_rect(box, Look.col("gold"), false, 2.0)
		var tex: Texture2D = _tex.get(k)
		if tex:
			draw_texture_rect_region(tex, Rect2(box.position + Vector2(4, 4), Vector2(FW, FH) * s), Rect2(0, 0, FW, FH))
		var tx := box.end.x + 12.0
		var tww := r.end.x - 14.0 - tx
		var job: String = {"stranger": "Ranger", "kite": "Attacker", "abe": "Healer", "mage": "Mage", "summoner": "Summoner"}.get(k, "")
		var nm_txt := Look.hero_name(k) + "  ▾"
		var nm_w := _bold.get_string_size(nm_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, f1).x
		var nm_r := Rect2(tx - 4.0, y + 1.0, nm_w + 8.0, float(f1) + 6.0)
		if Look.originals():
			draw_rect(nm_r, Color(Look.col("gold"), 0.12), true)
			draw_rect(nm_r, Color(Look.col("gold"), 0.45), false, 1.0)
			_pick_rects[k] = nm_r
		draw_string(_bold, Vector2(tx, y + f1), nm_txt if Look.originals() else Look.hero_name(k), HORIZONTAL_ALIGNMENT_LEFT, -1, f1, Look.col("gold"))
		draw_string(_font, Vector2(nm_r.end.x + 8.0, y + f1), job, HORIZONTAL_ALIGNMENT_LEFT, -1, f2, Look.dim())
		var path := Look.sprite_path(k)
		var builtin := path.begins_with("res://")
		draw_string(_font, Vector2(tx, y + f1 + 6 + f2), _fit(_font, (("Original art by Tonzoffun" if path.contains("/tonzoffun/") else "Built-in sprite") if builtin else "From the theme: " + path.get_file()), tww, f2), HORIZONTAL_ALIGNMENT_LEFT, -1, f2, Look.col("text"))
		var ok := tex != null and tex.get_width() == FW * 8 and (tex.get_height() == FH * 5 or tex.get_height() == FH * 9)
		var sz := "missing" if tex == null else "%d × %d" % [tex.get_width(), tex.get_height()]
		if not ok:   # the sheet's measurements matter only when they're wrong
			draw_string(_font, Vector2(tx, y + f1 + 6 + f2 + line_h * 2.0), _fit(_font, "This picture's size is wrong (%s). It has to be 768 × 936 or 768 × 520." % sz, tww, f2), HORIZONTAL_ALIGNMENT_LEFT, -1, f2, Look.col("warn"))
		draw_string(_font, Vector2(tx, y + f1 + 6 + f2 + line_h), _fit(_font, "Steps in for: " + str(sl[2]), tww, f2), HORIZONTAL_ALIGNMENT_LEFT, -1, f2, Look.dim())
		y += slot_h + 8.0
	_wrap(_font, Vector2(x, y), foot, r.size.x - 28.0, f2, Look.dim())
	return r.end.y


# ---------- loot shelf ----------

func _tier_color(tier: String) -> Color:
	for t in TIERS:
		if str(t[0]) == tier:
			return Color(str(t[2]))
	return Look.dim()


## Tonzoffun's 32 px icons (2026-12-25): item id -> file in sprites/tonzoffun/extras/icons
const ITEM_ART := {"resin": "dice-resin", "herb": "healing-herb", "mushroom": "red-mushroom", "blueleaf": "blue-leaf", "water": "spring-water",
	"ember": "ember-pepper", "ribs": "rack-of-ribs", "flour": "flour-sack", "sugar": "sugar", "crumbs": "burnt-crumbs", "glowcap": "glowcap",
	"honey": "wild-honey", "frostberry": "frost-berry", "amdust": "amethyst-dust", "melon": "melon-rind", "salt": "smoked-salt",
	"stardust": "stardust", "cordyceps": "cordyceps", "rootveg": "root-vegetable", "mandragora": "mandragora", "potion": "health-potion-bottle",
	"gem": "spirit-gem", "d20gold": "gold-d20", "tea": "blue-leaf-tea"}
const POTION_ART := {"E05A7A": "healing-potion", "4AA3FF": "mana-draught", "FF8A3C": "fire-tonic", "B9E6FF": "star-elixir"}


func _item_icon(id: String, c: Vector2, rad: float, ci: CanvasItem = null) -> void:
	if ci == null:
		ci = self
	var it: Array = ITEMS.get(id, ["", "common", "material", "FFFFFF", ""])
	var col := Color(str(it[3]))
	var tc := _tier_color(str(it[1]))
	var art: String = ITEM_ART.get(id, "")
	if art != "" and Look.icon(ci, "icons/" + art, c, rad * 2.5):
		return   # Tonzoffun's icon; the shapes below are for everything without one
	if id == "resin":   # a drop of resin
		var dp := PackedVector2Array()
		for k in 16:
			var a := k * TAU / 16.0
			dp.append(c + Vector2(cos(a) * rad * 0.8, sin(a) * rad * 0.8 + rad * 0.15) if sin(a) > -0.3 else c + Vector2(cos(a) * rad * 0.8 * (1.0 + sin(a)) * 1.4, -rad + (1.0 + sin(a)) * rad * 0.6))
		ci.draw_colored_polygon(dp, col)
		ci.draw_circle(c + Vector2(-rad * 0.25, rad * 0.1), rad * 0.18, Color(1, 1, 1, 0.6))
	elif id == "water":   # a water drop
		var wd := PackedVector2Array()
		for k in 18:
			var a := k * TAU / 18.0
			var rr := rad * 0.75
			wd.append(c + Vector2(cos(a) * rr, sin(a) * rr + rad * 0.2) if sin(a) > -0.35 else c + Vector2(cos(a) * rr * (1.0 + sin(a)) * 1.5, -rad + (1.0 + sin(a)) * rad * 0.65))
		ci.draw_colored_polygon(wd, col)
		ci.draw_circle(c + Vector2(-rad * 0.22, rad * 0.15), rad * 0.16, Color(1, 1, 1, 0.75))
	elif id == "tea":   # a teacup with steam
		ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-rad * 0.8, -rad * 0.2), c + Vector2(rad * 0.8, -rad * 0.2), c + Vector2(rad * 0.5, rad * 0.7), c + Vector2(-rad * 0.5, rad * 0.7)]), Color("F2EEE6"))
		ci.draw_line(c + Vector2(-rad * 0.7, -rad * 0.12), c + Vector2(rad * 0.7, -rad * 0.12), col, 2.0, true)
		ci.draw_arc(c + Vector2(rad * 0.85, rad * 0.2), rad * 0.25, -PI / 2, PI / 2, 8, Color("F2EEE6"), 1.5, true)
		for k in 2:
			ci.draw_arc(c + Vector2(-rad * 0.25 + k * rad * 0.45, -rad * 0.65), rad * 0.18, PI * 0.5, PI * 1.5, 6, Color(1, 1, 1, 0.6), 1.2, true)
	elif _ingredient_icon(ci, id, col, c, rad):
		pass
	elif id == "herb" or id == "blueleaf":   # a leaf
		ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-rad, rad * 0.7), c + Vector2(-rad * 0.2, -rad * 0.6), c + Vector2(rad, -rad), c + Vector2(rad * 0.4, rad * 0.2)]), col)
		ci.draw_line(c + Vector2(-rad, rad * 0.7), c + Vector2(rad * 0.7, -rad * 0.7), col.darkened(0.4), 1.0, true)
	elif id == "mushroom":   # a red cap with white spots on a stem
		ci.draw_rect(Rect2(c + Vector2(-rad * 0.22, -rad * 0.1), Vector2(rad * 0.44, rad)), Color("EDE6D6"), true)
		var cap := PackedVector2Array()
		for k in 13:
			cap.append(c + Vector2.from_angle(PI + k * PI / 12.0) * Vector2(rad, rad * 0.8))
		ci.draw_colored_polygon(cap, col)
		ci.draw_circle(c + Vector2(-rad * 0.35, -rad * 0.4), rad * 0.13, Color.WHITE)
		ci.draw_circle(c + Vector2(rad * 0.3, -rad * 0.5), rad * 0.11, Color.WHITE)
	elif str(it[2]) == "mold":
		_mold_icon(ci, c, rad * 0.9, id.trim_prefix("mold_"))
	else:
		_item_icon_kind(ci, id, it, col, c, rad)
	ci.draw_arc(c, rad + 2.0, 0.0, TAU, 20, Color(tc, 0.8), 1.2, true)


## Small drawings for the kitchen and alchemy ingredients (2026-12-06; they all shared a diamond before).
func _ingredient_icon(ci: CanvasItem, id: String, col: Color, c: Vector2, r: float) -> bool:
	match id:
		"ember":   # a chili pepper
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.9, -r * 0.4), c + Vector2(r * 0.2, -r * 0.6), c + Vector2(r, r * 0.8), c + Vector2(-r * 0.2, r * 0.1)]), col)
			ci.draw_line(c + Vector2(-r * 0.9, -r * 0.4), c + Vector2(-r * 1.0, -r * 0.9), Color("3c7a2a"), 2.0)
		"ribs":
			ci.draw_rect(Rect2(c - Vector2(r, r * 0.55), Vector2(r * 2.0, r * 1.1)), col, true)
			for k in 3:
				ci.draw_line(c + Vector2(-r * 0.6 + k * r * 0.6, -r * 0.55), c + Vector2(-r * 0.6 + k * r * 0.6, -r * 1.0), Color("efe6cf"), 2.0)
		"flour":   # a sack tied at the top
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.8, r), c + Vector2(r * 0.8, r), c + Vector2(r * 0.6, -r * 0.4), c + Vector2(-r * 0.6, -r * 0.4)]), col)
			ci.draw_line(c + Vector2(-r * 0.4, -r * 0.5), c + Vector2(r * 0.4, -r * 0.5), Color("8a6a3c"), 2.0)
		"sugar":   # two cubes
			ci.draw_rect(Rect2(c + Vector2(-r, -r * 0.2), Vector2(r, r)), col, true)
			ci.draw_rect(Rect2(c + Vector2(-r * 0.2, -r * 0.9), Vector2(r, r)), col.darkened(0.08), true)
		"crumbs":
			for k in 4:
				ci.draw_circle(c + Vector2(cos(k * 1.7) * r * 0.6, sin(k * 2.3) * r * 0.5), r * 0.3, col)
		"glowcap", "cordyceps":   # a glowing mushroom
			ci.draw_rect(Rect2(c + Vector2(-r * 0.2, 0), Vector2(r * 0.4, r)), Color("e8e2d0"), true)
			ci.draw_circle(c + Vector2(0, -r * 0.1), r * 0.75, col)
			ci.draw_circle(c + Vector2(0, -r * 0.1), r * 1.0, Color(col, 0.25))
		"honey":   # a jar
			ci.draw_rect(Rect2(c + Vector2(-r * 0.7, -r * 0.5), Vector2(r * 1.4, r * 1.5)), col, true)
			ci.draw_rect(Rect2(c + Vector2(-r * 0.8, -r * 0.9), Vector2(r * 1.6, r * 0.4)), Color("8a5a2e"), true)
		"frostberry":
			for k in 3:
				ci.draw_circle(c + Vector2(-r * 0.45 + k * r * 0.45, r * 0.2 - (k % 2) * r * 0.5), r * 0.45, col)
		"amdust", "stardust", "salt":   # a little heap that sparkles
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r, r * 0.7), c + Vector2(r, r * 0.7), c + Vector2(0, -r * 0.5)]), col)
			ci.draw_circle(c + Vector2(r * 0.4, -r * 0.6), r * 0.18, Color.WHITE)
		"melon":   # a slice
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r, -r * 0.2), c + Vector2(r, -r * 0.2), c + Vector2(0, r)]), Color("e8546a"))
			ci.draw_line(c + Vector2(-r, -r * 0.3), c + Vector2(r, -r * 0.3), col, 3.0)
		"rootveg", "mandragora":   # a root with leaves
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.5, -r * 0.3), c + Vector2(r * 0.5, -r * 0.3), c + Vector2(0, r)]), col)
			ci.draw_line(c + Vector2(0, -r * 0.3), c + Vector2(-r * 0.4, -r), Color("3f9a3a"), 2.0)
			ci.draw_line(c + Vector2(0, -r * 0.3), c + Vector2(r * 0.4, -r), Color("3f9a3a"), 2.0)
		_:
			return false
	return true


func _item_icon_kind(ci: CanvasItem, id: String, it: Array, col: Color, c: Vector2, rad: float) -> void:
	match str(it[2]):
		"pigment":
			if id == "watermelon":
				ci.draw_circle(c, rad, Color("2E8B3D"))
				ci.draw_circle(c, rad * 0.75, col)
				ci.draw_circle(c + Vector2(-rad * 0.25, 0), 1.2, Color.BLACK)
				ci.draw_circle(c + Vector2(rad * 0.25, rad * 0.2), 1.2, Color.BLACK)
			else:
				ci.draw_circle(c, rad, col)
				ci.draw_arc(c, rad, 0.0, TAU, 20, Color(1, 1, 1, 0.45), 1.0, true)
		"potion":
			ci.draw_rect(Rect2(c + Vector2(-rad * 0.3, -rad), Vector2(rad * 0.6, rad * 0.5)), Color(1, 1, 1, 0.7), true)
			ci.draw_circle(c + Vector2(0, rad * 0.25), rad * 0.75, col)
		"treasure":
			var pts := PackedVector2Array()
			for i in 10:
				var a := -PI / 2.0 + i * TAU / 10.0
				pts.append(c + Vector2(cos(a), sin(a)) * (rad if i % 2 == 0 else rad * 0.45))
			ci.draw_colored_polygon(pts, col)
		_:
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -rad), c + Vector2(rad, 0), c + Vector2(0, rad), c + Vector2(-rad, 0)]), col)



## The loot shelves, by what uses them: [key, title, what uses it].
const SHELVES := [["dice", "DICE MATERIALS", "the Forge: Dice Resin and a pigment cast a die"], ["mold", "MOLDS", "the Forge: one mold per die; 3 fuse into the next size"],
	["alchemy", "ALCHEMY INGREDIENTS", "the Alchemy bench: potions"], ["kitchen", "KITCHEN INGREDIENTS", "the Kitchen: tea and food for camp"],
	["treasure", "TREASURES & FINISHED ITEMS", "kept as they are"]]


static func _shelf_of(id: String) -> String:
	var kind := str(ITEMS[id][2])
	if kind == "pigment" or id == "resin":
		return "dice"
	if kind == "mold":
		return "mold"
	if kind != "material":
		return "treasure"
	for p in POTIONS:   # an ingredient sits on the shelf of whatever uses it first: potions, then the kitchen
		if (p[1] as Dictionary).has(id):
			return "alchemy"
	return "kitchen"


## Recipes from reward preview v3: [name, {item: n}, colour, pack].
## Healing Potion keeps its 2-ingredient recipe (decided earlier); its count stays in state.potions.
const POTIONS := [["Healing Potion", {"mushroom": 1, "herb": 1}, "E05A7A", ""],
	["Mana Draught", {"blueleaf": 1, "amdust": 1, "water": 1}, "4AA3FF", ""],
	["Fire Tonic", {"ember": 1, "glowcap": 1, "water": 1}, "FF8A3C", ""],
	["Star Elixir", {"stardust": 1, "frostberry": 1, "honey": 1}, "B9E6FF", ""]]
## Dishes: [name, {item: n}, colour, pack, kind]. kind "tea" = the kettle and cups, "soup" = the pot and bowls.
## One dish serves the whole party (three helpings).
const DISHES := [["Blue Leaf Tea", {"blueleaf": 1, "water": 1}, "3E8FC0", "", "tea"],
	["Spiced Jerky", {"ribs": 1, "ember": 1}, "8A3A22", "", "grill"],
	["Honey Bread", {"flour": 1, "honey": 1}, "D9A250", "", "grill"],
	["Mushroom Skewer", {"mushroom": 1, "glowcap": 1}, "B8553A", "", "grill"],
	["Fruit Bowl", {"melon": 1, "sugar": 1}, "E8546A", "", "fruit"],
	["Star Candy", {"stardust": 1, "sugar": 1}, "CFE4FF", "", "candy"],
	["Burnt Toast", {"crumbs": 5}, "3B2614", "", "toast"],
	["Crab Pie", {"flour": 1, "ribs": 1}, "C9925A", "personal", "grill"],
	["Crab Cakes", {"ribs": 1, "salt": 1, "flour": 1}, "B07A4A", "personal", "grill"],
	["Hot Pot", {"cordyceps": 1, "rootveg": 1, "water": 1}, "C8602A", "personal", "soup"],
	["Roast Drake", {"ribs": 1, "ember": 1, "mandragora": 1}, "7A4A2A", "personal", "grill"],
	["Stewed Cabbage", {"rootveg": 1, "salt": 1}, "7AA05A", "personal", "soup"]]


func can_make(need: Dictionary, have: Dictionary) -> bool:
	for id in need:
		if int(have.get(id, 0)) < int(need[id]):
			return false
	return true


## Make a potion or dish: spend its ingredients and count it (state.made, Healing Potion in state.potions).
func make_recipe(name: String, need: Dictionary) -> bool:
	if not can_make(need, owned()):
		return false
	for id in need:
		_spend(id, int(need[id]))
	if name == "Healing Potion":
		state["potions"] = int(state.get("potions", 0)) + 1
	elif name == "Blue Leaf Tea":
		state["tea"] = int(state.get("tea", 0)) + 3
	else:
		if not (state.get("made") is Dictionary):
			state["made"] = {}
		state["made"][name] = int(state["made"].get(name, 0)) + 1
	save_state()
	changed.emit()
	queue_redraw()
	return true


static func _tier_i(tier: String) -> int:
	for i in TIERS.size():
		if str(TIERS[i][0]) == tier:
			return i
	return 99


## ---- the Workshop's choices, kept in guild.json under "ws" (workshop.gd PREFS) ----
var batch := {}              # the batch on show: {items, spend, why, practice}; what you confirm is exactly this
var melt_offer := {}         # the recycling on show (Work.melt plus practice); confirming does exactly this
var melt_said := ""          # what the last one did
var dice_show := "all"
var find := ""               # an ingredient: both benches show only what uses it
var _bench_top := {"alchemy": 0, "kitchen": 0}
var _bench_area := {}        # bench -> [where its list was drawn, how many rows it can still go down]
var _rng := RandomNumberGenerator.new()


func prefs() -> Dictionary:
	return Work.prefs(state.get("ws"))


func _pref(k: String, v: Variant) -> void:
	var w := prefs()
	w[k] = v
	state["ws"] = w
	batch = {}   # another choice makes another batch
	melt_offer = {}
	melt_said = ""
	save_state()


## Dice you've had, as size and colour. Dice never go away, so this only grows.
func known_dice() -> Dictionary:
	var out := {}
	for d in state.get("dice", []):
		if not str(d.get("pig", "")) in DiceLook.SKINS:
			out[Work.pair(str(d.get("mold", "")), str(d.get("pig", "")))] = int(out.get(Work.pair(str(d.get("mold", "")), str(d.get("pig", ""))), 0)) + 1
	return out


static func colours() -> Array:
	return ITEMS.keys().filter(func(id): return str(ITEMS[id][2]) == "pigment" and str(ITEMS[id][4]) == "").map(func(id): return [id, _tier_i(str(ITEMS[id][1])) >= 2])


## The first look at a save from before loot packs: what it already has is old news. A brand-new player's first quests are not.
func _first_look() -> void:
	if Cfg.read_only or (state.get("seen_loot") is Dictionary and state.get("binder_seen") is Dictionary):
		return
	var done: Array = model.get("done", [])
	var fresh: bool = (state.get("spent", {}) as Dictionary).is_empty() and done.size() <= 5 and not state.has("log")
	if not (state.get("seen_loot") is Dictionary):
		state["seen_loot"] = {}
		if not fresh:
			for q in done:
				if q is Dictionary:
					state["seen_loot"][Work.quest_key(q)] = true
	if not (state.get("binder_seen") is Dictionary):
		state["binder_seen"] = {}
		if not fresh:
			for k in known_dice():
				state["binder_seen"][k] = true
	save_state()


## Finished quests whose loot you haven't opened yet. The loot itself is on the shelf already.
func new_loot() -> Array:
	var seen: Variant = state.get("seen_loot")
	if not (seen is Dictionary) or practice:
		return []
	var had := {}
	var out: Array = []
	for q in model.get("done", []):
		if q is Dictionary and not (seen as Dictionary).has(Work.quest_key(q)) and not had.has(Work.quest_key(q)):
			had[Work.quest_key(q)] = true
			out.append(q)
	return out


func _host() -> Control:
	var host: Control = self
	while host.get_parent() is Control:
		host = host.get_parent()
	return host


func _show_pack(title: String, note: String, cards: Array, treat := false) -> void:
	cards.sort_custom(func(a, b): return bool(a["fresh"]) and not bool(b["fresh"]))
	var t := party_treat() if treat else {}
	var p := Pack.new()
	p.treat_wanted.connect(func(): _row_clicked(["treat"]))
	p.open(_host(), title, note, cards, _treat_text(t))


func _die_card(mold: String, pig: String, fresh: bool, n := 1, sub := "") -> Dictionary:
	return {"title": "%s %s" % [_pig_name(pig), mold], "sub": sub if sub != "" else ("another one" if not fresh else ""), "fresh": fresh, "n": n,
		"draw": func(ci: CanvasItem, c: Vector2, rad: float):
			var pic := _die_pic(mold, pig)
			if pic:
				ci.draw_texture_rect(pic, Rect2(c - Vector2.ONE * rad * 1.5, Vector2.ONE * rad * 3.0), false)
			else:
				_draw_die(c, rad, mold, pig, str(faces(mold)) if mold != "d%" else "00", 0.0, ci)}


## Opens the loot of every finished quest you haven't looked at. Marked as seen first: showing it twice would be the lesser harm,
## losing it can't happen, because it never depended on this.
func open_pack() -> void:
	var qs := new_loot()
	if qs.is_empty():
		return
	var old: Array = (model.get("done", []) as Array).filter(func(q): return q is Dictionary and (state["seen_loot"] as Dictionary).has(Work.quest_key(q)))
	var before := _earned_now(old, personal_on())
	for id in (state.get("got", {}) as Dictionary):
		before[id] = 1
	var n := {}
	var cards: Array = []
	var known := {}
	for d in state.get("dice", []):
		if not d.has("found") or not qs.any(func(q): return Work.quest_key(q) == str(d["found"])):
			known[Work.pair(str(d["mold"]), str(d["pig"]))] = true
	for q in qs:
		for id in drops_for(q, personal_on()):
			n[id] = int(n.get(id, 0)) + 1
		var die := found_die(q)
		if not die.is_empty():
			var k := Work.pair(die["mold"], die["pig"])
			cards.append(_die_card(die["mold"], die["pig"], not known.has(k) and not die["pig"] in DiceLook.SKINS, 1, "ready-made"))
			known[k] = true
		state["seen_loot"][Work.quest_key(q)] = true
	for id in n:
		var item: String = id
		cards.append({"title": str(ITEMS[id][0]).replace(" pigment", ""), "sub": str(ITEMS[id][1]), "fresh": int(before.get(id, 0)) <= 0, "n": n[id], "draw": func(ci: CanvasItem, c: Vector2, rad: float): _item_icon(item, c, rad, ci)})
	save_state()
	_show_pack("Loot from %d finished quest%s" % [qs.size(), "" if qs.size() == 1 else "s"], "It's on your shelf already.", cards, true)


## A dish for the party, from what's cooked or what can be cooked without touching anything protected.
func party_treat() -> Dictionary:
	if practice:
		return {}
	return Work.treat(DISHES, state.get("made", {}) if state.get("made") is Dictionary else {}, owned(), prefs()["locks"], func(id): return maxi(0, _tier_i(str(ITEMS[id][1]))), func(d): return str(d[3]) == "" or personal_on())


## Gives the party its treat (party_treat): cooks it when it isn't ready and serves it, with one save, all of it or none of it.
## The Workshop and the 3D town both use this; whoever calls shows it afterwards. {ok, name, kind, col, practice} or {ok: false, why}.
func eat_treat() -> Dictionary:
	if practice:
		var p: Array = DISHES[1]
		return {"ok": true, "name": str(p[0]), "kind": str(p[4]), "col": str(p[2]), "practice": true}
	var t := party_treat()
	if t.is_empty():
		return {"ok": false, "why": "Nothing is cooked, and there's nothing you could cook without using something protected."}
	var d: Array = DISHES[int(t["i"])]
	if not t["ready"] and not can_make(d[1], owned()):
		return {"ok": false, "why": "Your stock changed, so nothing was cooked."}
	var was := {}
	for k in ["spent", "made", "meal"]:
		was[k] = (state[k] as Dictionary).duplicate(true) if state.get(k) is Dictionary else null
	if not state.get("made") is Dictionary:
		state["made"] = {}
	if t["ready"]:
		state["made"][d[0]] = int(state["made"][d[0]]) - 1
	else:
		for id in d[1]:
			_spend(id, int(d[1][id]))
	state["meal"] = {"what": d[0], "until": Time.get_unix_time_from_system() + MEAL_MIN * 60.0}
	if not save_state():   # couldn't be written: as if it never happened
		for k in was:
			if was[k] == null:
				state.erase(k)
			else:
				state[k] = was[k]
		return {"ok": false, "why": "It couldn't be saved, so nothing was used."}
	Cfg.camp_meal = state["meal"]
	changed.emit()
	queue_redraw()
	return {"ok": true, "name": str(d[0]), "kind": str(d[4]), "col": str(d[2]), "practice": false}


func _treat_text(t: Dictionary) -> String:
	if t.is_empty():
		return ""
	var d: Array = DISHES[int(t["i"])]
	return "Treat the party: %s (ready)" % d[0] if t["ready"] else "Treat the party: %s (uses %s)" % [d[0], ", ".join((t["need"] as Dictionary).keys().map(func(id): return "%d %s" % [int(t["need"][id]), ITEMS[id][0]]))]


## Makes the batch on show, all of it or none of it, and saves once. The stock is checked again first.
func confirm_batch() -> bool:
	var b := batch
	batch = {}   # a second click finds nothing to make
	if b.is_empty() or (b["items"] as Array).is_empty():
		return false
	if bool(b["practice"]) != practice or not Work.covers(owned(), b["spend"]):
		batch = {"items": [], "spend": {}, "why": "Your stock changed, so nothing was made. Here's what you can pick again.", "practice": practice, "n": 0}
		return false
	if not practice:
		var spent: Dictionary = (state["spent"] as Dictionary).duplicate()
		var dice: Array = (state["dice"] as Array).duplicate()
		for id in b["spend"]:
			_spend(id, int(b["spend"][id]))
		for x in b["items"]:
			(state["dice"] as Array).append({"mold": x["mold"], "pig": x["pig"], "charged": true})
		if not save_state():   # couldn't be written: as if it never happened
			state["spent"] = spent
			state["dice"] = dice
			batch = {"items": [], "spend": {}, "why": "It couldn't be saved, so nothing was made.", "practice": practice, "n": 0}
			return false
		changed.emit()
	var by := {}
	for x in b["items"]:
		var k := Work.pair(x["mold"], x["pig"])
		if by.has(k):
			by[k]["n"] += 1
		else:
			by[k] = _die_card(x["mold"], x["pig"], bool(x["fresh"]))
	_show_pack(("Practice: " if practice else "") + "%d new %s" % [(b["items"] as Array).size(), "die" if (b["items"] as Array).size() == 1 else "dice"], "Practice: nothing was spent or saved." if practice else "They're in your collection. Each one's first roll pays ingredients.", by.values(), false)
	return true


## What recycling spare molds would give right now. "Recycle" puts it on show (melt_offer); nothing is spent until confirm_melt().
func melt_plan() -> Dictionary:
	var o: Dictionary = Work.melt(owned(), prefs()["locks"])
	o["practice"] = practice
	return o


## Melts exactly what was shown, all of it or none of it, and saves once. Anything different by now cancels it.
func confirm_melt() -> bool:
	var o := melt_offer
	melt_offer = {}   # a second click finds nothing to melt
	if o.is_empty() or int(o["resin"]) <= 0:
		return false
	if o != melt_plan():
		melt_said = "Your stock changed, so nothing was recycled. Look at the new numbers first."
		return false
	if practice:
		melt_said = "Practice: that would give %d resin. Nothing was melted or saved." % int(o["resin"])
		return true
	var spent: Dictionary = (state["spent"] as Dictionary).duplicate()
	var got: Variant = state["got"].duplicate() if state.get("got") is Dictionary else null
	for m in o["molds"]:
		_spend("mold_" + m, int(o["molds"][m]))
	_gain("resin", int(o["resin"]))
	if not save_state():   # couldn't be written: as if it never happened
		state["spent"] = spent
		if got == null:
			state.erase("got")
		else:
			state["got"] = got
		melt_said = "It couldn't be saved, so nothing was recycled."
		return false
	batch = {}   # it was planned with the old stock
	melt_said = "Recycled: +%d resin. You have %d now." % [int(o["resin"]), int(o["had"]) + int(o["resin"])]
	changed.emit()
	return true


static func _melt_list(d: Dictionary) -> String:
	return " and ".join(d.keys().map(func(m): return "%d %s" % [int(d[m]), m]))


func make_plan(n: int) -> void:
	batch = Work.plan(owned(), colours(), COST, known_dice(), prefs(), n, _rng)
	batch["practice"] = practice
	batch["n"] = n


func _work_clicked(act: Array) -> void:
	match str(act[0]):
		"quick":
			make_plan(int(act[1]))
		"quick_go":
			confirm_batch()
		"quick_no":
			batch = {}
		"melt":
			melt_said = ""
			melt_offer = melt_plan()
			if int(melt_offer["resin"]) <= 0:
				melt_offer = {}
		"melt_go":
			var o: Dictionary = melt_offer.duplicate(true)
			if confirm_melt():   # saved by now; one picture for the whole batch
				_fx("melt", {"d4": int(o["molds"].get("d4", 0)), "d6": int(o["molds"].get("d6", 0)), "left": o["left"], "keep": Work.MELT_KEEP, "resin": int(o["resin"]),
					"line": ("Practice: " if o["practice"] else "") + "+%d Dice Resin" % int(o["resin"]), "note": "Practice workshop: nothing was used or saved" if o["practice"] else "%s molds recycled" % _melt_list(o["molds"])})
		"melt_no":
			melt_offer = {}
		"quick_n":
			_pref("n", clampf(float(prefs()["n"]) + float(act[1]), 1.0, 99.0))
		"pref":
			_pref(str(act[1]), not bool(prefs()[act[1]]))
		"reserve":
			_pref("reserve", {0: 3.0, 3: 5.0, 5: 10.0}.get(int(prefs()["reserve"]), 0.0))
		"custom":
			_pref("custom", not bool(prefs()["custom"]))
		"sort":
			_pref("sort", {"rarity": "amount", "amount": "name"}.get(prefs()["sort"], "rarity"))
		"fold", "fav":
			var m: Dictionary = prefs()["folds" if act[0] == "fold" else "fav"]
			if m.has(act[1]):
				m.erase(act[1])
			else:
				m[act[1]] = true
			if act[0] == "fav" and state.get("binder_seen") is Dictionary:
				state["binder_seen"][act[1]] = true
			_pref("folds" if act[0] == "fold" else "fav", m)
		"item_menu":
			_item_menu(str(act[1]))
		"find":
			find = "" if find == str(act[1]) else str(act[1])
			_bench_top = {"alchemy": 0, "kitchen": 0}
		"bench":
			_bench_top[act[1]] = maxi(0, int(_bench_top[act[1]]) + int(act[2]))
		"dice_show":
			dice_show = str(act[1])
		"pack":
			open_pack()
		"seen_all":
			for k in known_dice():
				state["binder_seen"][k] = true
			save_state()
		"missing":   # an empty pocket in the binder: set it up in Custom Craft
			pick_mold = str(act[1])
			pick_pig = str(act[2])
			_pref("custom", true)
			show_tab("workshop")
		"treat":
			var got := eat_treat()
			if got["ok"]:
				_served({"what": "food", "name": got["name"], "col": got["col"]})


## What you can do with something on the shelf.
func _item_menu(id: String) -> void:
	var locks: Dictionary = prefs()["locks"]
	var pm := PopupMenu.new()
	pm.add_item("Protected: let Quick Craft, recycling and treats use it again" if locks.has(id) else "Protect it from Quick Craft, recycling and treats", 0)
	if (POTIONS + DISHES).any(func(r): return (r[1] as Dictionary).has(id)):
		pm.add_item("Show every recipe again" if find == id else "Show only recipes that use it", 1)
	add_child(pm)
	pm.id_pressed.connect(func(k: int):
		if k == 0:
			if locks.has(id):
				locks.erase(id)
			else:
				locks[id] = true
			_pref("locks", locks)
		else:
			_work_clicked(["find", id])
		queue_redraw())
	pm.popup_hide.connect(pm.queue_free, CONNECT_DEFERRED)
	pm.position = Vector2i(get_screen_position() + _tip_at) if DisplayServer.get_name() != "headless" else Vector2i.ZERO
	pm.popup()


## Buttons in a row that wraps: [[text, action, can be pressed, picked, colour, icon], ...]. Returns the y below them.
func _chips(paint: bool, x0: float, y: float, maxx: float, list: Array) -> float:
	var x := x0
	for c in list:
		var icon: String = c[5] if c.size() > 5 else ""
		var w := _font.get_string_size(str(c[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(12)).x + 20.0 + (_chip_h() - 4.0 if icon != "" else 0.0)
		if x + w > maxx and x > x0:
			x = x0
			y += _chip_h() + 6.0
		if paint:
			_opt_chip(Vector2(x, y), str(c[0]), c[1], bool(c[2]), bool(c[3]), c[4] if c.size() > 4 else Look.col("teal"), icon)
			if c.size() > 6:   # what it does, on hover
				_tips.append([Rect2(x, y, w, _chip_h()), str(c[6])])
		x += w + 6.0
	return y + _chip_h()


## A paragraph; returns the y below it.
func _para(paint: bool, x0: float, y: float, maxx: float, t: String, fs: int, c: Color) -> float:
	var h := _font.get_multiline_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, maxx - x0, Cfg.fs(fs)).y
	if paint:
		_wrap(_font, Vector2(x0, y), t, maxx - x0, Cfg.fs(fs), c)
	return y + h


## Quick Craft: one press shows a batch and its price; a second one makes exactly that.
func _draw_quick(r: Rect2) -> float:
	var p := prefs()
	var have := owned()
	var loot := new_loot().size()
	var good := Look.col("good")
	var h := 0.0
	for pass_i in 2:
		var paint := pass_i == 1
		if paint:
			r.size.y = h
			_card(r, "QUICK CRAFT", "Practice • no materials spent" if practice else "make dice from your loot", _head, _font)
		var x0 := r.position.x + 14.0
		var maxx := r.end.x - 14.0
		var y := r.position.y + float(Cfg.fs(14)) + 28.0
		if loot > 0:
			y = _chips(paint, x0, y, maxx, [["Open loot: %d finished quest%s" % [loot, "" if loot == 1 else "s"], ["pack"], true, true, Look.col("gold"), "d20gold"]]) + 10.0
		var n := int(p["n"])
		y = _chips(paint, x0, y, maxx, [["Surprise me: 1 die", ["quick", 1], true, false, good], ["Make 5", ["quick", 5], true, false, good], ["Make 10", ["quick", 10], true, false, good],
			["−", ["quick_n", -1], n > 1, false], ["Make %d" % n, ["quick", n], true, false, good], ["+", ["quick_n", 1], n < 99, false], ["All that fits", ["quick", -1], true, false, good]]) + 8.0
		y = _chips(paint, x0, y, maxx, [[("✓ " if p["disc"] else "") + "New ones first", ["pref", "disc"], true, p["disc"], Look.col("teal"), "", "New ones first: %s\nPicks dice you don't have yet before it repeats one." % ("on" if p["disc"] else "off")],
			[("✓ " if p["uniq"] else "") + "No duplicates", ["pref", "uniq"], true, p["uniq"], Look.col("teal"), "", "No duplicates: %s\nNever makes a die you already have, even if that means fewer dice." % ("on" if p["uniq"] else "off")],
			[("✓ " if p["rare"] else "") + "Save rare colours", ["pref", "rare"], true, p["rare"], Look.col("teal"), "", "Save rare colours: %s\nUses only common and uncommon colours." % ("on" if p["rare"] else "off")],
			["✓ Keep back %d resin" % int(p["reserve"]) if int(p["reserve"]) > 0 else "Keep back resin: none", ["reserve"], true, int(p["reserve"]) > 0, Look.col("teal"), "", "Resin that Quick Craft leaves alone\nPress to change it: none, 3, 5 or 10."]]) + 10.0
		if batch.is_empty() or bool(batch["practice"]) != practice:
			var molds := 0
			for m in COST:
				molds += maxi(0, int(have.get("mold_" + m, 0)))
			y = _para(paint, x0, y, maxx, ("A die is made from a mold, Dice Resin and a colour. Finished quests drop all three. You have %d resin and %d molds. To try it first, switch on Practice mode at the top." if molds == 0 or int(have.get("resin", 0)) <= 0 else "Press how many you want: you see the dice and their price first. Nothing is spent until you press Craft and reveal. You have %d resin and %d molds.") % [maxi(0, int(have.get("resin", 0))), molds] if not practice else "Practice: plenty of everything, and nothing is spent or saved. Press how many you want, look at the dice, then Craft and reveal.", 12, Look.dim()) + 8.0
		elif (batch["items"] as Array).is_empty():
			y = _para(paint, x0, y, maxx, str(batch["why"]), 13, Look.col("warn")) + 8.0
		else:
			var items: Array = batch["items"]
			var new_n := items.filter(func(x): return x["fresh"]).size()
			var want := int(batch["n"])
			y = _para(paint, x0, y, maxx, "%d %s, %d you've never had%s" % [items.size(), "die" if items.size() == 1 else "dice", new_n, " · your stock isn't enough for %d" % want if want > items.size() else ""], 14, Look.col("text")) + 6.0
			var side := 46.0
			var per := maxi(1, int((maxx - x0 + 6.0) / (side + 6.0)))
			var shown := mini(items.size(), per * 2)
			if paint:
				for i in shown:
					var c := Rect2(x0 + (i % per) * (side + 6.0), y + floori(float(i) / per) * (side + 6.0), side, side)
					draw_rect(c, Color(0, 0, 0, 0.25), true)
					draw_rect(c, Look.col("gold") if items[i]["fresh"] else Color(Look.col("border"), 0.8), false, 1.5)
					if i == shown - 1 and items.size() > shown:
						draw_string(_bold, c.position + Vector2(0, side * 0.62), "+%d" % (items.size() - shown + 1), HORIZONTAL_ALIGNMENT_CENTER, side, Cfg.fs(13), Look.col("text"))
					else:
						_draw_die(c.get_center(), side * 0.32, items[i]["mold"], items[i]["pig"], str(faces(items[i]["mold"])) if items[i]["mold"] != "d%" else "00", 0.0)
						_tips.append([c, "%s %s%s" % [_pig_name(items[i]["pig"]), items[i]["mold"], "\nYou've never had this one" if items[i]["fresh"] else "\nAnother one of these"]])
			y += ceili(float(shown) / per) * (side + 6.0) + 4.0
			var spend: Dictionary = batch["spend"]
			var ids := spend.keys()
			ids.sort_custom(func(a, b): return int(a != "resin") * 100 + _tier_i(str(ITEMS[a][1])) * -1 < int(b != "resin") * 100 + _tier_i(str(ITEMS[b][1])) * -1)
			y = _para(paint, x0, y, maxx, ("Would use: " if practice else "Uses: ") + ", ".join(ids.map(func(id): return "%d of your %d %s" % [int(spend[id]), int(have.get(id, 0)), str(ITEMS[id][0]).replace(" pigment", "")] if not practice else "%d %s" % [int(spend[id]), str(ITEMS[id][0]).replace(" pigment", "")])), 12, Look.dim()) + 8.0
			y = _chips(paint, x0, y, maxx, [["Craft and reveal", ["quick_go"], true, true, good], ["Another idea", ["quick", int(batch["n"])], true, false], ["Cancel", ["quick_no"], true, false, Look.col("text")]]) + 8.0
		y = _draw_melt(paint, x0, y, maxx)
		y = _chips(paint, x0, y, maxx, [["Hide Custom Craft" if p["custom"] else "Custom Craft: pick everything yourself", ["custom"], true, p["custom"]]]) + 12.0
		h = y - r.position.y
	return r.end.y


## Recycling spare d4 and d6 molds: first what it gives and what stays, then a second press.
func _draw_melt(paint: bool, x0: float, y: float, maxx: float) -> float:
	var o := melt_offer
	if o.is_empty():
		var now := melt_plan()
		var n := int(now["resin"])
		y = _chips(paint, x0, y, maxx, [["Recycle spare d4 and d6 molds: +%d resin" % n if n > 0 else "Recycle spare molds: none to spare", ["melt"], n > 0, false, Look.col("teal")]]) + 6.0
		var why := melt_said
		if why == "" and n <= 0:
			why = "Spare d4 and d6 molds melt into resin. %d of each size always stay%s." % [Work.MELT_KEEP, ", and your protected molds" if not (now["locked"] as Array).is_empty() else ""]
		return _para(paint, x0, y, maxx, why, 12, Look.dim()) + 8.0 if why != "" else y + 4.0
	var t := "%s %s molds into %d resin: from %d to %d. You keep %s%s." % ["Practice: this would melt" if o["practice"] else "Melt", _melt_list(o["molds"]), int(o["resin"]), int(o["had"]), int(o["had"]) + int(o["resin"]), _melt_list(o["left"]), " (%s protected)" % " and ".join(o["locked"]) if not (o["locked"] as Array).is_empty() else ""]
	y = _para(paint, x0, y, maxx, t + ("" if o["practice"] else " Melted molds don't come back."), 13, Look.col("text")) + 6.0
	return _chips(paint, x0, y, maxx, [["Recycle them", ["melt_go"], true, true, Look.col("teal")], ["Keep them", ["melt_no"], true, false, Look.col("text")]]) + 10.0


const GROUPS := [["dice", "RESIN & COLOURS"], ["mold", "MOLDS"], ["food", "INGREDIENTS"], ["treasure", "TREASURES"]]


static func _group_of(id: String) -> String:
	var s := _shelf_of(id)
	return "food" if s in ["alchemy", "kitchen"] else s


## Everything you own, in four groups that fold. A small bottle or bowl beside an ingredient says which bench uses it.
func _draw_loot(r: Rect2) -> float:
	var have := owned()
	var p := prefs()
	var folds: Dictionary = p["folds"]
	var locks: Dictionary = p["locks"]
	var done: Array = model.get("done", [])
	var f2 := Cfg.fs(12)
	var line := float(Cfg.fs(13)) + 12.0
	var groups: Array = []
	for g in GROUPS:
		var ids: Array = ITEMS.keys().filter(func(id): return _group_of(id) == g[0] and str(ITEMS[id][4]) != "skin" and (str(ITEMS[id][4]) != "personal" or personal_on()) and int(have.get(id, 0)) > 0)
		ids.sort_custom(func(a, b):
			if p["sort"] == "amount" and int(have[a]) != int(have[b]):
				return int(have[a]) > int(have[b])
			if p["sort"] == "rarity" and _tier_i(str(ITEMS[a][1])) != _tier_i(str(ITEMS[b][1])):
				return _tier_i(str(ITEMS[a][1])) < _tier_i(str(ITEMS[b][1]))
			return str(ITEMS[a][0]) < str(ITEMS[b][0]))
		groups.append([g, ids])
	var drops: Array = done.filter(func(q): return q is Dictionary)
	drops.sort_custom(func(a, b): return str(a.get("date", "")) > str(b.get("date", "")))
	drops = drops.slice(0, 6)
	var h := 0.0
	for pass_i in 2:
		var paint := pass_i == 1
		if paint:
			r.size.y = h
			_card(r, "LOOT SHELF", "from %d finished quest%s · click something for its recipes or to protect it" % [done.size(), "" if done.size() == 1 else "s"], _head, _font)
		var x0 := r.position.x + 14.0
		var maxx := r.end.x - 14.0
		var y := r.position.y + float(Cfg.fs(14)) + 28.0
		y = _chips(paint, x0, y, maxx, [["Sorted by %s" % p["sort"], ["sort"], true, false]]) + 8.0
		if done.is_empty():
			y = _para(paint, x0, y, maxx, "Nothing yet. Add a quest on the Board page and press Done when it's finished: it drops dice materials, molds or ingredients here.", 13, Look.col("text")) + 8.0
		for g in groups + [[["drops", "LATEST DROPS"], []]]:
			var key: String = g[0][0]
			var ids: Array = g[1]
			var open: bool = not folds.has(key) if key != "drops" else folds.has(key)   # the drops start folded
			if (key == "drops" and drops.is_empty()) or (done.is_empty() and ids.is_empty()):   # four empty boxes say no more than the line above
				continue
			var hr := Rect2(x0, y, maxx - x0, line)
			if paint:
				var hov := _hover == _add_row(hr, ["fold", key])
				draw_rect(hr, Color(Look.col("panel_alt"), 0.9 if hov else 0.55), true)
				var total: int = ids.reduce(func(a, id): return a + int(have[id]), 0)
				var note := "%d kinds · %d" % [ids.size(), total] if key != "drops" else "the last %d quests" % drops.size()
				var nw := _font.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(11)).x
				draw_string(_bold, Vector2(x0 + 8.0, y + line * 0.5 + f2 * 0.36), ("▾  " if open else "▸  ") + g[0][1], HORIZONTAL_ALIGNMENT_LEFT, -1, f2, Look.col("gold"))
				draw_string(_font, Vector2(maxx - nw - 8.0, y + line * 0.5 + f2 * 0.36), note, HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(11), Look.dim())
			y += line + 5.0
			if not open:
				continue
			if key == "drops":
				for q in drops:
					if paint:
						var names: Array = drops_for(q, personal_on()).map(func(id): return str(ITEMS[id][0]))
						var die := found_die(q)   # a finished die, or a Gold d20: the finds worth a second look (#19)
						var star: bool = not die.is_empty() or names.has(str(ITEMS["d20gold"][0]))
						if not die.is_empty():
							names.push_front("%s %s, ready-made" % [_pig_name(die["pig"]), die["mold"]])
						var left := "%s %s" % [q.get("id", "?"), "Quest" if Veil.on else q.get("name", "?")]
						var lw := minf(_font.get_string_size(left, HORIZONTAL_ALIGNMENT_LEFT, -1, f2).x, (maxx - x0) * 0.45)
						draw_string(_font, Vector2(x0 + 6.0, y + f2), _fit(_font, left, lw, f2), HORIZONTAL_ALIGNMENT_LEFT, -1, f2, Look.col("text"))
						draw_string(_font, Vector2(x0 + 16.0 + lw, y + f2), _fit(_font, ("★ " if star else "→ ") + ", ".join(names), maxx - x0 - 20.0 - lw, f2), HORIZONTAL_ALIGNMENT_LEFT, -1, f2, Look.col("gold") if star else Look.dim())
					y += float(f2) + 10.0
				y += 4.0
				continue
			if ids.is_empty():
				y = _para(paint, x0 + 6.0, y, maxx, "None yet.", 12, Look.dim()) + 6.0
				continue
			var x := x0
			for id in ids:
				var uses: Array = []   # which benches want it
				if (POTIONS as Array).any(func(rc): return (rc[1] as Dictionary).has(id)):
					uses.append("potcol:4AA3FF")
				if DISHES.any(func(rc): return (rc[1] as Dictionary).has(id) and (str(rc[3]) == "" or personal_on())):
					uses.append("tea")
				var txt := "%s ×%d" % [str(ITEMS[id][0]).replace(" pigment", "").replace(" mold", ""), int(have[id])]
				var w := _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, f2).x + 30.0 + uses.size() * 15.0 + (14.0 if locks.has(id) else 0.0)
				if x + w > maxx and x > x0:
					x = x0
					y += line
				if paint:
					var tc := _tier_color(str(ITEMS[id][1]))
					var tr := Rect2(x, y, w, line - 4.0)
					var plain := key == "treasure"
					var hv: bool = false if plain else _hover == _add_row(tr, ["item_menu", id])
					draw_rect(tr, Color(tc, 0.24 if hv else 0.10), true)
					draw_rect(tr, Look.col("gold") if locks.has(id) or find == id else Color(tc, 0.55), false, 1.5 if locks.has(id) or find == id else 1.0)
					_item_icon(id, tr.position + Vector2(12, tr.size.y * 0.5), 5.0)
					_tips.append([tr, source_of(id) + ("\nProtected: Quick Craft and treats leave it alone." if locks.has(id) else "")])
					draw_string(_font, Vector2(x + 22.0, y + 4.0 + _font.get_ascent(f2)), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, f2, Look.col("text"))
					var ux := tr.end.x - 9.0
					if locks.has(id):   # a small padlock
						draw_rect(Rect2(ux - 5.0, tr.get_center().y - 1.0, 9.0, 7.0), Look.col("gold"), true)
						draw_arc(Vector2(ux - 0.5, tr.get_center().y - 1.0), 3.2, PI, TAU, 8, Look.col("gold"), 1.5)
						ux -= 14.0
					for u in uses:
						_icon(self, u, Vector2(ux, tr.get_center().y), 5.0)
						ux -= 15.0
				x += w + 6.0
			y += line + 4.0
		y = _para(paint, x0, y, maxx, "Made so far: %d dice · %d Healing Potions · %d cups of tea ready" % [(state["dice"] as Array).size(), int(state.get("potions", 0)), int(state.get("tea", 0))], 12, Look.col("teal")) + 12.0
		h = y - r.position.y
	return r.end.y


## ---- the binder ----

func _binder_count() -> Array:
	return [known_dice().size(), MOLD_SHOW.size() * colours().size()]


## A pocket for every size and colour. Click a die you have to mark it as a favorite; an empty pocket sets that die up in Custom Craft.
func _draw_binder(r: Rect2) -> float:
	var known := known_dice()
	var fav: Dictionary = prefs()["fav"]
	var seen: Dictionary = state.get("binder_seen", {}) if state.get("binder_seen") is Dictionary else {}
	var cols := colours()
	var sizes_done := MOLD_SHOW.filter(func(m): return known.keys().any(func(k): return str(k).begins_with(m + "|"))).size()
	var cols_done := cols.filter(func(c): return known.keys().any(func(k): return str(k).ends_with("|" + c[0]))).size()
	var unseen := known.keys().filter(func(k): return not seen.has(k))
	var f := Cfg.fs(11)
	var lab := 0.0
	for c in cols:
		lab = maxf(lab, _font.get_string_size(_pig_name(c[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, f).x)
	lab = minf(lab + 10.0, r.size.x * 0.28)
	var x0 := r.position.x + 14.0
	var cw := (r.size.x - 28.0 - lab) / MOLD_SHOW.size()
	var ch := clampf(cw * 0.7, 30.0, 46.0)
	var top := float(Cfg.fs(14)) + 28.0
	var gold_n := maxi(0, int(owned().get("d20gold", 0)))
	var foot := "Click an empty pocket to see what that die needs and make it." if known.is_empty() else "Click a die to mark it as a favorite (gold frame), an empty pocket to make that one. Gold dot: new." + (" Your %d gold d20%s in the Dice Collection below." % [gold_n, " is" if gold_n == 1 else "s are"] if gold_n > 0 else "")
	r.size.y = top + (_chip_h() + 8.0 if not unseen.is_empty() else 0.0) + float(f) + 10.0 + cols.size() * (ch + 4.0) + _font.get_multiline_string_size(foot, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 28.0, f).y + 14.0
	_card(r, "DICE BINDER", "%d of %d dice · %d of %d sizes · %d of %d colours" % [known.size(), MOLD_SHOW.size() * cols.size(), sizes_done, MOLD_SHOW.size(), cols_done, cols.size()], _head, _font)
	var y := r.position.y + top
	if not unseen.is_empty():
		y = _chips(true, x0, y, r.end.x - 14.0, [["%d new: mark as seen" % unseen.size(), ["seen_all"], true, false, Look.col("gold")]]) + 8.0
	for i in MOLD_SHOW.size():
		draw_string(_bold, Vector2(x0 + lab + i * cw, y + f), MOLD_SHOW[i], HORIZONTAL_ALIGNMENT_CENTER, cw, f, Look.col("gold"))
	y += float(f) + 10.0
	for c in cols:
		draw_string(_font, Vector2(x0, y + ch * 0.5 + f * 0.35), _fit(_font, _pig_name(c[0]), lab - 6.0, f), HORIZONTAL_ALIGNMENT_LEFT, -1, f, Color(str(ITEMS[c[0]][3])).lerp(Look.col("text"), 0.55))
		for i in MOLD_SHOW.size():
			var m: String = MOLD_SHOW[i]
			var k := Work.pair(m, c[0])
			var cell := Rect2(x0 + lab + i * cw + 2.0, y, cw - 4.0, ch)
			var n := int(known.get(k, 0))
			var hov := _hover == _add_row(cell, ["fav", k] if n > 0 else ["missing", m, c[0]])
			draw_rect(cell, Color(0, 0, 0, 0.35 if n == 0 else 0.18), true)
			draw_rect(cell, Look.col("gold") if fav.has(k) else Color(Look.col("accent") if hov else Look.col("border"), 0.9 if hov or n > 0 else 0.35), false, 2.0 if fav.has(k) else 1.0)
			if n > 0:
				_draw_die(cell.get_center(), ch * 0.34, m, c[0], str(faces(m)) if m != "d%" else "00", 0.0)
				if n > 1:
					draw_string(_bold, Vector2(cell.position.x, cell.end.y - 3.0), "×%d" % n, HORIZONTAL_ALIGNMENT_RIGHT, cell.size.x - 3.0, Cfg.fs(10), Look.col("text"))
				if not seen.has(k):
					draw_circle(cell.position + Vector2(6, 6), 3.5, Look.col("gold"))
			_tips.append([cell, "%s %s\n%s" % [_pig_name(c[0]), m, ("You have %d. Click to %s." % [n, "unmark it" if fav.has(k) else "mark it as a favorite"]) if n > 0 else "Not yet. Needs a %s mold, %d resin and %d %s. Click to set it up in Custom Craft." % [m, COST[m][0], COST[m][1], _pig_name(c[0])]]])
		y += ch + 4.0
	_wrap(_font, Vector2(x0, y + 2.0), foot, r.size.x - 28.0, f, Look.dim())
	return r.end.y


# ---------- crafting ----------

## A chip that can be off: an off chip is dim and does nothing.
## A button drawn in a panel (restyled 2026-12-04: filled, rounded, a clear border, a lift
## on hover, gold when picked. `icon`: an item id, "die:d8:crimson" or "mold:d8", drawn small at the left.
func _opt_chip(at: Vector2, text: String, act: Array, on: bool, picked: bool, c: Color, icon := "") -> float:
	var fsz := Cfg.fs(12)
	var ih := _chip_h()
	var iw := ih - 4.0 if icon != "" else 0.0
	var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x + 20.0 + iw
	var r := Rect2(at, Vector2(w, ih))
	var hov := false
	if on:
		hov = _hover == _add_row(r, act)
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(6)
	sb.set_border_width_all(2 if picked else 1)
	if on:
		sb.bg_color = Color(c.darkened(0.35), 0.75 if picked else (0.62 if hov else 0.42))
		sb.border_color = Look.col("gold") if picked else Color(c, 1.0 if hov else 0.75)
		sb.shadow_color = Color(0, 0, 0, 0.4)
		sb.shadow_size = 3
		sb.shadow_offset = Vector2(0, 2)
	else:
		sb.bg_color = Color(1, 1, 1, 0.03)
		sb.border_color = Color(1, 1, 1, 0.14)
	draw_style_box(sb, r)
	if on:
		draw_line(r.position + Vector2(6, 2), Vector2(r.end.x - 6, r.position.y + 2), Color(1, 1, 1, 0.25 if hov else 0.12), 1.0)
	var x := at.x + 10.0
	if icon != "":
		_icon(self, icon, Vector2(x + iw * 0.5 - 3.0, at.y + ih * 0.5), iw * 0.36, on)
		x += iw
	var tc := (Look.col("text") if picked or hov else c.lerp(Color.WHITE, 0.45)) if on else Color(1, 1, 1, 0.3)
	draw_string(_font, Vector2(x, at.y + (ih - fsz) * 0.5 + _font.get_ascent(fsz) - 1.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, tc)
	return w


func _chip_h() -> float:
	return float(Cfg.fs(12)) + 14.0


## A small icon from a spec: an item id, "die:<mold>:<pigment>" or "mold:<mold>".
func _icon(ci: CanvasItem, spec: String, c: Vector2, rad: float, on := true) -> void:
	if spec.begins_with("dish:"):   # the dish itself, drawn like the campfire shows it
		CampScene._food(ci, c, rad / 7.0, spec.substr(5), 0.0, 1.0)
		return
	if spec.begins_with("potcol:"):   # a potion bottle in that potion's colour
		if POTION_ART.has(spec.substr(7)) and Look.icon(ci, "icons/" + POTION_ART[spec.substr(7)], c, rad * 2.5):
			return
		var pc := Color(spec.substr(7))
		ci.draw_rect(Rect2(c + Vector2(-rad * 0.3, -rad), Vector2(rad * 0.6, rad * 0.5)), Color(1, 1, 1, 0.7), true)
		ci.draw_circle(c + Vector2(0, rad * 0.25), rad * 0.75, pc)
		ci.draw_circle(c + Vector2(-rad * 0.25, 0), rad * 0.18, Color(1, 1, 1, 0.6))
		return
	if spec.begins_with("die:"):
		var p := spec.split(":")
		_draw_die(c, rad * 1.15, p[1], p[2], "", 0.0, ci)
	elif spec.begins_with("mold:"):
		_mold_icon(ci, c, rad, spec.get_slice(":", 1), on)
	else:
		_item_icon(spec, c, rad, ci)


## A mold: a grey silicone block with the die's shape pressed into it.
func _mold_icon(ci: CanvasItem, c: Vector2, rad: float, mold: String, on := true) -> void:
	var base := Color("8C8F9A") if on else Color("4A4D55")
	var sb := StyleBoxFlat.new()
	sb.bg_color = base
	sb.set_corner_radius_all(int(rad * 0.35))
	sb.border_color = base.darkened(0.4)
	sb.set_border_width_all(1)
	ci.draw_style_box(sb, Rect2(c - Vector2(rad, rad), Vector2(rad, rad) * 2.0))
	ci.draw_line(c + Vector2(-rad + 2, -rad + 2), c + Vector2(rad - 2, -rad + 2), Color(1, 1, 1, 0.3), 1.0)
	var pts := _die_poly(c, rad * 0.62, mold, 0.0)
	ci.draw_colored_polygon(pts, base.darkened(0.45))
	var cl := pts.duplicate()
	cl.append(pts[0])
	ci.draw_polyline(cl, base.lightened(0.25), 1.0, true)


## A recipe drawn as slots: parts are {icon, need, have} or "+", "=", "→". Returns its size.
func _recipe(at: Vector2, parts: Array, paint: bool) -> Vector2:
	var slot := 40.0
	var f := Cfg.fs(11)
	var x := at.x
	for p in parts:
		if p is String:
			if paint:
				draw_string(_bold, Vector2(x, at.y + slot * 0.5 + Cfg.fs(16) * 0.35), p, HORIZONTAL_ALIGNMENT_CENTER, 18.0, Cfg.fs(16), Look.col("gold"))
			x += 18.0
			continue
		if paint:
			var ok: bool = int(p.get("have", 1)) >= int(p.get("need", 0))
			var r := Rect2(x, at.y, slot, slot)
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0, 0, 0, 0.3)
			sb.border_color = Color(Look.col("good") if ok else Look.col("bad"), 0.7) if p.has("need") else Color(Look.col("gold"), 0.8)
			sb.set_border_width_all(1)
			sb.set_corner_radius_all(6)
			draw_style_box(sb, r)
			_icon(self, str(p["icon"]), r.get_center(), slot * 0.3)
			if ITEMS.has(str(p["icon"])):
				_tips.append([r, source_of(str(p["icon"]))])
			var cap: String = str(p.get("cap", "have %d" % maxi(0, int(p.get("have", 0))) if p.has("need") else ""))
			draw_string(_font, Vector2(x - 8.0, at.y + slot + 3.0 + f), cap, HORIZONTAL_ALIGNMENT_CENTER, slot + 16.0, f, (Look.col("good") if ok else Look.col("bad")) if p.has("need") else Look.dim())
			if p.has("need"):
				draw_string(_font, Vector2(x - 8.0, at.y + slot + 5.0 + f * 2), "uses %d" % int(p["need"]), HORIZONTAL_ALIGNMENT_CENTER, slot + 16.0, f, Look.dim())
		x += slot + 12.0
	return Vector2(x - at.x, slot + float(f) * 2.0 + 8.0)


func _section(paint: bool, x0: float, y: float, maxx: float, title: String, note: String) -> float:
	var f1 := Cfg.fs(13)
	if paint:
		draw_string(_bold, Vector2(x0, y + f1), title, HORIZONTAL_ALIGNMENT_LEFT, -1, f1, Look.col("gold"))
		var tw := _bold.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, f1).x
		draw_string(_font, Vector2(x0 + tw + 10.0, y + f1), _fit(_font, note, maxx - x0 - tw - 10.0, Cfg.fs(11)), HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(11), Look.dim())
		draw_line(Vector2(x0, y + f1 + 6.0), Vector2(maxx, y + f1 + 6.0), Color(Look.col("border"), 0.6), 1.0)
	return y + float(f1) + 14.0


static func _mold_i(m: String) -> int:
	for i in MOLDS.size():
		if str(MOLDS[i][0]) == m:
			return i
	return 99


func _pig_name(pig: String) -> String:
	if pig in DiceLook.SKINS:
		return DiceLook.skin_name(pig)
	return str(ITEMS.get(pig, ["?"])[0]).replace(" pigment", "")


## The Forge.
func _draw_craft(r: Rect2) -> float:
	var have := owned()
	var pigs: Array = []
	for id in ITEMS:
		if str(ITEMS[id][2]) == "pigment" and int(have.get(id, 0)) > 0:
			pigs.append(id)
	if pick_pig == "" or not pigs.has(pick_pig):
		pick_pig = str(pigs[0]) if not pigs.is_empty() else ""
	if not mold_open(pick_mold):
		for m in MOLD_SHOW:
			if mold_open(str(m)):
				pick_mold = str(m)
				break
	var h := 0.0
	for pass_i in 2:
		var paint := pass_i == 1
		if paint:
			r.size.y = h
			_card(r, "CUSTOM CRAFT · THE FORGE", "PRACTICE: nothing is used or saved" if practice else "mold + resin + pigment = a die", _head, _font)
		var x0 := r.position.x + 14.0
		var maxx := r.end.x - 14.0
		var top := r.position.y + float(Cfg.fs(14)) + 26.0
		var wide := maxx - x0 >= 600.0
		var lw := (maxx - x0) * 0.56 if wide else maxx - x0
		var lmax := x0 + lw
		# --- left: molds
		var y := _section(paint, x0, top, lmax, "MOLDS", "pick one · 3 of a size fuse into the next")
		var cw := 86.0
		var chh := 72.0
		var per := maxi(1, int((lw + 6.0) / (cw + 6.0)))
		for i in MOLD_SHOW.size():
			var id: String = MOLD_SHOW[i]
			var cr := Rect2(x0 + (i % per) * (cw + 6.0), y + floori(float(i) / per) * (chh + 6.0), cw, chh)
			if paint:
				_mold_card(cr, id, maxi(0, int(have.get("mold_" + id, 0))))
		y += ceili(float(MOLD_SHOW.size()) / per) * (chh + 6.0) + 2.0
		var rz := int(have.get("resin", 0))
		# One Fuse row for the picked mold
		var up := next_mold(pick_mold)
		var fmax := int(have.get("mold_" + pick_mold, 0)) / FUSE_N if up != "" else 0
		fuse_n = clampi(fuse_n, 1, maxi(1, fmax))
		if paint:
			var fx := x0
			for side in [[-1, "−"], [1, "+"]]:
				var br := Rect2(fx if side[0] < 0 else fx + 62.0, y, 26.0, _chip_h())
				var ok: bool = (fuse_n > 1) if side[0] < 0 else (fuse_n < fmax)
				var hb := false
				if ok:
					hb = _hover == _add_row(br, ["fuse_n", side[0]])
				var sb := StyleBoxFlat.new()
				sb.bg_color = Color(Look.col("purple").darkened(0.3), 0.6 if hb else 0.35) if ok else Color(1, 1, 1, 0.04)
				sb.border_color = Color(Look.col("purple"), 0.9) if ok else Color(1, 1, 1, 0.15)
				sb.set_border_width_all(1)
				sb.set_corner_radius_all(5)
				draw_style_box(sb, br)
				draw_string(_bold, Vector2(br.position.x, br.position.y + _chip_h() * 0.5 + 6.0), side[1], HORIZONTAL_ALIGNMENT_CENTER, br.size.x, Cfg.fs(15), Look.col("text") if ok else Color(1, 1, 1, 0.3))
			draw_string(_head, Vector2(fx + 26.0, y + _chip_h() * 0.5 + 6.0), str(fuse_n), HORIZONTAL_ALIGNMENT_CENTER, 36.0, Cfg.fs(15), Look.col("gold"))
			var ftxt := ("Fuse %d %s → %d %s" % [fuse_n * FUSE_N, pick_mold, fuse_n, up]) if up != "" else "%s is the top size" % pick_mold
			var fw := _opt_chip(Vector2(fx + 96.0, y), ftxt, ["fuse", pick_mold], fmax > 0, false, Look.col("purple"), "mold:" + pick_mold)
			if fmax == 0 and up != "":
				draw_string(_font, Vector2(fx + 104.0 + fw, y + _chip_h() * 0.5 + 4.0), _fit(_font, "needs %d %s molds" % [FUSE_N, pick_mold], lmax - fx - 110.0 - fw, Cfg.fs(10)), HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(10), Look.dim())
		y += _chip_h() + 8.0
		if paint:
			var bw := _opt_chip(Vector2(x0, y), "Pour a d6 mold  (%d resin)" % BASIC_MOLD, ["basic_mold"], rz >= BASIC_MOLD, false, Look.col("teal"), "mold:d6")
			draw_string(_font, Vector2(x0 + bw + 10.0, y + _chip_h() * 0.5 + 4.0), _fit(_font, "no molds? start here", lmax - x0 - bw - 10.0, Cfg.fs(10)), HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(10), Look.dim())
		y += _chip_h() + 12.0
		# --- left: colours
		y = _section(paint, x0, y, lmax, "COLOUR", "")
		if paint:   # your own dice skins: open the folder, reload after editing
			var kx := lmax - 4.0
			for b in [["Reload skins", ["skins_reload"]], ["Skins folder", ["skins_open"]]]:
				var bw2 := _font.get_string_size(str(b[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(12)).x + 20.0
				kx -= bw2
				_opt_chip(Vector2(kx, y - _chip_h() - 6.0), str(b[0]), b[1], true, false, Look.col("teal"))
				kx -= 6.0
		var sw := 66.0
		var sh := 58.0
		per = maxi(1, int((lw + 4.0) / (sw + 4.0)))
		for i in pigs.size():
			var id: String = pigs[i]
			var tr := Rect2(x0 + (i % per) * (sw + 4.0), y + floori(float(i) / per) * (sh + 4.0), sw, sh)
			if paint:
				var sel: bool = id == pick_pig
				var hv := _hover == _add_row(tr, ["pig", id])
				var sb := StyleBoxFlat.new()
				sb.bg_color = Color(Look.col("accent").darkened(0.55), 0.75) if sel else Color(Look.col("panel_alt"), 0.85 if hv else 0.45)
				sb.border_color = Look.col("gold") if sel else Color(Look.col("border"), 0.7)
				sb.set_border_width_all(2 if sel else 1)
				sb.set_corner_radius_all(7)
				draw_style_box(sb, tr)
				_item_icon(id, Vector2(tr.get_center().x, tr.position.y + 17.0), 10.0)
				draw_string(_font, Vector2(tr.position.x + 2.0, tr.position.y + 39.0), _fit(_font, _pig_name(id), sw - 4.0, Cfg.fs(10)), HORIZONTAL_ALIGNMENT_CENTER, sw - 4.0, Cfg.fs(10), Look.col("text"))
				draw_string(_bold, Vector2(tr.position.x, tr.position.y + 53.0), "free" if id in DiceLook.SKINS else "×%d" % maxi(0, int(have.get(id, 0))), HORIZONTAL_ALIGNMENT_CENTER, sw, Cfg.fs(11), Look.col("gold") if sel else Look.dim())
		if pigs.is_empty():
			if paint:
				draw_string(_font, Vector2(x0, y + Cfg.fs(12)), "No pigments yet: they drop from cleared quests.", HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(12), Look.dim())
			y += float(Cfg.fs(12)) + 10.0
		else:
			y += ceili(float(pigs.size()) / per) * (sh + 4.0) + 6.0
		var left_end := y
		# --- right (or below): the recipe
		var rx := lmax + 14.0 if wide else x0
		var ry := top if wide else left_end + 4.0
		var rw := maxx - rx
		var pane_h := _recipe_pane(Rect2(rx, ry, rw, 0.0), have, false)
		if paint:
			_recipe_pane(Rect2(rx, ry, rw, pane_h), have, true)
		y = maxf(left_end, ry + pane_h + 10.0)
		h = y - r.position.y
	return r.end.y


## One mold card: the mold, its size, how many you have, its cost, and a Fuse button that fits inside it.
func _mold_card(cr: Rect2, id: String, n: int) -> void:
	var sel := id == pick_mold and n > 0
	var hov := n > 0 and _hover == _add_row(cr, ["mold", id])
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(Look.col("accent").darkened(0.5), 0.6 if sel else (0.45 if hov else 0.25)) if n > 0 else Color(1, 1, 1, 0.03)
	sb.border_color = Look.col("gold") if sel else Color(Look.col("accent") if n > 0 else Color(1, 1, 1, 0.3), 0.6)
	sb.set_border_width_all(2 if sel else 1)
	sb.set_corner_radius_all(7)
	draw_style_box(sb, cr)
	_mold_icon(self, Vector2(cr.position.x + 22.0, cr.position.y + 19.0 - (2.0 if hov else 0.0)), 13.0, id, n > 0)
	draw_string(_bold, Vector2(cr.position.x, cr.position.y + 46.0), id + " mold", HORIZONTAL_ALIGNMENT_CENTER, cr.size.x, Cfg.fs(12), Look.col("text") if n > 0 else Color(1, 1, 1, 0.35))
	# How many you have: a big count badge in the corner
	var cnt := "×%d" % n
	var bw := maxf(24.0, _bold.get_string_size(cnt, HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(13)).x + 10.0)
	var badge := Rect2(cr.end.x - bw - 4.0, cr.position.y + 4.0, bw, float(Cfg.fs(13)) + 6.0)
	var bs := StyleBoxFlat.new()
	bs.bg_color = Color(Look.col("gold"), 0.9) if n > 0 else Color(1, 1, 1, 0.08)
	bs.set_corner_radius_all(int(badge.size.y * 0.5))
	draw_style_box(bs, badge)
	draw_string(_bold, Vector2(badge.position.x, badge.end.y - 5.0), cnt, HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, Cfg.fs(13), Color(0.08, 0.06, 0.02) if n > 0 else Color(1, 1, 1, 0.35))
	var need := ("%d to fuse" % FUSE_N if n < FUSE_N else "ready to fuse") if next_mold(id) != "" else ""
	draw_string(_font, Vector2(cr.position.x, cr.position.y + 60.0), need, HORIZONTAL_ALIGNMENT_CENTER, cr.size.x, Cfg.fs(10), Look.col("good") if n >= FUSE_N else Look.dim())


## The recipe pane: a big preview of the die, a line per ingredient, the Forge button and the first-roll bonus.
## Returns its height; draws only when `paint`.
func _recipe_pane(r: Rect2, have: Dictionary, paint: bool) -> float:
	var pg := pick_pig if pick_pig != "" else "bone"
	var cost: Array = COST[pick_mold]
	var most := forge_max(have)
	forge_n = clampi(forge_n, 1, maxi(1, most))
	var n := forge_n
	var rows := [
		["mold:" + pick_mold, "%s mold" % pick_mold, int(have.get("mold_" + pick_mold, 0)), n, "drops from cleared quests, or fuse 3 smaller ones"],
		["resin", "Dice Resin", int(have.get("resin", 0)), int(cost[0]) * n, "drops from cleared quests"],
		[pg, "%s pigment" % _pig_name(pg), int(have.get(pick_pig, 0)), int(cost[1]) * n, "drops from cleared quests"]]
	var can := pick_pig != ""
	for row in rows:
		can = can and int(row[2]) >= int(row[3])
	var rh := 40.0
	var y := r.position.y + 12.0
	if paint:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0, 0, 0, 0.22)
		sb.border_color = Color(Look.col("gold") if can else Look.col("border"), 0.7)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(9)
		draw_style_box(sb, r)
		draw_string(_bold, Vector2(r.position.x + 12.0, y + Cfg.fs(13)), "RECIPE", HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(13), Look.col("gold"))
	y += float(Cfg.fs(13)) + 12.0
	# The result: a big die in the chosen colour
	if paint:
		var c := Vector2(r.get_center().x, y + 38.0)
		draw_circle(c, 44.0, Color(Look.col("gold"), 0.08 + 0.04 * sin(_t * 2.0)))
		_draw_die(c, 34.0, pick_mold, pg, str(faces(pick_mold)) if pick_mold != "d%" else "00", sin(_t * 0.8) * 0.08)
		draw_string(_head, Vector2(r.position.x, y + 96.0), "%s %s" % [_pig_name(pg), pick_mold], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, Cfg.fs(15), Look.col("title"))
	y += 108.0
	# What it takes
	for row in rows:
		var ok: bool = int(row[2]) >= int(row[3])
		if paint:
			var rr := Rect2(r.position.x + 10.0, y, r.size.x - 20.0, rh - 4.0)
			draw_rect(rr, Color(Look.col("good") if ok else Look.col("bad"), 0.08), true)
			_icon(self, str(row[0]), Vector2(rr.position.x + 18.0, rr.get_center().y), 10.0)
			draw_string(_font, Vector2(rr.position.x + 36.0, rr.position.y + 15.0), _fit(_font, str(row[1]), rr.size.x - 110.0, Cfg.fs(12)), HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(12), Look.col("text"))
			var sub: String = "have %d · uses %d" % [maxi(0, int(row[2])), int(row[3])] if ok else "have %d · need %d · %s" % [maxi(0, int(row[2])), int(row[3]), row[4]]
			draw_string(_font, Vector2(rr.position.x + 36.0, rr.position.y + 29.0), _fit(_font, sub, rr.size.x - 70.0, Cfg.fs(10)), HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(10), Look.dim() if ok else Look.col("bad"))
			var mk := Vector2(rr.end.x - 16.0, rr.get_center().y)
			if ok:
				draw_polyline(PackedVector2Array([mk + Vector2(-6, 0), mk + Vector2(-2, 5), mk + Vector2(7, -6)]), Look.col("good"), 2.5, true)
			else:
				draw_line(mk + Vector2(-5, -5), mk + Vector2(5, 5), Look.col("bad"), 2.5, true)
				draw_line(mk + Vector2(5, -5), mk + Vector2(-5, 5), Look.col("bad"), 2.5, true)
		y += rh
	y += 6.0
	# How many to cast at once: up to what the molds and materials allow
	var ch := 24.0
	if paint:
		draw_string(_font, Vector2(r.position.x + 12.0, y + 16.0), "How many:", HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(12), Look.col("text"))
		var bx := r.position.x + 90.0
		for side in [[-1, "−"], [1, "+"]]:
			var br := Rect2(bx if side[0] < 0 else bx + 70.0, y, 28.0, ch)
			var ok: bool = (n > 1) if side[0] < 0 else (n < most)
			var hb := false
			if ok:
				hb = _hover == _add_row(br, ["forge_n", side[0]])
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(Look.col("accent").darkened(0.3), 0.6 if hb else 0.35) if ok else Color(1, 1, 1, 0.04)
			sb.border_color = Color(Look.col("accent"), 0.9) if ok else Color(1, 1, 1, 0.15)
			sb.set_border_width_all(1)
			sb.set_corner_radius_all(5)
			draw_style_box(sb, br)
			draw_string(_bold, Vector2(br.position.x, br.position.y + 18.0), side[1], HORIZONTAL_ALIGNMENT_CENTER, br.size.x, Cfg.fs(15), Look.col("text") if ok else Color(1, 1, 1, 0.3))
		draw_string(_head, Vector2(bx + 28.0, y + 18.0), str(n), HORIZONTAL_ALIGNMENT_CENTER, 42.0, Cfg.fs(16), Look.col("gold"))
		draw_string(_font, Vector2(bx + 108.0, y + 16.0), _fit(_font, "of %d you can make" % most if most > 0 else "", r.end.x - bx - 118.0, Cfg.fs(11)), HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(11), Look.dim())
	y += ch + 8.0
	# One big button
	var bh := float(Cfg.fs(14)) + 20.0
	if paint:
		var br := Rect2(r.position.x + 10.0, y, r.size.x - 20.0, bh)
		var hov := false
		if can:
			hov = _hover == _add_row(br, ["craft"])
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(8)
		sb.set_border_width_all(2)
		sb.bg_color = Color(Look.col("good").darkened(0.35), 0.8 if hov else 0.6) if can else Color(1, 1, 1, 0.04)
		sb.border_color = Look.col("gold") if hov else (Color(Look.col("good"), 0.95) if can else Color(1, 1, 1, 0.16))
		sb.shadow_color = Color(0, 0, 0, 0.4 if can else 0.0)
		sb.shadow_size = 4
		sb.shadow_offset = Vector2(0, 2)
		draw_style_box(sb, br)
		draw_string(_head, Vector2(br.position.x, br.position.y + bh * 0.5 + Cfg.fs(14) * 0.38), ("FORGE %d DICE" % n if n > 1 else "FORGE IT") if can else "MISSING SOMETHING", HORIZONTAL_ALIGNMENT_CENTER, br.size.x, Cfg.fs(14), Look.col("text") if can else Color(1, 1, 1, 0.35))
	y += bh + 8.0
	if paint:
		var lo := bonus_for(pick_mold, 1)
		var hi := bonus_for(pick_mold, faces(pick_mold) if pick_mold != "d%" else 0)
		draw_string(_font, Vector2(r.position.x + 10.0, y + Cfg.fs(11)), _fit(_font, "Its first roll pays %d to %d potion ingredients." % [lo, hi], r.size.x - 20.0, Cfg.fs(11)), HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 20.0, Cfg.fs(11), Look.col("teal"))
	y += float(Cfg.fs(11)) + 14.0
	return y - r.position.y


## "All / Can make now" over the potions and the dishes (#17). What you've already made stays listed, to drink or serve.
var only_can := false


## A bench: what you can make comes first, the rest is dimmed and says what's missing. The list scrolls by itself, row by row, so
## its buttons and the page stay put. `what` is "alchemy" or "kitchen".
func _bench(r: Rect2, what: String, title: String, note: String, all: Array, rows: int) -> float:
	var have := owned()
	var made: Dictionary = state.get("made", {}) if state.get("made") is Dictionary else {}
	var stock := func(d: Array) -> int:
		if d[0] == "Healing Potion":
			return int(state.get("potions", 0))
		return int(state.get("tea", 0)) / 3 if d[0] == "Blue Leaf Tea" else int(made.get(d[0], 0))
	var list := all.filter(func(d): return (str(d[3]) == "" or personal_on()) and (find == "" or (d[1] as Dictionary).has(find)))
	var ready := list.filter(func(d): return can_make(d[1], have))
	var rest := list.filter(func(d): return not can_make(d[1], have))
	rest.sort_custom(func(a, b): return stock.call(a) > stock.call(b) if stock.call(a) != stock.call(b) else all.find(a) < all.find(b))   # something you've made comes before what you can't
	list = ready + rest
	var f := Cfg.fs(12)
	var rh := maxf(_chip_h() + 12.0, float(f) + float(Cfg.fs(11)) + 20.0)
	var shown := mini(rows, maxi(1, list.size()))
	var most := maxi(0, list.size() - shown)
	_bench_top[what] = clampi(int(_bench_top[what]), 0, most)
	var first: int = _bench_top[what]
	var x0 := r.position.x + 14.0
	var maxx := r.end.x - 14.0
	var bar: Array = []
	if find != "":
		bar.append(["Only with %s  ×" % ITEMS[find][0], ["find", find], true, true])
	if what == "kitchen":
		bar.append(["Serve tea at camp (3 cups)", ["serve"], int(state.get("tea", 0)) >= 3 or practice, false, Look.col("warn"), "tea"])
	if most > 0:
		bar.append(["▲", ["bench", what, -1], first > 0, false])
		bar.append(["▼", ["bench", what, 1], first < most, false])
	var top := r.position.y + float(Cfg.fs(14)) + 28.0
	var y := (_chips(false, x0, top, maxx, bar) + 8.0) if not bar.is_empty() else top
	r.size.y = y - r.position.y + shown * rh + 12.0 + (float(Cfg.fs(11)) + 6.0 if most > 0 else 0.0)
	_card(r, title, ("PRACTICE · " if practice else "") + "%d ready%s" % [ready.size(), note], _head, _font)
	if not bar.is_empty():
		_chips(true, x0, top, maxx, bar)
	_bench_area[what] = [Rect2(r.position.x, y, r.size.x, shown * rh), most]
	if list.is_empty():
		draw_string(_font, Vector2(x0, y + f + 6.0), "Nothing here uses it.", HORIZONTAL_ALIGNMENT_LEFT, -1, f, Look.dim())
	for i in shown:
		if first + i >= list.size():
			break
		var d: Array = list[first + i]
		var idx := all.find(d)
		var ok := can_make(d[1], have)
		var n: int = stock.call(d)
		var row := Rect2(x0, y + i * rh, maxx - x0, rh - 4.0)
		draw_rect(row, Color(Look.col("panel_alt"), 0.75 if ok else 0.35), true)
		draw_rect(Rect2(row.position, Vector2(3.0, row.size.y)), Look.col("good") if ok else Color(1, 1, 1, 0.12), true)
		var bx := row.end.x - 6.0
		var by := row.position.y + (row.size.y - _chip_h()) * 0.5
		var btns: Array = [["Brew" if what == "alchemy" else "Cook", ["make", "potion" if what == "alchemy" else "dish", idx], ok, Look.col("good")]]
		if (n > 0 or practice) and d[0] != "Blue Leaf Tea":
			btns.append(["Drink" if what == "alchemy" else "Serve", ["drink", idx] if what == "alchemy" else ["serve_dish", idx], true, Look.col("warn")])
		for b in btns:
			var w := _font.get_string_size(b[0], HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(12)).x + 20.0
			bx -= w
			_opt_chip(Vector2(bx, by), b[0], b[1], b[2], false, b[3])
			bx -= 6.0
		_icon(self, "potcol:" + str(d[2]) if what == "alchemy" else ("tea" if str(d[4]) == "tea" else "dish:" + str(d[0])), Vector2(row.position.x + 20.0, row.get_center().y), 9.0)
		var tx := row.position.x + 38.0
		draw_string(_bold, Vector2(tx, row.position.y + 4.0 + f), _fit(_bold, str(d[0]) + ("  ×%d" % n if n > 0 else ""), bx - tx, f), HORIZONTAL_ALIGNMENT_LEFT, -1, f, Color(str(d[2])).lightened(0.35) if ok or n > 0 else Look.dim())
		var parts: Array = []
		for id in d[1]:
			parts.append([id, "%d/%d" % [mini(99, maxi(0, int(have.get(id, 0)))), int(d[1][id])], int(have.get(id, 0)) >= int(d[1][id])])
		var px := tx
		var fs := Cfg.fs(11)
		for q in parts:
			var w := 16.0 + _font.get_string_size(q[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			if px + w > bx:
				break
			_item_icon(q[0], Vector2(px + 6.0, row.end.y - 5.0 - fs * 0.4), 5.0)
			draw_string(_font, Vector2(px + 15.0, row.end.y - 5.0), q[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Look.dim() if q[2] else Look.col("bad"))
			px += w + 9.0
		_tips.append([Rect2(row.position, Vector2(bx - row.position.x, row.size.y)), "%s\nNeeds %s%s" % [d[0], ", ".join((d[1] as Dictionary).keys().map(func(id): return "%d %s (you have %d)" % [int(d[1][id]), ITEMS[id][0], maxi(0, int(have.get(id, 0)))])), "\nOne serves the whole party." if what == "kitchen" else ""]])
	if most > 0:
		draw_string(_font, Vector2(x0, y + shown * rh + Cfg.fs(11)), "%d to %d of %d · scroll here for more" % [first + 1, mini(list.size(), first + shown), list.size()], HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(11), Look.dim())
	return r.end.y


## The wheel over a bench's list moves the list; at its end the page scrolls on as usual.
func _bench_wheel(ev: InputEventMouseButton) -> bool:
	if tab != "workshop" or ev.ctrl_pressed:
		return false
	for k in _bench_area:
		if _rects.has(k) and not is_min(k) and (_bench_area[k][0] as Rect2).has_point(ev.position):
			var to := clampi(int(_bench_top[k]) + (1 if ev.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1), 0, int(_bench_area[k][1]))
			if to == int(_bench_top[k]):
				return false
			_bench_top[k] = to
			queue_redraw()
			return true
	return false


func _draw_alchemy(r: Rect2) -> float:
	return _bench(r, "alchemy", "ALCHEMY", " to brew", POTIONS, 4)


func _draw_kitchen(r: Rect2) -> float:
	return _bench(r, "kitchen", "KITCHEN", " to cook · %d cups of tea" % int(state.get("tea", 0)), DISHES, 6)


## The scene for a potion or dish: the mortar and flask in the potion's colour, the kettle for tea, the pot for food.
func _recipe_fx(act: Array, rec: Array, prac: bool) -> void:
	var note := "Practice workshop: nothing was used or saved" if prac else ("One serves the whole party" if act[1] == "dish" else "")
	var line := ("Practice: " if prac else "") + str(rec[0])
	if act[1] == "potion":
		_fx("brew", {"line": line, "note": note, "col": str(rec[2]), "need": rec[1]})
	elif str(rec[4]) == "tea":
		_fx("tea", {"line": line, "note": note, "need": rec[1]})
	elif str(rec[4]) in ["candy", "toast", "grill", "fruit"]:
		_fx("toast" if rec[4] == "grill" else str(rec[4]), {"line": line, "note": note, "col": str(rec[2]), "dish": str(rec[0]), "need": rec[1]})
	else:
		_fx("soup", {"line": line, "note": note, "col": str(rec[2]), "need": rec[1]})


## Practice workshop: play a crafting scene without using or saving anything.
func _practice_fx(act: Array) -> void:
	match str(act[0]):
		"make":
			_recipe_fx(act, (POTIONS if act[1] == "potion" else DISHES)[int(act[2])], true)
		"craft":
			_fx("die", {"mold": pick_mold, "pig": pick_pig, "count": forge_n, "line": "Practice: %d × %s %s" % [forge_n, _pig_name(pick_pig), pick_mold], "note": "Practice workshop: nothing was used or saved"})
		"brew":
			_fx("brew", {"line": "Practice: a Healing Potion", "note": "Practice workshop: nothing was used or saved"})
		"fuse":
			_fx("fuse", {"from": str(act[1]), "to": next_mold(str(act[1])), "line": "Practice: a %s mold" % next_mold(str(act[1])), "note": "Practice workshop: nothing was used or saved"})
		"basic_mold":
			_fx("mold", {"line": "Practice: a d6 mold", "note": "Practice workshop: nothing was used or saved"})
		"tea":
			_fx("tea", {"line": "Practice: Blue Leaf Tea", "note": "Practice workshop: nothing was used or saved"})


const MEAL_MIN := 30   # how long the party enjoys a served meal at camp


## Serve three cups of tea at the campfire: every resting party holds a steaming cup for MEAL_MIN minutes.
func serve_at_camp() -> bool:
	if int(state.get("tea", 0)) < 3:
		return false
	state["tea"] = int(state["tea"]) - 3
	state["meal"] = {"what": "tea", "until": Time.get_unix_time_from_system() + MEAL_MIN * 60.0}
	Cfg.camp_meal = state["meal"]
	save_state()
	changed.emit()
	queue_redraw()
	return true


## The hover card (2026-12-08): drawn by the page itself on top of everything, instead of Godot's popup tooltip,
## which didn't appear in the live window and cut the text short. Shows after the mouse rests 0.25 s on an item.
func _tip_under(at: Vector2) -> String:
	for t in _tips:
		if (t[0] as Rect2).has_point(at):
			return str(t[1])
	return ""


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		for k in _pick_rects:
			if (_pick_rects[k] as Rect2).has_point(ev.position):
				_open_pick(str(k), ev.position)
				accept_event()
				return
	if ev is InputEventMouseButton and ev.pressed and ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and _bench_wheel(ev):
		accept_event()
		return
	if ev is InputEventMouseMotion:
		_tip_at = ev.position
		var txt := _tip_under(_tip_at)
		if txt != _tip_txt:
			_tip_txt = txt
			_tip_since = _t
			_tip_shown = false
			_tip_layer.queue_redraw()
	elif ev is InputEventMouseButton and ev.pressed:
		_tip_since = _t + 9999.0   # a click hides it until the mouse moves to another item
		_tip_layer.queue_redraw()
	super._gui_input(ev)


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_tip_at = Vector2(-1, -1)
		_tip_txt = ""
		_tip_layer.queue_redraw()
	super._notification(what)


func _draw() -> void:
	super._draw()
	_tip_layer.queue_redraw()


func _paint_tip(ci: CanvasItem) -> void:
	if _tip_txt == "" or _tip_at.x < 0.0 or _drag != "" or _t - _tip_since < 0.25:
		return
	if _tip_under(_tip_at) != _tip_txt:   # the page moved under a still mouse
		return
	var f := Cfg.fs(13)
	var lines := _tip_txt.split("
")
	var wmax := 0.0
	var view := Rect2(Vector2.ZERO, size)
	var sc := get_parent() as ScrollContainer
	if sc:
		view = Rect2(Vector2(sc.scroll_horizontal, sc.scroll_vertical), sc.size)
	var maxw := minf(360.0, view.size.x - 24.0)
	var wrapped: Array = []
	for ln in lines:   # wrap long lines by words
		var cur := ""
		for wd in ln.split(" "):
			var t := wd if cur == "" else cur + " " + wd
			if cur != "" and _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, f).x > maxw:
				wrapped.append(cur)
				cur = wd
			else:
				cur = t
		wrapped.append(cur)
	for ln in wrapped:
		wmax = maxf(wmax, _font.get_string_size(ln, HORIZONTAL_ALIGNMENT_LEFT, -1, f).x)
	var lh := float(f) + 6.0
	var box := Rect2(_tip_at + Vector2(14, 18), Vector2(wmax * 1.05 + 24.0, lh * wrapped.size() + 12.0))
	if box.end.x > view.end.x - 4.0:
		box.position.x = view.end.x - 4.0 - box.size.x
	if box.end.y > view.end.y - 4.0:
		box.position.y = _tip_at.y - 10.0 - box.size.y   # flip above the mouse near the bottom
	box.position.x = maxf(box.position.x, view.position.x + 4.0)
	box.position.y = maxf(box.position.y, view.position.y + 4.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(Look.col("bg"), 0.96)
	sb.border_color = Color(Look.col("gold"), 0.85)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 6
	ci.draw_style_box(sb, box)
	var y := box.position.y + 6.0
	for i in wrapped.size():
		var col: Color = Look.col("gold") if i == 0 else Look.col("text")
		ci.draw_string(_bold if i == 0 and _bold else _font, Vector2(box.position.x + 10.0, y + _font.get_ascent(f)), str(wrapped[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, f, col)
		y += lh


## Where an item comes from, for the hover text on the shelves and recipes.
func source_of(id: String) -> String:
	var it: Array = ITEMS[id]
	var kind := str(it[2])
	var out := "%s (%s)
" % [it[0], str(it[1]).capitalize()]
	if str(it[4]) == "skin":
		return out + "Your own dice skin: always free to use. Edit it in the skins folder."
	if kind == "mold":
		return out + "Drops from cleared quests (%d%% each), or fuse 3 molds of the size below. A d6 mold can be poured from %d Dice Resin." % [int(MOLD_CHANCE * 100), BASIC_MOLD]
	if id == "d20gold":
		return out + "A legendary drop, and every quest worth %d+ EXP cleared from %s on drops one." % [int(GOLD_EXP), RULES_SINCE]
	var src := "Drops from cleared quests"
	if id in NEW_ITEMS:
		src += " (from %s on)" % RULES_SINCE
	if id in BONUS_ITEMS:
		src += ", and from a new die's first roll"
	if str(it[4]) == "personal":
		src += ". Personal pack."
	var uses: Array = []
	for rec in POTIONS + DISHES:
		if (rec[1] as Dictionary).has(id):
			uses.append(str(rec[0]))
	return out + src + (("
Used in: " + ", ".join(uses)) if not uses.is_empty() else "")


## How many dice of the picked mold and pigment the shelf can pay for at once.
func forge_max(have: Dictionary) -> int:
	if pick_pig == "" or not COST.has(pick_mold):
		return 0
	var c: Array = COST[pick_mold]
	return maxi(0, mini(int(have.get("mold_" + pick_mold, 0)), mini(int(have.get("resin", 0)) / maxi(1, int(c[0])), int(have.get(pick_pig, 0)) / maxi(1, int(c[1])))))


## Brew Blue Leaf Tea: Blue Leaf + Spring Water make three cups.
func brew_tea() -> bool:
	var have := owned()
	if int(have.get("blueleaf", 0)) < 1 or int(have.get("water", 0)) < 1:
		return false
	_spend("blueleaf")
	_spend("water")
	state["tea"] = int(state.get("tea", 0)) + 3
	save_state()
	changed.emit()
	queue_redraw()
	return true


# ---------- dice collection ----------

static func dice_limit() -> int:
	return clampi(int(Cfg.data.get("dice_limit", TOWER_MAX)), 1, 20)


## Your dice grouped by size, pigment and whether they've been rolled:
## [{key, mold, pig, fresh, n, dice: [tray entries]}]. Fresh = never rolled, its first roll pays a bonus.
func dice_groups() -> Array:
	var by := {}
	var order: Array = []
	for d in tray():
		var fresh := bool(d.get("charged", false))
		var k := "%s|%s|%s" % [d["mold"], d["pig"], "new" if fresh else "used"]
		if not by.has(k):
			by[k] = {"key": k, "mold": str(d["mold"]), "pig": str(d["pig"]), "fresh": fresh, "n": 0, "dice": []}
			order.append(k)
		by[k]["n"] = int(by[k]["n"]) + 1
		(by[k]["dice"] as Array).append(d)
	var out: Array = order.map(func(k): return by[k])
	out.sort_custom(func(a, b): return MOLD_SHOW.find(a["mold"]) < MOLD_SHOW.find(b["mold"]) if a["mold"] != b["mold"] else str(a["pig"]) < str(b["pig"]))
	return out


func picked_total() -> int:
	var n := 0
	for k in picked:
		n += int(picked[k])
	return n


## Tick or untick a set, or change how many of it to roll (1 to its count, and never past the roll limit).
func pick_set(key: String, delta := 0) -> void:
	var g := {}
	for x in dice_groups():
		if x["key"] == key:
			g = x
	if g.is_empty():
		picked.erase(key)
		return
	var now := int(picked.get(key, 0))
	var room := dice_limit() - picked_total() + now
	now = (0 if now > 0 else 1) if delta == 0 else now + delta
	now = clampi(now, 0, mini(int(g["n"]), room))
	if now == 0:
		picked.erase(key)
	else:
		picked[key] = now


## Colour tags (Batch 9, 2026-12-14): tick every set of one pigment, as many of each as fit the roll limit.
## If they're all ticked already, untick them instead (the chip works as a toggle).
func pick_colour(pig: String) -> void:
	var sets := dice_groups().filter(func(g): return str(g["pig"]) == pig)
	if sets.is_empty():
		return
	var all_on := sets.all(func(g): return int(picked.get(g["key"], 0)) >= int(g["n"]))
	for g in sets:
		if all_on:
			picked.erase(g["key"])
		else:
			var room := dice_limit() - picked_total() + int(picked.get(g["key"], 0))
			var want := mini(int(g["n"]), room)
			if want > 0:
				picked[g["key"]] = want


## The pigments in the collection, in a steady order (for the colour tags).
func owned_pigments() -> Array:
	var out: Array = []
	for g in dice_groups():
		if not str(g["pig"]) in out:
			out.append(str(g["pig"]))
	return out


## Roll every ticked set (as many of each as its counter says) on the Dice Table.
func roll_picked() -> void:
	var entries: Array = []
	for g in dice_groups():
		entries += (g["dice"] as Array).slice(0, int(picked.get(g["key"], 0)))
	if entries.is_empty():
		say_nothing_picked()
		return
	tower_start(_table_for_roll(), _specs(entries.slice(0, dice_limit())))
	# The ticks stay, so clicking the table again rolls the same dice (a spent first roll is never paid twice)


## Roll one die of a set (or the whole set, up to the limit) on the Dice Table.
func roll_group(key: String, all := false) -> void:
	for g in dice_groups():
		if g["key"] == key:
			tower_start(_table_for_roll(), _specs((g["dice"] as Array).slice(0, dice_limit() if all else 1)))
			return


## The table a roll goes to: the pop-out if it's open, the panel if it's on screen, otherwise a new pop-out.
func _table_for_roll() -> Control:
	if is_instance_valid(overlay):
		return overlay.get("view")
	if tower_view and tower_view.is_visible_in_tree():
		var tr := tower_view.get_global_rect()
		if tr.intersection(get_viewport_rect()).get_area() > tr.get_area() * 0.7:
			return tower_view
	_row_clicked(["tower_pop"])
	return overlay.get("view")


func _draw_dice(r: Rect2) -> float:
	var groups := dice_groups().filter(func(g): return dice_show == "all" or (dice_show == "fav" and (prefs()["fav"] as Dictionary).has(Work.pair(g["mold"], g["pig"]))) or (dice_show == "new" and g["fresh"]))
	var fresh := groups.filter(func(g): return g["fresh"])
	var used := groups.filter(func(g): return not g["fresh"])
	var cw := 96.0
	var chh := 118.0
	var per := maxi(1, int((r.size.x - 28.0) / (cw + 8.0)))
	var f2 := Cfg.fs(12)
	var block := func(n: int) -> float: return (ceili(float(n) / per) * (chh + 8.0)) if n > 0 else float(f2) + 10.0
	var sect := float(Cfg.fs(13)) + 14.0
	var pigs := owned_pigments()
	var tag_rows := _colour_tag_rows(pigs, r.size.x - 28.0)
	r.size.y = float(Cfg.fs(14)) + 30.0 + sect * 2.0 + block.call(fresh.size()) + block.call(used.size()) + (_chip_h() + 8.0) * 2.0 + 14.0 + tag_rows * (_chip_h() + 6.0)
	var y := _card(r, "DICE COLLECTION", ("PRACTICE DICE: one of every colour at the size picked in Custom Craft · inspect them, roll them, nothing is spent" if practice else "tick sets, pick how many, then roll them on the Dice Table"), _head, _font)
	var x0 := r.position.x + 14.0
	var maxx := r.end.x - 14.0
	y = _chips(true, x0, y, maxx, [["All", ["dice_show", "all"], true, dice_show == "all"], ["Never rolled", ["dice_show", "new"], true, dice_show == "new"], ["Favorites", ["dice_show", "fav"], true, dice_show == "fav"]]) + 8.0
	for part in [[fresh, "NEW DICE", "never rolled: the first roll pays a bonus", "None. Make some in the Workshop: Quick Craft."], [used, "FREE TO ROLL", "rolled before: roll them as often as you like", "None yet. Dice you've rolled once move here."]]:
		y = _section(true, x0, y, maxx, part[1], part[2])
		var list: Array = part[0]
		if list.is_empty():
			draw_string(_font, Vector2(x0, y + f2), part[3], HORIZONTAL_ALIGNMENT_LEFT, -1, f2, Look.dim())
			y += float(f2) + 10.0
			continue
		for i in list.size():
			_set_card(list[i], Rect2(x0 + (i % per) * (cw + 8.0), y + floori(float(i) / per) * (chh + 8.0), cw, chh))
		y += block.call(list.size())
	# Colour tags: one chip per pigment; a click ticks (or unticks) every set of that colour
	if not pigs.is_empty():
		var tx := x0
		var ty := y + 4.0
		var lab := "By colour:"
		draw_string(_font, Vector2(tx, ty + _chip_h() * 0.5 + 4.0), lab, HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(11), Look.dim())
		tx += _font.get_string_size(lab, HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(11)).x + 8.0
		for pig in pigs:
			var sets := dice_groups().filter(func(g): return str(g["pig"]) == pig)
			var on := sets.all(func(g): return int(picked.get(g["key"], 0)) >= int(g["n"]))
			var name := _pig_name(pig)
			var cw2 := _font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(12)).x + 26.0
			if tx + cw2 > maxx and tx > x0 + 90.0:
				tx = x0 + 90.0
				ty += _chip_h() + 6.0
			var col := Color(str(ITEMS.get(pig, ["", "", "", "C0C0C0"])[3]))
			tx += _opt_chip(Vector2(tx, ty), name, ["pick_colour", pig], true, on, col.lightened(0.25)) + 6.0
		y = ty + _chip_h() + 6.0
	var n := picked_total()
	var w := _opt_chip(Vector2(x0, y + 4.0), "Roll ticked dice (%d)" % n, ["roll_picked"], n > 0, false, Look.col("good"))
	w += _opt_chip(Vector2(x0 + w + 8.0, y + 4.0), "Clear ticks", ["clear_picks"], n > 0, false, Look.col("text")) + 8.0
	draw_string(_font, Vector2(x0 + w + 14.0, y + 4.0 + _chip_h() * 0.5 + 4.0), "limit %d a roll (Settings)" % dice_limit(), HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(11), Look.dim())
	return r.end.y


## How many rows the colour tags take at this width (matches the drawing in _draw_dice).
func _colour_tag_rows(pigs: Array, width: float) -> int:
	if pigs.is_empty():
		return 0
	var rows := 1
	var tx := _font.get_string_size("By colour:", HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(11)).x + 8.0 if _font else 70.0
	for pig in pigs:
		var cw2 := (_font.get_string_size(_pig_name(pig), HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(12)).x if _font else 80.0) + 26.0 + 6.0
		if tx + cw2 > width and tx > 90.0:
			tx = 90.0
			rows += 1
		tx += cw2
	return rows


## One set in the collection: tick box, the die, its count, and a − n + counter when there's more than one.
## Pictures of the real 3D dice for the cards (#18): each kind and colour is photographed once, one at a time, in a small
## hidden 3D scene, and kept while GRIND runs. Until its photo is ready a card shows the drawn die.
static var _pics := {}
var _pic_queue: Array = []
var _pic_busy := false


func _die_pic(mold: String, pig: String) -> Texture2D:
	var k := mold + "|" + pig
	if not _pics.has(k):
		_pics[k] = null
		_pic_queue.append([k, mold, pig])
		if not _pic_busy and DisplayServer.get_name() != "headless":
			_pic_busy = true
			_photograph.call_deferred()
	return _pics[k]


func _photograph() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(128, 128)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(vp)
	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.position = Vector3(0, 3.6, 5.4)
	vp.add_child(cam)
	cam.look_at_from_position(cam.position, Vector3.ZERO)
	for l in [[Vector3(-50, -35, 0), 1.25], [Vector3(-20, 140, 0), 0.5]]:
		var d := DirectionalLight3D.new()
		d.rotation_degrees = l[0]
		d.light_energy = l[1]
		vp.add_child(d)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color.WHITE
	we.environment.ambient_light_energy = 0.45
	vp.add_child(we)
	for i in 3:   # the first picture comes out wrong until the camera is in place
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		await get_tree().process_frame
	while not _pic_queue.is_empty() and is_inside_tree():
		var q: Array = _pic_queue.pop_front()
		var c := Color("#" + str(ITEMS.get(q[2], ["", "", "", "E8E0D0"])[3])) if Color.html_is_valid(str(ITEMS.get(q[2], ["", "", "", "E8E0D0"])[3])) else Color("E8E0D0")
		var die: RigidBody3D = Dice3D.make(faces(q[1]), 1.15, c, Color.WHITE if c.get_luminance() < 0.6 else Color(0.08, 0.08, 0.1))
		die.freeze = true
		vp.add_child(die)
		DiceLook.apply(die, q[2])
		die.rotation = Vector3(0.35, 0.6, 0.12)
		await get_tree().process_frame
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		await get_tree().process_frame
		if not is_instance_valid(vp):
			break
		var img := vp.get_texture().get_image()
		if img and not img.is_empty():
			_pics[q[0]] = ImageTexture.create_from_image(img)
			queue_redraw()
		die.queue_free()
	_pic_busy = false
	if is_instance_valid(vp):
		vp.queue_free()


func _set_card(g: Dictionary, cr: Rect2) -> void:
	var key: String = g["key"]
	var n := int(picked.get(key, 0))
	var on := n > 0
	var ib := Rect2(cr.end.x - 24.0, cr.position.y + 26.0, 19.0, 19.0)   # inspect: registered first so it wins the click
	var ihov := _hover == _add_row(ib, ["inspect", key])
	var hov := _hover == _add_row(Rect2(cr.position, Vector2(cr.size.x, cr.size.y - 30.0)), ["pick_set", key])
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(Look.col("accent").darkened(0.55), 0.75) if on else Color(Look.col("panel_alt"), 0.9 if hov else 0.6)
	sb.border_color = Look.col("gold") if on else Color(Look.col("border"), 0.9)
	sb.set_border_width_all(2 if on else 1)
	sb.set_corner_radius_all(8)
	draw_style_box(sb, cr)
	var bx := Rect2(cr.position + Vector2(6, 6), Vector2(16, 16))
	draw_rect(bx, Color(0, 0, 0, 0.35), true)
	draw_rect(bx, Look.col("gold") if on else Color(1, 1, 1, 0.5), false, 1.5)
	if on:
		draw_polyline(PackedVector2Array([bx.position + Vector2(3, 8), bx.position + Vector2(7, 12), bx.position + Vector2(13, 4)]), Look.col("gold"), 2.5, true)
	var isb := StyleBoxFlat.new()
	isb.bg_color = Color(Look.col("accent").darkened(0.3), 0.7 if ihov else 0.35)
	isb.border_color = Color(Look.col("accent"), 0.9)
	isb.set_border_width_all(1)
	isb.set_corner_radius_all(5)
	draw_style_box(isb, ib)
	draw_arc(ib.position + Vector2(8.5, 8.5), 4.2, 0.0, TAU, 14, Look.col("text"), 1.6, true)   # a magnifier
	draw_line(ib.position + Vector2(11.5, 11.5), ib.position + Vector2(15.5, 15.5), Look.col("text"), 2.0, true)
	var mold := str(g["mold"])
	var pic := _die_pic(mold, str(g["pig"]))
	if pic:
		draw_texture_rect(pic, Rect2(cr.get_center().x - 27.0, cr.position.y + 5.0 - (2.0 if hov else 0.0), 54.0, 54.0), false)
	else:
		_draw_die(Vector2(cr.get_center().x, cr.position.y + 32.0 - (2.0 if hov else 0.0)), 21.0, mold, str(g["pig"]), str(faces(mold)) if mold != "d%" else "00", 0.0)
	if g["fresh"]:
		var sp := Vector2(cr.end.x - 13.0, cr.position.y + 13.0)
		var star := PackedVector2Array()
		for k in 8:
			star.append(sp + Vector2.from_angle(k * PI / 4.0 + _t * 0.6) * (7.5 if k % 2 == 0 else 2.8))
		draw_colored_polygon(star, Look.col("gold"))
	draw_string(_bold, Vector2(cr.position.x, cr.position.y + 68.0), "%s ×%d" % [mold, g["n"]], HORIZONTAL_ALIGNMENT_CENTER, cr.size.x, Cfg.fs(13), Look.col("text"))
	draw_string(_font, Vector2(cr.position.x + 4.0, cr.position.y + 82.0), _fit(_font, _pig_name(str(g["pig"])), cr.size.x - 8.0, Cfg.fs(10)), HORIZONTAL_ALIGNMENT_CENTER, cr.size.x - 8.0, Cfg.fs(10), Look.dim())
	var cy := cr.end.y - 26.0
	if int(g["n"]) > 1:
		var bw := 24.0
		for side in [[-1, "−", cr.position.x + 8.0], [1, "+", cr.end.x - 8.0 - bw]]:
			var br := Rect2(side[2], cy, bw, 20.0)
			var ok: bool = (n > 0) if side[0] < 0 else (n < int(g["n"]) and picked_total() < dice_limit())
			var hb := false
			if ok:
				hb = _hover == _add_row(br, ["cnt", key, side[0]])
			var b2 := StyleBoxFlat.new()
			b2.bg_color = Color(Look.col("accent").darkened(0.3), 0.6 if hb else 0.35) if ok else Color(1, 1, 1, 0.04)
			b2.border_color = Color(Look.col("accent"), 0.9) if ok else Color(1, 1, 1, 0.15)
			b2.set_border_width_all(1)
			b2.set_corner_radius_all(5)
			draw_style_box(b2, br)
			draw_string(_bold, Vector2(br.position.x, br.position.y + 15.0), side[1], HORIZONTAL_ALIGNMENT_CENTER, bw, Cfg.fs(14), Look.col("text") if ok else Color(1, 1, 1, 0.3))
		draw_string(_bold, Vector2(cr.position.x, cy + 15.0), str(n), HORIZONTAL_ALIGNMENT_CENTER, cr.size.x, Cfg.fs(13), Look.col("gold") if on else Look.dim())
	else:
		draw_string(_font, Vector2(cr.position.x, cy + 15.0), "ticked" if on else "click to tick", HORIZONTAL_ALIGNMENT_CENTER, cr.size.x, Cfg.fs(10), Look.col("gold") if on else Look.dim())


## Campfire: the party resting at the fire most of the time, in the same scene
## as the Campfire break pop-out (campscene.gd). While a served meal lasts they hold it and sip now and then.
func _draw_camp(r: Rect2) -> float:
	var ch := _chip_h()
	r.size.y = clampf(r.size.x * 0.36, 200.0, 300.0) + float(Cfg.fs(14)) + 34.0 + ch + 8.0
	var meal := _meal()
	var on := not meal.is_empty()
	var y := _card(r, "CAMPFIRE", ("the party is enjoying %s · %d min left" % [str(meal.get("what", "tea")).replace("tea", "Blue Leaf Tea"), ceili((float(meal["until"]) - Time.get_unix_time_from_system()) / 60.0)]) if on else "the party rests here between quests · serve food or tea from the Kitchen", _head, _font)
	var v := Rect2(r.position.x + 12.0, y, r.size.x - 24.0, r.end.y - y - 18.0 - ch)
	var info := {}
	if on:
		var tea := str(meal.get("what", "tea")) == "tea" or str(meal.get("what", "")) == "Blue Leaf Tea"
		var col := "3e8fc0"
		for d in DISHES:
			if d[0] == meal.get("what", ""):
				col = str(d[2])
		info = {"what": "tea" if tea else "food", "col": col, "name": str(meal.get("what", ""))}
	_fire_at = [v, info, r]
	if _drag == "":
		_fire.visible = true
		_fire.queue_redraw()
	else:
		_paint_fire(self)
	var cy := v.end.y + 8.0
	_opt_chip(Vector2(v.position.x, cy), "Show the scene big when serving: " + ("On" if camp_popout() else "Off"), ["camp_popout"], true, camp_popout(), Look.col("warn"))
	return r.end.y


func _paint_fire(ci: CanvasItem) -> void:
	CampScene.draw(ci, _fire_at[0], _t, "rest", _fire_at[1])
	var g := 1.0 - (_t - _camp_glow) / 2.5   # just served: a gold glow that fades
	if g > 0.0:
		ci.draw_rect((_fire_at[2] as Rect2).grow(-2.0), Color(Look.col("gold"), g * (0.6 + 0.4 * sin(_t * 9.0))), false, 3.0)


const PRAC_MEAL_S := 120.0   # how long a Practice serve stays at the campfire


func camp_popout() -> bool:
	return bool(state.get("camp_popout", true))


## Food or tea was served: it always lands at the Guild page's Campfire, the page scrolls there and
## the panel glows; the pop-out scene plays on top only while its switch is on.
func _served(data: Dictionary) -> void:
	show_tab("workshop")
	if is_min("camp"):
		set_min("camp", false)
	_camp_glow = _t
	var sc := get_parent() as ScrollContainer
	if sc and _rects.has("camp"):
		sc.scroll_vertical = int((_rects["camp"] as Rect2).position.y) - 4
		# Panels above can change height on the next frames (Kitchen rows wrapping, a panel opening): jump again
		# once the layout has settled, so the Campfire card really ends up at the top
		get_tree().create_timer(0.2).timeout.connect(func():
			if is_instance_valid(sc) and _rects.has("camp"):
				sc.scroll_vertical = int((_rects["camp"] as Rect2).position.y) - 4)
	if camp_popout():
		_camp_fx(data)
	queue_redraw()


## The campfire break pop-out (campfx.gd): the party runs in, sits at the fire and is served.
func _camp_fx(data: Dictionary) -> void:
	var host: Control = self
	while host.get_parent() is Control:
		host = host.get_parent()
	var Fire := preload("res://campfx.gd")
	for c in host.get_children():
		if c.get_script() == Fire:   # one at a time
			c.queue_free()
	Fire.new().call("play", self, host, data)


## Open the dice inspector (diceinspect.gd) for one set of your dice.
func inspect(key: String) -> void:
	for g in dice_groups():
		if g["key"] == key:
			var host: Control = self
			while host.get_parent() is Control:
				host = host.get_parent()
			preload("res://diceinspect.gd").new().call("open", self, host, {"mold": g["mold"], "pig": g["pig"], "fresh": g["fresh"], "n": g["n"]})
			return


## Play a crafting pop-out (craftfx.gd) over the whole app window. Only a picture: everything is saved before this is called.
## One at a time, so quick presses never pile them up.
func _fx(what: String, data: Dictionary) -> void:
	var host := _host()
	for c in host.get_children():
		if c is CraftFX:
			c.close()
	if not preload("res://craftstage.gd").kits_ready():
		notice = str(data.get("line", "Craft complete.")) + "  Workshop animation unavailable."
		_notice_until = Time.get_ticks_msec() / 1000.0 + 7.0
		queue_redraw()
		return
	CraftFX.new().play(self, host, what, data)


# ---------- dice table: towers, trays, open table ----------

## Unlocks (2026-12-06, from the 12-03 decisions): the Open table and Oak & Felt are free; the rest cost one Workshop
## token each (one every 10 Claude levels and every 25 cleared quests; the first is the Lv 10 pick). The table you
## were already using stays open. Practice mode opens everything.
const FREE_TABLES := [3, 6]   # Oak & Felt, Open table (TowerView indexes)


func tokens_earned() -> int:
	return int((model.get("level", {}) as Dictionary).get("life", level())) / 10 + (model.get("done", []) as Array).size() / 25


func tokens_left() -> int:
	_unlock_state()
	return maxi(0, tokens_earned() - (state["unlocked"] as Array).filter(func(i): return not int(i) in FREE_TABLES and int(i) != int(state.get("kept", -1))).size())


## Every table open: the token count is hidden from then on.
func all_tables_open() -> bool:
	for i in TowerView.OPEN + 1:
		if not table_open(i):
			return false
	return true


func _unlock_state() -> void:
	if not (state.get("unlocked") is Array):
		state["unlocked"] = []
		state["kept"] = int(state.get("tower", 6))   # grandfathered: what you used before unlocks came in


func table_open(i: int) -> bool:
	_unlock_state()
	return practice or i in FREE_TABLES or i == int(state.get("kept", -1)) or (state["unlocked"] as Array).any(func(u): return int(u) == i)   # saved as 1.0 etc. (JSON)


func _tower_i() -> int:
	return clampi(int(state.get("tower", 0)), 0, TowerView.OPEN)


func felt_color() -> Color:
	return Color(str(FELTS[int(state.get("felt", 0)) % FELTS.size()][1]))


func felt_name() -> String:
	return str(FELTS[int(state.get("felt", 0)) % FELTS.size()][0])


## The dice the next roll uses.
func tower_dice() -> Array:
	return tower_set(tower_mine)


## "Nothing chosen to roll": shown on the Dice Table and the pop-out for a few seconds instead of rolling.
var notice := ""
var _notice_until := 0.0


func say_nothing_picked() -> void:
	notice = "Nothing chosen to roll: tick some dice first."
	_notice_until = Time.get_ticks_msec() / 1000.0 + 4.0
	queue_redraw()


func notice_text() -> String:
	return notice if Time.get_ticks_msec() / 1000.0 < _notice_until else ""


## Start a roll on a table view (the panel's or the pop-out's).
func tower_start(v: Control, specs: Array = []) -> void:
	if v == null:
		return
	_tower_spec = specs if not specs.is_empty() else tower_dice()
	if _tower_spec.is_empty():
		say_nothing_picked()
		return
	notice = ""
	_tower_res = []
	_bonus = {}
	_bonus_dice = 0
	v.call("roll", _tower_spec)
	queue_redraw()


## A table roll settled: keep the results and pay any first-roll bonuses.
func tower_done(res: Array) -> void:
	_tower_res = res
	_bonus = {}
	_bonus_dice = 0
	for k in mini(res.size(), _tower_spec.size()):
		var paid := pay_first_roll(int(_tower_spec[k].get("idx", -1)), int(res[k][1]))
		if not paid.is_empty():
			_bonus_dice += 1
			for id in paid:
				_bonus[id] = int(_bonus.get(id, 0)) + int(paid[id])
	queue_redraw()


func tower_text() -> String:
	var total := 0
	var parts: Array = []
	for t in _tower_res:
		parts.append("%s → %s" % [_die_name(int(t[0])), _face(int(t[0]), int(t[1]))])
		total += int(t[1])
	return ("Total %d:  " % total if _tower_res.size() > 1 else "") + " · ".join(parts)


static func _die_name(sides: int) -> String:
	return "d%" if sides == 100 else "d%d" % sides


static func _face(sides: int, v: int) -> String:
	return "%02d" % v if sides == 100 else str(v)


func _bonus_text() -> String:
	var parts: Array = []
	for id in _bonus:
		parts.append("+%d %s" % [_bonus[id], ITEMS[id][0]])
	return "First roll bonus: " + ", ".join(parts) if not parts.is_empty() else ""


func results_height(w: float, big: bool) -> float:
	if _tower_res.is_empty():
		return 0.0
	var fs := Cfg.fs(15 if big else 12)
	var chip := float(fs) * 2.2 + 8.0
	var per := maxi(1, int((w - 24.0) / (chip * 1.25)))
	var rows := ceili(float(_tower_res.size()) / per)
	return float(Cfg.fs(20 if big else 14)) + 26.0 + rows * (chip + 8.0) + (float(fs) + 10.0 if not _bonus.is_empty() else 0.0) + 6.0


## The roll's results in the app's theme: a card with the total, a chip per die (its colour, gold rim on a top
## roll) and the first-roll bonus. Drawn on `ci`, so the pop-out can use it too.
func draw_results(ci: CanvasItem, r: Rect2, big: bool) -> void:
	var font := Cfg.font()
	var head := Cfg.heading_font()
	var fs := Cfg.fs(15 if big else 12)
	var hs := Cfg.fs(20 if big else 14)
	Look.glow(ci, r, Look.col("accent"))
	Look.panel(ci, r, Color(Look.col("panel"), 0.94), Color(Look.col("border"), 0.9))
	var total := 0
	for t in _tower_res:
		total += int(t[1])
	var y := r.position.y + 10.0 + hs
	Look.title(ci, head, Vector2(r.position.x + 12, y), "TOTAL %d" % total if _tower_res.size() > 1 else "RESULT", HORIZONTAL_ALIGNMENT_LEFT, -1, hs, Look.col("gold"))
	var note := "%d dice · %s" % [_tower_res.size(), TowerView.table_name(_tower_i())]
	ci.draw_string(font, Vector2(r.position.x + 24 + head.get_string_size("TOTAL %d" % total, HORIZONTAL_ALIGNMENT_LEFT, -1, hs).x, y), note, HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(12), Look.dim())
	y += 14.0
	var chip := float(fs) * 2.2 + 8.0
	var cw := chip * 1.25
	var per := maxi(1, int((r.size.x - 24.0) / cw))
	for k in _tower_res.size():
		var t: Array = _tower_res[k]
		var c: Color = _tower_spec[k]["color"] if k < _tower_spec.size() else Look.col("accent")
		var cr := Rect2(r.position.x + 12.0 + (k % per) * cw, y + floori(float(k) / per) * (chip + 8.0), cw - 8.0, chip)
		var top := int(t[1]) == int(t[0]) or (int(t[0]) == 100 and int(t[1]) == 0)
		ci.draw_rect(cr, Color(c, 0.35), true)
		ci.draw_rect(cr, Look.col("gold") if top else Color(c.lightened(0.3), 0.9), false, 2.0 if top else 1.0)
		ci.draw_string(font, Vector2(cr.position.x, cr.position.y + 4.0 + font.get_ascent(Cfg.fs(10))), _die_name(int(t[0])), HORIZONTAL_ALIGNMENT_CENTER, cr.size.x, Cfg.fs(10), Look.dim())
		ci.draw_string(head, Vector2(cr.position.x, cr.end.y - 6.0), _face(int(t[0]), int(t[1])), HORIZONTAL_ALIGNMENT_CENTER, cr.size.x, fs, Look.col("gold") if top else Look.col("text"))
	y += ceili(float(_tower_res.size()) / per) * (chip + 8.0)
	if not _bonus.is_empty():
		ci.draw_string(font, Vector2(r.position.x + 12, y + fs), _bonus_text(), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 24.0, fs, Look.col("good"))


## The dice a table roll uses: your TICKED dice only (2026-12-05, user: a plain click rolled every die and spent first
## rolls they meant to keep), or the plain practice set. Nothing ticked = nothing rolls.
func tower_set(mine: bool) -> Array:
	var out: Array = []
	if mine:
		var entries: Array = []
		for g in dice_groups():
			entries += (g["dice"] as Array).slice(0, int(picked.get(g["key"], 0)))
		return _specs(entries.slice(0, dice_limit()))
	else:
		for i in MOLDS.size():
			out.append({"sides": faces(str(MOLDS[i][0])), "color": Color.from_hsv(i / float(MOLDS.size()), 0.6, 0.55), "ink": Color("ffe9a8")})
	return out


## Table dice for tray entries (each keeps "idx", its place in state.dice, so its first roll can pay).
func _specs(entries: Array) -> Array:
	var out: Array = []
	if true:
		for d in entries:
			var c := Color(str(ITEMS.get(str(d["pig"]), ["", "", "", "C0C0C0"])[3]))
			out.append({"sides": faces(str(d["mold"])), "color": c, "ink": Color.WHITE if c.get_luminance() < 0.6 else Color(0.08, 0.08, 0.1), "idx": int(d.get("idx", -1)), "pig": str(d["pig"])})
	return out

func tower_roll(mine: bool) -> void:
	if tower_view == null:
		return
	tower_mine = mine
	tower_start(tower_view)


## Remember how you left this table (Batch 10).
func _keep_view() -> void:
	if tower_view == null:
		return
	if not (state.get("views") is Dictionary):
		state["views"] = {}
	state["views"][str(int(tower_view.get("which")))] = tower_view.call("view_state")
	save_state()


func _place_tower() -> void:
	var on := _tower_rect.size.x > 4.0 and is_visible_in_tree()
	if on and tower_view == null:
		tower_view = TowerView.new()
		tower_view.set("page_wheel", true)
		tower_view.tooltip_text = "Click: roll your dice\nHandles at the bottom left: drag to turn or move it (it stays that way)\nShift + wheel: turn\nTowers: left drag spins, right drag moves\nTrays and open table: left drag throws the dice\nCtrl + wheel: zoom"
		tower_view.set("felt", felt_color())
		add_child(tower_view)
		tower_view.connect("clicked", func(): tower_roll(tower_mine))
		tower_view.connect("settled", tower_done)
		tower_view.connect("view_changed", _keep_view)
	if tower_view == null:
		return
	if on:
		if tower_view.position != _tower_rect.position:
			tower_view.position = _tower_rect.position
		if tower_view.size != _tower_rect.size:
			tower_view.size = _tower_rect.size
		if int(tower_view.get("which")) != _tower_i():
			tower_view.call("pick", _tower_i())
			var vs: Dictionary = state.get("views", {}) if state.get("views") is Dictionary else {}
			tower_view.call("use_view", vs.get(str(_tower_i()), {}))
	if is_visible_in_tree():
		tower_view.visible = on and not is_instance_valid(overlay)   # the pop-out has its own view


func _draw_tower(r: Rect2) -> float:
	var f2 := Cfg.fs(12)
	var vh := clampf(r.size.x * 0.75, 300.0, 560.0)
	var rh := results_height(r.size.x - 28.0, false)
	var x0 := r.position.x + 14.0
	var maxx := r.end.x - 14.0
	var spare := tokens_left()
	var plain := Look.col("text")
	var tables: Array = []
	for i in TowerView.OPEN + 1:
		var open_ := table_open(i)
		var nm := TowerView.table_name(i)
		tables.append([nm if open_ else ("Unlock %s? 1 token" % nm if i == _unlock_ask else nm + (" (1 token)" if spare > 0 else " (locked)")), ["tower", i], true, i == _tower_i(), Look.col("accent") if open_ else plain, "",
			nm + ("\nPress to use this one." if open_ else "\nLocked. You get a Workshop token every 10 Claude levels and every 25 finished quests; one token opens one table.")])
	if _tower_i() >= 3 and _tower_i() < TowerView.OPEN:
		tables.append(["Felt: " + felt_name(), ["felt"], true, false, plain])
	var acts := [["Roll ticked (%d)" % mini(dice_limit(), picked_total()), ["tower_roll", "mine"], true, false, Look.col("good")], ["Roll a practice set", ["tower_roll", "practice"], true, false, Look.col("teal")],
		["Reset view", ["tower_reset"], true, false, plain], ["Pop out", ["tower_pop"], true, false, Look.col("accent")]]
	# Measured first: the buttons wrap in a narrow window
	var y := r.position.y + float(Cfg.fs(14)) + 22.0
	var end := _chips(false, x0, _chips(false, x0, y, maxx, tables) + 8.0, maxx, acts) + 6.0
	r.size.y = end - r.position.y + vh + maxf(rh, float(f2)) + 20.0
	y = _card(r, "DICE TABLE", ("" if all_tables_open() else "Workshop tokens: %d · " % spare) + ("click to roll · drag a tray to throw" if _tower_i() >= 3 else "click to roll · drag to spin"), _head, _font)
	y = _chips(true, x0, _chips(true, x0, y, maxx, tables) + 8.0, maxx, acts) + 6.0
	_tower_rect = Rect2(r.position.x + 14.0, y, r.size.x - 28.0, vh).abs()
	y += vh + 8.0
	if notice_text() != "":
		draw_string(_bold, Vector2(r.position.x + 14.0, y + f2), _fit(_bold, notice_text(), r.size.x - 28.0, f2), HORIZONTAL_ALIGNMENT_LEFT, -1, f2, Look.col("warn"))
		return r.end.y
	if rh > 0.0:
		draw_results(self, Rect2(r.position.x + 14.0, y, r.size.x - 28.0, rh), false)
		return r.end.y
	var txt := "Rolling…" if tower_view and bool(tower_view.get("rolling")) else ("Tick dice in the Dice Collection, then click the table to roll them." if not tray().is_empty() else "No dice of your own yet: roll a practice set, or make some in the Workshop.")
	draw_string(_font, Vector2(r.position.x + 14.0, y + f2), _fit(_font, txt, r.size.x - 28.0, f2), HORIZONTAL_ALIGNMENT_LEFT, -1, f2, Look.col("text") if txt == "Rolling…" else Look.dim())
	return r.end.y


# ---------- dice tray ----------

## One die: its mold's outline filled with the pigment, the face number in the middle. `ang` turns it (rolling).
func _draw_die(c: Vector2, rad: float, mold: String, pig: String, label: String, ang: float, ci: CanvasItem = null) -> void:
	if ci == null:
		ci = self
	var col := Color(str(ITEMS.get(pig, ["", "", "", "C0C0C0"])[3]))
	var pts := _die_poly(c, rad, mold, ang)
	var n := pts.size()
	var edge := col.darkened(0.45)
	var txt := Color.WHITE if col.get_luminance() < 0.6 else Color(0.08, 0.08, 0.1)
	if pig == "watermelon":
		ci.draw_colored_polygon(pts, Color("2E8B3D"))
		var inner := PackedVector2Array()
		for p in pts:
			inner.append(c + (p - c) * 0.8)
		ci.draw_colored_polygon(inner, col)
		for i in 5:
			var a2 := ang + i * TAU / 5.0 + 0.4
			ci.draw_circle(c + Vector2(cos(a2), sin(a2)) * rad * 0.48, 2.0, Color(0.05, 0.05, 0.05))
		edge = Color("1F5E2A")
		txt = Color.WHITE
	else:
		ci.draw_colored_polygon(pts, col)
		# A lighter top half: the light catching it
		ci.draw_colored_polygon(PackedVector2Array([pts[0], pts[1 % n], c]), col.lightened(0.18))
	var closed := pts.duplicate()
	closed.append(pts[0])
	ci.draw_polyline(closed, edge, 2.0, true)
	if mold == "d20" or mold == "d8":
		for p in pts:
			ci.draw_line(c, p, Color(edge, 0.35), 1.0, true)
	if pig == "starlight":
		for i in 4:
			var a3 := _t * 1.5 + i * TAU / 4.0
			var sp := c + Vector2(cos(a3), sin(a3)) * rad * 0.7
			ci.draw_line(sp - Vector2(3, 0), sp + Vector2(3, 0), Color(1, 1, 1, 0.8), 1.0)
			ci.draw_line(sp - Vector2(0, 3), sp + Vector2(0, 3), Color(1, 1, 1, 0.8), 1.0)
	if label == "":
		return
	var fsz := Cfg.fs(15) if label.length() < 3 else Cfg.fs(12)
	fsz = int(fsz * clampf(rad / 30.0, 0.6, 1.3))
	var bold := _bold if _bold else Cfg.bold_font()   # a pack can open before this page was ever drawn
	var lw := bold.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
	ci.draw_string_outline(bold, c + Vector2(-lw * 0.5, fsz * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, 3, Color(edge, 0.9))
	ci.draw_string(bold, c + Vector2(-lw * 0.5, fsz * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, txt)


## A die's outline as seen from above.
func _die_poly(c: Vector2, rad: float, mold: String, ang: float) -> PackedVector2Array:
	var sides := {"d4": 3, "d6": 4, "d8": 4, "d10": 5, "d12": 5, "d20": 6, "d%": 5}
	var n: int = sides.get(mold, 6)
	var start := -PI / 2.0 + (PI / 4.0 if mold == "d6" else 0.0)
	var pts := PackedVector2Array()
	for i in n:
		var a := start + ang + i * TAU / n
		var rr := rad
		if mold in ["d10", "d%"] and i in [1, 4]:
			rr = rad * 0.8
		if mold == "d8":
			rr = rad * (1.0 if i % 2 == 0 else 0.8)
		pts.append(c + Vector2(cos(a), sin(a)) * rr)
	return pts
