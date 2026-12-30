extends "res://room.gd"
## The battle room with real 3D figures (2026-12-28; Settings > Battle view, off by default). It IS a battle room: the data,
## the pacing, HP, limits, names, ring, "!", banners, footer and clicks come from room.gd. Only the scene in the middle is
## swapped: figures on a small stage (stage3d.gd), text over it at full resolution.
##
## `live` = this room has a stage. main.gd gives one to every fight and camp in view, up to eight; the others draw as Classic.
## What a step looks like: read = an arrow, edit = runs in and strikes, shell = a spell, passed test = healing,
## error = the foe hits the party (three quick ones knock somebody down), summon = a helper walks in and leaves again.

const Stage := preload("res://realm/stage3d.gd")
const Actor := preload("res://realm/actor.gd")
const Models := preload("res://realm/models.gd")
const Fx := preload("res://realm/fx3d.gd")
const Wardrobe := preload("res://realm/wardrobe.gd")

const HOMES := {"kite": Vector3(-1.5, 0, 0.35), "abe": Vector3(-3.0, 0, 1.1), "stranger": Vector3(-3.9, 0, -0.85), "mage": Vector3(-2.3, 0, -1.6), "summoner": Vector3(-4.7, 0, 0.45),
	"s:wildcard": Vector3(-0.3, 0, -2.9)}   # its cart reaches 1.2 m back: a place of its own
const GUESTS := [Vector3(-4.6, 0, -2.0), Vector3(-5.8, 0, -0.8), Vector3(-3.3, 0, -2.9), Vector3(-5.9, 0, 1.2), Vector3(-1.2, 0, -2.7)]   # behind the heroes, never in front
const SEATS := [Vector3(-1.33, 0, -0.19), Vector3(1.33, 0, -0.19), Vector3(-0.81, 0, -1.2), Vector3(0.81, 0, -1.2), Vector3(-2.75, 0, 0.75), Vector3(1.75, 0, 1.35), Vector3(-1.75, 0, 1.6), Vector3(-2.5, 0, -0.9)]   # inside the logs, then round them
const FOE := Vector3(2.5, 0, 0)
const OUTSIDE := Vector3(-9.0, 0, 0.6)
const LATE := 1500.0            # ms: an older step is history, it isn't acted out any more
const CAMP_AT := 2.7            # seconds after the last step until the party is at camp
const FADE := 0.28

var live := false:
	set(v):
		if v == live:
			return   # main.gd says it five times a second
		live = v
		if not v:
			_close()
		queue_redraw()
var stage: Stage
var fx: Fx
signal to_town()                # the little button at camp; main.gd opens the town

var cover: Control               # something that hides the whole page when it shows (the replay): no need to draw under it
var town_open := false          # there is a town to go to
var turned := false             # you moved the camera: it stays where you put it

var _cast := {}                 # slot -> Actor
var _acts := {}                 # slot -> [{kind, ev}], the first one is playing
var _going := {}                # slot -> {t, step, ...} of the act that plays
var _leaving: Array = []        # actors on their way out
var _down := {}                 # slot -> seconds left on the ground
var _foe: Actor
var _foe_key := ""
var _foe_back := {}             # its leap home: {from, t}
var _foe_hits: Array = []       # blows the foe still has to land: {ev, t}
var _told := {}                 # steps already acted out
var _of := ""                   # the tab this stage plays
var _place := ""                # "field" or "camp"
var _places := {}
var _fire: OmniLight3D
var _fade := 0.0                # > 0: the cut between two places
var _next_place := ""
var _hold := 0.0                # a blow landed: everything stands still for a moment
var _area := Rect2()            # where the scene is in this room
var _framed := []
var _home_btn := Rect2()
var _wave_t := 0.0
var off_view := false     # scrolled out of the page: the stage sleeps
var _town_btn := Rect2()


# ---------- the stage ----------

func _open() -> void:
	stage = Stage.new()
	stage.paint_self = false
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stage)
	fx = Fx.new()
	stage.world.add_child(fx)
	_of = ""


func _close() -> void:
	if stage:
		stage.queue_free()
	stage = null
	fx = null
	_fire = null
	_places = {}
	_sway = []
	_forget()


func _forget() -> void:
	for a in _cast.values() + _leaving + [_foe, _cook]:
		if a != null and is_instance_valid(a):
			(a as Node).queue_free()
	if fx:
		fx.clear()
	_cast = {}
	_acts = {}
	_going = {}
	_leaving = []
	_down = {}
	_foe = null
	_cook = null
	_foe_key = ""
	_foe_hits = []
	_veiled = {}
	_told = {}
	_place = ""
	_next_place = ""
	_fade = 0.0
	_framed = []


## Takes over from the room that stood here, so changing the view in the middle of a fight loses nothing.
func adopt(old: Control) -> void:
	for p in old.get_property_list():
		var n := str(p["name"])
		if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and n in self and not n in ["stage", "fx", "live", "_tween"] and not n in OWN:
			set(n, old.get(n))

const OWN := ["turned", "_cast", "_acts", "_going", "_leaving", "_down", "_foe", "_foe_key", "_foe_hits", "_foe_back", "_veiled", "_told", "_of", "_place", "_places", "_fade", "_next_place", "_hold", "_area", "_framed", "_home_btn", "_wave_t", "_fire", "_town_btn", "town_open", "cover", "off_view", "_undrawn", "_sway", "_swayed"]


func apply_cfg() -> void:
	super()
	if stage:
		stage.refit()
		_forget()   # other heroes, other clothes, other theme: cast the scene again
		_of = ""


func _calm() -> bool:
	return bool(Cfg.data.get("calm", false))


## Seconds between two drawings of this room. room.gd draws a busy room on every frame, and that drawing (panel, letters, ring, sprites)
## is most of what the Battles page costs, 3D or not (measured 2026-12-30). So: no more often than something in it can change.
func _gap() -> float:
	if off_view or (cover != null and cover.visible):
		return 1.0
	if _drag_mode != "" or _hover or t < _navi_until or not Cfg.potion.is_empty() or (_tween and _tween.is_running()):
		return 0.0
	var rest := 0.0 if Stage.resting() >= 30.0 else 1.0 / Stage.resting()
	match _mode():
		"hp":   # a circle and words; the "!" bounces
			return 0.1 if float(data.get("needsAt", 0.0)) > 0.0 else 0.5
		"camp":
			var turn := _latest(data.get("events", []), ["turn"], _now_ms())
			return 0.0 if not turn.is_empty() and float(turn["age"]) < DRAIN_S + 3.0 else 0.1
	return rest


var _undrawn := 0.0


func _process(delta: float) -> void:
	_undrawn += delta
	var was := _since_draw
	var early := not still and (_undrawn < _gap() - 0.004 if not (live and stage and stage.awake) else not stage.due_in(delta))   # letters move together with the picture
	if early:
		_since_draw = -1000.0
	super(delta)
	if early:
		_since_draw = was + delta
	elif _since_draw == 0.0:
		_undrawn = 0.0
	if not live or still:
		return
	if stage == null:
		_open()
	stage.sleep(off_view or _mode() == "hp" or data.is_empty() or (cover != null and cover.visible))
	if stage.awake:
		_tick(minf(delta, 0.1))
		_swayed += delta
		if stage.due_in(delta):
			for ap in _sway:
				if is_instance_valid(ap):
					ap.advance(_swayed)
			_swayed = 0.0


func _tick(delta: float) -> void:
	if _hold > 0.0:   # hit stop
		_hold -= delta
		stage.world.process_mode = Node.PROCESS_MODE_DISABLED if _hold > 0.0 else Node.PROCESS_MODE_INHERIT
		if _hold > 0.0:
			return
	var fresh := _of != _who
	if fresh:
		_forget()
		_of = _who
	var now := _now_ms()
	var events: Array = data.get("events", [])
	var fighting := _mode() == "battle"
	var turn := _latest(events, ["turn"], now)
	var since: float = turn["age"] if not turn.is_empty() else 99.0
	var want := "field" if fighting or since < CAMP_AT else "camp"
	if _place == "" or fresh:
		_set_place(want, true)
	elif want != _place and _next_place == "":
		_next_place = want
		_fade = FADE * 2.0
	if _fade > 0.0:
		_fade -= delta
		if _next_place != "" and (_fade <= FADE or _calm()):
			_set_place(_next_place, false)
			_next_place = ""
	if _place == "field":
		_sync_party(fresh)
		_sync_foe(fighting, events, now)
		_hear(events, now, fighting)
		for k in _acts.keys():
			_act(k, delta)
		_foe_blows(delta)
		_lying(delta)
		if not fighting:
			_after(since)
	_guests_leave()
	_idle_life(delta)
	_camera()
	_see_through(delta)


## Every step the feed names is acted out once: when it is fresh. Old ones (a restart in the middle of a fight, a long
## pause) are only ticked off.
func _hear(events: Array, now: float, fighting: bool) -> void:
	var keep := {}
	for ev in events:
		if not ev is Dictionary:
			continue
		var key := "%s|%s|%s" % [str(ev.get("at", 0)), ev.get("kind", ""), ev.get("text", "")]
		keep[key] = true
		if _told.has(key):
			continue
		var age := now - float(ev.get("at", 0))
		if age < 0.0:
			keep.erase(key)
			continue   # its turn comes
		_told[key] = true
		if age <= LATE and fighting:
			_step(ev)
	for key in _told.keys():
		if not keep.has(key):
			_told.erase(key)


## Which worker does this step, in this room.
func _doer(ev: Dictionary) -> String:
	var by := _actor(str(ev.get("by", "lead")))
	return by if by == "lead" or _cast.has(by) else ("kite" if _cast.has("kite") else "lead")


func _step(ev: Dictionary) -> void:
	var kind := str(ev.get("kind", ""))
	if RingDraw.is_hit(ev):
		if _foe_hits.size() < 4:
			_foe_hits.append({"ev": ev, "t": -1.0})
		return
	var by := str(ev.get("by", "lead"))
	var who := _doer(ev)
	var move := ""
	match kind:
		"tool":
			move = {"stranger": "arrow", "kite": "strike", "mage": "spell", "summoner": "spell", "abe": "spell"}.get(by, "strike" if who == "kite" else "spell")   # somebody we don't know: whoever stands in for them
		"test":
			move = "heal"
		"summon":
			move = "call"
			who = "summoner" if _cast.has("summoner") else who
		"fell":
			_say("%s knocked out" % str(ev.get("text", "?")), Color(0.8, 0.8, 0.86))
			return
	if move == "":
		return
	if who == "lead":   # Claude's own steps have no figure: the bolt comes from above
		_bolt_from_sky()
		return
	var q: Array = _acts.get_or_add(who, [])
	if q.size() >= 3:   # a burst: the newest steps count, the rest show as numbers
		_number(false)
		q.remove_at(1)
	q.append({"kind": move, "by": by})


# ---------- the cast ----------

func _home(slot: String) -> Vector3:
	if HOMES.has(slot):
		if slot == "kite" and _party.size() == 1:
			return Vector3(-1.9, 0, 0.2)
		return HOMES[slot]
	var g := _party.filter(func(k): return not HOMES.has(k))
	var i := maxi(0, g.find(slot))
	return GUESTS[i % GUESTS.size()] + Vector3(-0.9, 0, 0.3) * floorf(float(i) / GUESTS.size())


func _figure(slot: String) -> String:
	if slot.begins_with("s:"):
		return slot
	var pick := Look.hero_pick(slot)
	return pick if pick != "" else slot


func _enter(slot: String) -> Actor:
	var a: Actor = Actor.new()
	stage.world.add_child(a)
	a.setup(_figure(slot))
	a.pace = stage
	if a.kind == "model":
		Wardrobe.fit(a, a.id)
	_cast[slot] = a
	return a


func _sync_party(fresh: bool) -> void:
	var on: bool = Cfg.data.get("sprites", true)
	var want: Array = _party if on else []
	for slot in _cast.keys():
		if not slot in want:
			var a: Actor = _cast[slot]
			_cast.erase(slot)
			_acts.erase(slot)
			_going.erase(slot)
			_down.erase(slot)
			if on:
				_leaving.append(a)
				a.set_meta("t", 0.0)
				a.loop("idle")
				a.play("wave")
			else:
				a.queue_free()
	for slot in want:
		if _cast.has(slot):
			continue
		var a := _enter(slot)
		a.loop("ready")
		var spot := _home(slot)
		if fresh or not is_visible_in_tree():
			a.put(spot)
			a.face(a.global_position + Vector3(1, 0, 0), true)
		else:   # a helper, or a hero whose first job this is: in from the side
			var row := _cast.values().filter(func(x): return x != a and x.walking and x.position.x < -6.0).size()   # several at once: one behind the other, not inside each other
			a.put(Vector3(OUTSIDE.x - 1.2 * row, 0, spot.z - (1.0 if slot == "s:wildcard" else 0.0)))   # its cart rolls past behind the others
			a.walk_to(spot, 0.9 + 0.14 * row)
			if str(slot).begins_with("s:"):
				fx.ring(spot, PURPLE, 0.9)


var _cook: Actor


func _guests_leave() -> void:
	for a in _leaving.duplicate():
		if a.anim == "wave" and a.busy():
			continue
		if not a.has_meta("out"):
			a.set_meta("out", true)
			a.walk_to(Vector3(OUTSIDE.x - 1.0, 0, a.position.z), 1.1)
		elif not a.walking:
			_leaving.erase(a)
			a.queue_free()


func _species() -> Dictionary:
	var m: Dictionary = Monsters.for_prompt(quest, quest_name, str(data.get("size", "solo")))
	var skins: Variant = Cfg.data.get("mon_skin", {})
	var worn: Variant = (skins as Dictionary).get(str(data.get("size", "solo"))) if skins is Dictionary else null
	if worn is String and worn != "" and str(m.get("art", "")) != "" and not _mon_sheet(worn).is_empty():
		m = m.duplicate()
		m["art"] = worn
	return m


static var _warm := false


func _sync_foe(fighting: bool, events: Array, now: float) -> void:
	if not Cfg.data.get("monster", true):
		if _foe:
			_foe.queue_free()
			_foe = null
			_foe_key = ""
		return
	if not fighting and (_foe_key != "" or float(_latest(events, ["turn"], now).get("age", 99.0)) > 1.0):
		return   # a room that opens on the last blow still shows the foe fall
	var turn: Dictionary = data.get("turn", {}) if data.get("turn") is Dictionary else {}
	var m := _species()
	var key := "%s|%s|%s|%s" % [_who, str(turn.get("startedAt", "")) if not data.has("replay") else "", m["name"], str(data.get("size", "solo"))]
	if key == _foe_key:
		return
	var first := _foe_key == ""
	_foe_key = key
	_foe_hits = []
	if _foe:
		fx.shatter(_foe.position, _foe.tall * _foe.scale.y, m["color"], 14)
		_foe.queue_free()
	_foe = Actor.new()
	stage.world.add_child(_foe)
	var fight := str(data.get("size", "solo"))
	_foe.setup(_foe_model(m, fight))
	_foe.pace = stage
	var high: float = {"solo": 1.75, "party": 2.15, "boss": 2.9}.get(fight, 1.75)
	_foe.scale = Vector3.ONE * clampf(high / maxf(0.2, _foe.tall), 0.6, 2.2)
	_foe.put(FOE)
	if stage._day and not _warm:   # OpenGL builds a program when it first draws with it, up to a second each: all of them now, while the scene opens, not at the first blow
		_warm = true
		_foe.fade_to(0.0, 0.06)
		_foe.flash(Color.WHITE, 0.15, 0.01)
		fx.column(FOE, Color.WHITE, 0.02, 0.1)
		fx.shot("bolt", FOE, FOE + Vector3(0.1, 0, 0), Color.WHITE, 0.1)
	var yaw := deg_to_rad(Models.num(_foe.key, "stands", -60.0))   # a little towards the camera: the face counts
	_foe.face(FOE + Vector3(sin(yaw), 0, cos(yaw)), true)
	var began := _latest(events, ["prompt"], now)
	if not first or (not began.is_empty() and float(began["age"]) < 2.0):
		_foe.play("spawn")
		if Cfg.data.get("spawn_fx", true):
			fx.ring(FOE, m["color"], 1.6, 0.8, true)


## Whose model stands there. With Classic character art a monster has a name and a colour but no sheet (it was drawn by hand, "Byte Beetle"):
## there one of our own of that size stands in, always the same one for that name. It used to be a capsule.
static func _foe_model(m: Dictionary, fight: String) -> String:
	if str(m.get("art", "")) != "":
		return str(m["art"])
	var pool: Array = Monsters.ORIGINALS.get(fight, Monsters.ORIGINALS["solo"])
	return str(pool[Monsters._pick(str(m.get("name", "")), pool.size())][0])


func _reach() -> Vector3:
	var gap := (_foe.wide * _foe.scale.x if _foe else 0.6) + 0.75
	return FOE + Vector3(-gap, 0, 0.25)


func _heart() -> Vector3:
	return _foe.position + Vector3(-0.15, _foe.tall * _foe.scale.y * 0.5, 0.2) if _foe else FOE + Vector3(0, 0.8, 0)


# ---------- what they do ----------

## One figure's queue. The first act plays; when more wait it goes faster.
func _act(slot: String, delta: float) -> void:
	var q: Array = _acts[slot]
	if q.is_empty() or not _cast.has(slot) or _down.has(slot):
		return
	var a: Actor = _cast[slot]
	var rate := 1.0 + 0.35 * (q.size() - 1)
	if not _going.has(slot):
		if a.walking and a.position.distance_to(_home(slot)) > 0.6:
			return   # still on the way in
		_going[slot] = {"t": 0.0, "step": "go" if q[0]["kind"] == "strike" else "do", "rate": rate}
		if q[0]["kind"] == "strike":
			a.walk_to(_reach() + Vector3(0, 0, 0.35 if slot != "kite" else 0.0), 0.34 / rate)
		else:
			a.face(_heart())
	var g: Dictionary = _going[slot]
	g["t"] += delta
	var kind := str(q[0]["kind"])
	match str(g["step"]):
		"go":
			if not a.walking or g["t"] > 0.8:
				a.face(_heart())
				g["step"] = "do"
				g["t"] = 0.0
		"do":
			var move: String = {"arrow": "shoot", "strike": "slash", "spell": "cast", "heal": "heal", "call": "cast"}[kind]
			if move == "shoot" and a.has_move("shoot_cannon") and str(a.held.get("L", "")) != "bow":
				move = "shoot_cannon"   # Ping's own weapon
			if not g.has("len"):
				g["len"] = a.play(move, rate)
				g["at"] = a.lands_in(move, rate)
				if kind in ["spell", "call"]:
					fx.ring(a.position, HERO_COL.get(q[0]["by"], PURPLE), 0.8, 0.5, true)
			if g["t"] >= g["at"] and not g.has("landed"):
				g["landed"] = true
				_land(slot, a, kind, str(q[0]["by"]))
			if g["t"] >= minf(g["len"], g["at"] + 0.4):
				var more: bool = q.size() > 1 and q[1]["kind"] == "strike"
				if kind == "strike" and not more:
					g["step"] = "back"
					g["t"] = 0.0
					a.walk_to(_home(slot), 0.42 / rate)
				else:
					q.pop_front()
					_going.erase(slot)
		"back":
			if not a.walking or g["t"] > 0.9:
				a.face(a.global_position + Vector3(1, 0, 0))
				q.pop_front()
				_going.erase(slot)


func _land(_slot: String, a: Actor, kind: String, by: String) -> void:
	var hand: Vector3 = a.position + Vector3(0.45, a.tall * 0.6, 0.1)
	var col: Color = HERO_COL.get(by, GOLD)
	match kind:
		"arrow":
			fx.shot("bolt" if a.anim == "shoot_cannon" else "arrow", hand, _heart(), col, 0.27, _struck.bind(false, col))
			if a.anim == "shoot_cannon" and not _calm():
				fx.star(hand + Vector3(0.2, 0, 0), Color("ffd27a"), 0.55, 0.1)
		"strike":
			_struck(true, Color("ffe9b0"))
		"spell":
			fx.shot("bolt", hand + Vector3(0, 0.35, 0), _heart(), col, 0.22, _struck.bind(false, col))
		"heal":
			for k in _cast:
				fx.column(_cast[k].position, HERO_COL["abe"])
				fx.pluses(_cast[k].position, HERO_COL["abe"], 4)
				_pops.append({"at": _now_ms(), "dx": 0.0, "text": "+", "crit": false, "on": k, "good": true})
			fx.ring(a.position, HERO_COL["abe"], 2.6, 0.8)
		"call":
			fx.ring(a.position, PURPLE, 1.6, 0.8)


func _bolt_from_sky() -> void:
	fx.shot("bolt", _heart() + Vector3(-2.2, 5.0, 0.6), _heart(), Color.WHITE, 0.24, _struck.bind(false, Color("dfe8ff")))


## A blow of ours lands on the foe.
func _struck(close: bool, col: Color) -> void:
	if stage == null or _foe == null or _mode() != "battle":
		return
	# Where it connects: the near side of the foe, not its middle
	var at := _heart() + Vector3(-_foe.wide * _foe.scale.x * 0.8, 0.1, 0.25)
	fx.sparks(at, col, 10 if close else 6, 1.2 if close else 0.8)
	if not _calm():
		fx.star(at, col, 1.0 if close else 0.6)
	_foe.flash(Color.WHITE, 0.05, 0.16)   # short and see-through: the foe itself stays in sight
	if _foe.anim != "attack" and _foe.anim != "spawn":
		_foe.play("hit")
	_last_impact = _now_ms()
	_trauma = minf(1.0, _trauma + (0.3 if close else 0.18))
	if not _calm():
		_hold = 0.06 if close else 0.035
	_number(close and randi() % 4 == 0)


func _number(crit: bool) -> void:
	var dmg := randi_range(3, 19)
	_pops.append({"at": _now_ms(), "dx": randf_range(-2.0, 2.0), "text": "%d!" % (dmg * 2) if crit else str(dmg), "crit": crit})
	if _pops.size() > 12:
		_pops.pop_front()


## An error: the foe's turn.
func _foe_blows(delta: float) -> void:
	if _foe_hits.is_empty():
		if _foe and _foe.position != FOE:   # back to its place in one leap, as it came
			if _foe_back.is_empty():
				_foe_back = {"from": Vector3(_foe.position.x, 0, _foe.position.z), "t": 0.0}
			var way: float = (_foe_back["from"] as Vector3).distance_to(FOE)
			_foe_back["t"] += delta / clampf(way / 8.0, 0.16, 0.5)
			var u := minf(1.0, _foe_back["t"])
			_foe.position = (_foe_back["from"] as Vector3).lerp(FOE, u) + Vector3(0, sin(u * PI) * clampf(way * 0.14, 0.0, 0.45), 0)
			if u >= 1.0:
				_foe.position = FOE
				_foe_back = {}
		return
	_foe_back = {}
	var x: Dictionary = _foe_hits[0]
	var lands: float = _foe.lands_in("attack", x.get("rate", 1.0)) if _foe else Actor.lands("attack", x.get("rate", 1.0))
	if x["t"] < 0.0:
		x["t"] = 0.0
		x["rate"] = 1.0 + 0.6 * (_foe_hits.size() - 1)
		if _foe:
			_foe.play("attack", x["rate"])
			lands = _foe.lands_in("attack", x["rate"])
	x["t"] += delta
	if _foe:   # one leap up to whoever it hits, as far as its own lunge leaves open
		var it := _victim(_doer(x["ev"]))
		if it:
			var gap: float = 1.0 + _foe.wide * _foe.scale.x * 1.4 + Models.num(_foe.key, "lunge", 0.0) * _foe.scale.x   # how far its own attack carries it
			var to := Vector3(minf(FOE.x, it.position.x + gap), 0, it.position.z - 0.7)   # a little behind them, so the one who is hit stays in sight
			var u: float = clampf(x["t"] / lands, 0.0, 1.0)
			_foe.position = _foe.position.lerp(to, u * u)
			_foe.position.y = sin(u * PI) * 0.3
	if x["t"] >= lands and not x.has("landed"):
		x["landed"] = true
		_hurt(_doer(x["ev"]))
	if x["t"] >= lands + 0.17 / float(x["rate"]):
		_foe_hits.pop_front()


func _victim(slot: String) -> Actor:
	return _cast.get(slot, _cast.get("kite", null if _cast.is_empty() else _cast.values()[0]))


func _hurt(slot: String) -> void:
	if not _cast.has(slot):
		slot = "kite" if _cast.has("kite") else ("" if _cast.is_empty() else str(_cast.keys()[0]))
	_trauma = minf(1.0, _trauma + 0.6)
	if slot == "":
		return
	var a: Actor = _cast[slot]
	var at: Vector3 = a.position + Vector3(0.2, a.tall * 0.55, 0.15)
	fx.sparks(at, Color("ff4a4a"), 12, 1.4)
	fx.ring(a.position, Color("ff4a4a"), 1.3, 0.4)
	a.flash(Color("ff3030"), 0.24, 0.45)
	if not _calm():
		fx.star(at, Color("ff5a4a"), 1.2, 0.16)
		_hold = 0.06
	_pops.append({"at": _now_ms(), "dx": 0.0, "text": "-hit", "crit": false, "on": slot})
	if _down.has(slot):
		return
	if _down_for(data.get("events", []), _now_ms()) < DOWN_S:
		_down[slot] = DOWN_S
		_acts[slot] = []
		_going.erase(slot)
		a.play("down")
	elif not _going.has(slot):
		a.play("hit")


func _lying(delta: float) -> void:
	for slot in _down.keys():
		var was: float = _down[slot]
		_down[slot] = was - delta
		if not _cast.has(slot):
			_down.erase(slot)
			continue
		var a: Actor = _cast[slot]
		if was > 0.0 and _down[slot] <= 0.0:
			_down[slot] = -0.001
			a.play("rise")
			a.face(a.global_position + Vector3(1, 0, 0))
		elif was <= 0.0 and a.anim != "rise":   # first on both feet, then home
			_down.erase(slot)
			if a.position.distance_to(_home(slot)) > 0.1:
				a.walk_to(_home(slot))


## The last step is done: the foe falls, the party cheers, then they leave for camp.
func _after(since: float) -> void:
	_acts = {}
	_foe_hits = []
	if _foe and not _foe.has_meta("dead"):
		_foe.set_meta("dead", true)
		var lost: bool = _latest(data.get("events", []), ["turn"], _now_ms()).get("ev", {}).get("ok") == false
		if since > 5.0:
			_foe.visible = false
		else:
			_foe.play("die")
			fx.shatter(_foe.position, _foe.tall * _foe.scale.y, _species()["color"], 24)
			for slot in _cast:
				var a: Actor = _cast[slot]
				a.loop("idle")
				if not lost and not _down.has(slot):
					a.play("cheer")
	elif _foe and since > 1.0:
		_foe.visible = false
	if since > 1.75 and not _cast.is_empty() and not _cast.values()[0].has_meta("off"):
		for slot in _cast:
			var a: Actor = _cast[slot]
			a.set_meta("off", true)
			a.walk_to(Vector3(OUTSIDE.x, 0, a.position.z), 1.3)


var _waiting := ""   # who waits for your answer ("" = nobody)


## Whoever needs you turns to you and waves; the others stand ready.
func _idle_life(delta: float) -> void:
	_wave_t += delta
	_waiting = ""
	if float(data.get("needsAt", 0.0)) > 0.0:
		var last := _latest(data.get("events", []), ["tool", "hit", "test"], _now_ms())
		_waiting = _doer(last["ev"]) if not last.is_empty() else "kite"
		if not _cast.has(_waiting):
			_waiting = "kite" if _cast.has("kite") else ("" if _cast.is_empty() else str(_cast.keys()[0]))
	if _wave_t < 2.4:
		return
	_wave_t = 0.0
	if _place == "field" and data.get("state", "") == "working":   # whoever turned away looks at the foe again
		for slot in _cast:
			if slot != _waiting and not _going.has(slot) and not _down.has(slot) and not _cast[slot].walking:
				_cast[slot].face(_cast[slot].global_position + Vector3(1, 0, 0))
	if _waiting != "" and not _going.has(_waiting) and not _down.has(_waiting):
		var a: Actor = _cast[_waiting]
		a.face(stage.cam.lens.global_position)
		a.play("wave")


## A monster between the camera and whoever does something right now turns see-through until a moment after: from behind a boss you
## saw nothing of the fight (2026-12-29). With a camera you turned yourself the same goes for a friend who stands in the way.
var _veiled := {}   # Actor -> seconds until it is solid again


func _see_through(delta: float) -> void:
	var stars: Array = []
	for slot in _cast:
		if _going.has(slot) or _down.has(slot) or slot == _waiting or _cast[slot].anim == "hit":
			stars.append(_cast[slot])
	var eye: Vector3 = stage.cam.lens.global_position
	for a in ([_foe] if _foe else []) + (_cast.values() if turned else []):
		if not a in stars and a.visible and stars.any(func(s): return hides(eye, a, s)):
			_veiled[a] = 1.0
	# Behind a big monster with a camera you turned: whoever only stands there shows through as well, but it stays half solid
	var half: bool = turned and _foe != null and _foe.visible and not _veiled.has(_foe) and _cast.values().any(func(s): return hides(eye, _foe, s))
	if half or (_foe and _foe.solid < 1.0 and not _veiled.has(_foe)):
		_foe.fade_to(0.55 if half else 1.0, delta)
	for a in _veiled.keys():
		if not is_instance_valid(a):
			_veiled.erase(a)
			continue
		_veiled[a] -= delta
		if a in stars and _veiled[a] < 0.7:
			_veiled[a] = 0.0
		if a == _foe and _veiled[a] <= 0.0:
			_veiled.erase(a)   # the lines above bring it back
			continue
		a.fade_to(0.3 if _veiled[a] > 0.0 else 1.0, delta)
		if _veiled[a] <= 0.0 and a.solid >= 1.0:
			_veiled.erase(a)


## Does `a`'s body cover the chest of `b`, seen from here? Bodies are upright cylinders, which is close enough.
static func hides(eye: Vector3, a: Actor, b: Actor) -> bool:
	var goal: Vector3 = b.global_position + Vector3(0, b.tall * b.scale.y * 0.6, 0)
	var way := Vector2(goal.x - eye.x, goal.z - eye.z)
	var to := Vector2(a.global_position.x - eye.x, a.global_position.z - eye.z)
	var u := to.dot(way) / maxf(0.0001, way.length_squared())
	if u <= 0.05 or u >= 0.97 or (to - way * u).length() > a.wide * a.scale.x * 0.85:
		return false
	var y := lerpf(eye.y, goal.y, u)
	return y > a.global_position.y - 0.1 and y < a.global_position.y + a.tall * a.scale.y * 0.95


# ---------- the places ----------

func _set_place(to: String, at_once: bool) -> void:
	if _place != "" and to != _place:
		turned = false   # a view turned for the field is no view of the camp
	_place = to
	for k in _places:
		_places[k].visible = k == to
	if not _places.has(to):
		_places[to] = _build_place(to)
	_breathe()
	for a in _cast.values() + _leaving:
		a.queue_free()
	if _cook:
		_cook.queue_free()
		_cook = null
	_cast = {}
	_acts = {}
	_going = {}
	_down = {}
	_leaving = []
	fx.clear()
	if _foe:
		_foe.queue_free()
		_foe = null
	_foe_key = ""
	_foe_hits = []
	stage.fps = 30.0 if to == "field" else 15.0
	# By day in the field, at dusk round the fire
	var dusk := to == "camp"
	stage.sun.light_energy = 0.42 if dusk else 0.85
	stage.sun.light_color = Color("ffc890") if dusk else Color("fff0d8")
	stage.env.ambient_light_color = Color("8f96dc") if dusk else Color("a9b4e0")
	stage.env.ambient_light_energy = 0.55 if dusk else 0.6
	stage.env.background_color = Color("18242e") if dusk else Color("2c4c48")   # dark woods all round, also behind you
	if _fire:
		_fire.visible = dusk
	if to == "camp":
		_sit_down(at_once)
	elif not at_once:   # a new fight: they run in from the left
		for slot in (_party if Cfg.data.get("sprites", true) else []):
			var a := _enter(slot)
			a.loop("ready")
			a.put(_home(slot) + Vector3(-5.0, 0, 0))
			a.walk_to(_home(slot), 0.85)
	_framed = []


var _sway: Array = []     # what moves in the place on show; it moves for the stage's pictures only
var _swayed := 0.0


## Trees lean and the fire burns in the place on show ("sway"). Calm mode: only the fire ("burn").
func _breathe() -> void:
	_sway = []
	for k in _places:
		for n in (_places[k] as Node).find_children("*", "AnimationPlayer", true, false):
			var ap: AnimationPlayer = n
			var pick := ""
			for an in ap.get_animation_list():
				var nm := str(an).get_slice("|", str(an).get_slice_count("|") - 1).to_lower()
				if nm == ("burn" if _calm() else "sway") or (nm == "burn" and pick == ""):
					pick = an
			if k != _place or pick == "":
				ap.stop()
			else:
				ap.get_animation(pick).loop_mode = Animation.LOOP_LINEAR
				ap.play(pick)
				ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
				_sway.append(ap)


func _build_place(what: String) -> Node3D:
	var nm := "clearing" if what == "field" else "camp"
	var pack := Actor.scene(Models.file(nm, "res://realm/world/%s.glb" % nm))
	var root: Node3D
	if pack:
		root = pack.instantiate()
		for n in root.find_children("*", "MeshInstance3D", true, false):
			if str(n.name).begins_with("bg_"):
				(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		root = Node3D.new()
		var f := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(60, 60)
		f.mesh = pm
		var m := StandardMaterial3D.new()
		m.albedo_color = Color("6f9a52") if what == "field" else Color("4d6b4a")
		f.material_override = m
		root.add_child(f)
		if what == "camp":
			var fire := MeshInstance3D.new()
			fire.mesh = Fx.shape("ball")
			fire.material_override = Fx.glow(Color("ffb040"))
			fire.scale = Vector3(0.5, 0.9, 0.5)
			fire.position.y = 0.4
			root.add_child(fire)
	stage.world.add_child(root)
	if what == "camp":
		_fire = OmniLight3D.new()
		_fire.position = Vector3(0, 1.0, 0)
		_fire.omni_range = 7.0
		_fire.light_color = Color("ff9a40")
		_fire.light_energy = 1.5
		stage.world.add_child(_fire)
	root.set_meta("front", root.find_children("fg_*", "", true, false))
	return root


## Where the scene's file says something belongs; `other` when it has no such mark.
func _mark(what: String, other: Vector3) -> Vector3:
	var n: Node = (_places[_place] as Node).find_child(what, true, false) if _places.has(_place) else null
	return (n as Node3D).global_position if n is Node3D else other


## Round the fire: the first four on the logs, the others wherever there is room.
func _sit_down(at_once: bool) -> void:
	if not Cfg.data.get("sprites", true):
		return
	if Actor.scene(Models.file("master", "res://realm/actors/master.glb")):   # the Guild Master minds the pot
		var gm := _enter("master")
		_cast.erase("master")
		_cook = gm
		var pot := _mark("spot_cook", Vector3(3.38, 0, 0.6))
		gm.put(pot)
		gm.face(pot + Vector3(-1, 0, 0), true)
		gm.hold("ladle")
		gm.loop("stir")
	var i := -1
	for slot in _party:
		var a := _enter(slot)
		var cart: bool = slot == "s:wildcard"   # with its cart it needs the gap between the logs, and nobody's seat
		i += 0 if cart else 1
		var spot: Vector3 = Vector3(0.05, 0, -2.0) if cart else SEATS[i % SEATS.size()] + Vector3(0, 0, 0.5) * floorf(float(i) / SEATS.size())
		if i < 4 and not cart:   # on the logs; a drawn hero is drawn sitting on the ground
			spot = _mark("spot_%s_%d" % ["seat" if a.kind == "model" else "floor", i + 1], spot)
		a.tint = Color(0.86, 0.8, 0.84)
		a.loop("sit")
		if float(Cfg.camp_meal.get("until", 0.0)) > Time.get_unix_time_from_system():   # a meal from the Kitchen still lasts
			a.hold("bowl" if str(Cfg.camp_meal.get("what", "")) == "soup" else "treat", "L")
			if a.has_move("sit_eat"):
				a.loop("sit_eat")
		if at_once or spot.x > 0.0:   # the way to the right-hand seats leads through the fire: those sit already
			a.put(spot)
			a.face(Vector3(0, spot.y, 0), true)
		else:
			a.put(Vector3(spot.x - 5.0, 0, spot.z + 0.6))
			a.walk_to(spot, 1.3)
			a.arrived.connect(func(): a.face(Vector3(0, spot.y, 0)), CONNECT_ONE_SHOT)


# ---------- the camera ----------

func _camera() -> void:
	var cam: Stage.Rig = stage.cam
	var ratio := _area.size.x / maxf(1.0, _area.size.y)
	var key := [snappedf(ratio, 0.05), _place, _party.size(), str(data.get("size", "")), _foe != null]
	if key != _framed and _area.size.x > 10.0:
		var first := _framed.is_empty()
		_framed = key
		var left := -3.4
		var right := 4.4 if _cook else 3.0
		var high := 3.0
		if _place == "field":
			left = 0.0
			for slot in _party:
				left = minf(left, _home(slot).x)
			left -= 0.95
			right = FOE.x + (_foe.wide * _foe.scale.x * 1.35 if _foe else 0.7) + 0.35
			high = maxf(3.0, (_foe.tall * _foe.scale.y if _foe else 1.8) + 1.5)
		# Far enough to have everyone in the picture, sideways and upwards
		var half := tan(deg_to_rad(15.0))
		var away := maxf((right - left) * 0.5 / (half * ratio), high * 0.5 / half) + 1.2
		var at := Vector3((left + right) * 0.5, high * 0.27, 0.0)
		cam.home_aim = at
		cam.home_yaw = -0.12 if _place == "field" else 0.0
		cam.home_pitch = 0.5 if _place == "field" else 0.55
		cam.home_dist = clampf(away, 6.0, 24.0)
		if not turned:
			cam.home(first)
	var amp := _trauma * _trauma * 0.16 if Cfg.moving("shake") else 0.0
	cam.shake = Vector2(sin(t * 71.0), cos(t * 53.0)) * amp if amp > 0.0005 else Vector2.ZERO
	# Bushes in front stand in the way once you look from the side
	var front: bool = absf(wrapf(cam.yaw - cam.home_yaw, -PI, PI)) < 0.65
	for x in _places[_place].get_meta("front", []) if _places.has(_place) else []:
		(x as Node3D).visible = front


func turn(rad: float, up := 0.0) -> void:
	if stage:
		turned = true
		stage.cam.orbit(rad)
		stage.cam.tilt(up)
		queue_redraw()


func zoom(k: float) -> void:
	if stage:
		turned = true
		stage.cam.zoom(k)
		queue_redraw()


func home() -> void:
	turned = false
	if stage:
		stage.cam.home()
	queue_redraw()


# ---------- drawing: the picture, then text over it ----------

func _on() -> bool:
	return live and stage != null and not still


func _impacts(delta: float) -> void:
	if not _on():
		super(delta)
		return
	# The figures say when a blow lands, not the clock
	_trauma = maxf(0.0, _trauma - delta * 1.8)
	_lag_ms = 0.0
	var now := _now_ms()
	_pops = _pops.filter(func(p): return now - float(p["at"]) < 1000.0)


## The scene's picture, on whole screen pixels.
func _paint(w: float, ground: float) -> void:
	# Under the letters of the header, whatever their size: the HP line, and MP and week when they show
	var line := 20.0 + float(_fs(16)) + maxf(0.0, float(_fs(12)) - 17.0)
	var small := float(_fs(10))
	var top := line + 8.0 + float(_fs(12)) * 0.3
	if _lim_h > 0.0:
		top = maxf(top, line + maxf(13.0, 3.0 + small * 0.8) + 7.0 + small * 0.3)
	top += 3.0
	var off := (get_global_transform().origin + Vector2(7, top)).round() - get_global_transform().origin
	_area = Rect2(off, Vector2(floorf(w - 14.0), floorf(ground + 12.0 - off.y)))
	if _area.size.x < 8.0 or _area.size.y < 8.0:
		return
	stage.set_box(_area.size)
	draw_texture_rect_region(stage.picture(), _area, Rect2(Vector2.ZERO, _area.size / stage.k))
	if _fade > 0.0 and not _calm():
		draw_rect(_area, Color(0.02, 0.02, 0.05, 1.0 - absf(_fade - FADE) / FADE), true)
	if turned:
		var c := Vector2(_area.position.x + 15.0, _area.end.y - 15.0)
		_home_btn = Rect2(c - Vector2.ONE * 11.0, Vector2.ONE * 22.0)
		draw_circle(c, 11.0, Color(0, 0, 0, 0.6))
		draw_arc(c, 5.5, PI * 0.35, PI * 1.85, 14, Color.WHITE, 1.8, true)
		draw_circle(c + Vector2(cos(PI * 1.85), sin(PI * 1.85)) * 5.5, 2.4, Color.WHITE)
	else:
		_home_btn = Rect2()


func _spot(p: Vector3) -> Vector2:
	return _area.position + stage.spot(p)


func _box_of(a: Actor) -> Rect2:
	var foot := _spot(a.global_position)
	var head := _spot(a.head_top())
	var hw: float = maxf(10.0, stage.metre(a.global_position) * a.wide * a.scale.x)
	return Rect2(foot.x - hw, head.y, hw * 2.0, maxf(8.0, foot.y - head.y)).intersection(_area)


## Letters over a moving picture: always with a dark edge.
func _label(txt: String, at: Vector2, fsz: int, c: Color, f: Font = null, plate := false) -> void:
	var ff := f if f else font
	var tw := ff.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
	var p := Vector2(clampf(at.x - tw * 0.5, _area.position.x + 4.0, maxf(_area.position.x + 4.0, _area.end.x - tw - 4.0)), clampf(at.y, _area.position.y + fsz, _area.end.y - 4.0))
	if plate:
		_plate(Rect2(p.x - 6.0, p.y - fsz, tw + 12.0, fsz * 1.35), c.a)
	draw_string_outline(ff, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, 5, Color(0.03, 0.03, 0.07, 0.85 * c.a))
	draw_string(ff, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, c)


## Banners sit in the upper left of the scene, over the trees; the low-HP helper's words in the lower left. Both on a dark strip,
## so they read by day and by the fire, and nobody's face is behind them.
func _ink(what: String, f: Font, pos: Vector2, txt: String, align: HorizontalAlignment, w: float, fsz: int, c: Color) -> void:
	if not _on() or _area.size.x < 40.0:
		super(what, f, pos, txt, align, w, fsz, c)
		return
	var wide := _area.size.x - 28.0
	if what != "help" and _ring_box.size != Vector2.ZERO and _ring_box.end.y > _area.position.y + 8.0:
		wide = minf(wide, _ring_box.position.x - _area.position.x - 24.0)
	var s := _ellipsis(f, txt, wide, fsz)
	var tw := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
	var r := Rect2(_area.position + Vector2(8, 8), Vector2(tw + 14.0, fsz * 1.4))
	if what == "line":
		r.position.y += _fs(20) * 1.4
	elif what == "help":
		r.position = Vector2(_area.position.x + (34.0 if turned else 8.0), _area.end.y - fsz * 1.4 - 8.0)
	else:
		_banner = Rect2(r.position, Vector2(wide, fsz * 1.4 + _fs(13) * 1.4))
	var a := clampf(c.a * 2.2, 0.0, 1.0)   # clear to read for most of its time, then gone
	draw_rect(r, Color(0.03, 0.03, 0.07, 0.72 * a), true)
	draw_string(f, r.position + Vector2(7, fsz * 1.03), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(c.lerp(Color.WHITE, 0.35), a))


var _mark_box := Rect2() # and the "!" over whoever waits
var _banner := Rect2()   # where the banner was this frame, so the foe's name can wait for it


## A dark strip behind words that must be read at a glance.
func _plate(r: Rect2, a := 1.0) -> void:
	draw_rect(r, Color(0.03, 0.03, 0.07, 0.62 * a), true)


func _marked() -> bool:
	return _on() and _waiting != "" and _cast.has(_waiting) and _area.size.x >= 8.0 and _area.size.y >= 8.0


var _said := {}   # a line that floats over the scene for a moment


func _say(txt: String, c: Color) -> void:
	_said = {"text": txt, "col": c, "at": _now_ms()}


func _draw_battle(w: float, h: float, ground: float, s: float, fight: String, events: Array, latest: Dictionary, now: float, newest_hit: float, fade: float) -> void:
	if not _on():
		super(w, h, ground, s, fight, events, latest, now, newest_hit, fade)
		return
	_field_w = w
	_fight_now = fight
	_paint(w, ground)
	if _place != "field":
		return
	_ring_again()
	_people(now)
	if _foe and not _foe.has_meta("dead"):
		var mon := _species()
		var box := _box_of(_foe)
		_mon_box = box
		var a := 1.0
		if _foe.anim == "spawn":
			a = clampf((_foe._t - 0.4) / 0.3, 0.0, 1.0)
		var bw := clampf(box.size.x, 60.0, 150.0)
		var bx := clampf(box.get_center().x - bw * 0.5, _area.position.x + 6.0, _area.end.x - bw - 6.0)
		var by := maxf(box.position.y - 14.0, _area.position.y + float(_fs(11)) + 12.0)
		draw_rect(Rect2(bx - 2.0, by - 2.0, bw + 4.0, 10.0), Color(0.03, 0.03, 0.07, 0.8 * a), true)
		draw_rect(Rect2(bx, by, bw * _mon_hp(), 6.0), RED * Color(1, 1, 1, a), true)
		_heroes_r = _area.position.x + 4.0
		_mon_name(Vector2(bx + bw * 0.5, box.end.y), by + 4.0, w, mon, (mon["color"] as Color).lightened(0.55), a)
		if not _mon_label.is_empty():
			var tw := font.get_string_size(str(_mon_label["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, _mon_label["fs"]).x
			var lp: Vector2 = _mon_label["pos"]
			var strip := Rect2(lp.x - 6.0, lp.y - float(_mon_label["fs"]), tw + 12.0, float(_mon_label["fs"]) * 1.3)
			if latest.get("kind", "") == "prompt" and float(latest["age"]) < 2.0 and strip.intersects(_banner):
				_mon_label = {}   # the banner is naming it right there
			elif _waiting != "" and strip.intersects(_mark_box):
				_mon_label = {}   # who needs you comes first
			else:
				_plate(strip, a)
		_mon_stage(box, fight)
		_hit_rects["monster"] = box.grow(6.0)
	for p in _pops:
		var u := (now - float(p["at"])) / 900.0
		if u < 0.0 or u > 1.0:
			continue
		var on: Actor = _cast.get(str(p.get("on", "")), _foe)
		if on == null:
			continue
		var red: bool = p.has("on")
		var at := _spot(on.global_position + Vector3(float(p["dx"]) * 0.28 * u, on.tall * on.scale.y * (0.75 if not red else 1.0), 0)) + Vector2(0, -34.0 * u + 22.0 * u * u)
		_label(str(p["text"]), at, _fs(19 if p["crit"] or red else 15), ((Color("7dffa8") if p.has("good") else Color("ff8a8a")) if red else (GOLD if p["crit"] else Color.WHITE)) * Color(1, 1, 1, 1.0 - u * u * u), Cfg.heading_font() if p["crit"] else null, red and not p.has("good"))
	_saying(now)


func _saying(now: float) -> void:
	if not _said.is_empty():
		var u := (now - float(_said["at"])) / 2000.0
		if u >= 1.0:
			_said = {}
		else:
			_label(str(_said["text"]), Vector2(_area.get_center().x, _area.end.y - 14.0 - 10.0 * u), _fs(12), (_said["col"] as Color) * Color(1, 1, 1, 1.0 - u))


## The ring goes on again over the picture, on a dark disc so it reads against grass and sky.
func _ring_again() -> void:
	if _ring_box.size == Vector2.ZERO:
		return
	var c := _ring_box.get_center()
	var r := _ring_box.size.x * 0.5 - 14.0
	draw_circle(c, r + 13.0, Color(Look.col("panel"), 0.72))
	RingDraw.draw(self, c, r, data, _now_ms(), t)


## Click boxes for everyone, and who waits for you.
func _people(now: float) -> void:
	for slot in _cast:
		var a: Actor = _cast[slot]
		_hit_rects[slot] = _box_of(a)
	var out := {}
	for so in data.get("summonsOut", []):
		var id := Look.summon_id(str((so as Dictionary).get("ally", "")) if so is Dictionary else str(so))
		out[id] = int(out.get(id, 0)) + 1
	for id in out:
		if out[id] > 1 and _cast.has(id):
			_label("×%d" % out[id], _spot(_cast[id].head_top()) + Vector2(0, -6), _fs(12), PURPLE.lightened(0.3))
	if _waiting != "" and _cast.has(_waiting):
		var r := 10.0 * Cfg.scale()
		var out_of := _outside(_cast[_waiting], r)
		if not out_of.is_empty():
			_edge_mark(out_of, r, now)
			return
		var at := _spot(_cast[_waiting].head_top()) + Vector2(0, -10.0 - (0.0 if _calm() else absf(sin(t * 4.0)) * 6.0))
		var mins := (now - float(data.get("needsAt", now))) / 60000.0
		at.y = maxf(at.y - r, _area.position.y + r + 2.0)
		_mark_box = Rect2(at - Vector2.ONE * (r + 2.0), Vector2.ONE * (r + 2.0) * 2.0)
		draw_circle(at, r + 2.0, Color(0.03, 0.03, 0.07, 0.85))
		draw_circle(at, r, RED if mins >= 15.0 else (Color("F5D547") if mins >= 5.0 else Color.WHITE))
		draw_string(font, at + Vector2(-20, 5.5 * Cfg.scale()), "!", HORIZONTAL_ALIGNMENT_CENTER, 40, _fs(15), Color(0.05, 0.05, 0.1))
		var foot := _spot(_cast[_waiting].global_position)
		var txt := "%s needs you" % Look.hero_name(_waiting) if not _waiting.begins_with("s:") else "needs you"
		_label(txt, foot + Vector2(0, _fs(12) + 6.0), _fs(12), GOLD.lightened(0.45), null, true)


## Turned away from the one who waits: {at, dir} on the edge of the picture nearest to them, {} while they are in it.
func _outside(a: Actor, r: float) -> Dictionary:
	var lens: Camera3D = stage.cam.lens
	var p: Vector3 = lens.global_transform.affine_inverse() * (a.global_position + Vector3(0, a.tall * 0.6, 0))
	var box := _area.grow(-r * 0.5)
	if p.z < 0.0 and box.has_point(_spot(a.global_position + Vector3(0, a.tall * 0.6, 0))):
		return {}
	var dir := Vector2(p.x, -p.y * (1.0 if p.z < 0.0 else 0.2))
	if p.z >= 0.0 and absf(dir.x) < 0.2:
		dir.x = 1.0   # right behind the camera
	dir = dir.normalized() if dir.length() > 0.001 else Vector2.RIGHT
	var half := _area.size * 0.5 - Vector2.ONE * (r + 12.0)
	var k := minf(half.x / maxf(0.001, absf(dir.x)), half.y / maxf(0.001, absf(dir.y)))
	return {"at": _area.get_center() + dir * k, "dir": dir}


func _edge_mark(m: Dictionary, r: float, now: float) -> void:
	var at: Vector2 = m["at"]
	var d: Vector2 = m["dir"]
	var side := d.orthogonal()
	_mark_box = Rect2(at - Vector2.ONE * (r + 10.0), Vector2.ONE * (r + 10.0) * 2.0)
	var mins := (now - float(data.get("needsAt", now))) / 60000.0
	var c := RED if mins >= 15.0 else (Color("F5D547") if mins >= 5.0 else Color.WHITE)
	draw_circle(at, r + 2.0, Color(0.03, 0.03, 0.07, 0.85))
	draw_colored_polygon(PackedVector2Array([at + d * (r + 10.0), at + side * r * 0.7 + d * r * 0.6, at - side * r * 0.7 + d * r * 0.6]), c)
	draw_circle(at, r, c)
	draw_string(font, at + Vector2(-20, 5.5 * Cfg.scale()), "!", HORIZONTAL_ALIGNMENT_CENTER, 40, _fs(15), Color(0.05, 0.05, 0.1))
	var txt := "%s needs you" % Look.hero_name(_waiting) if not _waiting.begins_with("s:") else "needs you"
	_label(txt, at + Vector2(0, r + _fs(12) + 6.0) if at.y < _area.get_center().y else at - Vector2(0, r + 8.0), _fs(12), GOLD.lightened(0.45), null, true)


func _draw_camp(w: float, ground: float, s: float, fade: float, low: bool) -> void:
	if not _on():
		super(w, ground, s, fade, low)
		return
	_paint(w, ground)
	var now := _now_ms()
	_people(now)
	_town_btn = Rect2()
	if town_open and _place == "camp" and not data.has("replay"):
		var fsz := _fs(12)
		var bw := font.get_string_size("To town", HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x + 20.0
		_town_btn = Rect2(_area.end - Vector2(bw + 8.0, fsz + 20.0), Vector2(bw, fsz + 12.0))
		var hot := _town_btn.has_point(get_local_mouse_position())
		draw_rect(_town_btn, Color(0.03, 0.03, 0.07, 0.9 if hot else 0.7), true)
		draw_rect(_town_btn, GOLD if hot else Color(1, 1, 1, 0.4), false, 1.0)
		draw_string(font, _town_btn.position + Vector2(10, fsz + 3.0), "To town", HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, GOLD.lightened(0.3))
	var turn_ev := _latest(data.get("events", []), ["turn"], now)
	if not turn_ev.is_empty() and not data.has("replay"):
		_exp_float(Vector2(_area.get_center().x, _area.end.y - 30.0), float(turn_ev["age"]), data.get("events", []))
	_saying(now)


func _data_bug(age: float, w: float, h: float) -> void:
	if not _on():
		super(age, w, h)   # with figures you see who was hit; the torn picture would only hide it


# ---------- clicks ----------

func _hit_at(p: Vector2) -> String:
	var k := super(p)
	return "" if _on() and k != "" and k == _waiting else k   # the one who waits for you opens the tab's card, as the room does


func _gui_input(ev: InputEvent) -> void:
	if _on() and _area.has_point(get_local_mouse_position() if not ev is InputEventMouse else (ev as InputEventMouse).position):
		if ev is InputEventMouseMotion and ev.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			turn(-ev.relative.x * 0.008, ev.relative.y * 0.005)
			accept_event()
			return
		if ev is InputEventMouseButton and ev.pressed:
			if ev.button_index == MOUSE_BUTTON_LEFT and _home_btn.has_point(ev.position):
				home()
				accept_event()
				return
			if ev.button_index == MOUSE_BUTTON_LEFT and _town_btn.has_point(ev.position) and _place == "camp":
				_press_pos = Vector2(-1, -1)
				to_town.emit()
				accept_event()
				return
			if ev.button_index == MOUSE_BUTTON_RIGHT:
				if ev.double_click:
					home()
				accept_event()
				return
			if ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and (ev.ctrl_pressed or data.has("replay")):
				zoom(1.12 if ev.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.12)
				accept_event()
				return
	super(ev)
