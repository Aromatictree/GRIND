extends Node
## Sounds.

const Cfg := preload("res://cfg.gd")
const Synth := preload("res://sfxsynth.gd")
const EVENTS := ["gate_in", "gate_out", "spawn", "shot", "slash", "bolt", "chant", "thud", "crunch", "heal", "buzz",
	"victory", "retreat", "drain", "exp", "levelup", "needs", "needs_urgent", "restore", "click", "mini"]
const BIG := ["gate_in_big", "victory", "retreat", "levelup", "restore"]
const NEEDS := ["needs", "needs_urgent"]
const UI := ["click", "mini"]
const MIN_GAP := 0.07          # the same sound never restarts faster than this
const SPACING := 0.22          # events that arrive together are spread out, like the room animations

var synth: Dictionary = {}
var pack: Dictionary = {}
var pack_name := ""
var pack_gain := 0.0
var players: Array[AudioStreamPlayer] = []
var amb: AudioStreamPlayer
var _t := 0.0
var _last := {}                # event -> _t it last played
var _queue: Array = []         # [due _t, event, big]
var _seen := {}                # sid -> {keys: {}, needs_stage: int}
var _last_focus := ""         # the last tab that held the focus keeps it until another tab fights (its VICTORY)


func _ready() -> void:
	synth = Synth.build()
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	amb = AudioStreamPlayer.new()
	amb.stream = synth.get("crackle")
	add_child(amb)
	reload_pack()


## Load the pack named in Settings (call again after the setting changes).
func reload_pack() -> void:
	pack_name = str(Cfg.data.get("sound_pack", "synth"))
	pack = {}
	pack_gain = 0.0
	if pack_name == "synth":
		return
	var dir := Cfg.at("user://sounds/" + pack_name)
	var f := FileAccess.open(dir + "/pack.json", FileAccess.READ)
	if f == null:
		return
	var j: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (j is Dictionary):
		return
	pack_gain = float((j as Dictionary).get("gain_db", 0.0))
	var evs: Variant = (j as Dictionary).get("events", {})
	if not (evs is Dictionary):
		return
	for ev in evs:
		var path := str(evs[ev])
		if path.replace("\\", "/").begins_with("//"):   # not from the network
			continue
		if path.is_relative_path():
			path = ProjectSettings.globalize_path(dir) + "/" + path
		var st: AudioStream = null
		var low := path.to_lower()
		if low.ends_with(".wav"):
			st = AudioStreamWAV.load_from_file(path)
		elif low.ends_with(".ogg"):
			st = AudioStreamOggVorbis.load_from_file(path)
		elif low.ends_with(".mp3"):
			st = AudioStreamMP3.load_from_file(path)
		if st:
			pack[str(ev)] = st


func _stream(ev: String) -> AudioStream:
	if pack.has(ev):
		return pack[ev]
	return synth.get(ev)


## Play a sound now. big: a "big moment" (always allowed past the small-sound rules, and may cut off a small one).
func play(ev: String, big := false, _sid := "") -> void:
	if not Cfg.data.get("sound_on", true):
		return
	if ev in NEEDS and not Cfg.data.get("sound_needs", true):
		return
	if ev in UI and not Cfg.data.get("sound_ui", true):
		return
	if big and not Cfg.data.get("sound_big", true):
		return
	if not big and not ev in NEEDS and not ev in UI and not Cfg.data.get("sound_moves", true):
		return
	if str(Cfg.data.get("sound_pack", "synth")) != pack_name:
		reload_pack()
	if _t - float(_last.get(ev, -9.0)) < MIN_GAP:
		return
	var st := _stream(ev)
	if st == null:
		return
	var p: AudioStreamPlayer = null
	for q in players:
		if not q.playing:
			p = q
			break
	if p == null:
		if not big:
			return  # all busy: drop the small sound
		p = players[0]
		for q in players:
			if q.get_playback_position() > p.get_playback_position():
				p = q
	_last[ev] = _t
	if OS.has_environment("PW_SFX_LOG"):
		print("sfx %.2f %s%s" % [_t, ev, " (big)" if big else ""])  # test aid
	p.stream = st
	p.volume_db = linear_to_db(maxf(0.001, float(Cfg.data.get("sound_volume", 50)) / 100.0)) + (pack_gain if pack.has(ev) else 0.0)
	p.play()


func later(ev: String, delay: float, big := false) -> void:
	_queue.append([_t + delay, ev, big])


func _process(delta: float) -> void:
	_t += delta
	if _queue.is_empty():
		return
	var due: Array = []
	var keep: Array = []
	for q in _queue:
		if float(q[0]) <= _t:
			due.append(q)
		else:
			keep.append(q)
	_queue = keep
	for q in due:
		play(str(q[1]), bool(q[2]))


## Called every refresh with the open tabs: new events in a feed become sounds. The first look at a tab only
## learns what's there (no sounds for old news). focus: the tab whose small sounds play.
func observe(tabs: Array, focus_sid: String) -> void:
	var now := Time.get_unix_time_from_system() * 1000.0
	if focus_sid != "":
		_last_focus = focus_sid
	var resting := false
	var alive := {}
	for t in tabs:
		var sid := str(t.get("sessionId", t.get("name", "")))
		alive[sid] = true
		var first := not _seen.has(sid)
		var st: Dictionary = _seen.get(sid, {"keys": {}, "needs_stage": 0})
		var keys: Dictionary = st["keys"]
		var fresh: Array = []
		var next_keys := {}
		for ev in t.get("events", []):
			if not (ev is Dictionary):
				continue
			var key := "%s|%s|%s" % [str(ev.get("at", 0)), str(ev.get("kind", "")), str(ev.get("text", ""))]
			next_keys[key] = true
			if not first and not keys.has(key) and now - float(ev.get("at", 0)) < 15000.0:
				fresh.append(ev)
		st["keys"] = next_keys
		var focus := sid == (focus_sid if focus_sid != "" else _last_focus)
		var i := 0
		for ev in fresh:
			_sounds_for(ev, focus, i * SPACING)
			i += 1
		# Needs you: a ping when it starts, again at 5 minutes, the urgent one at 15
		var needs := float(t.get("needsAt", 0.0))
		var stage := 0
		if needs > 0.0:
			var mins := (now - needs) / 60000.0
			stage = 3 if mins >= 15.0 else (2 if mins >= 5.0 else 1)
		if not first and stage > int(st["needs_stage"]):
			play("needs_urgent" if stage == 3 else "needs", false, sid)
		st["needs_stage"] = stage
		_seen[sid] = st
		if str(t.get("state", "")) == "waiting" and float(t.get("waitMs", 0.0)) < float(Cfg.data.get("camp_min", 30)) * 60000.0:
			resting = true
	for sid in _seen.keys():
		if not alive.has(sid):
			_seen.erase(sid)
	# Campfire crackle while a tab rests at camp (off by default)
	var want_amb: bool = resting and Cfg.data.get("sound_on", true) and Cfg.data.get("sound_ambience", false)
	if want_amb:
		amb.volume_db = linear_to_db(maxf(0.001, float(Cfg.data.get("sound_volume", 50)) / 100.0 * 0.35))
		if not amb.playing:
			amb.play()
	elif amb.playing:
		amb.stop()


## One feed event -> its sounds. Big moments play for every tab; moves only for the focus tab.
func _sounds_for(ev: Dictionary, focus: bool, delay: float) -> void:
	var kind := str(ev.get("kind", ""))
	var by := str(ev.get("by", "lead"))
	match kind:
		"prompt":
			later("gate_in", delay, true)
			if focus:
				later("spawn", delay + 0.35)
		"tool":
			if focus:
				later(str({"stranger": "shot", "kite": "slash", "abe": "chant", "mage": "bolt", "summoner": "gate_in"}.get(by, "bolt")), delay)
		"test":
			if focus:
				later("heal" if ev.get("ok") != false else "buzz", delay)
		"hit":
			if focus:
				later("crunch", delay)
		"summon":
			if focus:
				later("gate_in", delay)
		"return", "fell":
			if focus:
				later("gate_out", delay)
		"turn":
			if ev.get("ok") != false:
				later("victory", delay, true)
				if focus and Cfg.data.get("drain_fx", true):
					later("drain", delay + 0.35)
				if focus:
					later("exp", delay + 2.9)
			else:
				later("retreat", delay, true)


## --sound-test: every sound once, 1.6 s apart, printing each name.
func play_all() -> void:
	var i := 0
	for ev in EVENTS:
		get_tree().create_timer(0.3 + i * 1.6).timeout.connect(func():
			print("sound: ", ev, " (", "pack" if pack.has(ev) else "synth", ")")
			play(ev, true))
		i += 1
