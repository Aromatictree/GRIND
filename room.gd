extends Control
## One room for one Claude tab (A-12). Three looks:
##   BATTLE    while the tab works: the design doc's sprite fight plus a lot-map ring radar (option C).
##             Who fights: solo = Attacker alone; party adds Ranger; boss, a test run or a summon adds Healer.
##             In a solo fight Attacker does every move himself.
##   CAMP      after the reply, the same party sits around a campfire (one on each side when it can;
##             who sits where, and who stands, is shuffled per rest) for the "Time at camp" setting.
##   HP CIRCLE then the room goes quiet: just the HP ring, as in Session 1.
## Settings can keep a resting tab at camp, or skip camp and go straight to the HP circle.
## Moves: reads = Ranger fires; edits = Attacker dashes in; tests = Healer chants (heal ring on a pass, red on a
## fail); other calls = Claude's white bolt. A hit makes the monster strike back (red float, shake, red border).
## Kept from the causes table: ENCOUNTER / VICTORY / RETREAT / REGROUP banners, the needs-you "!",
## The helper at HP 50% and 20%, the low-HP campfire sign.

const Cfg := preload("res://cfg.gd")
const RingDraw := preload("res://ringdraw.gd")
const Monsters := preload("res://monsters.gd")
const GateFX := preload("res://gatefx.gd")
const BattleLog := preload("res://battlelog.gd")
const TimeLeft := preload("res://timeleft.gd")
const CampSky := preload("res://campsky.gd")
const PotionFX := preload("res://potionfx.gd")
const Look := preload("res://skin.gd")
const SIZE_COLOR := {"solo": Color("2EC4A0"), "party": Color("3399FF"), "boss": Color("D2283C")}
const HERO_COL := {"stranger": Color("E8A04A"), "kite": Color("3399FF"), "abe": Color("3DDC84"), "mage": Color("B57BFF"), "summoner": Color("F2D25A"), "lead": Color(1, 1, 1, 0.95)}
var GOLD: Color:
	get:
		return Look.col("gold")
var RED: Color:
	get:
		return Look.col("bad")
var PURPLE: Color:
	get:
		return Look.col("purple")
var TEXT: Color:
	get:
		return Look.col("text")
const BANNER_S := 3.0
const NAVI_S := 8.0
const CAMP_HP := 30.0
# Sprite sheets: cells of 96x104; which row and how many frames comes from Look.pose (v1 and v2 sheets)
const FW := 96
const FH := 104
const POSE_S := {"act": 0.6, "jump": 0.55, "wave": 0.4, "dash": 1.0, "attack": 0.6, "cast": 0.6}
## A v2 dash: run in, swing (the blow lands on frame 4 of the attack row), run home.
const DASH_IN := 0.26
const DASH_BLOW := 0.42
const DASH_OUT := 0.68
const DOWN_S := 2.2         # three errors in 8 s knock the hero down for this long
const MONSTER_CALLS := {"solo": 10.0, "party": 40.0, "boss": 120.0}
const MONSTER_GRID := {"solo": [9, 7], "party": [11, 9], "boss": [15, 13]}

## The newest limits, set by main.gd on every refresh: {"claude": {"mp": left %, "wk": left %}, "chatgpt": {...}}
static var limits := {}
var _lim_h := 0.0          # height the MP and week bars took this frame
static var _tex := {}
static var _tex_ver := -1

## Grid and Bars: drag a room by its title onto another room to swap them.
## Free layout: drag the title to move a room, the bottom-right corner to resize it.
signal swap_rooms(from_name: String, to_name: String)
signal free_changed(name: String, rect: Rect2)
## A click on the room (focus ""), a hero ("kite", "stranger", "abe") or the monster opens its info card.
signal inspect(session_id: String, focus: String)

var report: Dictionary = {}    # this tab's last after-battle report (battlelog.gd)
var usual_ms := 0.0            # how long this tab's fights usually take (0 = unknown: HP falls with the calls instead)
var live_tokens := 0.0         # tokens used so far in the fight under way
var free_layout := false
var bar_layout := false      # Bars layout: drag any bar's bottom edge to set every bar's height
var _bar_start_h := 0.0
var _bar_from_y := 0.0
var _rs := 1.0             # room text scale
var quest := ""
var quest_name := ""      # the tab's quest on the Hub board (names the monster)           # the prompt that started this fight; names the monster
var _hit_rects := {}      # where each hero and the monster were drawn last frame, for clicks
var _press_pos := Vector2(-1, -1)
# Game feel (animation pass 1, 2026-11-23): hit stop, decaying shake, damage numbers
var _lag_ms := 0.0        # time spent frozen in hit stop; the room's clock runs this far behind
var _freeze := 0.0
var _trauma := 0.0        # 0..1; shake strength is trauma squared, so small hits stay subtle
var _shake_off := Vector2.ZERO
var _last_impact := 0.0
var _pops: Array = []     # damage numbers: {at, dx, text, crit}
var _drag_mode := ""      # "", "move" or "resize"
var _drag_off := Vector2.ZERO

var data: Dictionary = {}
var font: Font
var t := 0.0
var _since_draw := 0.0
var _who := ""
var _last_hp := -1.0
var _navi_until := 0.0
var _navi_text := ""
var _grid: Array = []
var _grid_key := ""
# Animation pass 2 (2026-11-29): gate warps, EXP after a win
var _warps := {}          # hero -> {in: bool, at: room clock t} when a hero joins (gates in) or leaves (gates out)
var _exp_key := ""        # the turn the EXP base belongs to
var _exp_base := -1.0     # the party's battle EXP when this room first saw the turn
var _exp_gain := 0        # EXP won by the last finished turn ("+N EXP" floats up at VICTORY)
var _seen := {}           # event key -> the time this room first saw it (animations start then, not late)
var _seen_ready := false
var _party: Array = ["kite"]   # who fought last; they stay for camp
var _camp_key := ""
var _party_known := false
var _camp: Array = []          # [{hero, x (0..1 of the field), sit, flip}]
# Readability pass (2026-12-02): where the ring, the monster and the heroes sit this frame, so text can avoid them
var _fight_now := ""
var _mon_top := {}             # where this fight's monster name starts, the highest it bobs: {key, y}
var _ring_box := Rect2()       # the ring's footprint when it sits inside the scene (not beside it)
var _mon_box := Rect2()        # the monster's body as drawn this frame
var _mon_label := {}           # the monster's name, drawn after the ring so nothing covers it
var _heroes_r := 0.0           # right edge of the rightmost hero at home (the name never reaches left of it)


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS  # wheel scrolling still reaches the page
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	apply_cfg()


## Hero sprites: the theme's own if it has them, else the built-ins. Loaded straight from the PNG
## so the window needs no editor import step; reloaded when the theme changes.
static func _load_sprites() -> void:
	if _tex_ver == Look.version and not _tex.is_empty():
		return
	_tex_ver = Look.version
	for k in Look.SLOTS:
		var img := Look.sprite(k)
		_tex[k] = ImageTexture.create_from_image(img) if img else null
	for n in Look.SUMMONS + Look.CLASSIC:
		var si := Look.summon_sheet("s:" + n)
		_tex["s:" + n] = ImageTexture.create_from_image(si) if si else null


## Re-read the settings (font); the box size comes from main.gd through set_box().
func apply_cfg() -> void:
	_load_sprites()
	font = Cfg.font()
	_update_rs()
	queue_redraw()


## Room text scale: bigger rooms get bigger text (setting "Room text grows with the room"); never below 1.
## Stepped by 0.1 so the font cache stays small while you drag a corner.
func _update_rs() -> void:
	var g := 1.0
	if Cfg.data.get("room_text_grow", true):
		g = snappedf(clampf(minf(size.x / 520.0, size.y / 300.0), 1.0, 1.6), 0.1)
	if g != _rs:
		_rs = g
		queue_redraw()


func _fs(base: float) -> int:
	return maxi(8, int(round(Cfg.fs(base) * _rs)))


func set_box(sz: Vector2) -> void:
	if custom_minimum_size != sz:
		custom_minimum_size = sz


func set_data(d_in: Dictionary) -> void:
	# A copy: the pacing below rewrites event times, which must never leak back into the caller's data
	# (in demo mode the same dictionaries come back every refresh and the animations restarted forever)
	var d := d_in.duplicate(true)
	var who: String = str(d.get("sessionId", d.get("name", "")))
	var hp := float(d.get("hp", -1.0))
	if who != _who:
		_who = who
		_last_hp = hp
		_navi_until = 0.0
		_seen = {}
		_seen_ready = false
		_party = ["kite"]
		_party_known = false
		_camp_key = ""
		quest = ""
	elif hp >= 0.0 and _last_hp >= 0.0:
		for mark in [50.0, 20.0]:
			if _last_hp > mark and hp <= mark:
				_navi_until = t + NAVI_S
				_navi_text = "Hey! HP %d%%" % int(mark)
		_last_hp = hp
	# The window reads the feed about once a second, so a call can be a second old when it arrives.
	# Start each new call's animation when this room first sees it, spaced out a little.
	var events: Array = d.get("events", [])
	var now := _now_ms()
	var fresh: Array = []
	var keep := {}
	for ev in events:
		var key := "%s|%s|%s" % [str(ev.get("at", 0)), ev.get("kind", ""), ev.get("text", "")]
		keep[key] = true
		if _seen.has(key):
			ev["at"] = _seen[key]
		elif _seen_ready and now - float(ev.get("at", 0)) < 5000.0:
			fresh.append([key, ev])
		else:
			_seen[key] = float(ev.get("at", 0))
	for i in fresh.size():
		var at2 := now - float(fresh.size() - 1 - i) * 220.0
		fresh[i][1]["at"] = at2
		_seen[fresh[i][0]] = at2
	for k in _seen.keys():
		if not keep.has(k):
			_seen.erase(k)
	_seen_ready = true
	data = d
	for i in range(events.size() - 1, -1, -1):
		if events[i].get("kind", "") == "prompt" and str(events[i].get("text", "")) != "":
			quest = str(events[i]["text"])
			break
	# The party is set while fighting and kept for camp; a room that opens on a resting tab guesses it once
	if d.get("state", "") == "working" or not _party_known:
		var newp := _members(d, now)
		if _party_known and d.get("state", "") == "working":
			# Joining or leaving mid-fight is a gate warp (summons arrive and return this way)
			for k in newp:
				if not k in _party:
					_warps[k] = {"in": true, "at": t}
			for k in _party:
				if not k in newp:
					_warps[k] = {"in": false, "at": t}
		_party = newp
		_party_known = true
	# EXP for the "+N EXP" at VICTORY: the party's battle EXP now, minus what it was when the turn began
	var bsum := 0.0
	if d.get("battle") is Dictionary:
		for k in Look.SLOTS:
			bsum += float((d["battle"] as Dictionary).get(k, 0))
	var turn_key := str((d.get("turn", {}) as Dictionary).get("startedAt", "")) if d.get("turn") is Dictionary else ""
	if d.get("state", "") == "working" and turn_key != _exp_key:
		_exp_key = turn_key
		_exp_base = bsum
	elif d.get("state", "") != "working" and _exp_base >= 0.0:
		_exp_gain = int(bsum - _exp_base)
		_exp_base = -1.0


func _process(delta: float) -> void:
	if still:
		delta = 0.0
		_trauma = 0.0
		_since_draw += 0.004   # redrawn now and then, for a new theme or size
	t += delta
	_since_draw += delta
	_impacts(delta)
	_prune_warps()
	var since_turn := _latest(data.get("events", []), ["turn"], _now_ms())
	var busy: bool = not _warps.is_empty() or _drag_mode != "" or data.get("state", "") == "working" or not (data.get("summonsOut", []) as Array).is_empty() or t < _navi_until or not Cfg.potion.is_empty() or _trauma > 0.0 or (not since_turn.is_empty() and since_turn["age"] < DRAIN_S + 3.0)
	var gap := 0.0 if busy else (0.12 if _mode() == "camp" else 0.5)
	if _since_draw >= gap:
		_since_draw = 0.0
		queue_redraw()


## Forget warps that have finished.
func _prune_warps() -> void:
	for k in _warps.keys():
		var w: Dictionary = _warps[k]
		if GateFX.done(t - float(w["at"]), bool(w["in"])):
			_warps.erase(k)


func _now_ms() -> float:
	return Time.get_unix_time_from_system() * 1000.0 - _lag_ms


## Hit stop and shake: when a shot or Attacker's blade lands, the room freezes for 60 ms and shakes a little;
## a hit taken shakes harder. Each blow also pops a damage number.
func _impacts(delta: float) -> void:
	_trauma = maxf(0.0, _trauma - delta * 1.8)
	if _freeze > 0.0:
		_freeze -= delta
		_lag_ms += delta * 1000.0
		return
	# After a freeze the clock catches up at 1.5x speed, so the delay never builds up over a long fight
	_lag_ms = maxf(0.0, _lag_ms - delta * 500.0)
	if _mode() != "battle":
		_lag_ms = 0.0
		return
	var events: Array = data.get("events", [])
	var now := _now_ms()
	var n := events.size()
	for i in range(maxi(0, n - 6), n):
		var ev: Dictionary = events[i]
		var kind: String = ev.get("kind", "")
		if not kind in ["tool", "hit", "test"]:
			continue
		var bad := RingDraw.is_hit(ev)
		var by := _actor(str(ev.get("by", "lead")))
		if by == "abe" and not bad:
			continue  # Healer heals; nothing lands on the monster
		var hit_t := 0.0 if bad else ((DASH_BLOW if Look.is_v2(_tex.get("kite")) else 0.25) if by == "kite" and _newest_move(ev) == "jump" else 0.33)
		var age := (now - float(ev.get("at", 0))) / 1000.0
		if age >= hit_t and age - delta < hit_t:
			_freeze = 0.06
			if bad:
				_trauma = minf(1.0, _trauma + 0.6)
				continue
			_last_impact = now
			_trauma = minf(1.0, _trauma + 0.18)
			var hs := absi(str(ev.get("text", "")).hash() + int(ev.get("at", 0)))
			var crit := by == "kite" and hs % 4 == 0
			var dmg := 3 + hs % 17
			_pops.append({"at": now, "dx": float(hs % 7 - 3) / 1.5 + (1.0 if _pops.size() % 2 == 0 else -1.0), "text": ("%d!" % (dmg * 2)) if crit else str(dmg), "crit": crit})
	_pops = _pops.filter(func(p): return now - float(p["at"]) < 1000.0)


## Who is in the fight: Attacker always; Ranger from party size; Healer at boss size, after a test, or with a summon out.
func _members(d: Dictionary, now: float) -> Array:
	var fight: String = d.get("size", "solo")
	var m := ["kite"]
	if fight != "solo":
		m.append("stranger")
	var turn: Dictionary = d.get("turn", {}) if d.get("turn") is Dictionary else {}
	var tested := int(turn.get("tests", 0)) > 0
	if fight == "boss" or tested:
		m.append("abe")
	# The new jobs (2026-12-16): the Mage joins once a shell command ran this turn, the Summoner while a summon is
	# out or after an agent call this turn
	var since := float(d.get("lastPromptAt", 0.0)) if d.get("lastPromptAt") != null else 0.0
	for ev in d.get("events", []):
		if ev is Dictionary and float(ev.get("at", 0.0)) >= since:
			var by := str(ev.get("by", ""))
			if by in ["mage", "summoner"] and not by in m:
				m.append(by)
			if str(ev.get("kind", "")) == "summon" and not "summoner" in m:
				m.append("summoner")
	if not (d.get("summonsOut", []) as Array).is_empty() and not "summoner" in m:
		m.append("summoner")
	# A summon comes as itself (2026-12-25; before Tonzoffun's five it borrowed the Ranger, Healer or Attacker)
	for so in d.get("summonsOut", []):
		var id := Look.summon_id(str((so as Dictionary).get("ally", "")) if so is Dictionary else str(so))
		if not id in m:
			m.append(id)
	return m


## battle, camp or hp, from the tab's state and the idle settings.
func _mode() -> String:
	if data.get("state", "") == "working":
		return "battle"
	var view := str(Cfg.data.get("idle_view", "both"))
	if view == "hp":
		return "hp"
	if view == "camp":
		return "camp"
	var wait_min := float(data.get("waitMs", 0.0)) / 60000.0
	return "camp" if wait_min < float(Cfg.data.get("camp_min", 30)) else "hp"


func _draw() -> void:
	var w := size.x
	var h := size.y
	var now := _now_ms()
	var mode := _mode()
	var fight: String = data.get("size", "solo")
	var col: Color = SIZE_COLOR.get(fight, SIZE_COLOR["solo"])
	var events: Array = data.get("events", [])
	var latest := _latest(events, ["turn", "compact", "prompt"], now)
	var hp: float = clampf(float(data.get("hp", 100.0)), 0.0, 100.0)
	var low: bool = hp <= CAMP_HP and data.has("hp")
	var dim := Look.dim()
	var compact := h < 200.0
	_hit_rects = {}
	_ring_box = Rect2()
	_mon_box = Rect2()
	_mon_label = {}

	var newest_hit := 99.0
	for ev in events:
		if RingDraw.is_hit(ev):
			newest_hit = minf(newest_hit, (now - float(ev.get("at", 0))) / 1000.0)
	var fade := 1.0
	if latest.get("kind", "") == "compact":
		fade = 0.35 + 0.65 * absf(cos(latest["age"] / BANNER_S * PI))
	_shake_off = Vector2.ZERO
	if _trauma > 0.0 and Cfg.moving("shake"):
		var amp := _trauma * _trauma * 8.0
		_shake_off = Vector2(sin(t * 71.0) * amp, cos(t * 53.0) * amp * 0.6)
		draw_set_transform(_shake_off)

	# Panel
	var border := (col if mode == "battle" and Cfg.data.get("size_borders", true) else Look.col("border")) * Color(1, 1, 1, 0.75)
	if mode == "battle" and newest_hit < 0.5:
		border = RED
	elif str(data.get("ai", "")) == "chatgpt" and mode != "battle":
		border = Color(str(Cfg.data.get("ai_chatgpt", ""))) if str(Cfg.data.get("ai_chatgpt", "")).is_valid_html_color() else Color("4AA8FF")   # ChatGPT's rooms stand out at rest
	elif _hover:
		border = border.lightened(0.3)
	var prect := Rect2(3, 3, w - 6, h - 6)
	Look.glow(self, prect, border)
	Look.panel(self, prect, Color(Look.col("panel"), float(Look.shape("panel_alpha", 0.95)) * fade), border * Color(1, 1, 1, fade), maxf(Look.border_w(), 2.0 if mode == "battle" else 1.0))

	# Title row
	var title_fs := _fs(16)
	var tag := fight.to_upper() if mode == "battle" else ("CAMP" if mode == "camp" else "RESTING")
	if data.get("nofeed", false):
		tag = "NO FEED"
	var tag_w := float(_fs(12)) * 6.0
	var inset := Look.border_w() + 1.0
	var band_col: Color = col if mode == "battle" else Look.col("border")
	var alert_s := -1.0
	if bool(Look.shape("alert", false)) and float(data.get("needsAt", 0.0)) > 0.0:
		alert_s = (_now_ms() - float(data["needsAt"])) / 1000.0
		band_col = Look.col("bad") if alert_s > 3.0 or int(alert_s * 4.0) % 2 == 0 else Look.col("bad").darkened(0.6)
		tag = "ALERT %02d:%02d" % [int(alert_s / 60.0) % 100, int(alert_s) % 60]
		tag_w = float(_fs(12)) * 7.5
	var band_text := Look.band(self, Rect2(inset + 2.0, inset + 2.0, w - 2.0 * inset - 4.0, title_fs + 13.0 - inset), band_col, _hover)
	var name_right := _draw_title_buttons(w - tag_w - 16.0, title_fs)
	var name_x := 12.0 + (float(title_fs) * 0.95 if str(Look.shape("band", "")) == "plate" else 0.0)  # room for the plate's badge
	var title_w := maxf(40.0, name_right - name_x - 8.0)
	Look.title(self, font, Vector2(name_x, 10 + title_fs), _ellipsis(font, str(data.get("alias", data.get("name", "?"))), title_w, title_fs), HORIZONTAL_ALIGNMENT_LEFT, title_w, title_fs, band_text * Color(1, 1, 1, fade))
	var tag_c: Color = Look.col("bad").lightened(0.3) if alert_s >= 0.0 else band_text if str(Look.shape("band", "")) in ["inverted", "plate", "noren"] else (col if mode == "battle" else dim)
	draw_string(font, Vector2(w - tag_w - 12, 10 + title_fs), _ellipsis(font, tag, tag_w, _fs(12)), HORIZONTAL_ALIGNMENT_RIGHT, tag_w, _fs(12), tag_c)
	var top := 20.0 + title_fs + maxf(0.0, float(_fs(12)) - 17.0)   # big letters: the HP line stays below the title
	if float(Cfg.camp_meal.get("until", 0.0)) > Time.get_unix_time_from_system() and w > 260.0:   # a meal still lasts (#20)
		var fed := "Well fed · %dm" % ceili((float(Cfg.camp_meal["until"]) - Time.get_unix_time_from_system()) / 60.0)
		draw_string(font, Vector2(14.0, h - float(_fs(13)) - 20.0), fed, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(11), Look.col("warn"))

	var footer_fs := _fs(13)
	var footer_h := float(footer_fs) + 10.0

	# Wide rooms (bars, or a box dragged wide) keep the scene a sensible width; the ring sits beside it
	# and the space left over lists the tab's latest moves.
	var wide := w > h * 2.4
	var fw := minf(w * 0.58, (h - top) * 2.4) if wide else w
	var ring_on: bool = mode == "battle" and Cfg.data.get("ring", true)
	var field_h := h - top - footer_h - 20.0
	var rr := clampf(minf(w * 0.14, field_h * 0.26), 18.0, 80.0)   # small enough to stay above the monster (2026-12-27);   # rooms stop below the Map page's full-label size
	var ring_left := false
	# The ring keeps clear of the monster's name and HP bar: it shrinks first, and where even a small one won't fit above the monster it moves to the left of the name
	# (2026-12-27: in small rooms a boss's name was written across the ring)
	if ring_on and not wide and not compact and size.y >= 200.0 and _mon_top.get("key") == [size, fight, Cfg.scale()]:
		rr = minf(rr, (float(_mon_top["y"]) - top - 20.0) * 0.5)
		ring_on = rr >= 15.0
		ring_left = not ring_on
	var coin_r := 11.0 * Cfg.scale()
	var coin_x := w * 0.5    # the needs-you "!" coin; beside the HP text when there is an HP bar
	if ring_on and not wide:
		# The ring sits inside the scene; text in the scene keeps clear of it where it can (orbit nodes reach ~rr + 14)
		var rc := Vector2(w - rr - 22.0, (top + rr + 4.0) if not compact else (h * 0.5))
		_ring_box = Rect2(rc - Vector2.ONE * (rr + 14.0), Vector2.ONE * (rr + 14.0) * 2.0)
	# A resting box with room to spare: a smaller circle on top, the after-battle report under it
	var under: bool = mode == "hp" and not wide and not report.is_empty() and h - top - footer_h > 210.0
	if under:
		var ch := clampf((h - top - footer_h) * 0.42, 90.0, 170.0)
		_draw_hp_circle(fw, top + ch + footer_h, top, footer_h, hp, fade)
		_draw_report(Rect2(18.0, top + ch, w - 36.0, h - top - ch - footer_h - 8.0), now)
	elif mode == "hp":
		_draw_hp_circle(fw, h, top, footer_h, hp, fade)
	else:
		# HP bar under the title
		var bar_w := fw - 24.0 - (rr * 2.0 + 30.0 if ring_on and not compact and not wide else 0.0)
		# In a small room the bar gives way, so "HP nn%" never runs past the edge
		var hp_w := font.get_string_size("HP 100%", HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(12)).x
		var bar_l := maxf(20.0, minf(bar_w * 0.75, bar_w - hp_w - 6.0))
		draw_rect(Rect2(12, top, bar_l, 7), Color(1, 1, 1, 0.08), true)
		draw_rect(Rect2(12, top, bar_l * hp / 100.0, 7), RingDraw.hp_color(hp), true)
		var hp_x := 18.0 + bar_l
		draw_string(font, Vector2(hp_x, top + 8), "HP %d%%" % int(hp), HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(12), (RED if low else TEXT) * Color(1, 1, 1, fade))
		# The coin bounces just left of the HP text and below the bar, so it never covers "HP nn%"
		coin_x = maxf(12.0 + coin_r, hp_x - coin_r - 6.0)
		# MP and week, side by side under HP. Every tab shares them, so every room shows the same newest numbers
		var lim: Dictionary = limits.get("chatgpt" if str(data.get("ai", "")) == "chatgpt" else "claude", {}) if bool(Cfg.data.get("room_limits", true)) and h >= 170.0 and not data.has("replay") else {}
		_lim_h = 0.0
		if not lim.is_empty():
			var small := _fs(10)
			var ly := top + maxf(13.0, 3.0 + float(small) * 0.8)
			var each := (bar_l + 6.0 + hp_w - 10.0) * 0.5
			var lx := 12.0
			for L in [["mp", "MP", Look.col("accent"), 30.0], ["wk", "WK", Look.col("purple"), 40.0]]:
				if not lim.has(L[0]):
					continue
				var lv := clampf(float(lim[L[0]]), 0.0, 100.0)
				var lt := "%s %d%%" % [L[1], int(lv)]
				var ltw := font.get_string_size("WK 100%", HORIZONTAL_ALIGNMENT_LEFT, -1, small).x
				var lw2 := maxf(16.0, each - ltw - 5.0)
				var lc: Color = RED if lv <= float(L[3]) * 0.5 else (Look.col("warn") if lv <= float(L[3]) else L[2])
				draw_rect(Rect2(lx, ly + 2.0, lw2, 4), Color(1, 1, 1, 0.08), true)
				draw_rect(Rect2(lx, ly + 2.0, lw2 * lv / 100.0, 4), lc * Color(1, 1, 1, fade), true)
				draw_string(font, Vector2(lx + lw2 + 5.0, ly + 7.0), lt, HORIZONTAL_ALIGNMENT_LEFT, -1, small, (lc if lv <= float(L[3]) else Look.dim()) * Color(1, 1, 1, fade))
				lx += each + 10.0
			_lim_h = float(small) + ly - top - 8.0
		var ground := h - footer_h - 14.0
		draw_rect(Rect2(6, ground, fw - 12, 12), Look.col("panel_alt"), true)
		var gx := 12.0
		while gx < fw - 12:
			draw_rect(Rect2(gx, ground, 10, 2), Look.col("panel_alt").lightened(0.15), true)
			gx += 22.0
		var s := clampf((ground - top - 14.0 - _lim_h) * 0.8 / FH, 0.3, 2.4 if data.has("replay") else _roomy(fw, ground - top - _lim_h))   # a replay has the whole window: bigger fighters
		# The ring inside the scene goes behind the fight, so heroes and monsters are never hidden by it
		# (2026-12-16: a boss vanished behind it in narrow rooms)
		if ring_on and not wide:
			RingDraw.draw(self, Vector2(w - rr - 22.0, (top + rr + 4.0) if not compact else (h * 0.5)), rr, data, now, t)
		if ring_left:
			RingDraw.draw(self, Vector2(maxf(60.0, float(_mon_top["x"]) - 74.0), top + _lim_h + 31.0), 15.0, data, now, t)
		if mode == "battle":
			_draw_battle(fw, h, ground, s, fight, events, latest, now, newest_hit, fade)
		else:
			_draw_camp(fw, ground, s, fade, low)
	var info_x := fw + 16.0
	if ring_on:
		if wide:
			rr = clampf((h - top - footer_h) * 0.36, 18.0, 80.0)
			RingDraw.draw(self, Vector2(fw + rr + 26.0, top + (h - top - footer_h) * 0.5), rr, data, now, t)
			info_x = fw + rr * 2.0 + 50.0
	# The monster's name goes on last in the scene, over the ring, with a panel-colored outline to stay legible
	if not _mon_label.is_empty():
		var ml: Dictionary = _mon_label
		var ml_pos: Vector2 = ml["pos"]
		var ml_fs: int = ml["fs"]
		var ml_col: Color = ml["col"]
		draw_string_outline(font, ml_pos, str(ml["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, ml_fs, 4, Color(Look.col("panel"), 0.85 * ml_col.a))
		draw_string(font, ml_pos, str(ml["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, ml_fs, ml_col)
	if wide and w - info_x > 140.0:
		var ir := Rect2(info_x, top - 4.0, w - info_x - 12.0, h - top - footer_h - 4.0)
		if mode != "battle" and not report.is_empty():
			_draw_report(ir, now)
		elif mode == "battle" or not events.is_empty():
			_draw_info(ir, events, now)

	# Banners
	if not latest.is_empty() and Cfg.data.get("banners", true):
		var bk: String = latest["kind"]
		var ba: float = latest["age"]
		var txt := ""
		var bc := GOLD
		if bk == "prompt" and ba < 2.0:
			txt = "ENCOUNTER!"
			bc = Color.WHITE
		elif bk == "turn":
			txt = "VICTORY" if latest["ev"].get("ok") != false else "RETREAT"
			bc = GOLD if txt == "VICTORY" else Color(0.65, 0.65, 0.7)
		elif bk == "compact":
			txt = "REGROUP"
			bc = Color("3399FF")
		if txt != "" and ba < BANNER_S:
			var lift := minf(ba * 20.0, 8.0)
			var ba_a := 1.0 - ba / BANNER_S
			_ink("title", Cfg.heading_font(), Vector2(0, h * 0.45 - lift), txt, HORIZONTAL_ALIGNMENT_CENTER, w * 0.7, _fs(20), bc * Color(1, 1, 1, ba_a))
			if (txt == "ENCOUNTER!" or txt == "VICTORY") and quest != "" and Cfg.data.get("monster", true):
				var mn: Dictionary = Monsters.for_prompt(quest, quest_name, str(data.get("size", "solo")))
				var line2: String = ("%s appears!" if txt == "ENCOUNTER!" else "%s defeated") % mn["name"]
				line2 = _ellipsis(font, line2, w * 0.7 - 12.0, _fs(13))
				_ink("line", font, Vector2(0, h * 0.45 - lift + _fs(20) * 0.9), line2, HORIZONTAL_ALIGNMENT_CENTER, w * 0.7, _fs(13), (mn["color"] as Color).lightened(0.25) * Color(1, 1, 1, ba_a))

	# Needs you: "!" bounces (white, yellow at 5 min, red at 15)
	var needs := float(data.get("needsAt", 0.0))
	if needs > 0.0 and not _marked():
		var mins := (now - needs) / 60000.0
		var nc := RED if mins >= 15.0 else (Color("F5D547") if mins >= 5.0 else Color.WHITE)
		var bounce := absf(sin(t * 4.0)) * 8.0
		# With an HP bar the coin rests below it (top of the coin clears the bar even at the top of the bounce)
		var np := Vector2(coin_x, (top + 18.0 + coin_r - bounce) if mode != "hp" else (top + 22.0 - bounce))
		draw_circle(np, coin_r, nc)
		draw_string(font, np + Vector2(-20, 6 * Cfg.scale()), "!", HORIZONTAL_ALIGNMENT_CENTER, 40, _fs(16), Color(0.05, 0.05, 0.1))

	# The helper flies in when HP crosses 50% or 20%
	if t < _navi_until and Cfg.data.get("navi", true):
		var na := clampf(_navi_until - t, 0.0, 1.0)
		var nv := Vector2(w * 0.45 + cos(t * 2.2) * 40.0, h * 0.4 + sin(t * 3.1) * 16.0)
		var spark := Look.extra("helper") if Look.originals() else null
		draw_circle(nv, 9.0 if spark == null else 15.0, Color(0.8, 0.95, 1.0, (0.25 if spark == null else 0.12) * na))
		if spark:   # Tonzoffun's helper: 4 frames of 24 x 24
			draw_texture_rect_region(spark, Rect2(nv - Vector2(24, 24), Vector2(48, 48)), Rect2(int(t * 6.0) % 4 * 24, 0, 24, 24), Color(1, 1, 1, na))
		else:
			draw_circle(nv, 4.5, Color(1, 1, 1, na))
			draw_circle(nv + Vector2(-5, -3), 3.0, Color(0.7, 0.9, 1.0, 0.6 * na))
			draw_circle(nv + Vector2(5, -3), 3.0, Color(0.7, 0.9, 1.0, 0.6 * na))
		_ink("help", font, nv + Vector2(26 if spark else 10, -8), _navi_text, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(12), Color(0.8, 0.95, 1.0, na))

	# Footer
	var turn: Dictionary = data.get("turn", {}) if data.get("turn") is Dictionary else {}
	var line := ""
	var line_col := dim
	var last_act := _latest(events, ["tool", "hit", "test", "summon", "return"], now)
	if low and not data.has("replay"):
		line = "Low HP: start a new chat"
		line_col = Color("F5D547")
	elif mode == "battle" and not last_act.is_empty() and last_act["age"] < 6.0 and str(last_act["ev"].get("text", "")) != "":
		var who: String = _actor(str(last_act["ev"].get("by", "lead")))
		var nm: String = Look.hero_names().get(who, "Claude")
		if last_act["kind"] in ["summon", "return"]:
			nm = "Summon"
		line = "%s: %s" % [nm, str(last_act["ev"].get("text", ""))]
		line_col = HERO_COL.get(who, GOLD) if last_act["kind"] != "hit" else RED
	elif mode == "battle" and not turn.is_empty():
		var mins2 := int((now - float(turn.get("startedAt", now))) / 60000.0)
		line = "%s · %s · %dm" % [BattleLog.many(int(turn.get("calls", 0)), "call"), BattleLog.many(int(turn.get("hits", 0)), "hit"), mins2]
		var tl := _time_left()
		if not tl.is_empty():
			line += " · ~%s left" % _wait_text(float(tl["left"])) if float(tl["left"]) > 45000.0 else (" · nearly done?" if float(tl["left"]) > 0.0 else " · longer than usual")
		if live_tokens > 0.0:
			line += " · %s tokens" % BattleLog.tok(live_tokens)
	elif data.has("waitMs"):
		line = ("at camp " if mode == "camp" else "resting ") + _wait_text(float(data["waitMs"]))
		if str(data.get("cold", "")) != "":
			line = str(data["cold"]) + "  ·  " + line
			line_col = Color("F5A05A")
		elif not report.is_empty() and not wide and not under:
			line += " · last battle: " + BattleLog.line(report)
	if data.has("replay") and mode != "battle":
		line = "The end"
	draw_rect(Rect2(6, h - footer_h - 2, w - 12, footer_h - 4), Color(Look.col("bg"), 0.75), true)
	draw_string(font, Vector2(12, h - 10), _ellipsis(font, line, w - 24, footer_fs), HORIZONTAL_ALIGNMENT_LEFT, w - 24, footer_fs, line_col)
	if mode == "battle":
		_data_bug(newest_hit, w, h)
	draw_set_transform(Vector2.ZERO)
	var pt := PotionFX.room_t()   # a potion just drunk on the Guild page (Settings: rooms or both)
	if pt >= 0.0:
		PotionFX.draw_fx(self, Rect2(Vector2.ZERO, size), str(Cfg.potion.get("kind", "")), pt, clampf(minf(w, h) / 400.0, 0.45, 0.8))
	_draw_drag_feedback(w, h)


## Words over the scene: "title" and "line" of a banner, "help" from the low-HP helper. battle3d.gd gives each a quiet place.
func _ink(_what: String, f: Font, pos: Vector2, txt: String, align: HorizontalAlignment, w: float, fsz: int, c: Color) -> void:
	draw_string(f, pos, txt, align, w, fsz, c)


## In a solo fight Attacker makes every move; otherwise the hero who did the work moves (if present).
func _actor(by: String) -> String:
	if by == "lead":
		return "lead"
	if by in _party:
		return by
	return "kite"


# ---------- the three looks ----------

## The "!" is already in the scene, over whoever waits (battle3d.gd): one is enough.
func _marked() -> bool:
	return false


func _draw_hp_circle(w: float, h: float, top: float, footer_h: float, hp: float, fade: float) -> void:
	var c := Vector2(w * 0.5, top + (h - top - footer_h) * 0.5)
	var r := clampf(minf(w, h - top - footer_h) * 0.34, 18.0, 160.0)
	var breathe := 0.65 + 0.2 * sin(t * 1.5)
	var lw := clampf(r * 0.1, 4.0, 12.0)
	draw_arc(c, r, 0, TAU, 64, Color(1, 1, 1, 0.08), lw, true)
	draw_arc(c, r, -PI / 2, -PI / 2 + TAU * hp / 100.0, 64, RingDraw.hp_color(hp) * Color(1, 1, 1, breathe * fade), lw, true)
	var said := _hp_words(hp, (r - lw) * 2.0 - 4.0, _fs(clampf(r * 0.28, 11.0, 30.0)))
	var fsz: int = said[1]
	draw_string(font, c + Vector2(-r, fsz * 0.35), said[0], HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, fsz, (RED if hp <= CAMP_HP else Color.WHITE) * Color(1, 1, 1, fade))


## What stands in the resting circle, whole: [words, size]. Large letters shrink until it fits; in a very small circle "HP" goes and
## the number stays (2026-12-29: at the larger text sizes "HP 24%" lost its %).
func _hp_words(hp: float, wide: float, fsz: int) -> Array:
	for words in ["HP %d%%" % int(hp), "%d%%" % int(hp)]:
		var tw := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
		var fits := mini(fsz, floori(fsz * wide / maxf(1.0, tw)))
		while fits > 9 and font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, fits).x > wide:
			fits -= 1
		if fits >= 9:
			return [words, fits]
	return ["%d%%" % int(hp), 8]


const PLAIN := 1.25          # the fighters' greatest size in a normal room
const LARGE := 3.0           # and in a very large one
var _cap_now := PLAIN
var _cap_for := ""
var _cap_t := 0.0


## How large the fighters may get (2026-12-28: in a room that filled the screen they stayed as small as in a tile). Grows evenly from
## 744 px of width and 281 of height; anything smaller looks as it always did. Everybody must still fit: with more people in the line
## the size gives way, so the heroes never stand in each other's faces or in the monster. When a helper joins in the middle of
## a fight the size glides there. The camp uses the same size, so nobody jumps when the fight ends.
func _roomy(fw: float, high: float) -> float:
	var n := maxi(1, _line().filter(func(k): return k in _party or _warps.has(k)).size())
	# The line of heroes ends left of the monster (_slots: 62% across; a boss, 192 px wide, pushes it back further)
	var line := minf((0.62 * fw - 10.0) / (FW * (1.2 + 0.4 * (n - 1))), (fw - 30.0) / (FW * (0.72 + 0.4 * (n - 1)) + 184.0))
	var want := clampf(minf(minf(fw / 595.0, high / 225.0), line), PLAIN, LARGE)
	var key := "%s|%s" % [_who, size]
	if key != _cap_for or t < _cap_t or t - _cap_t > 1.0 or still:
		_cap_now = want
	_cap_now = move_toward(_cap_now, want, (t - _cap_t) * 0.9)
	_cap_for = key
	_cap_t = t
	return _cap_now


var _field_w := 600.0   # the scene's width this frame (set by _draw_battle), for hero spacing


## Everyone who can stand in the line, back to front: the summons behind the heroes.
func _line() -> Array:
	var out: Array = []
	for k in _party + _warps.keys():
		if str(k).begins_with("s:") and not k in out:
			out.append(k)
	return out + Look.SLOTS


func _slots(sw: float) -> Dictionary:
	var slots := {"kite": 10.0 + sw * 1.1, "stranger": 10.0, "abe": 10.0 + sw * 0.55}
	if _party.size() == 1:
		slots["kite"] = 10.0 + sw * 0.4
	# With a Mage, Summoner or summon in the fight, everyone present lines up back to front, 0.5 of a sprite apart
	var here: Array = _line().filter(func(k): return k in _party or _warps.has(k))
	if here.any(func(k): return k in ["mage", "summoner"] or str(k).begins_with("s:")):
		# Spacing shrinks in narrow rooms so the front hero stays clear of the monster (about 60% across)
		var front := minf(_field_w * 0.62 - sw * 1.2, _front_max)
		var gap := clampf((front - 10.0) / maxf(1.0, here.size() - 1.0), sw * 0.24, sw * 0.5)
		for i in here.size():
			slots[here[i]] = 10.0 + gap * i
	for k in _line():
		if not slots.has(k):
			slots[k] = 10.0
	return slots


var _front_max := 1e9      # how far right the front hero may stand (a boss needs room)
var _mon_at := [0.0, 0.0]  # [room width, monster_x] of the last fight drawn, so the Data Siphon starts where it stood


func _monster_x(w: float, h: float) -> float:
	if _mode() == "camp" and _mon_at[0] == w:
		return _mon_at[1]
	return w * 0.62 if h < 200.0 else w * 0.66


static func _ease_out(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return 1.0 - pow(1.0 - x, 3.0)


## Attacker's dash: fast out (ease-out), a beat at the target, then back home (ease-in-out).
static func _dash_u(q: float) -> float:
	if q < 0.45:
		return _ease_out(q / 0.45)
	if q < 0.55:
		return 1.0
	var b := (q - 0.55) / 0.45
	return 1.0 - b * b * (3.0 - 2.0 * b)


func _draw_battle(w: float, h: float, ground: float, s: float, fight: String, events: Array, latest: Dictionary, now: float, newest_hit: float, fade: float) -> void:
	var sw := FW * s
	_field_w = w
	_fight_now = fight
	var monster_x := _monster_x(w, h)
	_front_max = 1e9
	if fight == "boss" and Look.originals() and _ring_box.size == Vector2.ZERO or fight == "boss" and Look.originals() and _ring_box.end.y <= ground - FH * s:
		# A boss fills 192 px cells: it stands as far right as it fits, and the line closes up in front of it
		var bh := 92.0 * s
		monster_x = maxf(monster_x, w - bh - 10.0)
		_front_max = maxf(10.0, monster_x - bh - sw * 0.72)
	_mon_at = [w, monster_x]
	var slots := _slots(sw)
	# Narrow rooms put the lot-map ring inside the scene: keep the monster left of it, or the ring covers it
	# (2026-12-16: a boss vanished behind the ring in a 760 px window with two columns). Never into the heroes.
	if _ring_box.size != Vector2.ZERO and _ring_box.end.y > ground - FH * s:
		var half := 0.5 * 96.0 * s * (1.0 if fight == "boss" else 0.8)
		var hero_r := float(slots.get("kite", 10.0)) + sw * 1.1
		monster_x = clampf(_ring_box.position.x - half - 4.0, hero_r + half, monster_x)
	var show_monster: bool = Cfg.data.get("monster", true)
	var gate_on: bool = Cfg.data.get("gate_fx", true)
	# ENCOUNTER: the party gates in on the rings (or walks in with gate rings off)
	var walk_in := -1.0
	var arrive := -1.0
	if latest.get("kind", "") == "prompt":
		if gate_on and latest["age"] < GateFX.SPARK_S + 0.4:
			arrive = latest["age"]
		elif not gate_on and latest["age"] < 1.0:
			walk_in = latest["age"] / 1.0
	# The newest blow the monster landed, and on whom (hurt reaction)
	var hurt_by := ""
	var hurt_age := 99.0
	for i in range(events.size() - 1, -1, -1):
		if RingDraw.is_hit(events[i]):
			hurt_age = (now - float(events[i].get("at", 0))) / 1000.0
			hurt_by = _actor(str(events[i].get("by", "kite")))
			if hurt_by == "lead" or not hurt_by in _party:
				hurt_by = "kite"
			break
	var needs_at := float(data.get("needsAt", 0.0))
	# Where the heroes end (the visible body is about the frame's first 80%), so the monster's name stays clear
	_heroes_r = 12.0
	if Cfg.data.get("sprites", true):
		for k in _party:
			_heroes_r = maxf(_heroes_r, float(slots.get(k, 10.0)) + sw * 0.8)
	if Cfg.data.get("sprites", true):
		var order: Array = _line()
		var down := _down_for(events, now)
		for k in order:
			var warp: Dictionary = _warps.get(k, {})
			var leaving := not warp.is_empty() and not bool(warp["in"])
			if not k in _party and not leaving:
				continue
			# Which warp is playing on this hero: its own join/leave, or the party's arrival
			var wt := -1.0
			var w_in := true
			if not warp.is_empty():
				wt = t - float(warp["at"])
				w_in = bool(warp["in"])
			elif arrive >= 0.0 and k in _party:
				wt = arrive - 0.14 * float(_party.find(k))
				w_in = true
				if wt < 0.0:
					continue  # not here yet
			var pose := "idle"
			var age := 99.0
			var tex: Texture2D = _tex.get(k)
			var v2 := Look.is_v2(tex)
			var turned := false
			var ev := _newest_for(events, k, now)
			if not ev.is_empty() and not (v2 and k == hurt_by and ev["bad"]):   # a failed step is the monster's blow, not a dash of ours
				age = ev["age"]
				var move: String = ev["move"]
				if v2:
					move = "dash" if move == "jump" else ("attack" if k == "stranger" else "cast")
				if age < POSE_S.get(move, 0.5):
					pose = move
			var hx: float = slots[k]
			var squash := Vector2.ONE
			var tint := Color.WHITE
			var target := monster_x - sw * 1.05
			# Hurt: knocked back a step with a red flash
			if k == hurt_by and hurt_age < 0.45:
				hx -= 14.0 * s * sin(clampf(hurt_age / 0.45, 0.0, 1.0) * PI)
				if v2:
					pose = "hit"
					age = hurt_age
				elif hurt_age < 0.22:
					tint = Color(1.0, 0.35, 0.35)
					squash = Vector2(0.94, 1.04)
			if v2 and k == hurt_by and down < DOWN_S:
				pose = "ko"
			var hop := 0.0
			if walk_in >= 0.0:
				pose = "walk"
				hx = lerpf(-sw, slots[k], _ease_out(walk_in))
			elif pose == "jump" and show_monster:
				var q: float = age / float(POSE_S["jump"])
				hx = lerpf(slots[k], target, _dash_u(q))
				# Afterimages trail the dash
				for g in [2, 1]:
					var qg := maxf(0.0, q - 0.05 * g)
					var gx := lerpf(slots[k], target, _dash_u(qg))
					_sprite(k, pose, mini(int(qg * 5.0), 4), Vector2(gx, ground + 2.0), s, 0.22 / g * fade, false, false, Vector2.ONE, Color(0.6, 0.8, 1.0))
				if q > 0.42 and q < 0.6:
					squash = Vector2(1.14, 0.9)  # landing on the blow
			elif pose == "dash" and show_monster:
				var reach := maxf(slots[k], target)
				if age < DASH_IN:
					hx = lerpf(slots[k], reach, _ease_out(age / DASH_IN))
					pose = "run"
				elif age < DASH_OUT:
					hx = reach
					pose = "attack"
				else:
					hx = lerpf(reach, slots[k], clampf((age - DASH_OUT) / (float(POSE_S["dash"]) - DASH_OUT), 0.0, 1.0))
					pose = "run"
					turned = true
			elif pose == "dash":
				pose = "attack" if age >= DASH_IN and age < DASH_OUT else "idle"
			elif str(k).begins_with("s:") and pose == "idle" and needs_at <= 0.0 and fmod(t + 1.3 * order.find(k), 4.5) < 0.9:
				# A summon out on its errand works its trade now and then
				pose = "cast"
				age = fmod(t + 1.3 * order.find(k), 4.5)
			elif needs_at > 0.0 and pose == "idle":
				# Needs you: every 2.5 s the party turns to you and waves, with a little hop
				var ph := fmod(t + 0.3 * order.find(k), 2.5)
				if ph < 0.6:
					pose = "wave"
					age = ph
					hop = sin(ph / 0.6 * PI) * 6.0 * s
			var n: int = Look.pose(tex, pose)[1]
			var frame := 0
			if pose == "idle":
				frame = int(t * 6.0 * Cfg.pace()) % n
			elif pose in ["walk", "run"]:
				frame = int(t * (14.0 if pose == "run" else 12.0)) % n
			elif pose == "ko":   # staggers and falls, lies there, then gets up the way they went down
				frame = clampi(int(minf(down, DOWN_S - down) / 0.13), 0, n - 1)
			elif pose == "hit":
				frame = clampi(int(age / 0.15), 0, n - 1)
			elif pose == "attack":   # frame 4 is the blow: it lands with the damage number
				frame = clampi(int((age - DASH_IN) / ((DASH_BLOW - DASH_IN) / 3.0)), 0, n - 1) if k == "kite" else _shot_frame(age)
			elif pose == "wave" and needs_at > 0.0:
				frame = clampi(int(age / 0.15), 0, n - 1)
			else:
				frame = clampi(int(maxf(age, 0.0) / (float(POSE_S.get(pose, 0.5)) / n)), 0, n - 1)
			var foot := Vector2(hx, ground + 2.0 - hop)
			var body_c := foot + Vector2(FW * s * 0.5, 0)
			var alpha := fade
			if wt >= 0.0:
				GateFX.rings(self, body_c, FH * s * 0.9, FW * s * 0.75, wt, w_in, false, t)
				alpha *= GateFX.body_alpha(wt, w_in)
				var wh := GateFX.body_white(wt, w_in)
				tint = tint.lerp(Color(2.4, 2.3, 1.9), wh)
			if alpha > 0.01:
				_shadow(body_c.x, ground + 1.0, sw * 0.3 * (1.0 - hop / maxf(1.0, 20.0 * s)), alpha)
				_sprite(k, pose, frame, foot, s, alpha, false, turned, squash, tint)
			if wt >= 0.0:
				GateFX.rings(self, body_c, FH * s * 0.9, FW * s * 0.75, wt, w_in, true, t)
				GateFX.sparkles(self, body_c, FH * s * 0.9, FW * s * 0.75, wt - (0.35 if w_in else 0.0), k.hash())
			if not leaving:
				_hit_rects[k] = Rect2(Vector2(hx, ground + 2.0 - FH * s) + _shake_off, Vector2(FW, FH) * s)
	if show_monster:
		_draw_monster(Vector2(monster_x, ground - 2.0), fight, s, latest, now, newest_hit, w)
	# Shots, spells and damage numbers
	for ev in events:
		var age := (now - float(ev.get("at", 0))) / 1000.0
		var kind: String = ev.get("kind", "")
		var by := _actor(str(ev.get("by", "lead")))
		var draws := by == "stranger" and Look.is_v2(_tex.get("stranger"))   # draws the weapon first; the shot leaves on frame 4
		if (kind == "tool" or kind == "hit") and age < 0.45 and age >= (SHOT_AT if draws else 0.0) and show_monster and (by == "stranger" or by == "lead") and walk_in < 0.0:
			var from := Vector2(slots["stranger"] + sw * 0.8, ground - FH * s * 0.55) if by == "stranger" else Vector2(w * 0.4, 40)
			var to := Vector2(monster_x, ground - 30.0 * s)
			var k2 := clampf((age - SHOT_AT) / (0.33 - SHOT_AT) if draws else age / 0.33, 0.0, 1.0)
			var pos := from.lerp(to, k2)
			var hc: Color = HERO_COL[by]
			if age < (SHOT_AT + 0.05 if draws else 0.08):
				draw_circle(from, 9.0 * maxf(1.0, s), Color(1, 0.95, 0.7, 0.8))  # muzzle flash
			if k2 < 1.0:
				draw_line(from.lerp(to, maxf(0.0, k2 - 0.25)), pos, hc * Color(1, 1, 1, 0.5), 3.0 * maxf(1.0, s))
				draw_circle(pos, 4.0 * maxf(1.0, s), hc)
			else:
				draw_circle(to, (6.0 + 40.0 * (age - 0.33)) * maxf(1.0, s), hc * Color(1, 1, 1, 1.0 - (age - 0.33) / 0.12))
		if kind == "test" and age < 1.0:
			var hc2 := HERO_COL["abe"] if ev.get("ok") != false else RED
			var at := Vector2(slots["kite"] + sw * 0.5, ground - FH * s * 0.4)
			draw_arc(at, 12.0 + 40.0 * s * age, 0, TAU, 32, hc2 * Color(1, 1, 1, 1.0 - age), 3.0, true)
			# Healer's chant: glyphs rise around him
			for gi in 5:
				var gp := Vector2(slots["abe"] + sw * (0.2 + 0.15 * gi), ground - FH * s * (0.3 + age * 0.9) - gi * 4.0)
				draw_string(font, gp, "+" if gi % 2 == 0 else "*", HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(12), HERO_COL["abe"] * Color(1, 1, 1, 1.0 - age))
			if ev.get("ok") != false:
				_float_text("+", at - Vector2(0, FH * s * 0.5), age, HERO_COL["abe"])
		if kind == "summon" and age < 0.8:
			draw_arc(Vector2(slots["abe"] + sw * 0.5, ground - FH * s * 0.4), 10.0 + 50.0 * s * age, 0, TAU, 32, PURPLE * Color(1, 1, 1, 1.0 - age / 0.8), 3.0, true)
		if RingDraw.is_hit(ev) and age < 1.0:
			_float_text("-hit", Vector2(slots["kite"] + sw * 0.5, ground - FH * s - 6.0), age, RED)
		if kind == "fell" and age < 2.0:
			draw_string(font, Vector2(0, ground - FH * s - 20.0), _ellipsis(font, "%s knocked out" % str(ev.get("text", "?")), w - 16.0, _fs(12)), HORIZONTAL_ALIGNMENT_CENTER, w, _fs(12), Color(0.7, 0.7, 0.75, 1.0 - age / 2.0))
	# Damage numbers pop up off the monster's body and arc away, staying under its HP bar and name
	if show_monster:
		for p in _pops:
			var k3 := (now - float(p["at"])) / 900.0
			if k3 < 0.0 or k3 > 1.0:
				continue
			var big: bool = p["crit"]
			var grown := _grown(s)
			var pfs := roundi(_fs(18 if big else 14) * grown)
			var arc := (-60.0 * k3 + 50.0 * k3 * k3) * grown   # rises 18 px at most (k3 = 0.6), then drops back
			var py := ground - FH * s * 0.6 + arc
			if _mon_box.size != Vector2.ZERO:
				# Highest baseline that keeps the digits' tops below the HP bar (which sits 5-10 px over the body)
				var top_lim := _mon_box.position.y - 2.0 + float(pfs) * 0.8
				var y0 := minf(maxf(_mon_box.position.y + _mon_box.size.y * 0.55, top_lim + 18.0 * grown), _mon_box.end.y - 2.0)
				py = maxf(y0 + arc, top_lim)
			var px := Vector2(monster_x + float(p["dx"]) * k3 * 40.0 * grown, py)
			var pc := GOLD if big else Color.WHITE
			if s > PLAIN:   # a dark edge: white on the monster's white flash couldn't be read
				draw_string_outline(Cfg.heading_font() if big else font, px + Vector2(-60, 0), str(p["text"]), HORIZONTAL_ALIGNMENT_CENTER, 120, pfs, 6, Color(0.03, 0.03, 0.07, 0.8 * (1.0 - k3 * k3)))
			draw_string(Cfg.heading_font() if big else font, px + Vector2(-60, 0), str(p["text"]), HORIZONTAL_ALIGNMENT_CENTER, 120, pfs, pc * Color(1, 1, 1, 1.0 - k3 * k3))


## What belongs to a fighter (numbers, HP bar) grows with it, but slower: 1 in a normal room, 1.6 at most.
func _grown(s: float) -> float:
	return clampf(1.0 + (s - PLAIN) * 0.5, 1.0, 1.6)


## Data Siphon (2026-11-27): when a fight is won the monster is drained instead of just bursting.
## Phases over DRAIN_S seconds:
## lock (letterbox) > protect break (red orb, ribbon) > bracelet unfolds (hex petals) > beam > drain field
## (hex mesh, sliced and color-split monster) > white-out (needles) > extract (pixels pulled into a core gem).
const DRAIN_S := 2.6
static var test_drain := -1.0
const DD_CYAN := Color("6BFFFF")
const DD_GREEN := Color("5BF44C")
const DD_MAGENTA := Color("FF0068")
const DD_VIOLET := Color("8C30FF")
const DD_RED := Color("FC3642")
const DD_PINK := Color("FE6183")
const DD_GOLD := Color("F3F146")


func _hexagon(c: Vector2, r: float, rot: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 7:
		var a := rot + TAU * i / 6.0
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts


func _data_drain(tt: float, src: Vector2, mx: float, ground: float, px: float, body: Color, w: float, h: float) -> void:
	var gw: float = float((_grid[0] as Array).size()) * px
	var gh: float = float(_grid.size()) * px
	var C := Vector2(mx, ground - gh * 0.5)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(tt * 40.0) + 7  # jitter changes 40 times a second, the same within a frame
	# 0. Lock: letterbox bars and the caption
	var lb := h * 0.08 * clampf(minf(tt / 0.25, (DRAIN_S - tt) / 0.25), 0.0, 1.0)
	# The monster: whole until the drain field, then sliced and color-split, gone after the white-out
	if tt < 2.0:
		var slices := tt >= 1.5
		for y in _grid.size():
			var row: Array = _grid[y]
			var off := 0.0
			if slices and (y * 7 + int(tt * 20.0)) % 3 == 0:
				off = rng.randf_range(-24.0, 24.0) * clampf((tt - 1.5) / 0.3, 0.0, 1.0)
			for x in row.size():
				if row[x] == 0:
					continue
				var p := Vector2(mx - gw / 2.0 + x * px + off, ground - gh + y * px)
				var cc: Color = Color("FFE36B") if row[x] == 3 else body
				if tt > 0.25 and tt < 0.6:
					cc = cc.lerp(DD_RED, 0.35)  # protect break tint
				if slices:
					draw_rect(Rect2(p + Vector2(-3, 0), Vector2(px, px)), Color(DD_MAGENTA, 0.55))
					draw_rect(Rect2(p + Vector2(3, 0), Vector2(px, px)), Color(DD_CYAN, 0.55))
				draw_rect(Rect2(p, Vector2(px, px)), cc)
	# 1. Protect break: a red orb swells and pops, a white ring, a pink ribbon spinning around the target
	if tt >= 0.25 and tt < 1.5:
		var k := clampf((tt - 0.25) / 0.3, 0.0, 1.0)
		if tt < 0.6:
			draw_circle(C, 40.0 * k * px / 6.5, Color(DD_RED, 0.55 * (1.0 - k * 0.4)))
			draw_arc(C, gw * 0.4 + 90.0 * k, 0.0, TAU, 40, Color(1, 1, 1, 0.8 * (1.0 - k)), 2.5, true)
		var rib := PackedVector2Array()
		var spin := tt * 9.0
		var tighten := 1.0 - clampf((tt - 1.0) / 0.5, 0.0, 0.6)
		for i in 33:
			var a := TAU * i / 32.0
			rib.append(C + Vector2(cos(a + spin) * gw * 0.75 * tighten, sin(a + spin) * gh * 0.28 * tighten))
		draw_polyline(rib, Color(DD_PINK, 0.85), 2.0, true)
	# 2. Bracelet unfolds at the source: six hex petals fanning open under a gold halo
	if tt >= 0.6 and tt < 2.0:
		var k2 := _ease_out((tt - 0.6) / 0.4)
		draw_circle(src, 26.0 * k2, Color(DD_GOLD, 0.25))
		for i in 6:
			var a := -PI / 2.0 + (i - 2.5) * 0.42 * k2
			var pc := src + Vector2(cos(a), sin(a)) * 22.0 * k2
			draw_polyline(_hexagon(pc, 7.0 * k2, a + tt * 2.0), Color(DD_CYAN, 0.9), 1.5, true)
		draw_arc(src, 16.0 * k2, 0.0, TAU, 24, Color("FF8A3A", 0.6), 2.0, true)
	# 3. Beam: jittering lines from the bracelet to the target, cyan shards streaming along them
	if tt >= 1.0 and tt < 2.0:
		var bk := clampf((tt - 1.0) / 0.15, 0.0, 1.0)
		var end := src.lerp(C, bk)
		for n in 4:
			var pts := PackedVector2Array([src])
			for j in range(1, 8):
				var f := float(j) / 8.0
				pts.append(src.lerp(end, f) + Vector2(0, rng.randf_range(-7.0, 7.0)))
			pts.append(end)
			draw_polyline(pts, Color(DD_CYAN if n % 2 == 0 else Color("77C3E5"), 0.75), 1.5 + n * 0.4, true)
		for j in 14:
			var f2 := fmod(tt * 2.2 + j * 0.071, 1.0)
			var sp := src.lerp(C, f2) + Vector2(0, sin(j * 3.1 + tt * 9.0) * 6.0)
			draw_colored_polygon(PackedVector2Array([sp + Vector2(-4, 0), sp + Vector2(0, -1.5), sp + Vector2(4, 0), sp + Vector2(0, 1.5)]), Color(DD_CYAN, 0.9))
	# 4. Drain field: green hex mesh flooding out from the target, a blue streak across
	if tt >= 1.5 and tt < 2.25:
		var fk := clampf((tt - 1.5) / 0.5, 0.0, 1.0)
		var rad := 14.0
		for ring in range(0, 4):
			if ring > fk * 4.0:
				break
			var cnt := maxi(1, ring * 6)
			for i in cnt:
				var a := TAU * i / cnt + ring * 0.3
				var hc := C + Vector2(cos(a), sin(a)) * ring * rad * 1.75
				draw_polyline(_hexagon(hc, rad, PI / 6.0), Color(DD_GREEN, 0.5 * (1.0 - fk * 0.5)), 1.2, true)
		var sy := C.y + sin(tt * 30.0) * gh * 0.3
		draw_line(Vector2(6, sy), Vector2(size.x - 6, sy), Color("3123F6", 0.6), 3.0)
	# 5. White-out with magenta needles from a violet core
	if tt >= 2.0 and tt < 2.3:
		var wk := 1.0 - clampf((tt - 2.0) / 0.25, 0.0, 1.0)
		draw_rect(Rect2(4, 4, size.x - 8, h - 8), Color("F4FFFF", 0.85 * wk))
		draw_circle(C, 10.0, Color(DD_VIOLET, 0.9))
		for i in 10:
			var a := TAU * i / 10.0 + 0.2
			draw_line(C, C + Vector2(cos(a), sin(a)) * (30.0 + 40.0 * (1.0 - wk)), Color(DD_MAGENTA, 0.9 * wk + 0.1), 2.0)
	# 6. Extract: the monster's pixels pulled into the core, then a gold-rimmed gem bobbing
	if tt >= 2.0:
		var ek := clampf((tt - 2.0) / 0.5, 0.0, 1.0)
		var i2 := 0
		for y in _grid.size():
			var row2: Array = _grid[y]
			for x in row2.size():
				if row2[x] == 0:
					continue
				i2 += 1
				if i2 % 3 != 0:
					continue
				var p0 := Vector2(mx - gw / 2.0 + x * px, ground - gh + y * px)
				var pp := p0.lerp(C, _ease_out(ek))
				draw_rect(Rect2(pp, Vector2(px, px) * (1.0 - ek * 0.6)), Color(DD_CYAN if i2 % 2 == 0 else DD_VIOLET, 1.0 - ek * 0.5))
		if ek > 0.08:  # a zero-size gem can't be triangulated (the odd "Invalid polygon data" error)
			var bob := sin(tt * 8.0) * 3.0
			var gem := _hexagon(C + Vector2(0, bob), 7.0 * ek, PI / 6.0)
			draw_colored_polygon(gem, Color(DD_CYAN, 0.8 * ek))
			draw_polyline(gem, Color(DD_GOLD, ek), 1.5, true)
	# Letterbox and caption last, over everything
	if lb > 0.5:
		draw_rect(Rect2(4, 4, size.x - 8, lb), Color(0, 0, 0, 0.85))
		draw_rect(Rect2(4, h - 4 - lb, size.x - 8, lb), Color(0, 0, 0, 0.85))
		draw_string(font, Vector2(0, 4 + lb - 4), "DATA SIPHON", HORIZONTAL_ALIGNMENT_CENTER, size.x, maxi(8, int(lb * 0.7)), Color(DD_CYAN, 0.9))


## Data bug glitch: when a tab takes a hit (an error), the room tears for a moment.
## Horizontal strips shift, a magenta/cyan split line, static specks. 0.45 s.
func _data_bug(age: float, w: float, h: float) -> void:
	if age >= 0.45 or not Cfg.data.get("drain_fx", true):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(age * 20.0) + 91  # re-randomized every 50 ms
	var k := 1.0 - age / 0.45
	for i in 4:
		var y := rng.randf_range(10.0, h - 20.0)
		var hh := rng.randf_range(4.0, 12.0)
		var off := rng.randf_range(-14.0, 14.0)
		draw_rect(Rect2(6 + off, y, w - 12, hh), Color(Look.col("bg"), 0.55 * k))
		draw_line(Vector2(6 + off, y), Vector2(w - 6 + off, y), Color(DD_MAGENTA, 0.7 * k), 1.0)
		draw_line(Vector2(6 - off, y + hh), Vector2(w - 6 - off, y + hh), Color(DD_CYAN, 0.7 * k), 1.0)
	for i in 16:
		draw_rect(Rect2(rng.randf_range(6, w - 8), rng.randf_range(6, h - 8), rng.randf_range(1, 3), rng.randf_range(1, 3)), Color(1, 1, 1, 0.8 * k) if i % 2 == 0 else Color(DD_CYAN, 0.8 * k))


## The party sits around the fire: one on each side when it can, shuffled per rest, some standing.
## Right after VICTORY the monster bursts into pixels and the party walks over to the fire.
func _draw_camp(w: float, ground: float, s: float, fade: float, low: bool) -> void:
	var fire_x := w * 0.5
	var now := _now_ms()
	var key := "%s|%s|%s" % [_who, str(data.get("lastTurnEndAt", "")), ",".join(_party)]
	if key != _camp_key:
		_camp_key = key
		var rng := RandomNumberGenerator.new()
		rng.seed = absi(key.hash())
		var heroes: Array = _party.duplicate()
		for i in range(heroes.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp: Variant = heroes[i]
			heroes[i] = heroes[j]
			heroes[j] = tmp
		_camp = []
		# Sides: 1 hero left; 2 = one each side; after that they fill up in turn, the first side picked at random
		# (2026-12-25: a fourth and fifth camper used to stand on top of the second)
		var left_two := rng.randf() < 0.5
		var step := 0.12 if heroes.size() <= 4 else 0.1
		for i in heroes.size():
			var left := i == 0 or (i >= 2 and (i % 2 == 0) == left_two)
			var slot := _camp.filter(func(c): return bool(c["flip"]) != left).size()
			var off := 0.16 + step * slot
			_camp.append({"hero": heroes[i], "x": 0.5 - off if left else 0.5 + off, "sit": rng.randf() < 0.75, "flip": not left, "wave": rng.randf() * 9.0})
	var events: Array = data.get("events", [])
	var turn_ev := _latest(events, ["turn"], now)
	var since_win: float = turn_ev["age"] if not turn_ev.is_empty() else 99.0
	if test_drain >= 0.0:
		# --drain-at=T (test aid): freeze the drain at T seconds, with a monster even if this room never fought
		since_win = test_drain
		if _grid.is_empty():
			var spec: Array = MONSTER_GRID["party"]
			_grid = _invader(absi(_who.hash()) % 2147483646 + 1, int(spec[0]), int(spec[1]))
	var sw := FW * s
	var slots := _slots(sw)
	var drain_on: bool = Cfg.data.get("drain_fx", true) and not _grid.is_empty() and Cfg.data.get("monster", true)
	if drain_on and since_win < DRAIN_S:
		# Data Siphon: the bracelet opens at Attacker's hand and drains the monster
		var src := Vector2(float(slots.get("kite", w * 0.2)) + sw * 0.75, ground - FH * s * 0.55)
		_data_drain(since_win, src, _monster_x(w, size.y), ground, maxf(3.0, 6.5 * s), Monsters.for_prompt(quest, quest_name, str(data.get("size", "solo")))["color"], w, size.y)
	# (Data Siphon off) The monster bursts into its own pixels
	elif not drain_on and since_win < 1.1 and not _grid.is_empty() and Cfg.data.get("monster", true) and str(Monsters.for_prompt(quest, quest_name, str(data.get("size", "solo"))).get("art", "")) == "":
		var px := maxf(3.0, 6.5 * s)
		var gw: float = float((_grid[0] as Array).size()) * px
		var gh: float = float(_grid.size()) * px
		var mx := _monster_x(w, size.y)
		var body: Color = Monsters.for_prompt(quest, quest_name, str(data.get("size", "solo")))["color"]
		for y in _grid.size():
			var row: Array = _grid[y]
			for x in row.size():
				if row[x] == 0:
					continue
				var hsh := float((x * 73 + y * 151) % 97) / 97.0
				var v := Vector2((x - row.size() * 0.5) * 18.0 + (hsh - 0.5) * 60.0, -60.0 - hsh * 90.0)
				var p := Vector2(mx - gw / 2.0 + x * px, ground - gh + y * px) + v * since_win + Vector2(0, 260.0 * since_win * since_win)
				draw_rect(Rect2(p, Vector2(px, px)), (Color("FFE36B") if row[x] == 3 else body) * Color(1, 1, 1, 1.0 - since_win / 1.1))
	if since_win > DRAIN_S and bool(Cfg.data.get("camp_sky", true)):
		# The sky over the camp follows your clock; soft, so the text and the party stay easy to read
		var sky_top := 20.0 + float(_fs(16)) + 14.0 + _lim_h
		var sky := Rect2(7, sky_top, w - 14, ground - sky_top)
		var sa := fade * minf(1.0, (since_win - DRAIN_S) / 2.0)
		if sky.size.y > 30.0:
			CampSky.draw(self, sky, t, 0.42 * sa)
			CampSky.fireflies(self, sky, t, sa)
	if Cfg.data.get("campfire", true):
		var fs := clampf(s * 2.4, 1.0, 3.2) * (1.15 if low else 1.0)
		_campfire(Vector2(fire_x, ground - 2.0), fs)
		# Warm light on the ground, and a little smoke curling up (2026-11-29)
		var glow_r := 46.0 * fs * (1.0 + 0.04 * sin(t * 7.0))
		_ellipse(Vector2(fire_x, ground + 1.0), glow_r, glow_r * 0.22, Color(1.0, 0.6, 0.25, 0.09))
		_ellipse(Vector2(fire_x, ground + 1.0), glow_r * 0.55, glow_r * 0.12, Color(1.0, 0.7, 0.3, 0.12))
		for i in 3:
			var ph2 := fmod(t * 0.18 + i / 3.0, 1.0)
			var sp2 := Vector2(fire_x + sin(ph2 * 5.0 + i) * 8.0 * fs, ground - 18.0 * fs - ph2 * 60.0 * fs)
			draw_circle(sp2, (2.0 + ph2 * 7.0) * fs * 0.6, Color(0.75, 0.75, 0.8, 0.06 * (1.0 - ph2) * minf(1.0, ph2 * 5.0)))
		# Sparks drift up from the fire
		for i in 4:
			var ph := fmod(t * 0.5 + i * 0.25, 1.0)
			var sp := Vector2(fire_x + sin(i * 7.0 + t * 2.0) * 6.0 * fs, ground - 10.0 * fs - ph * 34.0 * fs)
			draw_rect(Rect2(sp, Vector2(2, 2) * maxf(1.0, fs * 0.6)), Color(1.0, 0.7, 0.3, 1.0 - ph))
	_exp_float(Vector2(fire_x, ground - FH * s - 6.0), since_win, events)
	if not Cfg.data.get("sprites", true):
		return
	var needs := float(data.get("needsAt", 0.0)) > 0.0
	var wave_every := 2.5 if needs else 9.0
	var walk_t := since_win - (DRAIN_S if drain_on else 0.0)  # the party walks to the fire after the drain
	for c in _camp:
		var hero := str(c["hero"])
		var x: float = w * float(c["x"]) - sw * 0.5
		var pose := "idle"
		var sit: bool = c["sit"] and not needs  # when the tab needs you, the campers get up to wave
		var flip: bool = c["flip"]
		var frame := int(t * 2.5 + float(hero.length())) % 6
		if walk_t < 0.0:
			# Still on the battle line, watching the drain
			x = float(slots.get(hero, 10.0))
			pose = "idle"
			sit = false
			flip = false
		elif walk_t < 1.4:
			# Walk over from the battle line
			var k := _ease_out(walk_t / 1.4)
			var from_x: float = slots.get(hero, 10.0)
			x = lerpf(from_x, x, k)
			pose = "run"
			frame = int(t * 12.0) % 8
			sit = false
			flip = x > w * float(c["x"]) - sw * 0.5 + 1.0
		elif not sit and fmod(t + float(c["wave"]), wave_every) < 0.6:
			pose = "wave"  # now and then a standing hero waves; when the tab needs you, every 2.5 s
			frame = int(fmod(t + float(c["wave"]), wave_every) / 0.15) % 4
		# Firelight: campers near the fire take a warm, flickering tint (2026-11-29)
		var tint := Color.WHITE
		if Cfg.data.get("campfire", true):
			var near := clampf(1.0 - absf(x + sw * 0.5 - fire_x) / (w * 0.5), 0.0, 1.0)
			var fl := 0.5 + 0.5 * sin(t * 9.0 + hero.length()) * sin(t * 5.3)
			tint = Color.WHITE.lerp(Color(1.0, 0.86 + 0.04 * fl, 0.7 + 0.05 * fl), 0.55 * near)
		_shadow(x + sw * 0.5, ground + 1.0, sw * (0.42 if sit else 0.3), fade)
		var seat_h := 0.0
		var v2 := Look.is_v2(_tex.get(hero))
		if sit and v2 and walk_t >= 1.4 and not hero.begins_with("s:"):   # a real sitting pose: down on the ground by the fire
			_sprite(hero, "sit", int(t * 3.0 * Cfg.pace() + float(hero.length())) % 4, Vector2(x, ground + 2.0), s, fade, false, flip, Vector2.ONE, tint)
			_hit_rects[hero] = Rect2(Vector2(x, ground + 2.0 - FH * s * 0.72), Vector2(FW * s, FH * s * 0.72))
			continue
		if v2:
			sit = false   # a summon has no sitting pose: it stands
		if bool(c["sit"]) and not v2 and walk_t >= 1.4:
			seat_h = _log(x + sw * 0.5, ground, sw * 0.86, FH * s * 0.2, float(c["wave"]))  # stays put when they stand
		if sit and walk_t >= 1.4:
			_sprite_seated(hero, frame, x, ground, seat_h, s, fade, flip, tint)
			_hit_rects[hero] = Rect2(Vector2(x, ground - seat_h - FH * s * HIP.get(hero, 0.62)), Vector2(FW * s, seat_h + FH * s * HIP.get(hero, 0.62)))
		else:
			_sprite(hero, pose, frame, Vector2(x, ground + 2.0), s, fade, false, flip, Vector2.ONE, tint)
			_hit_rects[hero] = Rect2(Vector2(x, ground + 2.0 - FH * s), Vector2(FW * s, FH * s))


## The +EXP after a win; battle3d.gd shows it too.
func _exp_float(at: Vector2, since_win: float, events: Array) -> void:
	# +EXP floats up over the party after a win (pass 2)
	# It waits for the VICTORY banner to fade, so the two never overlap, and rises as the party walks to the fire
	var exp_t := since_win - (BANNER_S - 0.2)
	if exp_t > 0.0 and exp_t < 2.4 and Cfg.data.get("banners", true):
		var gain := 0 if data.has("ai") else _exp_gain if _exp_gain > 0 else _exp_from_events(events)  # ChatGPT rooms earn no EXP yet
		if gain > 0:
			var ek := exp_t / 2.4
			var ep := at - Vector2(0, 26.0 * ek)
			var ea := clampf((1.0 - ek) * 2.2, 0.0, 1.0) * clampf(exp_t / 0.15, 0.0, 1.0)
			draw_string(Cfg.heading_font(), ep + Vector2(-90, 0), "+%d EXP" % gain, HORIZONTAL_ALIGNMENT_CENTER, 180, _fs(15), GOLD * Color(1, 1, 1, ea))


## Tea at camp (2026-12-05): while a meal served from the Guild page's Kitchen lasts, each camper holds a steaming
## cup, and now and then a little heart floats up.
func _meal_cup(hero: String, x: float, ground: float, seat_h: float, s: float, fade: float, flip: bool) -> void:
	var meal: Dictionary = Cfg.camp_meal
	if meal.is_empty() or float(meal.get("until", 0.0)) < Time.get_unix_time_from_system():
		return
	var cx := x + FW * s * (0.38 if flip else 0.62)
	var cy := ground - seat_h - FH * s * (0.34 if seat_h > 0.0 else 0.42)
	var u := maxf(2.0, 3.2 * s)
	var sip := fmod(t + hero.length() * 1.7, 6.0) < 0.8   # a sip now and then: the cup lifts
	if sip:
		cy -= u * 2.5
	var cup := PackedVector2Array([Vector2(cx - u * 1.6, cy - u), Vector2(cx + u * 1.6, cy - u), Vector2(cx + u * 1.1, cy + u * 1.4), Vector2(cx - u * 1.1, cy + u * 1.4)])
	draw_colored_polygon(cup, Color(0.96, 0.94, 0.9, fade))
	draw_line(Vector2(cx - u * 1.4, cy - u * 0.7), Vector2(cx + u * 1.4, cy - u * 0.7), Color(0.24, 0.56, 0.75, fade), maxf(1.0, u * 0.5))
	for i in 2:
		var ph := fmod(t * 0.6 + i * 0.5 + hero.length() * 0.3, 1.0)
		draw_circle(Vector2(cx + sin(ph * 6.0 + i) * u, cy - u * 2.0 - ph * u * 6.0), u * (0.5 + ph * 0.8), Color(1, 1, 1, 0.22 * (1.0 - ph) * fade))
	var hp := fmod(t * 0.25 + hero.length() * 0.37, 1.0)
	if hp < 0.25:
		var hk := hp / 0.25
		var hc := Vector2(x + FW * s * 0.5, ground - seat_h - FH * s * 0.95 - hk * 14.0 * s)
		var hr := u * 0.9
		draw_circle(hc + Vector2(-hr * 0.5, 0), hr * 0.6, Color(1.0, 0.45, 0.55, (1.0 - hk) * fade))
		draw_circle(hc + Vector2(hr * 0.5, 0), hr * 0.6, Color(1.0, 0.45, 0.55, (1.0 - hk) * fade))
		draw_colored_polygon(PackedVector2Array([hc + Vector2(-hr * 1.05, hr * 0.2), hc + Vector2(hr * 1.05, hr * 0.2), hc + Vector2(0, hr * 1.3)]), Color(1.0, 0.45, 0.55, (1.0 - hk) * fade))


# ---------- sprites and the monster ----------

## Where the hips are in each hero's frame (fraction of the frame height from the top), for sitting.
const HIP := {"stranger": 0.6, "kite": 0.66, "abe": 0.62}


## Sitting on a log (rebuilt 2026-11-29: the old version drew the log over the legs). The sheets have no sit
## frames, so: the body above the hips rests on the log's top edge, and the legs fold down the front of the log
## to the ground (drawn shorter, a step toward the viewer). The log is drawn first, so nothing covers the hero.
func _sprite_seated(k: String, frame: int, x: float, ground: float, seat_h: float, s: float, alpha: float, flip: bool, tint: Color) -> void:
	var tex: Texture2D = _tex.get(k)
	var pk := Look.hero_pick(k)
	var hip: float = (HIP.get(pk, 0.62) if pk in Look.CLASSIC else 0.6) if pk != "" else HIP.get(k, 0.62)  # Tonzoffun's heroes: hips at ~60% of the cell
	var seat_y := ground - seat_h
	var bob := sin(t * 1.6 + k.length()) * 0.6  # breathing
	if tex == null:
		draw_circle(Vector2(x + FW * s * 0.5, seat_y - 14.0), 10.0, HERO_COL.get(k, PURPLE))
		return
	var cx := x + FW * s * 0.5
	if flip:
		draw_set_transform(_shake_off + Vector2(cx * 2.0, 0), 0.0, Vector2(-1, 1))
	var col := tint * Color(1, 1, 1, alpha)
	# legs: from the hips down, squeezed to the seat height, set a little forward and down so they hang in front
	var leg_src := Rect2(frame * FW, FH * hip, FW, FH * (0.985 - hip))
	var leg_h := seat_h + 3.0 * s
	draw_texture_rect_region(tex, Rect2(Vector2(x + FW * s * 0.03, ground - leg_h + 1.0), Vector2(FW * s * 0.94, leg_h)), leg_src, col)
	# upper body: hips on the log's top edge (sunk 6% of the frame into it, so it reads as weight on the seat)
	var body_h := FH * s * hip
	var body_src := Rect2(frame * FW, 0, FW, FH * hip)
	draw_texture_rect_region(tex, Rect2(Vector2(x, seat_y - body_h + FH * s * 0.06 + bob), Vector2(FW * s, body_h)), body_src, col)
	if flip:
		draw_set_transform(_shake_off)


## A log seen from the side: bark body, highlight, knots, and an end with growth rings. Returns its seat height.
func _log(cx: float, ground: float, lw: float, lh: float, seed_v: float) -> float:
	var r := Rect2(cx - lw * 0.5, ground - lh, lw, lh)
	var bark := Color("5A3A1E")
	draw_rect(Rect2(r.position + Vector2(lh * 0.3, 0), Vector2(lw - lh * 0.6, lh)), bark, true)
	draw_circle(Vector2(r.position.x + lh * 0.3, r.get_center().y), lh * 0.5, bark)
	draw_rect(Rect2(r.position + Vector2(lh * 0.3, 0), Vector2(lw - lh * 0.6, maxf(2.0, lh * 0.22))), Color("7A4E2A"), true)  # top highlight
	draw_rect(Rect2(r.position + Vector2(lh * 0.3, lh * 0.78), Vector2(lw - lh * 0.6, lh * 0.22)), bark.darkened(0.35), true)  # underside
	for i in 3:  # bark lines and a knot
		var bx := r.position.x + lh * 0.6 + (lw - lh * 1.4) * fmod(seed_v * 0.37 + i * 0.33, 1.0)
		draw_line(Vector2(bx, r.position.y + lh * 0.3), Vector2(bx + lh * 0.5, r.position.y + lh * 0.45), bark.darkened(0.3), 1.0)
	# the cut end, facing right, with rings
	var ec := Vector2(r.end.x - lh * 0.3, r.get_center().y)
	_ellipse(ec, lh * 0.32, lh * 0.5, Color("C8955A"))
	_ellipse(ec, lh * 0.2, lh * 0.32, Color("A87440"))
	_ellipse(ec, lh * 0.08, lh * 0.13, Color("8A5A2E"))
	return lh


func _ellipse(c: Vector2, rx: float, ry: float, col: Color) -> void:
	if rx < 0.75 or ry < 0.75:
		return  # too thin to triangulate
	var pts := PackedVector2Array()
	for i in 20:
		var a := TAU * i / 20.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, col)


## A soft shadow under a hero's feet.
func _shadow(cx: float, y: float, rx: float, alpha: float) -> void:
	_ellipse(Vector2(cx, y), rx, maxf(2.0, rx * 0.18), Color(0, 0, 0, 0.28 * alpha))

## sit: draw the top 72% of the frame lowered to the ground, so the hero reads as seated behind a log.
## squash scales around the feet (landing on a blow); tint colors afterimages.
func _sprite(k: String, pose: String, frame: int, foot: Vector2, s: float, alpha: float, sit: bool, flip: bool, squash: Vector2, tint: Color) -> void:
	var tex: Texture2D = _tex.get(k)
	var sz := Vector2(FW, FH) * s * squash
	if s > PLAIN and Look.is_v2(tex):
		foot.y += 6.0 * (s - PLAIN)   # the sheets have 6 empty rows under the feet: without this a large hero floats over the shadow
	if tex == null:
		draw_circle(foot + Vector2(sz.x * 0.5, -sz.y * 0.4), 10.0, HERO_COL.get(k, PURPLE))
		return
	var r: int = Look.pose(tex, pose)[0]
	var src := Rect2(frame * FW, r * FH, FW, FH)
	var dst := Rect2(foot - Vector2((sz.x - FW * s) * 0.5, sz.y), sz)
	if sit:
		src.size.y = FH * 0.72
		dst = Rect2(foot - Vector2(0, sz.y * 0.72 + sz.y * 0.06), Vector2(sz.x, sz.y * 0.72))
	if flip:
		draw_set_transform(Vector2(dst.position.x * 2.0 + dst.size.x, 0), 0.0, Vector2(-1, 1))
	draw_texture_rect_region(tex, dst, src, tint * Color(1, 1, 1, alpha))
	if flip:
		draw_set_transform(_shake_off)


## {hp, stage, left, since} from timeleft.gd while this fight runs, {} when there's no usual length to go by.
func _time_left() -> Dictionary:
	var turn: Dictionary = data.get("turn", {}) if data.get("turn") is Dictionary else {}
	if usual_ms <= 0.0 or str(data.get("state", "")) != "working" or not turn.has("startedAt"):
		return {}
	return TimeLeft.at(maxf(0.0, _now_ms() - float(turn["startedAt"])), usual_ms)


var fixed_hp := -1.0   # a replay sets the monster's HP itself


func _mon_hp() -> float:
	if fixed_hp >= 0.0:
		return fixed_hp
	var tl := _time_left()
	if not tl.is_empty():
		return tl["hp"]
	var turn: Dictionary = data.get("turn", {}) if data.get("turn") is Dictionary else {}
	return clampf(1.0 - float(turn.get("calls", 0)) / float(MONSTER_CALLS.get(str(data.get("size", "solo")), 10.0)), 0.1, 1.0)


## A long fight: the monster's potion and heals (green sparks and the name of what it did), then a boss's red rage.
func _mon_stage(body: Rect2, fight: String) -> void:
	var tl := _time_left()
	if tl.is_empty() or int(tl["stage"]) == 0:
		return
	var stage: int = tl["stage"]
	var age: float = float(tl["since"]) / 1000.0
	if stage < TimeLeft.NAMES.size() and age < 2.6:
		var a := clampf((2.6 - age) / 0.8, 0.0, 1.0)
		var c := Color(0.45, 1.0, 0.6, a)
		for i in 9:
			var u := fmod(age * 0.7 + i * 0.137, 1.0)
			var p := Vector2(body.position.x + body.size.x * fmod(i * 0.381 + 0.1, 1.0), body.end.y - body.size.y * u)
			var k := 3.0 * (1.0 - u) + 1.0
			draw_rect(Rect2(p - Vector2(k, 0.8), Vector2(k * 2.0, 1.6)), c * Color(1, 1, 1, 1.0 - u), true)
			draw_rect(Rect2(p - Vector2(0.8, k), Vector2(1.6, k * 2.0)), c * Color(1, 1, 1, 1.0 - u), true)
		var fs := _fs(12)
		var tx: String = TimeLeft.NAMES[stage]
		var tw := font.get_string_size(tx, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var at := Vector2(clampf(body.get_center().x - tw * 0.5, 8.0, maxf(8.0, _field_w - tw - 8.0)), body.get_center().y - minf(age * 14.0, 16.0))
		draw_string_outline(font, at, tx, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0, 0, 0, 0.7 * a))
		draw_string(font, at, tx, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)
	elif stage >= TimeLeft.ENDS.size() and fight == "boss":
		var pulse := 0.5 + 0.5 * sin(t * 7.0)
		for i in 14:   # heat rising off it
			var u2 := fmod(t * 0.55 + i * 0.0714, 1.0)
			var x := body.position.x + body.size.x * fmod(i * 0.29 + 0.08, 1.0) + sin(t * 3.0 + i) * 3.0
			draw_line(Vector2(x, body.position.y + body.size.y * (0.5 - 0.5 * u2)), Vector2(x, body.position.y + body.size.y * (0.4 - 0.5 * u2)), Color(1.0, 0.35 + 0.3 * pulse, 0.15, 0.9 * (1.0 - u2)), 3.0)


func _draw_monster(foot: Vector2, fight: String, s: float, latest: Dictionary, now: float, newest_hit: float, field_w: float) -> void:
	var spec: Array = MONSTER_GRID.get(fight, MONSTER_GRID["solo"])
	var turn: Dictionary = data.get("turn", {}) if data.get("turn") is Dictionary else {}
	var key := "%s|%s|%s|%s" % [_who, fight, str(turn.get("startedAt", "")), quest]
	if key != _grid_key:
		_grid_key = key
		_grid = _invader(absi(key.hash()) % 2147483646 + 1, int(spec[0]), int(spec[1]))
	var px := maxf(3.0, 6.5 * s)
	var calls := float(turn.get("calls", 0))
	var mhp := _mon_hp()
	var alpha := 1.0
	if latest.get("kind", "") == "turn":
		mhp = 0.0
		alpha = clampf(1.0 - latest["age"] / 0.9, 0.0, 1.0)
	if alpha <= 0.0 and latest.get("kind", "") != "turn":
		return
	var mon0: Dictionary = Monsters.for_prompt(quest, quest_name, str(data.get("size", "solo")))
	var worn: Variant = Cfg.data.get("mon_skin", {}).get(fight)   # a skin picked in the Bestiary; the fight still counts for its real species
	if worn is String and worn != "" and str(mon0.get("art", "")) != "" and not _mon_sheet(worn).is_empty():
		mon0 = mon0.duplicate()
		mon0["art"] = worn
	if str(mon0.get("art", "")) != "" and not _mon_sheet(str(mon0["art"])).is_empty():
		_draw_monster_sheet(foot, fight, s, latest, now, newest_hit, field_w, mon0, mhp)
		return
	if alpha <= 0.0:
		return
	# Flash white and squash for a moment when a blow lands
	var flash := now - _last_impact < 130.0
	var pw := px * (1.15 if flash else 1.0)
	var ph := px * (0.87 if flash else 1.0)
	var gw: float = float((_grid[0] as Array).size()) * pw
	var gh: float = float(_grid.size()) * ph
	var mon: Dictionary = Monsters.for_prompt(quest, quest_name, str(data.get("size", "solo")))
	var body: Color = mon["color"]
	var dark := body.darkened(0.45)
	var lunge := 10.0 * s * sin(newest_hit / 0.3 * PI) if newest_hit < 0.3 else 0.0
	var ox := foot.x - gw / 2.0 - lunge
	var oy := foot.y - gh + sin(t * 3.0) * 2.0
	# Spawn (pass 2): on ENCOUNTER a Rift Gate opens where the monster stands, its pixels fly out of the
	# gate and assemble, then the gate turns edge-on and closes.
	var sp := 99.0
	if latest.get("kind", "") == "prompt" and Cfg.data.get("spawn_fx", true):
		sp = float(latest["age"])
	var gate_c := Vector2(foot.x, foot.y - gh * 0.55)
	var gate_h := maxf(gh * 1.25, 40.0)
	if sp < 1.6:
		var open := clampf(sp / 0.3, 0.0, 1.0) * clampf((1.6 - sp) / 0.35, 0.0, 1.0)
		GateFX.gate_rings(self, gate_c, gate_h, t, open * 0.9, false)
		GateFX.chaos_gate(self, gate_c, gate_h, open, t * 4.0, 0.9)
	for y in _grid.size():
		var row: Array = _grid[y]
		for x in row.size():
			var c: int = row[x]
			if c == 0:
				continue
			var cc: Color = Color.WHITE if flash else (Color("FFE36B") if c == 3 else (dark if c == 2 else body))
			var pos := Vector2(ox + x * pw, oy + y * ph)
			var pa := alpha
			if sp < 1.4:
				var hsh := float((x * 73 + y * 151) % 97) / 97.0
				var k := clampf((sp - 0.25 - hsh * 0.45) / 0.5, 0.0, 1.0)
				if k <= 0.0:
					continue
				var ke := 1.0 - pow(1.0 - k, 3.0)
				pos = gate_c.lerp(pos, ke) + Vector2(sin(hsh * 40.0) * 26.0, cos(hsh * 31.0) * 18.0) * (1.0 - ke)
				cc = cc.lerp(GateFX.SPARK, (1.0 - ke) * 0.8)
				pa *= minf(1.0, k * 2.0)
			draw_rect(Rect2(pos, Vector2(pw, ph)), cc * Color(1, 1, 1, pa))
	if sp < 1.6:
		var open2 := clampf(sp / 0.3, 0.0, 1.0) * clampf((1.6 - sp) / 0.35, 0.0, 1.0)
		GateFX.gate_rings(self, gate_c, gate_h, t, open2 * 0.9, true)
	if sp < 0.9:
		alpha *= clampf((sp - 0.5) / 0.4, 0.0, 1.0)  # the HP bar and name show once it has formed
	_mon_box = Rect2(ox, oy, gw, gh)
	var bw := maxf(52.0, gw)
	draw_rect(Rect2(foot.x - bw / 2.0, oy - 10, bw, 5), Color(1, 1, 1, 0.12 * alpha), true)
	draw_rect(Rect2(foot.x - bw / 2.0, oy - 10, bw * mhp, 5), RED * Color(1, 1, 1, alpha), true)
	_mon_name(foot, oy, field_w, mon, body, alpha)
	_hit_rects["monster"] = Rect2(ox, oy - 12.0, gw, gh + 12.0).grow(6.0)


## The monster's name over its HP bar (rooms tall enough to fit it); _draw puts it on after the ring.
func _mon_name(foot: Vector2, oy: float, field_w: float, mon: Dictionary, body: Color, alpha: float) -> void:
	# Its name over the HP bar (rooms tall enough to fit it). Centered on the monster but kept between the
	# heroes and the scene's right edge (and left of the ring when that leaves room); a long name shrinks a
	# step or two, then ends in an ellipsis. _draw puts it on after the ring.
	if size.y >= 200.0:
		var nfs := _fs(11)
		var base_y := oy - 15.0
		var left := maxf(12.0, _heroes_r + 4.0)
		var right := field_w - 12.0
		if _ring_box.size != Vector2.ZERO and base_y > _ring_box.position.y and base_y - float(nfs) < _ring_box.end.y:
			if _ring_box.position.x - 6.0 - left >= 110.0:
				right = minf(right, _ring_box.position.x - 6.0)
		var avail := maxf(0.0, right - left)
		var txt := str(mon["name"])
		var min_fs := maxi(8, nfs - 2)
		while nfs > min_fs and font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs).x > avail:
			nfs -= 1
		txt = _ellipsis(font, txt, avail, nfs)
		if txt != "":
			var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs).x
			var nx := clampf(foot.x - tw / 2.0, left, maxf(left, right - tw))
			var tk := [size, _fight_now, Cfg.scale()]
			if _mon_top.get("key") != tk:
				_mon_top = {"key": tk, "y": base_y - float(nfs), "x": nx}
			_mon_top["x"] = minf(float(_mon_top["x"]), nx)
			_mon_top["y"] = minf(float(_mon_top["y"]), base_y - float(nfs))
			_mon_label = {"text": txt, "pos": Vector2(nx, base_y), "fs": nfs, "col": body.lightened(0.3) * Color(1, 1, 1, 0.9 * alpha)}


## How each species moves while it waits (idle life 3, user 2026-12-02): [x, y, width, height] on top of its frames.
func _idle_move(art: String, s: float) -> Array:
	match art:
		"glitchmite":   # skips sideways for an instant, like a dropped frame
			var g := fmod(t, 1.7)
			return [(5.0 if g < 0.09 else (-4.0 if g > 0.3 and g < 0.37 else 0.0)) * s, 0.0, 1.0, 1.0]
		"off-by-one":   # little hops, squashing as it lands
			var hop := absf(sin(t * 3.2))
			return [0.0, -9.0 * s * hop, 1.0 + 0.10 * (1.0 - hop), 1.0 - 0.10 * (1.0 - hop)]
		"memory-leak":  # swells, sags, swells a bit more
			var sw := sin(t * 1.6) * 0.5 + 0.5
			return [0.0, 0.0, 1.0 + 0.05 * sw, 1.0 + 0.09 * sw]
		"race-condition":   # both heads straining to go first
			return [sin(t * 9.0) * 2.0 * s, 0.0, 1.0 + 0.02 * sin(t * 4.5), 1.0]
		"spaghetti-hydra":  # sways
			return [sin(t * 1.5) * 4.0 * s, 0.0, 1.0, 1.0 + 0.025 * sin(t * 3.0)]
		"blue-screen-wraith":   # drifts off the ground
			return [sin(t * 0.8) * 4.0 * s, (-7.0 + 5.0 * sin(t * 1.5)) * s, 1.0, 1.0]
		"cache-rat":   # quick shallow breaths, and now and then its head jerks
			var j := fmod(t, 3.1)
			return [(-3.0 if j < 0.08 or (j > 0.16 and j < 0.22) else 0.0) * s, 0.0, 1.0, 1.0 + 0.02 * sin(t * 9.0)]
		"legacy":   # slow, heavy breaths
			return [0.0, 0.0, 1.0 - 0.012 * sin(t * 1.3), 1.0 + 0.022 * sin(t * 1.3)]
	return [0.0, 0.0, 1.0, 1.0]


## Tonzoffun's monster sheets (2026-12-14): cells 96 px (bosses 192), rows idle 4 · hit 2 · defeat 6 · attack 4 (v2), facing left.
## Loaded straight from the PNG; each entry keeps the texture, the cell size and frame 0's used rect.
static var _msheets := {}


static func _mon_sheet(id: String) -> Dictionary:
	if _msheets.has(id):
		return _msheets[id]
	var out: Variant = null
	var img := Look.load_image("res://sprites/tonzoffun/%s.png" % id)
	if img:
		var cell := img.get_width() / 6
		var used := img.get_region(Rect2i(0, 0, cell, cell)).get_used_rect()
		out = {"tex": ImageTexture.create_from_image(img), "cell": cell, "used": used, "attack": img.get_height() >= cell * 4}
	if out == null:
		out = {}
	_msheets[id] = out
	return out


## Monsters that turn in place -> the point they turn about, as a share of the cell (the middle of the ring).
const SPIN := {"infinite-loop": Vector2(0.505, 0.573)}


func _draw_monster_sheet(foot: Vector2, fight: String, s: float, latest: Dictionary, now: float, newest_hit: float, field_w: float, mon: Dictionary, mhp: float) -> void:
	var sh: Dictionary = _mon_sheet(str(mon["art"]))
	var cell: int = sh["cell"]
	var used: Rect2i = sh["used"]
	# Drawn size: small and medium a bit under a hero, bosses clearly bigger
	var k: float = {"solo": 0.7, "party": 0.8, "boss": 1.0}.get(fight, 0.7) * s
	# Never taller than the room's field: its name and HP bar stay below the title row and the party's HP bar
	var sky := 20.0 + float(_fs(16)) + 12.0 + (float(_fs(11)) + 18.0 if size.y >= 200.0 else 14.0) + _lim_h
	k = minf(k, maxf(0.2, (foot.y - sky) / maxf(1.0, float(used.size.y))))
	var flash := now - _last_impact < 130.0
	var row := 0
	var frame := int(t * 5.0 * Cfg.pace()) % 4
	var alpha := 1.0
	if latest.get("kind", "") == "turn":
		var age := float(latest["age"])
		row = 2
		frame = mini(5, int(age / 0.9 * 6.0))
		alpha = clampf(1.0 - (age - 0.75) / 0.35, 0.0, 1.0)
		mhp = 0.0
		if alpha <= 0.0:
			return
	elif newest_hit < 0.55 and bool(sh["attack"]):   # an error is the monster's blow: its attack row (v2 sheets)
		row = 3
		frame = mini(3, int(newest_hit / 0.55 * 4.0))
	elif newest_hit < 0.3 or (bool(sh["attack"]) and now - _last_impact < 200.0):   # and a blow of ours makes it flinch
		row = 1
		frame = (0 if newest_hit < 0.12 else 1) if newest_hit < 0.3 else int((now - _last_impact) > 90.0)
	var lunge := 10.0 * s * sin(newest_hit / 0.3 * PI) if newest_hit < 0.3 else 0.0
	var bob := sin(t * 3.0) * 2.0
	var dw := cell * k
	# The feet (frame 0's lowest pixel) sit on the ground, centered on the monster's spot
	var ox := foot.x - (used.position.x + used.size.x * 0.5) * k - lunge
	var oy := foot.y - float(used.end.y) * k + bob
	var sp := 99.0
	if latest.get("kind", "") == "prompt" and Cfg.data.get("spawn_fx", true):
		sp = float(latest["age"])
	var body_r := Rect2(ox + used.position.x * k, oy + used.position.y * k, used.size.x * k, used.size.y * k)
	var gate_c := body_r.get_center()
	var gate_h := maxf(body_r.size.y * 1.25, 40.0)
	var open := 0.0
	if sp < 1.6:
		open = clampf(sp / 0.3, 0.0, 1.0) * clampf((1.6 - sp) / 0.35, 0.0, 1.0)
		GateFX.gate_rings(self, gate_c, gate_h, t, open * 0.9, false)
		GateFX.chaos_gate(self, gate_c, gate_h, open, t * 4.0, 0.9)
	var form := 1.0
	if sp < 1.4:
		form = clampf((sp - 0.35) / 0.6, 0.0, 1.0)  # steps out of the gate: grows and fades in
	if form > 0.0:
		var sc := lerpf(0.3, 1.0, form)
		var dst := Rect2(gate_c + (Vector2(ox, oy) - gate_c) * sc, Vector2(dw, dw) * sc)
		# The Infinite Loop rolls head-first after its own tail. One still
		# frame turned about the ring's middle, in small steps so it reads as pixel art; a hit speeds past the squash row.
		var spin: bool = SPIN.has(str(mon["art"]))
		if spin and row < 2:
			row = 0
			frame = 0
		var src := Rect2(frame * cell, row * cell, cell, cell)
		var tint := Color(1, 1, 1, alpha * form)
		if spin and row == 0:
			var mid: Vector2 = dst.position + dst.size * (SPIN[str(mon["art"])] as Vector2)
			draw_set_transform(_shake_off + mid, -snappedf(fmod(t * TAU / 9.0, TAU), TAU / 72.0))
			dst.position -= mid
		if row == 0 and not spin and form >= 1.0:
			# Its own idle motion, about its feet
			var im := _idle_move(str(mon["art"]), s)
			var ft := Vector2(foot.x, foot.y)
			dst = Rect2(ft + (dst.position - ft) * Vector2(im[2], im[3]) + Vector2(im[0], im[1]), dst.size * Vector2(im[2], im[3]))
		draw_texture_rect_region(_mon_tex(sh), dst, src, tint)
		if flash and row != 2:
			draw_texture_rect_region(_mon_tex(sh), dst, src, Color(3, 3, 3, 0.55 * alpha))  # white flash on a blow
		if spin and row == 0:
			draw_set_transform(_shake_off)
	if sp < 1.6:
		GateFX.gate_rings(self, gate_c, gate_h, t, open * 0.9, true)
	var a2 := alpha
	if sp < 0.9:
		a2 *= clampf((sp - 0.5) / 0.4, 0.0, 1.0)
	_mon_box = body_r
	var bw := maxf(52.0, body_r.size.x)
	var bar_h := roundf(5.0 * _grown(s))
	var bar_y := body_r.position.y - 5.0 - bar_h
	# Large fighters: name and bar of a small monster stand above the heroes' heads, so they aren't written over the face of whoever
	# runs in to strike (2026-12-28). It comes on gradually, so nothing jumps while a room grows
	bar_y -= maxf(0.0, bar_y - (foot.y - FH * s * 0.88 - bar_h)) * clampf((s - PLAIN) * 4.0, 0.0, 1.0)
	draw_rect(Rect2(foot.x - bw / 2.0, bar_y, bw, bar_h), Color(1, 1, 1, 0.12 * a2), true)
	draw_rect(Rect2(foot.x - bw / 2.0, bar_y, bw * mhp, bar_h), RED * Color(1, 1, 1, a2), true)
	if alpha >= 1.0 and form >= 1.0:
		_mon_stage(body_r, fight)
	_mon_name(foot, bar_y + 10.0, field_w, mon, mon["color"], a2)
	_hit_rects["monster"] = Rect2(body_r.position.x, body_r.position.y - 12.0, body_r.size.x, body_r.size.y + 12.0).grow(6.0)


static func _mon_tex(sh: Dictionary) -> Texture2D:
	return sh["tex"]


## A symmetric pixel monster (the design doc's placeholder until real art arrives).
func _invader(seed_v: int, w: int, h: int) -> Array:
	var s := seed_v
	var out := []
	var half := int(ceil(w / 2.0))
	for y in h:
		var row := []
		for x in half:
			s = (s * 16807) % 2147483647
			var r1 := float(s) / 2147483647.0
			s = (s * 16807) % 2147483647
			var r2 := float(s) / 2147483647.0
			row.append((2 if r2 > 0.78 else 1) if (x == half - 1 or (y > 0 and r1 > 0.38)) else 0)
		var mirror := row.slice(0, w - half)
		mirror.reverse()
		out.append(row + mirror)
	var ey := int(h * 0.42)
	var ex := int(w * 0.27)
	out[ey][ex] = 3
	out[ey][w - 1 - ex] = 3
	return out


# ---------- helpers ----------

## EXP from this turn's moves when the feed has no battle totals: read 1, edit 2, test 3, summon back 10.
func _exp_from_events(events: Array) -> int:
	var n := 0
	for i in range(events.size() - 1, -1, -1):
		var ev: Dictionary = events[i]
		var kind := str(ev.get("kind", ""))
		if kind == "prompt":
			break
		if kind == "tool":
			n += {"stranger": 1, "kite": 2}.get(str(ev.get("by", "")), 0)
		elif kind == "test":
			n += 3
		elif kind == "return":
			n += 10
	return n


## Text that fits max_w at size fs: unchanged if it fits, else cut and ended with an ellipsis ("…", or "..."
## when the font has no such glyph) so it never stops mid-letter at a box edge. "" if not even the dots fit.
## Results are cached (rooms redraw every frame while fighting), keyed by font, whole-pixel width, size and text.
static var _ell_cache := {}


static func _ellipsis(f: Font, text: String, max_w: float, fs: int) -> String:
	if f == null or text == "":
		return text
	var mw := floorf(max_w)
	var key := "%d|%d|%d|%s" % [f.get_instance_id(), int(mw), fs, text]
	if _ell_cache.has(key):
		return _ell_cache[key]
	var out := text
	if f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > mw:
		var dots := "…" if f.has_char(0x2026) else "..."
		out = ""
		if f.get_string_size(dots, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= mw:
			# The longest start of the text that fits with the dots (binary search)
			var lo := 0
			var hi := text.length()
			while lo < hi:
				var mid := (lo + hi + 1) >> 1
				if f.get_string_size(text.left(mid).strip_edges(false, true) + dots, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= mw:
					lo = mid
				else:
					hi = mid - 1
			out = text.left(lo).strip_edges(false, true) + dots
	if _ell_cache.size() > 600:
		_ell_cache.clear()
	_ell_cache[key] = out
	return out


func _float_text(s: String, at: Vector2, age: float, c: Color) -> void:
	draw_string(font, at + Vector2(-80, -age * 24.0), s, HORIZONTAL_ALIGNMENT_CENTER, 160, _fs(15), c * Color(1, 1, 1, clampf(1.0 - age, 0.0, 1.0)))


## The newest call this hero acts out, with the move: Ranger and Healer "act", Attacker "jump" on edits and "act"
## on everything else he takes over in a solo fight.
func _newest_for(events: Array, hero: String, now: float) -> Dictionary:
	for i in range(events.size() - 1, -1, -1):
		var ev: Dictionary = events[i]
		if not ev.get("kind", "") in ["tool", "test", "hit"]:
			continue
		var by := str(ev.get("by", "lead"))
		if by == "lead" or _actor(by) != hero:
			continue
		var move := _newest_move(ev)
		return {"age": maxf(0.0, (now - float(ev.get("at", 0))) / 1000.0), "move": move, "bad": RingDraw.is_hit(ev)}
	return {}


static func _newest_move(ev: Dictionary) -> String:
	return "jump" if str(ev.get("by", "lead")) == "kite" else "act"


const SHOT_AT := 0.12


## The Ranger's attack row against the clock: three quick frames to draw, the shot on frame 4, then the follow-through.
static func _shot_frame(age: float) -> int:
	return clampi(int(age / (SHOT_AT / 3.0)), 0, 2) if age < SHOT_AT else (3 if age < 0.27 else (4 if age < 0.42 else 5))


## Seconds since the hero was knocked down: the third error inside 8 seconds does it. 99 = standing.
static func _down_for(events: Array, now: float) -> float:
	var at: Array = []
	for ev in events:
		if ev is Dictionary and RingDraw.is_hit(ev):
			at.append(float(ev.get("at", 0.0)))
	if at.size() < 3 or at[-1] - at[-3] > 8000.0:
		return 99.0
	return maxf(0.0, (now - at[-1]) / 1000.0)


## The newest event of the given kinds, with its age in seconds.
func _latest(events: Array, kinds: Array, now: float) -> Dictionary:
	for i in range(events.size() - 1, -1, -1):
		var ev: Dictionary = events[i]
		if ev.get("kind", "") in kinds:
			return {"kind": ev["kind"], "age": (now - float(ev.get("at", 0))) / 1000.0, "ev": ev}
	return {}


func _campfire(base: Vector2, scale_f: float) -> void:
	var fire := Look.extra("camp/campfire") if Look.originals() else null
	if fire:   # Tonzoffun's fire: 6 frames of 96 x 96, its stones on the ground line
		var side := 48.0 * scale_f
		_ellipse(base + Vector2(0, -7) * scale_f, 14.0 * scale_f, 15.0 * scale_f, Color(1.0, 0.55, 0.2, 0.07 + 0.03 * sin(t * 5.0)))
		draw_texture_rect_region(fire, Rect2(base + Vector2(-side * 0.5, 6.0 * scale_f - side), Vector2(side, side)), Rect2(int(t * 8.0) % 6 * 96, 0, 96, 96))
		return
	draw_line(base + Vector2(-9, 4) * scale_f, base + Vector2(9, -1) * scale_f, Color("6B4423"), 3.0 * scale_f)
	draw_line(base + Vector2(-9, -1) * scale_f, base + Vector2(9, 4) * scale_f, Color("7A4E2A"), 3.0 * scale_f)
	_ellipse(base + Vector2(0, -7) * scale_f, 11.0 * scale_f, 13.0 * scale_f, Color(1.0, 0.55, 0.2, 0.07 + 0.03 * sin(t * 5.0)))
	var flames := [[Color("D2283C"), 7.0, 0.0], [Color("F08A24"), 5.5, 1.3], [Color("F5D547"), 3.5, 2.6]]
	for f in flames:
		var fh: float = (f[1] as float) * (1.0 + 0.25 * sin(t * 9.0 + (f[2] as float))) * scale_f
		var fw: float = (f[1] as float) * 0.6 * scale_f
		var pts := PackedVector2Array([base + Vector2(-fw, 0), base + Vector2(fw, 0), base + Vector2(sin(t * 7.0 + (f[2] as float)) * 1.5, -fh * 1.8)])
		draw_colored_polygon(pts, f[0])


func _wait_text(ms: float) -> String:
	var m := int(ms / 60000.0)
	if m < 1:
		return "now"
	if m < 60:
		return "%dm" % m
	return "%dh %dm" % [int(m / 60.0), m % 60]


# ---------- moving, resizing and swapping rooms ----------
# Free layout (overhaul 2026-11-23): drag the title to move; drag any edge or corner to resize; rooms snap
# to each other's edges and the page sides (guides show where), Shift skips snapping; double-click the
# title to fill the width (again to restore). Title buttons: pin (lock in place), reset, fill width.
# Grid and Bars: drag a title onto another room to swap them. A click in the scene opens the info card.

const EDGE := 7.0                    # grab zone along each edge
const CORNER := 16.0                 # bigger grab zone at the corners
const SNAP_PX := 10.0                # how close an edge must come before it snaps
const GAP := 6.0                     # gap kept when rooms snap side by side
const MIN_SIZE := Vector2(240, 170)

signal lock_toggled(name: String)
signal reset_one(name: String)
signal maximize(name: String)
signal drag_started()                # main keeps an undo step
signal bar_resize(height: float, done: bool)

var locked := false
var still := false   # a picture of a room: nothing in it moves (the Settings preview set to Still)
var fixed := false   # the window is too narrow for your layout: main.gd lines the rooms up and they can't be moved until it's wider
var canvas_w := 0.0                 # the page width main.gd lays rooms out on
var _edges := ""                     # edges a resize moves: any of l, r, t, b
var _drag_start_rect := Rect2()
var _drag_from := Vector2.ZERO
var _undo_sent := false
var _guides: Array = []              # [Vector2 from, Vector2 to] in the page's coordinates
var _hover := false
var _drop_hover := false
var _btn_rects := {}                 # title buttons: "lock", "reset", "max" -> Rect2
var _btn_hover := ""
var _target := Rect2()
var _tween: Tween


## Which spot this room has. Two tabs of one name have a slot each (main.gd _name_slots).
func _name() -> String:
	return str(data.get("slot", data.get("name", "")))


func _title_h() -> float:
	return 20.0 + _fs(16)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_MOUSE_ENTER:
			_hover = true
			queue_redraw()
		NOTIFICATION_MOUSE_EXIT:
			_hover = false
			_btn_hover = ""
			_drop_hover = false
			queue_redraw()
		NOTIFICATION_DRAG_END:
			_drop_hover = false
			queue_redraw()
		NOTIFICATION_RESIZED:
			_update_rs()


## Free layout: move to a rect, gliding there unless it is the first placement.
func place(r: Rect2, glide: bool) -> void:
	if _drag_mode != "" or r == _target:
		return
	_target = r
	if custom_minimum_size != MIN_SIZE:
		custom_minimum_size = MIN_SIZE
	if _tween:
		_tween.kill()
	if not glide or not is_visible_in_tree() or size == Vector2.ZERO:
		position = r.position
		size = r.size
		return
	_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "position", r.position, 0.18)
	_tween.tween_property(self, "size", r.size, 0.18)


## Which edges the mouse is on (free layout, unlocked): "", or l/r/t/b and the corners lt, rt, lb, rb.
func _zone(p: Vector2) -> String:
	if bar_layout and not free_layout:
		return "b" if p.y > size.y - EDGE - 2.0 else ""
	if not free_layout or locked or fixed:
		return ""
	var near_l := p.x < CORNER
	var near_r := p.x > size.x - CORNER
	if p.y > size.y - CORNER and (near_l or near_r):
		return "lb" if near_l else "rb"
	if p.y < 6.0 and (near_l or near_r):
		return "lt" if near_l else "rt"
	var e := ""
	if p.x < EDGE:
		e += "l"
	elif p.x > size.x - EDGE:
		e += "r"
	if p.y < 4.0:
		e += "t"
	elif p.y > size.y - EDGE:
		e += "b"
	return e


## The bar height the mouse asks for while dragging a bar's bottom edge (snapped to 10 px).
func _bar_h() -> float:
	return clampf(snappedf(_bar_start_h + get_global_mouse_position().y - _bar_from_y, 10.0), 150.0, 900.0)


static func _zone_cursor(z: String) -> int:
	if z in ["l", "r"]:
		return Control.CURSOR_HSIZE
	if z in ["t", "b"]:
		return Control.CURSOR_VSIZE
	if z in ["lt", "rb", "tl", "br"]:
		return Control.CURSOR_FDIAGSIZE
	return Control.CURSOR_BDIAGSIZE


func _btn_at(p: Vector2) -> String:
	for k in _btn_rects:
		if (_btn_rects[k] as Rect2).grow(3.0).has_point(p):
			return k
	return ""


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			var b := _btn_at(ev.position)
			if b != "":
				match b:
					"lock":
						lock_toggled.emit(_name())
					"reset":
						reset_one.emit(_name())
					"max":
						maximize.emit(_name())
				_press_pos = Vector2(-1, -1)
				accept_event()
				return
			if ev.double_click and free_layout and not locked and not fixed and ev.position.y < _title_h() and _zone(ev.position) == "":
				_drag_mode = ""
				maximize.emit(_name())
				_press_pos = Vector2(-1, -1)
				accept_event()
				return
			_press_pos = ev.position
			if bar_layout and not free_layout and _zone(ev.position) == "b":
				_drag_mode = "barh"
				_bar_start_h = size.y
				_bar_from_y = get_global_mouse_position().y
				accept_event()
				return
			if free_layout and not locked and not fixed:
				var z := _zone(ev.position)
				if z != "":
					_drag_mode = "resize"
					_edges = z
				elif ev.position.y < _title_h():
					_drag_mode = "move"
				if _drag_mode != "":
					if _tween:
						_tween.kill()
					_drag_start_rect = Rect2(position, size)
					_drag_from = get_parent_control().get_local_mouse_position()
					_undo_sent = false
					move_to_front()
					accept_event()
		else:
			if _drag_mode == "barh":
				_drag_mode = ""
				bar_resize.emit(_bar_h(), true)
				_press_pos = Vector2(-1, -1)
				accept_event()
				return
			if _drag_mode != "":
				var moved := Rect2(position, size) != _drag_start_rect
				_drag_mode = ""
				_guides = []
				queue_redraw()
				if moved:
					_target = Rect2(position, size)
					free_changed.emit(_name(), _target)
					_press_pos = Vector2(-1, -1)
					accept_event()
					return
			# A click in the scene (not the title bar) opens the info card
			if _press_pos.x >= 0.0 and ev.position.distance_to(_press_pos) < 6.0 and _press_pos.y >= _title_h():
				inspect.emit(_who, _hit_at(ev.position))
				accept_event()
			_press_pos = Vector2(-1, -1)
	elif ev is InputEventMouseMotion:
		if _drag_mode == "barh":
			bar_resize.emit(_bar_h(), false)
			accept_event()
			return
		if _drag_mode != "":
			_drag_update()
			accept_event()
			return
		var bh := _btn_at(ev.position)
		if bh != _btn_hover:
			_btn_hover = bh
			queue_redraw()
		var z := _zone(ev.position)
		if bh != "":
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		elif z != "":
			mouse_default_cursor_shape = _zone_cursor(z)
		elif ev.position.y < _title_h():
			if free_layout:
				mouse_default_cursor_shape = Control.CURSOR_ARROW if locked or fixed else Control.CURSOR_MOVE
			else:
				mouse_default_cursor_shape = Control.CURSOR_DRAG
		else:
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _hit_at(ev.position) != "" else Control.CURSOR_ARROW


func _drag_update() -> void:
	var par := get_parent_control()
	var d := par.get_local_mouse_position() - _drag_from
	if not _undo_sent and d.length() >= 3.0:
		_undo_sent = true
		drag_started.emit()
	var W := maxf(canvas_w if canvas_w > 0.0 else par.size.x, MIN_SIZE.x)
	var s0 := _drag_start_rect
	var r := s0
	if _drag_mode == "move":
		r.position += d
	else:
		if "l" in _edges:
			r.position.x = minf(s0.position.x + d.x, s0.end.x - MIN_SIZE.x)
			r.size.x = s0.end.x - r.position.x
		if "r" in _edges:
			r.size.x = maxf(MIN_SIZE.x, s0.size.x + d.x)
		if "t" in _edges:
			r.position.y = minf(s0.position.y + d.y, s0.end.y - MIN_SIZE.y)
			r.size.y = s0.end.y - r.position.y
		if "b" in _edges:
			r.size.y = maxf(MIN_SIZE.y, s0.size.y + d.y)
	_guides = []
	var snap := str(Cfg.data.get("free_snap", "grid"))
	if snap != "off" and not Input.is_key_pressed(KEY_SHIFT):
		r = _snap(r, W, snap == "edges", par.size.y)
	# Stay on the page
	if _drag_mode == "move":
		r.position.x = clampf(r.position.x, 0.0, maxf(0.0, W - r.size.x))
		r.position.y = maxf(0.0, r.position.y)
	else:
		if r.position.x < 0.0:
			r.size.x += r.position.x
			r.position.x = 0.0
		if r.end.x > W:
			r.size.x = W - r.position.x
		if r.position.y < 0.0:
			r.size.y += r.position.y
			r.position.y = 0.0
	position = r.position
	size = r.size
	queue_redraw()


## Snap the moving edges to the page sides and the other rooms' edges (with or without a gap); else to an 8 px grid.
func _snap(r: Rect2, W: float, edges: bool, H: float) -> Rect2:
	if not edges:
		return _to_grid(r, W)
	var xs: Array = [0.0, W]
	var ys: Array = [0.0]
	if edges:
		for sib in get_parent().get_children():
			if sib == self or not (sib is Control) or not sib.visible:
				continue
			var sr := Rect2(sib.position, sib.size)
			xs.append_array([sr.position.x, sr.end.x, sr.end.x + GAP, sr.position.x - GAP])
			ys.append_array([sr.position.y, sr.end.y, sr.end.y + GAP, sr.position.y - GAP])
	var moving := _drag_mode == "move"
	# x: which of my vertical edges move
	var ex: Array = []
	if moving or "l" in _edges:
		ex.append(["l", r.position.x])
	if moving or "r" in _edges:
		ex.append(["r", r.end.x])
	var bx := _best(ex, xs if edges else [0.0, W])
	if not bx.is_empty():
		r = _apply_snap(r, bx[0], bx[1], true, moving)
		_guides.append([Vector2(bx[2], 0.0), Vector2(bx[2], maxf(H, r.end.y + 40.0))])
	elif ex.size() > 0:
		var e0: Array = ex[0]
		var g := roundf(float(e0[1]) / 8.0) * 8.0
		r = _apply_snap(r, e0[0], g - float(e0[1]), true, moving)
	var ey: Array = []
	if moving or "t" in _edges:
		ey.append(["t", r.position.y])
	if moving or "b" in _edges:
		ey.append(["b", r.end.y])
	var by := _best(ey, ys if edges else [0.0])
	if not by.is_empty():
		r = _apply_snap(r, by[0], by[1], false, moving)
		_guides.append([Vector2(0.0, by[2]), Vector2(W, by[2])])
	elif ey.size() > 0:
		var e1: Array = ey[0]
		var g2 := roundf(float(e1[1]) / 8.0) * 8.0
		r = _apply_snap(r, e1[0], g2 - float(e1[1]), false, moving)
	return r


## Snap: grid. Sides jump to 12 columns, heights to 20 px steps (or to a neighbour's bottom edge when that's close).
func _to_grid(r: Rect2, W: float) -> Rect2:
	var cw: float = preload("res://freelayout.gd").col_w(W, GAP)
	if _drag_mode == "move":
		r.position.x = clampf(roundf(r.position.x / cw) * cw, 0.0, maxf(0.0, W - r.size.x))
		_guides.append([Vector2(r.position.x, 0.0), Vector2(r.position.x, r.end.y + 40.0)])
		return r
	var least := ceilf((MIN_SIZE.x + GAP) / cw)
	if "l" in _edges:
		var to := r.end.x
		r.position.x = minf(roundf(r.position.x / cw), roundf((to + GAP) / cw) - least) * cw
		r.position.x = maxf(0.0, r.position.x)
		r.size.x = to - r.position.x
	if "r" in _edges:
		r.size.x = maxf(least, roundf((r.end.x + GAP) / cw) - roundf(r.position.x / cw)) * cw - GAP
		r.size.x = minf(r.size.x, W - r.position.x)
	if "t" in _edges or "b" in _edges:
		var want := maxf(MIN_SIZE.y, snappedf(r.size.y, 20.0))
		for sib in get_parent().get_children():
			if sib != self and sib is Control and sib.visible and absf(sib.position.y - r.position.y) < 2.0 and absf(sib.size.y - r.size.y) < 14.0:
				want = sib.size.y
				_guides.append([Vector2(0.0, r.position.y + want), Vector2(W, r.position.y + want)])
		if "t" in _edges:
			r.position.y = maxf(0.0, r.end.y - want)
		r.size.y = want
	return r


## The closest (edge, delta, target) within SNAP_PX, or [].
static func _best(edges: Array, targets: Array) -> Array:
	var best: Array = []
	var bd := SNAP_PX
	for e in edges:
		for tv in targets:
			var dd: float = float(tv) - float(e[1])
			if absf(dd) < bd:
				bd = absf(dd)
				best = [e[0], dd, float(tv)]
	return best


static func _apply_snap(r: Rect2, edge: String, dd: float, horizontal: bool, moving: bool) -> Rect2:
	if moving:
		if horizontal:
			r.position.x += dd
		else:
			r.position.y += dd
		return r
	match edge:
		"l":
			if r.size.x - dd >= MIN_SIZE.x:
				r.position.x += dd
				r.size.x -= dd
		"r":
			r.size.x = maxf(MIN_SIZE.x, r.size.x + dd)
		"t":
			if r.size.y - dd >= MIN_SIZE.y:
				r.position.y += dd
				r.size.y -= dd
		"b":
			r.size.y = maxf(MIN_SIZE.y, r.size.y + dd)
	return r


func _get_drag_data(at: Vector2) -> Variant:
	if free_layout or at.y >= _title_h():
		return null
	var ghost := Label.new()
	ghost.text = "  " + _name()
	ghost.add_theme_font_size_override("font_size", _fs(16))
	ghost.add_theme_color_override("font_color", GOLD)
	set_drag_preview(ghost)
	return {"room": _name()}


func _can_drop_data(_at: Vector2, d: Variant) -> bool:
	var ok: bool = not free_layout and d is Dictionary and d.has("room") and d["room"] != _name()
	if ok != _drop_hover:
		_drop_hover = ok
		queue_redraw()
	return ok


func _drop_data(_at: Vector2, d: Variant) -> void:
	_drop_hover = false
	var to := _name()
	if d["room"] != to:
		swap_rooms.emit(d["room"], to)


# ---------- room chrome: title band, title buttons, drag feedback ----------

## Title buttons in the free layout: pin always shows on a locked room; the rest show on hover.
func _draw_title_buttons(right: float, title_fs: int) -> float:
	_btn_rects = {}
	if not free_layout:
		return right
	var bs := clampf(float(title_fs) * 1.05, 16.0, 30.0)
	var y := 6.0 + (float(title_fs) + 12.0 - bs) * 0.5
	var keys: Array = []
	if fixed:
		pass
	elif _hover or _drag_mode != "":
		keys = ["lock"] if locked else ["max", "reset", "lock"]
	elif locked:
		keys = ["lock"]
	var x := right
	for k in keys:
		x -= bs + 6.0
		var r := Rect2(x, y, bs, bs)
		_btn_rects[k] = r
		var hot: bool = _btn_hover == k
		draw_rect(r, Color(1, 1, 1, 0.16 if hot else 0.06), true)
		var c := GOLD if (k == "lock" and locked) else Color(1, 1, 1, 0.95 if hot else 0.6)
		var cx := r.get_center()
		var u := bs / 16.0
		match k:
			"lock":
				draw_rect(Rect2(cx + Vector2(-5, -1) * u, Vector2(10, 7.5) * u), c, true)
				if locked:
					draw_arc(cx + Vector2(0, -1) * u, 3.4 * u, PI, TAU, 10, c, 1.6 * u)
				else:
					draw_arc(cx + Vector2(2.5, -2) * u, 3.4 * u, PI * 1.05, PI * 1.85, 10, c, 1.6 * u)
			"reset":
				draw_arc(cx, 4.6 * u, PI * 0.35, PI * 1.85, 16, c, 1.6 * u)
				var tip := cx + Vector2(cos(PI * 1.85), sin(PI * 1.85)) * 4.6 * u
				draw_colored_polygon(PackedVector2Array([tip + Vector2(-3.5, -1.5) * u, tip + Vector2(2.0, -3.5) * u, tip + Vector2(1.5, 2.5) * u]), c)
			"max":
				draw_rect(Rect2(cx - Vector2(5, 4) * u, Vector2(10, 8) * u), c, false, 1.4 * u)
				draw_rect(Rect2(cx - Vector2(5, 4) * u, Vector2(10, 2.2) * u), c, true)
	return x


## Drawn last: guides while snapping, the size while resizing, a highlight when a swap would land here.
func _draw_drag_feedback(w: float, h: float) -> void:
	if _drop_hover:
		draw_rect(Rect2(2, 2, w - 4, h - 4), GOLD, false, 3.0)
		draw_rect(Rect2(3, 3, w - 6, h - 6), Color(GOLD, 0.08), true)
		draw_string(font, Vector2(0, h * 0.5), "Swap here", HORIZONTAL_ALIGNMENT_CENTER, w, _fs(16), GOLD)
	if _drag_mode == "":
		if free_layout and not locked and not fixed and _hover:
			for i in 3:
				var o := 6.0 + i * 5.0
				draw_line(Vector2(w - o, h - 4), Vector2(w - 4, h - o), Color(1, 1, 1, 0.5), 1.5)
		return
	draw_rect(Rect2(2, 2, w - 4, h - 4), GOLD, false, 2.5)
	for g in _guides:
		var a: Vector2 = g[0] - position
		var b: Vector2 = g[1] - position
		draw_dashed_line(a, b, Color("5FD3FF"), 1.5, 6.0)
	if _drag_mode == "resize":
		var txt := "%d × %d" % [int(size.x), int(size.y)]
		var fz := _fs(14)
		var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fz).x + 20.0
		var box := Rect2((w - tw) * 0.5, (h - fz - 14.0) * 0.5, tw, fz + 14.0)
		draw_rect(box, Color(0, 0, 0, 0.75), true)
		draw_string(font, Vector2(box.position.x, box.position.y + fz + 3.0), txt, HORIZONTAL_ALIGNMENT_CENTER, tw, fz, Color.WHITE)


## What a click at p lands on: a hero, the monster, or "" for the room itself.
func _hit_at(p: Vector2) -> String:
	for k in ["replay", "kite", "summoner", "abe", "mage", "stranger"] + _hit_rects.keys().filter(func(x): return str(x).begins_with("s:")) + ["monster"]:
		if _hit_rects.has(k) and (_hit_rects[k] as Rect2).has_point(p):
			return k
	return ""


## Wide rooms: the tab's latest moves, newest first, in the hero's color.
## The after-battle report beside a resting party: what the last fight cost.
func _draw_report(r: Rect2, _now: float) -> void:
	if r.size.x < 230.0 or r.size.y < 118.0:
		_report_text(r)   # too small for pictures: the plain list
		return
	var graded := bool(Cfg.data.get("battle_grade", true))
	var f1 := _fs(14)
	var f2 := _fs(11)
	# Who fell, and the verdict
	var pic := clampf(r.size.y * 0.26, 40.0, 64.0)
	if not data.has("replay") and str(report.get("ai", "claude")) == "claude" and BattleLog.num(report.get("calls")) > 1.0:
		_hit_rects["replay"] = Rect2(r.position + _shake_off, Vector2(r.size.x, pic + 12.0))
	draw_rect(Rect2(r.position, Vector2(r.size.x, pic + 12.0)), Color(Look.col("panel_alt"), 0.75), true)
	draw_rect(Rect2(r.position, Vector2(3, pic + 12.0)), GOLD, true)
	var x := r.position.x + 12.0
	var foe := str(report.get("monster", ""))
	var face := _foe_face(Monsters.art_of(foe))
	if face:
		draw_texture_rect(face, Rect2(x, r.position.y + 6.0, pic, pic), false)
		x += pic + 10.0
	var right := r.end.x - 10.0
	if graded:
		var g := BattleLog.grade(report)
		var rad := pic * 0.46
		var gc: Color = {"S": GOLD, "A": Look.col("good"), "B": Look.col("teal"), "C": Look.col("warn")}.get(g[0], RED)
		var c := Vector2(right - rad, r.position.y + 6.0 + pic * 0.5)
		draw_set_transform(_shake_off + c)
		draw_circle(Vector2.ZERO, rad, Color(gc, 0.18))
		draw_arc(Vector2.ZERO, rad, 0, TAU, 40, gc, 3.0, true)
		draw_arc(Vector2.ZERO, rad - 5.0, 0, TAU, 40, Color(gc, 0.5), 1.0, true)
		var gs := int(rad * 1.25)
		var hf := Cfg.bold_font()   # some themes' heading fonts turn an A into a puzzle at this size
		var gw := hf.get_string_size(g[0], HORIZONTAL_ALIGNMENT_LEFT, -1, gs).x
		draw_string(hf, Vector2(-gw * 0.5, (hf.get_ascent(gs) - hf.get_descent(gs)) * 0.5), g[0], HORIZONTAL_ALIGNMENT_LEFT, -1, gs, gc.lightened(0.2))
		draw_set_transform(_shake_off)
		right = c.x - rad - 10.0
		draw_string(font, Vector2(x, r.position.y + 6.0 + pic * 0.5 + float(f2) + 9.0), _ellipsis(font, "“%s”" % str(g[1]).trim_suffix("."), right - x, f2), HORIZONTAL_ALIGNMENT_LEFT, -1, f2, gc.lightened(0.35))
	var ms := float(report.get("end", 0.0)) - float(report.get("start", 0.0))
	draw_string(font, Vector2(x, r.position.y + 6.0 + pic * 0.5 - 2.0 - (0.0 if graded else -8.0)), _ellipsis(font, "%s  ·  %s" % [foe if foe != "" else "Fight over", _wait_text(ms) if ms >= 60000.0 else "under a minute"], right - x, f1), HORIZONTAL_ALIGNMENT_LEFT, -1, f1, TEXT)
	# What it cost: a tile each, the part this fight used in a bright colour
	var tiles: Array = []
	var fresh := BattleLog.fresh(report)
	var usual := BattleLog.num(report.get("usual"))
	tiles.append(["TOKENS", BattleLog.tok(fresh), clampf(fresh / (usual * 2.0), 0.0, 1.0) if usual > 0.0 else -1.0, 0.0, GOLD, 0.5 if usual > 0.0 else -1.0])
	var ap := "≈ " if report.get("with") is Array and not (report["with"] as Array).is_empty() else ""
	if BattleLog.num(report.get("mp"), -1.0) >= 0.0:
		var left := BattleLog.num(report.get("mp_left"), -1.0)
		tiles.append(["MP USED", BattleLog._about(float(report["mp"]), ap), (left + float(report["mp"])) / 100.0 if left >= 0.0 else float(report["mp"]) / 100.0, maxf(0.0, left) / 100.0, Look.col("accent"), -1.0])
	if BattleLog.num(report.get("wk"), -1.0) >= 0.0:
		tiles.append(["WEEK USED", BattleLog._about(float(report["wk"]), ap), clampf(float(report["wk"]) / 100.0, 0.0, 1.0), 0.0, PURPLE, -1.0])
	if BattleLog.num(report.get("hp0"), -1.0) >= 0.0 and BattleLog.num(report.get("hp1"), -1.0) >= 0.0:
		tiles.append(["HP", "%d → %d%%" % [int(report["hp0"]), int(report["hp1"])], float(report["hp0"]) / 100.0, float(report["hp1"]) / 100.0, RingDraw.hp_color(float(report["hp1"])), -1.0])
	var y := r.position.y + pic + 20.0
	var th := float(f1 + f2) + 21.0
	var per := tiles.size() if r.size.x >= 118.0 * _rs * Cfg.scale() * tiles.size() else 2
	if per < tiles.size() and y + ceilf(float(tiles.size()) / per) * (th + 6.0) > r.end.y + 8.0:
		per = tiles.size()   # no room for a second row: all of them on one
	var tw := (r.size.x - 6.0 * (per - 1)) / per
	for i in tiles.size():
		var T: Array = tiles[i]
		var tr := Rect2(r.position.x + (i % per) * (tw + 6.0), y + floori(float(i) / per) * (th + 6.0), tw, th)
		if tr.end.y > r.end.y + 2.0:
			break
		draw_rect(tr, Color(Look.col("panel_alt"), 0.55), true)
		var slim := font.get_string_size("WEEK USED", HORIZONTAL_ALIGNMENT_LEFT, -1, f2).x > tw - 12.0   # short words before cut ones
		var fv := f2 + 1 if slim else f1
		draw_string(font, tr.position + Vector2(8, 4.0 + f2), {"TOKENS": "TOK", "MP USED": "MP", "WEEK USED": "WK"}.get(T[0], T[0]) if slim else str(T[0]), HORIZONTAL_ALIGNMENT_LEFT, tw - 12.0, f2, Look.dim())
		draw_string(Cfg.bold_font(), tr.position + Vector2(8, 7.0 + f2 + f1), _ellipsis(Cfg.bold_font(), str(T[1]).replace(" → ", "→") if slim else str(T[1]), tw - 10.0, fv), HORIZONTAL_ALIGNMENT_LEFT, -1, fv, (T[4] as Color).lightened(0.25))
		var br := Rect2(tr.position.x + 8.0, tr.end.y - 7.0, tw - 16.0, 4.0)
		if float(T[2]) >= 0.0:
			draw_rect(br, Color(1, 1, 1, 0.08), true)
			draw_rect(Rect2(br.position, Vector2(br.size.x * clampf(float(T[2]), 0.0, 1.0), 4.0)), RED if float(T[3]) > 0.0 else T[4], true)
			draw_rect(Rect2(br.position, Vector2(br.size.x * clampf(float(T[3]), 0.0, 1.0), 4.0)), T[4], true)
			if float(T[5]) >= 0.0:   # the notch: what this tab's fights usually cost
				draw_rect(Rect2(br.position.x + br.size.x * float(T[5]) - 1.0, br.position.y - 3.0, 2.0, 10.0), TEXT, true)
	y += ceilf(float(tiles.size()) / per) * (th + 6.0) + float(f2) + 2.0
	if _hit_rects.has("replay") and y <= r.end.y:
		draw_string(font, Vector2(r.position.x + 4.0, y), _ellipsis(font, "▶ Click the report to watch this fight again", r.size.x - 8.0, f2), HORIZONTAL_ALIGNMENT_LEFT, -1, f2, Look.col("accent").lightened(0.2))
		y += float(f2) + 5.0
	# The small print, one thought a line while there's room
	for row in BattleLog.rows(report, false):
		if row[0] != "" and row[0] != "Re-read" or str(row[1]).contains(" written"):
			continue
		if y > r.end.y:
			break
		draw_string(font, Vector2(r.position.x + 4.0, y), _ellipsis(font, ("Re-read " if row[0] != "" else "") + str(row[1]), r.size.x - 8.0, f2), HORIZONTAL_ALIGNMENT_LEFT, -1, f2, Look.dim())
		y += float(f2) + 5.0


static var _foe_faces := {}


static func _foe_face(art: String) -> Texture2D:
	if art != "" and not _foe_faces.has(art):
		var img := Look.load_image("res://sprites/tonzoffun/portraits/%s-portrait.png" % art)
		_foe_faces[art] = ImageTexture.create_from_image(img) if img else null
	return _foe_faces.get(art)


func _report_text(r: Rect2) -> void:
	var fsz := _fs(13)
	var lh := float(fsz) + 6.0
	var y := r.position.y + lh
	var title := "AFTER-BATTLE REPORT"
	draw_string(font, Vector2(r.position.x, y), _ellipsis(font, title, r.size.x, _fs(11)), HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(11), GOLD)
	y += lh
	var foe := str(report.get("monster", ""))
	if foe != "":
		draw_string(font, Vector2(r.position.x, y), _ellipsis(font, "%s defeated in %s" % [foe, _wait_text(float(report.get("end", 0.0)) - float(report.get("start", 0.0))) if float(report.get("end", 0.0)) - float(report.get("start", 0.0)) >= 60000.0 else "under a minute"], r.size.x, fsz), HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(1, 1, 1, 0.75))
		y += lh
	var rows: Array = BattleLog.rows(report, bool(Cfg.data.get("battle_grade", true)))
	# Labels in one column, values in the next; the small print goes when there isn't room for it
	var lw := 0.0
	for row in rows:
		lw = maxf(lw, font.get_string_size(str(row[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x)
	var fits := int((r.end.y - y) / lh) + 1
	if rows.size() > fits:
		rows = rows.filter(func(x): return str(x[0]) != "")
	if rows.size() > fits:
		rows = rows.filter(func(x): return str(x[0]) != "Re-read")   # HP matters more than cached re-reading
	for row in rows:
		if y > r.end.y:
			break
		var dimmed: bool = row[2] == "dim"
		draw_string(font, Vector2(r.position.x, y), str(row[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Look.dim())
		draw_string(font, Vector2(r.position.x + lw + 14.0, y), _ellipsis(font, str(row[1]), r.size.x - lw - 14.0, fsz), HORIZONTAL_ALIGNMENT_LEFT, -1, fsz,
			GOLD if row[2] == "gold" else (Look.dim() if dimmed else TEXT))
		y += lh


func _draw_info(r: Rect2, events: Array, now: float) -> void:
	var fsz := _fs(13)
	var lh := float(fsz) + 6.0
	var y := r.position.y + lh
	draw_string(font, Vector2(r.position.x, y), "LATEST", HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(11), GOLD)
	y += lh
	var names := Look.hero_names()
	for i in range(events.size() - 1, -1, -1):
		if y > r.end.y:
			break
		var ev: Dictionary = events[i]
		var kind: String = ev.get("kind", "")
		var line := ""
		var c := Color(1, 1, 1, 0.85)
		match kind:
			"tool", "test", "hit":
				if str(ev.get("text", "")) == "":
					continue   # a name with nothing after it says nothing
				var who := _actor(str(ev.get("by", "lead")))
				line = "%s: %s" % [names.get(who, "Claude"), str(ev.get("text", ""))]
				c = RED if RingDraw.is_hit(ev) else HERO_COL.get(who, Color.WHITE)
			"prompt":
				line = "You sent a message"
				c = GOLD
			"turn":
				line = str(ev.get("text", "Reply done"))
				c = GOLD
			"summon", "return", "fell":
				line = "Summon: " + str(ev.get("text", ""))
				c = PURPLE
			_:
				continue
		var age := (now - float(ev.get("at", 0))) / 1000.0
		if age > 1.5:
			c = c * Color(1, 1, 1, 0.7)
		draw_string(font, Vector2(r.position.x, y), _ellipsis(font, line, r.size.x, fsz), HORIZONTAL_ALIGNMENT_LEFT, r.size.x, fsz, c)
		y += lh
