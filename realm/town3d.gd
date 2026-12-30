extends Control
## The town between fights (2026-12-28; only there while Settings > Battle view says 3D). The Guild Master walks round a small
## square: Guild (clothes), kitchen (a treat for the party), forge (a hero's weapon), gate (back to the battles).
##
## main.gd puts it where a page stands and calls enter(from). Nothing is decided here that GRIND doesn't decide elsewhere: the
## treat is the Workshop's (guildview.gd eat_treat), clothes and weapons are wardrobe.gd's. Whatever you press is saved first and
## acted out afterwards, so leaving in the middle loses nothing.
##
## Click = walk there. WASD or arrows walk while the town has the keyboard. E or Enter = what you stand at. Esc = leave, always.

signal leave(to: String)        # "" = the page you came from, "battles", "guild", "workshop"
signal to_battle(sid: String)   # "" = whichever the Battles page shows
signal open_tab(sid: String)    # somebody needs you there
signal dressed                  # clothes or a weapon changed: 3D rooms should cast their figures again

const Cfg := preload("res://cfg.gd")
const Look := preload("res://skin.gd")
const Stage := preload("res://realm/stage3d.gd")
const Actor := preload("res://realm/actor.gd")
const Models := preload("res://realm/models.gd")
const Fx := preload("res://realm/fx3d.gd")
const Wardrobe := preload("res://realm/wardrobe.gd")
const Walk := preload("res://realm/townwalk.gd")
const Wear := preload("res://realm/townwear.gd")

const SITES := {"guild": "Guild", "kitchen": "Kitchen", "forge": "Forge", "gate": "To the battles"}
const SIGN := {"guild": Vector3(-3.9, 4.6, -4.4), "kitchen": Vector3(3.2, 4.0, -4.6), "forge": Vector3(6.6, 3.6, -2.4), "gate": Vector3(-7.6, 3.3, 0.1)}
const HANG := [Vector3(-1.5, 0, -2.3), Vector3(-0.7, 0, -2.95), Vector3(0.4, 0, -2.95), Vector3(1.4, 0, -2.5), Vector3(2.3, 0, -1.7)]   # where the party stands about
const TABLE := Vector3(2.4, 0, -0.5)   # they eat here, in front of the kitchen
const AT := 0.35                # this close to a spot counts as standing at it
const NEAR := 1.1
const COOK_S := 1.3
const EAT_S := 5.2
const WAYS := {KEY_W: Vector2(0, -1), KEY_S: Vector2(0, 1), KEY_A: Vector2(-1, 0), KEY_D: Vector2(1, 0), KEY_UP: Vector2(0, -1), KEY_DOWN: Vector2(0, 1), KEY_LEFT: Vector2(-1, 0), KEY_RIGHT: Vector2(1, 0)}
const NOW := "  (now)"
const ARROWS := [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]

var guild: Control              # guildview.gd: the Workshop's stock and rules
var tabs: Array = []            # [{sid, name, state, needsAt}]
var stage: Stage
var fx: Fx
var master: Actor
var party := {}                 # hero id -> Actor
var site := ""                  # the open panel
var here := ""                  # the spot you stand at
var act := {}                   # what is being acted out: {kind, t, ...}
var spots := {}
var turned := false             # you moved the camera

var _town: Node3D
var _front: Array = []
var _gem: Node3D
var _path: Array = []
var _goal := ""                 # a click on a house: open it on arrival
var _keys := {}
var _hover := ""
var _guest: Actor               # the hero whose clothes you look at, when it isn't the Guild Master
var _who := "master"            # whose clothes
var _hero := ""                 # whose weapon
var _try := "-"                 # clothes on trial, "-" = none
var _over := Control.new()
var _box := PanelContainer.new()
var _list := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _marked := 0                # the button the arrow keys are on
var _bar := HFlowContainer.new()
var _leave := Button.new()
var _ask := Button.new()
var _ask_sid := ""
var _said := ""
var _said_t := 0.0
var _fade := 0.0
var _hits := {}                 # house -> its sign on the screen
var _views := {}                # house -> its box in the scene, for clicks


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	clip_contents = true
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL


func _ready() -> void:
	_box.mouse_filter = Control.MOUSE_FILTER_STOP
	_box.visible = false
	add_child(_box)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_box.add_child(_scroll)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	_scroll.add_child(_list)
	# The scroll bar keeps its place, shown or not: else it takes width from the text, the text gets higher, the box grows, the bar
	# goes, the text gets lower, and so on without end (a panel opened in a 480 x 1400 window crashed Godot, chaos seed 61022)
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	_list.minimum_size_changed.connect(_box_later)
	_bar.add_theme_constant_override("h_separation", 8)
	_bar.add_theme_constant_override("v_separation", 6)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bar)
	for b in [_leave, _ask]:
		b.focus_mode = Control.FOCUS_NONE
		_bar.add_child(b)
	_leave.pressed.connect(func(): _go(""))
	_ask.pressed.connect(func(): open_tab.emit(_ask_sid))
	_ask.visible = false
	_over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.draw.connect(_paint)
	add_child(_over)
	resized.connect(_lay_out.call_deferred)
	visibility_changed.connect(_seen)
	focus_exited.connect(_drop_keys)
	apply_cfg()


# ---------- in and out ----------

## Comes into the town. from: "guild", "camp" or "battle" (through the gate), "" (the middle of the square).
func enter(from := "") -> void:
	_open()
	var gate := from in ["camp", "battle", "battles"]
	master.put(spots["guild"] if from == "guild" else (spots["gate"] if gate else spots["start"]))
	master.face(master.global_position + Vector3(0.4, 0, 1), true)
	_home_cam()
	stage.cam.home(true)
	if gate and not _calm():
		_walk(spots["start"])
	_fade = 0.0 if _calm() else 0.35
	if is_visible_in_tree():
		grab_focus()


## Builds the scene from its beginning.
func _open() -> void:
	_close()
	stage = Stage.new()
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(stage)
	move_child(stage, 0)
	stage.env.ambient_light_energy = 0.95   # soft midday: faces under hats and hair stay readable
	fx = Fx.new()
	stage.world.add_child(fx)
	var pack := Actor.scene(Models.file("town", "res://realm/world/town.glb"))
	_town = pack.instantiate() if pack else _plain()
	stage.world.add_child(_town)
	_new_houses()
	_front = _town.find_children("fg_*", "", true, false)
	_gem = _houses.get("d20", _town.find_child("d20", true, false)) as Node3D
	_sway()
	spots = Walk.spots(_town)
	_views = {}
	for k in SITES:
		var n := _town.find_child(k, true, false)
		if _houses.has(k):
			_views[k] = Models.box(_houses[k])
		elif n is MeshInstance3D and n.mesh:
			_views[k] = (n as MeshInstance3D).transform * (n as MeshInstance3D).mesh.get_aabb()
	_walls = []
	_left_out = false
	for n in _town.get_children():
		if n is Node3D and n.visible and (_views.has(str(n.name)) or str(n.name).begins_with("bg_") or n in _houses.values()):
			_walls.append([n, Models.box(n).grow(0.2)])
	master = _figure("master")
	_party_in()


var _walls: Array = []          # [house or tree, its box]
var _left_out := false          # one of them is hidden right now


var _houses := {}               # part of the town -> the model that stands there instead


## One part of the town alone can come from a file of its own: models.json "town_guild", "town_forge", "town_gate" ... (any mesh name in
## town.glb). The old one is hidden, not removed. "at", "yaw" and "scale" place the new one; without them it keeps the town's own
## coordinates, as a part exported from town.blend does.
func _new_houses() -> void:
	_houses = {}
	for n: MeshInstance3D in _town.find_children("*", "MeshInstance3D", true, false):
		var key := "town_" + str(n.name)
		var path := Models.file(key, "")
		var pack := Actor.scene(path) if path != "" else null
		if pack == null:
			continue
		var own: Node3D = pack.instantiate()
		var at := Models.names(key, "at")
		if at.size() == 3 and at.all(func(v): return v is float):
			own.position += Vector3(at[0], at[1], at[2])
		own.rotation.y += deg_to_rad(Models.num(key, "yaw", 0.0))
		own.scale *= clampf(Models.num(key, "scale", 1.0), 0.01, 100.0)
		_town.add_child(own)
		n.visible = false
		_houses[str(n.name)] = own


## Trees and smoke move a little, unless motion is off. A sleeping stage stops them by itself.
func _sway() -> void:
	for p: AnimationPlayer in _town.find_children("*", "AnimationPlayer", true, false):
		for a in p.get_animation_list():
			if str(a).trim_suffix("*").to_lower().ends_with("sway"):
				p.get_animation(a).loop_mode = Animation.LOOP_LINEAR
				if _calm():
					p.stop()
				elif not p.is_playing():
					p.play(a)


## Everything of the 3D scene goes; settings, stock and tabs stay.
func _close() -> void:
	_shut_panel()
	_drop_keys()
	if stage:
		remove_child(stage)
		stage.queue_free()
	stage = null
	fx = null
	master = null
	_town = null
	_gem = null
	party = {}
	act = {}
	here = ""
	_front = []
	_path = []
	_goal = ""
	_hover = ""
	_hits = {}
	_said_t = 0.0
	turned = false


## No model: a floor and four blocks. Everything works just the same.
func _plain() -> Node3D:
	var root := Node3D.new()
	var bits := [["floor", Vector3(0, -0.05, 0.1), Vector3(15, 0.1, 9), "a89a80"], ["guild", Vector3(-3.9, 1.5, -5.4), Vector3(5, 3, 3), "4a6fb0"], ["kitchen", Vector3(3.2, 1.2, -5.4), Vector3(4, 2.4, 3), "d98040"],
		["forge", Vector3(7.6, 1.2, -3.2), Vector3(3, 2.4, 3), "505060"], ["gate", Vector3(-8.0, 1.2, 0.1), Vector3(0.8, 2.4, 3.6), "8a7a60"]]
	for b in bits:
		var m := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = b[2]
		m.mesh = mesh
		m.name = b[0]
		m.position = b[1]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(str(b[3]))
		m.material_override = mat
		root.add_child(m)
		m.owner = root   # so find_child sees it like a model's part
	return root


func _seen() -> void:
	if is_visible_in_tree():
		if stage:
			grab_focus()
	else:
		_drop_keys()
		if not visible:
			_close()   # another page: nothing of it runs or takes memory; enter() builds it again


func _go(to: String) -> void:
	_close()
	leave.emit(to)


func apply_cfg() -> void:
	var th := Theme.new()
	th.default_font = Cfg.font()
	th.default_font_size = Cfg.fs(14)
	_box.theme = th
	_bar.theme = th
	_leave.text = "Leave town (Esc)"
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(Look.col("panel"), 0.96)
	sb.border_color = Look.col("border")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(14)
	_box.add_theme_stylebox_override("panel", sb)
	for b in [_leave, _ask]:
		_dress_button(b, b == _ask)
	if stage:
		stage.refit()
		for a in party.values():
			a.queue_free()
		act = {}
		_party_in()
		_sway()
		_fit(master, "master")
		master.loop("idle")
		if site != "":
			_fill()
	_lay_out()


func _calm() -> bool:
	return bool(Cfg.data.get("calm", false))


## The tabs, as main.gd knows them: for "needs you" and for the gate's list.
func set_tabs(list: Array) -> void:
	var was := tabs.hash()
	tabs = list.filter(func(x): return x is Dictionary).duplicate(true)
	if tabs.hash() == was:
		return
	var asking := tabs.filter(func(x): return _num(x.get("needsAt")) > 0.0)
	asking.sort_custom(func(a, b): return _num(a["needsAt"]) < _num(b["needsAt"]))
	_ask.visible = not asking.is_empty()
	if not asking.is_empty():
		_ask_sid = str(asking[0].get("sid", ""))
		_ask.text = "! %s needs you: open it%s" % [str(asking[0].get("name", "A tab")).left(40), "  (+%d more)" % (asking.size() - 1) if asking.size() > 1 else ""]
	if site == "gate":
		_fill()
	_lay_out()


static func _num(v: Variant) -> float:
	return float(v) if v is float or v is int else 0.0


# ---------- who is there ----------

func _figure(id: String) -> Actor:
	var a := Actor.new()
	stage.world.add_child(a)
	a.setup(id)
	_fit(a, id)
	return a


func _fit(a: Actor, id: String) -> void:
	a.hold(Wardrobe.weapon(id))
	a.dress(Wear.worn(id))


## The five you fight with, each hero once.
func _heroes() -> Array:
	var out: Array = []
	if Cfg.data.get("sprites", true):
		for slot in Look.SLOTS:
			var id := Look.hero_pick(slot)
			if id == "":
				id = slot
			if not id in out:
				out.append(id)
	return out


func _party_in() -> void:
	party = {}
	var who := _heroes()
	for i in who.size():
		var a := _figure(who[i])
		party[who[i]] = a
		a.put(HANG[i % HANG.size()])
		a.face(a.global_position + Vector3(0.3 - 0.2 * i, 0, 1), true)
	if not party.has(_hero) or party[_hero].kind == "sprite":
		_hero = ""
		for h in party:
			if _hero == "" or (party[_hero].kind == "sprite" and party[h].kind != "sprite"):
				_hero = h


static func name_of(id: String) -> String:
	if id == "master":
		return "Guild Master"
	for h in Cfg.HERO_CHOICES:
		if h[1] == id:
			return str(h[0]).trim_suffix(" (classic)")
	return id.capitalize()


# ---------- walking ----------

## Walks to the nearest place to p that you can stand on.
func _walk(p: Vector3, goal := "") -> void:
	if master == null:
		return
	_path = Walk.path(master.position, p)
	_goal = goal
	_step()


func _step() -> void:
	if not _path.is_empty():
		master.walk_to(_path.pop_front())


func _drop_keys() -> void:
	if not _keys.is_empty() and master:
		master.walk_to(master.position)
	_keys = {}


func _steer() -> void:
	var d := Vector2.ZERO
	for k in _keys:
		d += _keys[k]
	if _keys.is_empty():
		return
	_path = []
	_goal = ""
	if d == Vector2.ZERO:
		master.walk_to(master.position)
		return
	var v := Vector3(d.x, 0, d.y).normalized().rotated(Vector3.UP, stage.cam.yaw) * 0.5
	var to := Walk.near(master.position + v)
	if to.distance_to(master.position) > 0.02:
		master.walk_to(to)
	else:
		if master.walking:
			master.walk_to(master.position)
		master.face(master.global_position + v)


func _process(delta: float) -> void:
	if stage == null or not stage.awake or not is_visible_in_tree():
		return
	var dt := minf(delta, 0.1)
	_fade = maxf(0.0, _fade - dt)
	_said_t = maxf(0.0, _said_t - dt)
	_steer()
	if not master.walking and _keys.is_empty():
		if not _path.is_empty():
			_step()
		elif _goal != "":
			var g := _goal
			_goal = ""
			_show_panel(g)
	here = ""
	for k in SITES:
		if master.position.distance_to(spots[k]) < NEAR:
			here = k
	if site != "" and here != site:
		_shut_panel()   # you walked away
	_make_way()
	_play(dt)
	if _gem and not _calm():
		_gem.rotate_y(dt * 0.6)
	_camera()
	var lively: bool = master.walking or not act.is_empty() or stage.cam.moving() or fx.busy() > 0 or party.values().any(func(a): return a.walking)
	stage.fps = 30.0 if lively else 15.0
	_over.queue_redraw()


## Whoever stands in your way steps aside, and goes back when you're gone.
func _make_way() -> void:
	if str(act.get("kind", "")) == "meal":
		return
	var i := -1
	for id in party:
		i += 1
		if str(act.get("hero", "")) == id:
			continue
		var a: Actor = party[id]
		var spot: Vector3 = _stand() if site == "forge" and id == _hero and a.kind != "sprite" else HANG[i % HANG.size()]
		var gap: Vector3 = a.position - master.position
		if gap.length() < 0.75 and master.walking:
			a.walk_to(_aside(a, gap), 0.25)
		elif not a.walking and a.position.distance_to(spot) > 0.05 and master.position.distance_to(spot) > 1.1:
			var to := _round(a, spot)
			a.walk_to(to, a.position.distance_to(to) / (Actor.RUN if site == "forge" else 2.5))
		elif not a.walking and not a.busy():
			a.face(master.global_position if gap.length() < 2.2 else a.global_position + Vector3(0.3 - 0.2 * i, 0, 1))


## The way to a spot leads round whoever stands on it, not through them: first to the point in front of that friend.
func _round(a: Actor, to: Vector3) -> Vector3:
	var way := to - a.position
	for x: Actor in party.values():
		if x == a or x.position.distance_to(a.position) < 0.3:
			continue
		var u := clampf((x.position - a.position).dot(way) / maxf(0.001, way.length_squared()), 0.0, 1.0)
		if u > 0.0 and u < 1.0 and x.position.distance_to(a.position + way * u) < 0.6:
			var past := Walk.near(x.position + Vector3(0, 0, 0.95))
			if past.distance_to(a.position) > 0.3 and past.distance_to(x.position) > 0.7:
				return past
	return to


## One step to the side of the Guild Master's way, where nobody else stands. (Straight away from the Guild Master, they were pushed along
## in front of them, into the next one.)
func _aside(a: Actor, gap: Vector3) -> Vector3:
	var ahead := Vector3(sin(master.rotation.y), 0, cos(master.rotation.y))
	var across := Vector3(ahead.z, 0, -ahead.x)
	var best := a.position
	var room := -1.0
	for s in [1.0, -1.0] if gap.dot(across) >= 0.0 else [-1.0, 1.0]:
		var p := Walk.near(a.position - across * gap.dot(across) + across * s * 1.0)
		var free := p.distance_to(master.position)
		for x in party.values():
			if x != a:
				free = minf(free, p.distance_to(x.position))
		if free > 0.75:
			return p
		if free > room:
			room = free
			best = p
	return best


# ---------- the camera ----------

func _home_cam() -> void:
	var cam: Stage.Rig = stage.cam
	var ratio := maxf(0.4, size.x / maxf(1.0, size.y))
	var half := tan(deg_to_rad(cam.lens.fov * 0.5))
	cam.home_yaw = 0.0
	cam.home_pitch = 0.54
	cam.home_dist = clampf(maxf(14.5 / (2.0 * half * ratio), 7.6 / (2.0 * half)), 12.0, 26.0)
	cam.home_aim = _look_at()


## A little behind the middle, following the Guild Master half way.
func _look_at() -> Vector3:
	if _calm():
		return Vector3(-0.3, 1.0, -1.4)
	var p := master.position
	return Vector3(p.x * 0.5, 1.0, clampf(p.z * 0.4 - 1.4, -2.7, 0.2))


func _camera() -> void:
	var cam: Stage.Rig = stage.cam
	cam.home_aim = _look_at()
	var aim := cam.home_aim
	if site != "":
		# The panel covers one side: what counts moves to the middle of the rest
		var free := _free()
		var dist: float = {"guild": 7.0, "kitchen": 12.0, "forge": 9.5, "gate": 14.0}[site]
		if _narrow():
			dist *= 1.5
		aim = (spots[site] as Vector3) + ({"guild": Vector3(0, 0.95, 0), "kitchen": Vector3(-0.7, 0.9, 0.9), "forge": Vector3(-0.2, 1.0, 0), "gate": Vector3(0.6, 1.3, 0)}[site] as Vector3)
		var high := 2.0 * dist * tan(deg_to_rad(cam.lens.fov * 0.5))   # metres from top to bottom
		var off := (size * 0.5 - free.get_center()) / maxf(1.0, size.y) * high   # no height yet: the camera would be lost for good
		aim += Vector3(off.x, 0, 0).rotated(Vector3.UP, cam.yaw) - Vector3(0, off.y, 0)
		cam.dist = dist
	elif not turned:
		cam.dist = cam.home_dist
	if not turned:
		cam.pitch = 0.36 if site == "guild" else cam.home_pitch
	cam.aim = aim
	if _calm() and cam.moving():   # cuts instead of gliding
		cam._now = [cam.aim, cam.yaw, cam.pitch, cam.dist]
		cam._place()
	var front: bool = absf(wrapf(cam.yaw - cam.home_yaw, -PI, PI)) < 0.65 and site == ""
	for n in _front:
		(n as Node3D).visible = front
	# Turned by you: a house or tree between the camera and the Guild Master is left out while it stands in the way
	if turned or _left_out:
		var eye := cam.lens.global_position
		var who := master.global_position + Vector3(0, 1.0, 0)
		_left_out = false
		for w in _walls:
			var away: bool = turned and (w[1] as AABB).intersects_segment(eye, who)
			(w[0] as Node3D).visible = not away
			_left_out = _left_out or away


## The part of the picture no panel covers.
func _free() -> Rect2:
	var r := Rect2(Vector2.ZERO, size)
	if _box.visible:
		if _narrow():
			r.size.y = _box.position.y
		else:
			r.size.x = _box.position.x
	return r


func _narrow() -> bool:
	return size.x < 460.0 * Cfg.scale()


func home() -> void:
	turned = false
	if stage:
		stage.cam.home()


# ---------- the mouse and the keys ----------

## The house under a point of the screen.
func _at(p: Vector2) -> String:
	for k in _hits:
		if (_hits[k] as Rect2).has_point(p):
			return k
	var ray := _ray(p)
	var best := ""
	var far := 1.0e9
	for k in _views:
		var hit: Variant = (_views[k] as AABB).intersects_ray(ray[0], ray[1])
		if hit is Vector3 and (hit as Vector3).distance_to(ray[0]) < far:
			far = (hit as Vector3).distance_to(ray[0])
			best = k
	return best


func _ray(p: Vector2) -> Array:
	var lens: Camera3D = stage.cam.lens
	return [lens.project_ray_origin(p / stage.k), lens.project_ray_normal(p / stage.k)]


## The ground under a point of the screen; where you stand when there is none.
func _ground(p: Vector2) -> Vector3:
	var r := _ray(p)
	var from: Vector3 = r[0]
	var to: Vector3 = r[1]
	return master.position if to.y > -0.01 else from + to * (-from.y / to.y)


func click(p: Vector2) -> void:
	if stage == null or not p.is_finite():
		return
	var g := Walk.near(_ground(p))
	# A house's box reaches a little over the square: ground you can stand on wins, unless it's the sign you hit
	var k := _at(p)
	if k != "" and not ((_hits.has(k) and (_hits[k] as Rect2).has_point(p)) or g.distance_to(_ground(p)) > 0.05):
		k = ""
	if k != "":
		visit(k)
		return
	_walk(g)
	if not _calm():
		fx.ring(g, Color("fff2b0"), 0.35, 0.4)


## Goes to a house and opens its panel there.
func visit(k: String) -> void:
	if stage == null or not SITES.has(k):
		return
	if master.position.distance_to(spots[k]) < AT:
		_show_panel(k)
	elif site != k:
		_shut_panel()
		_walk(spots[k], k)


func _gui_input(ev: InputEvent) -> void:
	if stage == null:
		return
	if ev is InputEventMouseMotion:
		if ev.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
			turned = true
			stage.cam.orbit(-ev.relative.x * 0.008)
			stage.cam.tilt(ev.relative.y * 0.005)
			stage.cam.pitch = clampf(stage.cam.pitch, 0.3, 1.2)
			accept_event()
		else:
			_hover = _at(ev.position)
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _hover != "" else Control.CURSOR_ARROW
	elif ev is InputEventMouseButton and ev.pressed:
		grab_focus()
		match ev.button_index:
			MOUSE_BUTTON_LEFT:
				click(ev.position)
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if site == "":
					turned = true
					stage.cam.zoom(1.12 if ev.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.12)
			MOUSE_BUTTON_RIGHT:
				if ev.double_click:
					home()
		accept_event()
	elif ev is InputEventKey:
		if _key(ev):
			accept_event()


## True when the key was for the town. Everything else (numbers, M, F8, anything with Ctrl) stays GRIND's.
func _key(ev: InputEventKey) -> bool:
	if ev.ctrl_pressed or ev.alt_pressed or ev.meta_pressed:
		return false
	var k := ev.keycode
	if WAYS.has(k):
		if not ev.pressed:   # first, so a key held while a panel opened doesn't stick
			_keys.erase(k)
			if _keys.is_empty() and _path.is_empty() and _goal == "" and master:
				master.walk_to(master.position)
		elif site != "" and k in ARROWS:
			_mark(1 if k in [KEY_DOWN, KEY_RIGHT] else -1)
		elif not ev.echo:
			_keys[k] = WAYS[k]
		return true
	if not k in [KEY_E, KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE, KEY_HOME]:
		return false
	if not ev.pressed or ev.echo:
		return true
	match k:
		KEY_ESCAPE:
			_go("")
		KEY_HOME:
			home()
		_:
			var b := _buttons()
			if site != "" and _marked < b.size():
				(b[_marked] as Button).pressed.emit()
			elif site == "" and here != "":
				visit(here)
	return true


# ---------- the panels ----------

func _show_panel(k: String) -> void:
	if site == k or stage == null:
		return
	site = k
	_marked = 0
	_keys = {}
	if k == "guild":
		master.face(master.global_position + Vector3(0.1, 0, 1))   # to the camera
	elif k == "gate":
		master.face(master.global_position + Vector3(-1, 0, 0.4))
	elif k == "forge":
		master.face(spots["anvil"])
	else:
		master.face(master.global_position + Vector3(-0.4, 0, 1))
	_fill()
	_marked = maxi(0, _buttons().find_custom(func(b): return str(b.text).ends_with(NOW)))


func _shut_panel() -> void:
	if _try != "-" and _who == "master" and master:   # clothes you only tried on go back on their hook
		_fit(master, "master")
	if _guest:
		_guest.queue_free()
		_guest = null
	_who = "master"
	site = ""
	_try = "-"
	_box.visible = false


func _fill() -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_text(SITES[site], 18, Look.col("gold")).add_theme_font_override("font", Cfg.heading_font())
	match site:
		"guild":
			_guild_panel()
		"kitchen":
			_kitchen_panel()
		"forge":
			_forge_panel()
		"gate":
			_gate_panel()
	_choice("Close", _shut_panel)
	_marked = clampi(_marked, 0, maxi(0, _buttons().size() - 1))
	_box.visible = true
	_lay_out()


func _text(s: String, fs: int, c: Color) -> Label:
	var l := Label.new()
	l.text = s
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", Cfg.fs(fs))
	l.add_theme_color_override("font_color", c)
	_list.add_child(l)
	return l


## One button of the panel. on: chosen now.
func _choice(s: String, what: Callable, on := false) -> void:
	var b := Button.new()
	b.text = s + (NOW if on else "")
	b.focus_mode = Control.FOCUS_NONE
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dress_button(b, on)
	b.pressed.connect(what)
	b.mouse_entered.connect(func(): _marked = maxi(0, _buttons().find(b)))
	_list.add_child(b)


func _dress_button(b: Button, on := false) -> void:
	b.add_theme_font_size_override("font_size", Cfg.fs(14))
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(Look.col("bg").lerp(Look.col("accent"), {"normal": 0.12, "hover": 0.3, "pressed": 0.45, "disabled": 0.04}[st]), 0.96)
		sb.border_color = Look.col("gold") if on else Color(Look.col("border"), 0.4 if st == "disabled" else 1.0)
		sb.set_border_width_all(2 if on else 1)
		sb.set_corner_radius_all(6)
		sb.content_margin_left = 12
		sb.content_margin_right = 12
		sb.content_margin_top = 7
		sb.content_margin_bottom = 7
		b.add_theme_stylebox_override(st, sb)
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(c, Look.col("gold") if on else Look.col("text"))
	b.add_theme_color_override("font_disabled_color", Color(Look.col("text"), 0.75))


func _buttons() -> Array:
	return _list.get_children().filter(func(c): return c is Button and not c.disabled)


func _mark(by: int) -> void:
	var b := _buttons()
	if not b.is_empty():
		_marked = posmod(_marked + by, b.size())
		_scroll.ensure_control_visible(b[_marked])


func _lay_out() -> void:
	if not is_inside_tree() or size.x < 10.0:
		return
	_bar.position = Vector2(10, 10)
	_bar.size = Vector2(size.x - 20.0, 0)
	if stage:
		_home_cam()
	if not _box.visible:
		return
	var top := _bar_end() + 6.0
	var tall := size.y - top - 10.0
	var wide := clampf(size.x * 0.4, 290.0, 270.0 + 130.0 * Cfg.scale())
	if _narrow():   # the panel lies below
		wide = size.x - 20.0
		tall = maxf(120.0, size.y * 0.5)
	_box.size = Vector2(wide, _box.size.y)
	_list.size.x = wide - 28.0
	_room = [wide, tall, top]
	_box_h()


var _room := []                 # the panel's width, greatest height and top

## Once a frame at most, however often the text changes its mind.
func _box_later() -> void:
	if is_inside_tree() and not get_tree().process_frame.is_connected(_box_h):
		get_tree().process_frame.connect(_box_h, CONNECT_ONE_SHOT)


## As high as its text; again whenever that changes, for wrapped text only knows its height once it has its width.
func _box_h() -> void:
	if _room.is_empty() or not _box.visible:
		return
	var wide: float = _room[0]
	var tall: float = _room[1]
	var top: float = _room[2]
	_box.size = Vector2(wide, minf(_list.get_combined_minimum_size().y + 30.0, tall))
	_box.position = Vector2(10, size.y - _box.size.y - 10.0) if _narrow() else Vector2(size.x - wide - 10.0, top)


func _bar_end() -> float:
	var y := 10.0
	for b in [_leave, _ask]:
		if b.visible:
			y = maxf(y, _bar.position.y + b.position.y + b.get_combined_minimum_size().y)
	return y


## [Claude's level over all rebirths, finished quests].
func _progress() -> Array:
	var m: Dictionary = guild.model if guild and guild.get("model") is Dictionary else {}
	var lv: Dictionary = m.get("level", {}) if m.get("level") is Dictionary else {}
	return [int(_num(lv.get("life", lv.get("level", 0)))), (m.get("done", []) as Array).size() if m.get("done") is Array else 0]


# --- Guild: clothes ---

func _guild_panel() -> void:
	var p := _progress()
	var who := ["master"] + _heroes().filter(func(h): return Wear.list(h).size() > 1)
	if not _who in who:
		_who = "master"
	if who.size() > 1:
		_text("Whose clothes?", 13, Look.col("text"))
		for h in who:
			_choice(name_of(h), _pick_who.bind(h), h == _who)
	_text(name_of(_who) + " wears", 15, Look.col("text"))
	var now := Wear.worn(_who)
	for o in Wear.list(_who):
		var open: bool = Wear.open(o, p[0], p[1]) or o[0] == now   # what you wear is never taken away
		_choice(str(o[1]) if open else "%s: locked, %s. Press to try it on." % [o[1], Wear.how(o)], _wear.bind(str(o[0]), open), o[0] == now)
	if _try != "-":
		_text("Only trying it on. It goes back when you leave.", 13, Look.col("gold"))
	_text("You: Claude level %d, %d finished quests. Clothes are looks only." % p, 12, Look.col("text"))


func _pick_who(h: String) -> void:
	if _try != "-" and _who == "master":
		_fit(master, "master")
	_who = h
	_try = "-"
	if _guest:
		_guest.queue_free()
		_guest = null
	if h != "master":
		_guest = _figure(h)
		_guest.put(Walk.near(spots["guild"] + Vector3(1.0, 0, 0.3)))
		_guest.face(_guest.global_position + Vector3(-0.1, 0, 1), true)
	_fill()


func _wear(id: String, open: bool) -> void:
	var a := master if _who == "master" else _guest
	if a == null:
		return
	if open and Wear.worn(_who) != id:
		Wardrobe.set_outfit(_who, id)
		dressed.emit()
		a.play("cheer")
		if party.has(_who):
			party[_who].dress(id)
	_try = "-" if open else id
	a.dress(id)
	if not _calm():
		fx.ring(a.position, Look.col("gold"), 0.9, 0.5)
	_fill()


# --- Kitchen: the Workshop's treat ---

func _meal_left() -> int:
	return maxi(0, ceili((_num(Cfg.camp_meal.get("until")) - Time.get_unix_time_from_system()) / 60.0))


func _kitchen_panel() -> void:
	if str(act.get("kind", "")) == "meal":
		_text("%s for everyone!" % act["name"], 15, Look.col("text"))
	elif guild == null or not guild.has_method("eat_treat"):
		_text("The kitchen is closed. You can cook in the Workshop.", 14, Look.col("text"))
	elif bool(guild.get("practice")):
		_text("Practice is on in the Workshop: nothing is used or saved.", 14, Look.col("text"))
		_choice("Treat the party (practice)", _treat)
	elif _meal_left() > 0:
		var what := str(Cfg.camp_meal.get("what", "a treat"))
		_text("The party is still enjoying %s: %d min left." % ["Blue Leaf Tea" if what == "tea" else what, _meal_left()], 14, Look.col("text"))
	else:
		var t: Dictionary = guild.party_treat()
		if t.is_empty():
			_text("Nothing to cook with right now. Ingredients drop from finished quests, and what you protected stays on its shelf.", 14, Look.col("text"))
		else:
			_text("From your Workshop shelf, at the usual cost.", 13, Look.col("text"))
			_choice(str(guild._treat_text(t)), _treat)
	_choice("Open the Workshop", _go.bind("workshop"))


## Paid and saved by the Workshop first; then they eat. A second press finds a meal under way.
func _treat() -> void:
	if stage == null or not act.is_empty() or guild == null or not guild.has_method("eat_treat"):
		return
	if _meal_left() > 0 and not bool(guild.get("practice")):
		return
	var got: Variant = guild.eat_treat()
	if got is Dictionary and bool(got.get("ok", false)):
		act = {"kind": "meal", "t": 0.0, "step": 0, "name": str(got.get("name", "A treat")), "item": "bowl" if str(got.get("kind", "")) in ["soup", "fruit", "tea"] else "treat"}
	else:
		_say(str(got.get("why", "That didn't work.")) if got is Dictionary else "That didn't work.")
	if site == "kitchen":
		_fill()


# --- Forge: one hero's weapon ---

func _forge_panel() -> void:
	if party.is_empty():
		_text("Nobody is here: the heroes are switched off in Settings.", 14, Look.col("text"))
		return
	_text("Whose weapon?", 13, Look.col("text"))
	var flat := party.keys().filter(func(h): return party[h].kind == "sprite").map(name_of)
	for h in party:
		if party[h].kind != "sprite":
			_choice(name_of(h), _pick_hero.bind(h), h == _hero)
	if not flat.is_empty():
		_text("No 3D figure yet: %s." % ", ".join(flat), 12, Look.col("text"))
	if party[_hero].kind == "sprite":
		return
	_text(name_of(_hero) + " fights with", 15, Look.col("text"))
	for w in Wardrobe.choices(_hero).filter(func(x): return x[0] in ["", "sword-ember"]):
		_choice(w[1], _arm.bind(w[0]), w[0] == Wardrobe.weapon(_hero))
	_text("Looks only: it changes nothing about a fight.", 12, Look.col("text"))


## Where the hero stands whose weapon it is.
func _stand() -> Vector3:
	return Walk.near(spots["forge"] + Vector3(-1.2, 0, 0.35))


func _pick_hero(h: String) -> void:
	_hero = h
	_fill()


func _arm(item: String) -> void:
	if not party.has(_hero) or Wardrobe.weapon(_hero) == item:
		return
	Wardrobe.set_weapon(_hero, item)
	dressed.emit()
	_end_act()
	act = {"kind": "forge", "t": 0.0, "hero": _hero, "step": 0, "blows": 0}
	_fit(party[_hero], _hero)
	party[_hero].hold("sword-ember" if item == "" else "")   # the old one until the last blow
	_fill()


# --- the gate ---

func _gate_panel() -> void:
	var fights := tabs.filter(func(x): return str(x.get("state", "")) == "working")
	_text("No fight right now. The rooms show your party at camp." if fights.is_empty() else "%d fight%s going on." % [fights.size(), "" if fights.size() == 1 else "s"], 14, Look.col("text"))
	_choice("Go to the battles", _out.bind(""))
	for x in fights.slice(0, 5):
		_choice("Watch " + str(x.get("name", "a tab")).left(40), _out.bind(str(x.get("sid", ""))))


func _out(sid: String) -> void:
	_close()
	to_battle.emit(sid)


# ---------- acted out ----------

func _end_act() -> void:
	act = {}
	for h in party:
		_fit(party[h], h)
		party[h].loop("idle")
	if master:
		master.hold(Wardrobe.weapon("master"))
		master.loop("idle")


func _play(dt: float) -> void:
	if act.is_empty():
		return
	act["t"] += dt
	if act["kind"] == "meal":
		_play_meal()
	else:
		_play_forge()


func _seat(i: int, n: int) -> Vector3:
	var ang := lerpf(PI * 1.05, -PI * 0.05, 0.5 if n == 1 else float(i) / (n - 1))
	return Walk.near(TABLE + Vector3(cos(ang) * 1.85, 0, -sin(ang) * 1.0))


func _play_meal() -> void:
	var t: float = act["t"]
	var i := 0
	if act["step"] == 0:
		act["step"] = 1
		if site == "kitchen":
			master.hold("ladle")
			master.loop("stir")
		for h in party:
			party[h].loop("sit")
			party[h].walk_to(_seat(i, party.size()), COOK_S - 0.1 * i)
			i += 1
	elif act["step"] == 1 and t >= COOK_S:
		act["step"] = 2
		master.hold(Wardrobe.weapon("master"))
		master.loop("idle")
		if site == "kitchen":
			master.play("wave")
		for h in party:
			party[h].face(party[h].global_position + Vector3(0, 0, 1).lerp((TABLE - party[h].position).normalized(), 0.45))
			party[h].hold(act["item"])
	elif act["step"] in [2, 3]:
		if act["step"] == 2 and t >= COOK_S + EAT_S - 1.0:
			act["step"] = 3
			for h in party if not _calm() else {}:
				fx.pluses(party[h].position, Color("ffd070"), 4)
		for h in party:   # they don't all bite at once
			var a: Actor = party[h]
			var due := COOK_S + 0.2 + 0.4 * i
			i += 1
			if not a.walking and not a.busy() and t >= due and t < COOK_S + EAT_S - 1.2:
				a.play("sit_eat" if a.has_move("sit_eat") else "eat")
		if t >= COOK_S + EAT_S:
			_end_act()
			if site == "kitchen":
				_fill()


func _play_forge() -> void:
	var t: float = act["t"]
	var a: Actor = party[act["hero"]]
	var spot := _stand()
	if act["step"] == 0:
		act["step"] = 1
		var far := a.position.distance_to(spot)
		act["at"] = 0.3 + far / Actor.RUN
		if far > 0.05:
			a.walk_to(spot)
		if site == "forge":
			master.hold("wrench")
	elif act["step"] == 1 and t >= float(act["at"]):
		a.face(spots["anvil"])
		if int(act["blows"]) < 3:
			act["blows"] += 1
			if site == "forge":
				master.face(spots["anvil"])
				act["at"] = t + master.play("hammer", 1.25)
			else:
				act["at"] = t + 0.6
			act["lands"] = t + Actor.lands("hammer", 1.25)
		else:
			act["step"] = 2
			act["at"] = t + 1.6
			_fit(a, act["hero"])
			a.face(a.global_position + Vector3(-0.2, 0, 1))
			a.play("cheer")
			a.flash(Color("ffcf70"), 0.18)
			master.hold(Wardrobe.weapon("master"))
			if not _calm():
				fx.ring(a.position, Color("ff9a40"), 1.0, 0.6)
	elif act["step"] == 2 and t >= float(act["at"]) and site != "forge":
		_end_act()   # the hero shows it off as long as you stand there
	if act.has("lands") and t >= float(act["lands"]):
		act.erase("lands")
		if not _calm():
			fx.sparks(spots["anvil"], Color("ffb040"), 8, 0.8)


# ---------- letters over the picture ----------

func _say(s: String) -> void:
	_said = s
	_said_t = 4.0


func _label(s: String, at: Vector2, fs: int, c: Color, hot := false) -> Rect2:
	var f := Cfg.bold_font()
	var free := _free()
	var sz := f.get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_CENTER, free.size.x - 30.0, fs)
	var top := _bar_end() + 6.0
	var r := Rect2(at - Vector2(sz.x * 0.5 + 9.0, sz.y + 6.0), sz + Vector2(18, 8))
	r.position.x = clampf(r.position.x, 4.0, maxf(4.0, free.end.x - r.size.x - 4.0))
	r.position.y = clampf(r.position.y, top, maxf(top, free.end.y - r.size.y - 4.0))
	_over.draw_rect(r, Color(0.05, 0.04, 0.1, 0.92 if hot else 0.74), true)
	if hot:
		_over.draw_rect(r, Look.col("gold"), false, 2.0)
	_over.draw_multiline_string(f, r.position + Vector2(9, 4 + f.get_ascent(fs)), s, HORIZONTAL_ALIGNMENT_CENTER, sz.x + 1.0, fs, -1, c)
	return r


func _paint() -> void:
	if stage == null or master == null:
		return
	_hits = {}
	var over := func(a: Actor) -> Vector2: return stage.spot(a.head_top()) - Vector2(0, 8)
	if site == "":
		for k in SITES:
			var p := stage.spot(SIGN[k])
			if p.x > -9000.0:
				var hot: bool = k == _hover or k == here
				_hits[k] = _label(SITES[k], p, Cfg.fs(14), Look.col("gold") if hot else Color.WHITE, hot)
		if here != "" and not master.walking:
			_label("E: " + str({"guild": "clothes", "kitchen": "treat the party", "forge": "weapons", "gate": "battles"}[here]), over.call(master), Cfg.fs(13), Look.col("gold"))
	elif site == "guild":
		_label(name_of(_who), over.call(_guest if _guest else master), Cfg.fs(13), Color.WHITE)
	elif site == "forge" and party.has(_hero):
		_label(name_of(_hero), over.call(party[_hero]), Cfg.fs(13), Color.WHITE)
	var b := _buttons() if site != "" else []
	if has_focus() and _marked < b.size():   # where the arrow keys are
		var r: Rect2 = (b[_marked] as Control).get_global_rect()
		r.position -= global_position
		r = r.intersection(Rect2(_box.position, _box.size).grow(-8.0))
		if r.has_area():
			_over.draw_rect(r.grow(2.0), Look.col("accent"), false, 3.0)
	var free := _free()
	if _said_t > 0.0:
		_label(_said, Vector2(free.get_center().x, free.end.y - 8.0), Cfg.fs(14), Color("ffb0a0"))
	elif site == "":
		var tip := "Click or WASD: walk · E: go in · right-drag: turn · wheel: zoom" if has_focus() else "Click the town to walk"
		if Cfg.bold_font().get_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, -1, Cfg.fs(12)).x > size.x - 30.0:
			tip = "Click: walk · E: go in"
		_label(tip, Vector2(size.x * 0.5, size.y - 6.0), Cfg.fs(12), Color(1, 1, 1, 0.85))
	if _fade > 0.0:
		_over.draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.02, 0.05, _fade / 0.35), true)
