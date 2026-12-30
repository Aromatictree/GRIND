extends Node3D
## One character on a 3D stage (2026-12-28). The body is, in this order: the real model (realm/actors/hero_<id>.glb,
## foe_<id>.glb or <id>.glb), the character's own sprite standing up in the scene, or a coloured capsule. All three answer to
## the same calls, so a scene never has to know which one it got.
##
## A model faces +Z. `play` runs a move once and falls back to the current `loop`; "down" stays down until something else plays.

signal arrived                  # the last walk_to is done (a newer walk_to replaces the older one: this comes once, for the newest)

const Look := preload("res://skin.gd")
const Models := preload("res://realm/models.gd")
const LOOPS := ["idle", "ready", "run", "sit", "sit_eat", "pour", "stir", "roll", "burn", "sway"]
## When a blow, shot or spell lands, in seconds from the start of the move at speed 1. A model with other times says so in models.json.
const LANDS := {"slash": 0.40, "shoot": 0.45, "shoot_cannon": 0.45, "cast": 0.50, "heal": 0.50, "hammer": 0.35, "attack": 0.45}
## How long a move lasts when the body has no such animation of its own.
const SECS := {"slash": 0.8, "shoot": 0.9, "cast": 1.0, "heal": 1.0, "hit": 0.45, "down": 0.7, "rise": 0.7, "cheer": 1.2, "wave": 1.0, "eat": 1.4, "hammer": 0.7, "attack": 0.9, "die": 0.9, "spawn": 0.8}
const INSTEAD := {"ready": "idle", "attack": "slash", "die": "down", "spawn": "rise"}
const COLORS := {"patch-knight": "4a5a8c", "redline": "d2283c", "voidcast": "8a5bd6", "saint-failsafe": "e8dcb0", "query": "3aa6a0", "ping": "e8a04a", "lady-latency": "e06ba8", "master": "c79a4a"}
const ITEM_COLORS := {"sword-iron": "c8d0dc", "sword-ember": "ff7a30", "bow": "a8743c", "staff": "8a5bd6", "lantern-staff": "ffd070"}
const RUN := 4.2                # metres a second

static var _packs := {}         # path -> PackedScene or null
## Materials nobody shows, one of each sort that comes and goes (a flash, a see-through body, a spark). Godot throws a sort's program away
## with its last material and builds it anew for the next one: under OpenGL the window stood still for 0.2 to 1 second, again and again in
## every fight (measured 2026-12-30). These keep the programs.
static var _kept := {}
static var _sheets := {}        # sprite id -> {tex, cell, rows, left, used, tall, px}

var id := ""
var key := ""                   # its entry in models.json, "" when the body isn't a model
var kind := ""                  # "model", "sprite" or "capsule"
var tall := 1.7
var wide := 0.45
var tint := Color.WHITE:         # a sprite takes no light: a dim place tints it instead
	set(v):
		tint = v
		if _sprite and _flash <= 0.0:
			_sprite.modulate = v
var anim := ""                  # what plays now
var outfit := ""
var held := {}                  # hand -> item id
var walking := false
var speed := RUN
var skeleton: Skeleton3D        # null unless kind is "model"; yours to pose after pausing `player`
var player: AnimationPlayer     # the same
var pace: Node:                 # a stage: the body moves only for its pictures, not on every frame of the window (skinning is costly)
	set(v):
		pace = v
		_behind = 0.0
		if player:
			player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL if v else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
var _behind := 0.0

var _body: Node3D               # bobs, leans and squashes; the actor itself only walks and turns
var _model: Node3D
var _names := {}                # our name -> the animation's name in the file
var _sprite: Sprite3D
var _sheet := {}
var _blob: MeshInstance3D
var _grips := {}
var _items := {}
var _loop := "idle"
var _t := 0.0                   # seconds into the current move
var _len := 0.0                 # its length; 0 = a loop
var _rate := 1.0
var _to := Vector3.ZERO
var _yaw := 0.0
var _flash := 0.0
var _flash_mat: StandardMaterial3D
var _meshes: Array = []
var _own_weapon: Node3D         # the model's own weapon; put away while the right hand holds an item


## Builds the body. "hero_ping", "ping" and "foe_glitchmite" all work; so do the ids of the 2D sheets ("s:finder", "rubber-duck").
func setup(who: String) -> void:
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()
	id = who.trim_prefix("hero_").trim_prefix("foe_")
	player = null
	skeleton = null
	_model = null
	_sprite = null
	_names = {}
	_grips = {}
	_items = {}
	held = {}
	_meshes = []
	_own_weapon = null
	anim = ""
	_len = 0.0
	_body = Node3D.new()
	add_child(_body)
	var pack: PackedScene = null
	var bare := id.trim_prefix("s:")   # a helper's 2D sheet is "s:finder", its model hero_finder.glb
	key = ""
	for p in ["hero_" + bare, "foe_" + bare, bare]:
		pack = scene(Models.file(p, "res://realm/actors/%s.glb" % p))
		if pack:
			key = p
			break
	if pack:
		_from_model(pack)
	else:
		_sheet = _sheet_of(id)
		if not _sheet.is_empty():
			_from_sprite()
		else:
			_from_capsule()
	_blob = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE * wide * 3.0
	q.orientation = PlaneMesh.FACE_Y
	_blob.mesh = q
	var bm := ShaderMaterial.new()
	bm.shader = preload("res://realm/blob.gdshader")
	_blob.material_override = bm
	_blob.position.y = 0.025
	_blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_blob)
	dress("")
	loop("idle")


static func keep(sort: String, m: Material) -> void:
	if not _kept.has(sort):
		_kept[sort] = m.duplicate()
		_kept[sort].get_rid()   # only now does it really have the program


## A packed model, or null when it isn't there (yet) or can't be read. Kept, so a second one costs nothing.
static func scene(path: String) -> PackedScene:
	if not _packs.has(path):
		_packs[path] = Models.scene(path)
	return _packs[path]


func _from_model(pack: PackedScene) -> void:
	kind = "model"
	_model = pack.instantiate()
	_body.add_child(_model)
	_model.scale *= clampf(Models.num(key, "scale", 1.0), 0.01, 100.0)
	_model.rotation.y += deg_to_rad(Models.num(key, "yaw", 0.0))
	for n in _model.find_children("*", "", true, false):
		if n is AnimationPlayer and player == null:
			player = n
		elif n is Skeleton3D and skeleton == null:
			skeleton = n
		elif n is MeshInstance3D:
			_meshes.append(n)
			if str(n.name) == "weapon":
				_own_weapon = n
	if player:
		for a in player.get_animation_list():
			var nm := str(a).get_slice("|", str(a).get_slice_count("|") - 1).trim_suffix("*").to_lower()
			_names[nm] = a
			if nm in LOOPS:
				player.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	var box := _bounds()
	if box.size.y > 0.2:
		tall = box.end.y
		wide = clampf(maxf(box.size.x, box.size.z) * 0.32, 0.25, 1.6)


## The model's size in its rest pose, in our own space.
func _bounds() -> AABB:
	var out := AABB()
	var first := true
	for m in _meshes:
		var mi: MeshInstance3D = m
		if mi.mesh == null:
			continue
		var x := Transform3D.IDENTITY
		var n: Node = mi
		while n != self and n is Node3D:
			x = (n as Node3D).transform * x
			n = n.get_parent()
		var b := x * mi.mesh.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out


static func _sheet_of(who: String) -> Dictionary:
	if _sheets.has(who):
		return _sheets[who]
	var out := {}
	var n := who.trim_prefix("s:")
	var path := ("res://sprites/%s.png" if n in Look.CLASSIC else "res://sprites/tonzoffun/%s.png") % n
	if n != "" and n.is_valid_filename() and (FileAccess.file_exists(path) or ResourceLoader.exists(path)):
		var img := Look.load_image(path)
		if img:
			# Heroes and summons: 8 cells of 96 x 104 to a row, facing right. Monsters: 6 square cells, facing left
			var hero := img.get_width() == 768
			var cell := Vector2i(96, 104) if hero else Vector2i.ONE * maxi(1, img.get_width() / 6)
			var used := img.get_region(Rect2i(Vector2i.ZERO, cell)).get_used_rect()
			var t := 1.7 if hero else (2.7 if cell.x > 100 else 1.5)
			out = {"tex": ImageTexture.create_from_image(img), "cell": cell, "rows": img.get_height() / cell.y, "left": not hero, "used": used, "tall": t, "px": t / maxf(1.0, used.size.y)}
	_sheets[who] = out
	return out


func _from_sprite() -> void:
	kind = "sprite"
	tall = _sheet["tall"]
	var cell: Vector2i = _sheet["cell"]
	var used: Rect2i = _sheet["used"]
	wide = clampf(used.size.x * float(_sheet["px"]) * 0.36, 0.3, 1.3)
	_sprite = Sprite3D.new()
	_sprite.texture = _sheet["tex"]
	_sprite.region_enabled = true
	_sprite.region_rect = Rect2(Vector2.ZERO, cell)
	_sprite.pixel_size = _sheet["px"]
	_sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_sprite.shaded = false
	_sprite.offset = Vector2(cell.x * 0.5 - (used.position.x + used.size.x * 0.5), float(used.end.y) - cell.y * 0.5)   # the feet on the ground
	_body.add_child(_sprite)


func _from_capsule() -> void:
	kind = "capsule"
	var c := Color(str(COLORS[id])) if COLORS.has(id) else Color.from_hsv(float(absi(id.hash()) % 100) / 100.0, 0.55, 0.8)
	var trunk := CapsuleMesh.new()
	trunk.radius = 0.3
	trunk.height = 1.24
	var head := SphereMesh.new()
	head.radius = 0.32
	head.height = 0.64
	var eyes := BoxMesh.new()
	eyes.size = Vector3(0.34, 0.08, 0.1)
	for p in [[trunk, Vector3(0, 0.62, 0), c], [head, Vector3(0, 1.38, 0), c.lightened(0.35)], [eyes, Vector3(0, 1.4, 0.3), Color("1a1626")]]:
		var mi := MeshInstance3D.new()
		mi.mesh = p[0]
		mi.position = p[1]
		var m := StandardMaterial3D.new()
		m.albedo_color = p[2]
		m.roughness = 0.9
		mi.material_override = m
		_body.add_child(mi)
		_meshes.append(mi)
	tall = 1.7
	wide = 0.4


# ---------- moves ----------

## Plays a move once and returns how many seconds it lasts. A loop name here plays one round of it.
func play(move: String, rate := 1.0) -> float:
	_rate = maxf(0.05, rate)
	anim = move
	_t = 0.0
	_len = float(SECS.get(move, 0.8))
	var real := _real(move)
	if real != "":
		_len = maxf(0.05, player.get_animation(real).length)
		player.play(real, 0.08, _rate)
		player.seek(0.0, true)
	return _len / _rate


## Seconds until the blow of a move lands, at the speed it is played.
static func lands(move: String, rate := 1.0) -> float:
	return float(LANDS.get(move, 0.4)) / maxf(0.05, rate)


## The same for this body, whose model may have times of its own.
func lands_in(move: String, rate := 1.0) -> float:
	return Models.lands(key, move, float(LANDS.get(move, 0.4))) / maxf(0.05, rate)


## What it does whenever nothing else plays.
func loop(move: String) -> void:
	_loop = move
	if _len <= 0.0 or anim in ["down", "die"]:
		_rest()


func _rest() -> void:
	var want := "run" if walking else _loop
	_len = 0.0
	_rate = 1.0
	if want == anim:
		return
	anim = want
	_t = 0.0
	var real := _real(want)
	if real != "":
		player.play(real, 0.15, clampf(speed / RUN, 0.6, 2.2) if want == "run" else 1.0)   # the feet keep up with the ground


## The animation in the file for one of our names: itself, the nearest thing to it, or "" when the body has none.
func _real(move: String) -> String:
	if player == null:
		return ""
	return str(_names.get(move, _names.get(INSTEAD.get(move, ""), "")))


## The body itself has this animation (it isn't made up here).
func has_move(move: String) -> bool:
	return _names.has(move)


func busy() -> bool:
	return _len > 0.0


## Turns to look at a point in the world; `at_once` for the first pose.
func face(to: Vector3, at_once := false) -> void:
	var d := to - (global_position if is_inside_tree() else position)
	if Vector2(d.x, d.z).length() < 0.01:
		return
	_yaw = atan2(d.x, d.z)
	if at_once:
		rotation.y = _yaw


## Runs to a point on the stage (the parent's space). secs < 0: at its own pace. `await actor.walk_to(p)` waits until it's there.
func walk_to(p: Vector3, secs := -1.0) -> Signal:
	_to = p
	var dist := position.distance_to(p)
	speed = RUN if secs < 0.0 else maxf(0.01, dist / maxf(0.01, secs))
	walking = true
	if dist > 0.05:
		_yaw = atan2(p.x - position.x, p.z - position.z)
	if dist > 0.3 and not anim in ["rise", "spawn", "down", "die"]:
		_len = 0.0   # whoever goes somewhere runs: the rest of a blow or a wave used to slide along over the ground
	if _len <= 0.0 or anim in ["down", "die"]:
		_rest()
	return arrived


## Stands at a point at once; a walk under way ends there.
func put(p: Vector3) -> void:
	position = p
	_to = p
	if walking:
		walking = false
		_rest()
		arrived.emit()


func _process(delta: float) -> void:
	if _body == null:
		return
	if pace and player:
		_behind += delta
		if pace.due:
			player.advance(_behind)
			_behind = 0.0
	if walking:
		position = position.move_toward(_to, speed * delta)
		if position.is_equal_approx(_to):
			position = _to
			walking = false
			if _len <= 0.0:
				_rest()
			arrived.emit()
	rotation.y = lerp_angle(rotation.y, _yaw, 1.0 - exp(-14.0 * delta))
	_t += delta * _rate
	if _len > 0.0 and _t >= _len and not anim in ["down", "die"]:
		_rest()
	if anim == "die" or anim == "spawn":   # the shadow goes with the body, and comes with it
		_dark(clampf((_len - _t) / 0.5, 0.0, 1.0) if anim == "die" else clampf(_t / maxf(0.1, _len), 0.0, 1.0))
	elif _dim < 1.0:
		_dark(1.0)
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta)
		if _flash == 0.0:
			_overlay(null)
	if kind == "sprite":
		_frame()
	if kind != "model" or _real(anim) == "":
		_pretend()
	elif _body.position != Vector3.ZERO or _body.scale != Vector3.ONE or _body.rotation != Vector3.ZERO:
		_body.transform = Transform3D.IDENTITY


var _dim := 1.0


func _dark(u: float) -> void:
	_dim = u
	(_blob.material_override as ShaderMaterial).set_shader_parameter("strength", 0.5 * u)


## The 2D sheet's frame for this move, and which way it looks on screen.
func _frame() -> void:
	var cell: Vector2i = _sheet["cell"]
	var row := 0
	var n := 4
	var f := int(_t * 4.0)
	if _sheet["left"]:
		match anim:
			"hit":
				row = 1
				n = 2
				f = mini(1, int(_t / 0.2))
			"die", "down":
				row = 2
				n = 6
				f = mini(5, int(_t / 0.15))
			"attack", "slash":
				row = 3
				f = mini(3, int(_t / 0.2))
	else:
		var pose: String = {"run": "run", "sit": "sit", "eat": "sit", "slash": "attack", "shoot": "attack", "attack": "attack", "cast": "cast", "heal": "cast", "hit": "hit", "down": "ko", "die": "ko", "rise": "ko", "wave": "wave", "cheer": "wave"}.get(anim, "idle")
		var got: Array = Look.pose(_sheet["tex"], pose)
		row = got[0]
		n = got[1]
		if _len > 0.0:
			f = clampi(int(_t / _len * n), 0, n - 1)
			if anim == "rise":
				f = n - 1 - f
		else:
			f = int(_t * (12.0 if anim == "run" else 4.0))
	if row >= int(_sheet["rows"]):
		row = 0
	_sprite.region_rect = Rect2(Vector2(f % n, row) * Vector2(cell), cell)
	var lens := get_viewport().get_camera_3d() if is_inside_tree() else null
	if lens:
		var right := global_transform.basis.z.dot(lens.global_transform.basis.x)
		if absf(right) > 0.12:
			_sprite.flip_h = (right < 0.0) != bool(_sheet["left"])


## Movement for a body without that animation: enough to read what happens.
func _pretend() -> void:
	var p := Vector3.ZERO
	var r := Vector3.ZERO
	var s := Vector3.ONE
	var u := clampf(_t / maxf(0.01, _len), 0.0, 1.0)
	var arc := sin(u * PI)
	var turn := kind != "sprite"   # a flat picture that leans shows its edge
	match anim:
		"idle", "ready":
			s.y = 1.0 + 0.015 * sin(_t * 3.0)
		"run":
			p.y = absf(sin(_t * 11.0)) * 0.09
			r.x = 0.18
		"sit":
			p.y = -0.35 if turn else 0.0
		"slash", "hammer", "attack":
			var k := clampf(_t / lands_in(anim), 0.0, 1.0)
			p.z = 0.35 * (k * k if _t < lands_in(anim) else 1.0 - clampf((_t - lands_in(anim)) / 0.35, 0.0, 1.0))
			r.x = 0.5 * arc
		"shoot", "cast", "heal", "stir", "pour":
			p.y = 0.08 * arc
			r.x = -0.2 * arc
		"hit":
			p.z = -0.3 * arc
			r.x = -0.35 * arc
		"down", "die":
			if turn:
				r.x = -1.45 * minf(1.0, u * u * 1.2)
				p.y = 0.15 * u
		"rise", "spawn":
			if turn and anim == "rise":
				r.x = -1.45 * (1.0 - u)
			if anim == "spawn":
				s = Vector3.ONE * lerpf(0.2, 1.0, u)
		"cheer", "wave":
			p.y = absf(sin(_t * 8.0)) * 0.2 * (1.0 - u * 0.5)
	_body.position = p
	_body.rotation = r if turn else Vector3.ZERO
	_body.scale = s


## One flash of colour over the whole body, for a blow.
func flash(c: Color, secs := 0.1, strength := 0.55) -> void:
	if _flash_mat == null:
		_flash_mat = StandardMaterial3D.new()
		_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	keep("flash", _flash_mat)
	_flash_mat.albedo_color = Color(c, strength)
	_flash = secs
	_overlay(_flash_mat)
	if _sprite:
		_sprite.modulate = Color.WHITE.lerp(c, strength)


func _overlay(m: Material) -> void:
	if _sprite:
		_sprite.modulate = tint
	for x in _meshes:
		(x as MeshInstance3D).material_overlay = m


var solid := 1.0                # 1 = as it is, less = see-through


## Glides to see-through or back, a little with every call. The dark outline goes with it: it only follows solid things.
func fade_to(want: float, delta: float) -> void:
	if is_equal_approx(solid, want):
		return
	solid = move_toward(solid, want, delta * 5.0)
	if _sprite:
		_sprite.transparency = 1.0 - solid
	for x in _meshes + _items.values().reduce(func(l, it): return l + (it as Node).find_children("*", "MeshInstance3D", true, false) if is_instance_valid(it) else l, []):
		var mi: MeshInstance3D = x
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			if solid >= 1.0:
				if mi.has_meta("was_%d" % i):
					mi.set_surface_override_material(i, mi.get_meta("was_%d" % i) as Material)
					mi.remove_meta("was_%d" % i)
					mi.remove_meta("thin_%d" % i)
				continue
			if not mi.has_meta("thin_%d" % i):
				var m := mi.get_active_material(i)
				if not m is BaseMaterial3D:
					continue
				var thin: BaseMaterial3D = m.duplicate()
				thin.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				keep("thin %d" % m.get_instance_id(), thin)
				mi.set_meta("was_%d" % i, mi.get_surface_override_material(i))
				mi.set_meta("thin_%d" % i, thin)
				mi.set_surface_override_material(i, thin)
			(mi.get_meta("thin_%d" % i) as BaseMaterial3D).albedo_color.a = solid


# ---------- hands, head, clothes ----------

## The node that follows a hand. Hang things on it; the handle runs along its +Y.
func grip(hand := "R") -> Node3D:
	if _grips.has(hand):
		return _grips[hand]
	var g: Node3D = null
	if skeleton:
		for b in ["grip." + hand, "grip_" + hand, "hand." + hand, "hand_" + hand]:
			if skeleton.find_bone(b) >= 0:
				var at := BoneAttachment3D.new()
				skeleton.add_child(at)
				at.bone_name = b
				g = at
				break
	if g == null:
		g = Node3D.new()
		_body.add_child(g)
		g.position = Vector3(-0.42 if hand == "R" else 0.42, tall * 0.42, 0.18)
		g.rotation = Vector3(0.5, 0, 0)
	_grips[hand] = g
	return g


## Puts an item (realm/items/<id>.glb) in a hand; "" empties it, and the hero has their own weapon back. One item to a hand.
## A bow always goes in the left hand, and the next thing for the right hand (or "") takes its place.
func hold(item_id: String, hand := "R") -> void:
	if hand == "R" and str(held.get("L", "")) == "bow" and item_id != "bow":
		hold("", "L")
	if item_id == "bow" and hand == "R":
		hold("", "R")
		hand = "L"
	if str(held.get(hand, "")) == item_id:
		return
	if _items.has(hand) and is_instance_valid(_items[hand]):
		(_items[hand] as Node).queue_free()
	_items.erase(hand)
	held.erase(hand)
	if item_id != "":
		held[hand] = item_id
	if _own_weapon:
		_own_weapon.visible = not held.has("R") and str(held.get("L", "")) != "bow"
	if item_id == "":
		return
	if kind == "sprite":
		return   # its weapon is painted on
	var it := item(item_id)
	grip(hand).add_child(it)
	_items[hand] = it


## An item by itself, for a shelf or a table: the model, or a plain stand-in.
static func item(item_id: String) -> Node3D:
	var pack := scene(Models.file("item_" + item_id, "res://realm/items/%s.glb" % item_id))
	if pack:
		return pack.instantiate()
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.09, 1.0, 0.05) if ITEM_COLORS.has(item_id) else Vector3.ONE * 0.25
	mi.mesh = b
	mi.position.y = b.size.y * 0.45
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(str(ITEM_COLORS.get(item_id, "b8926a")))
	mi.material_override = m
	root.add_child(mi)
	return root


## Clothes: a part of the model named outfit_<id> is shown (and the others hidden). "" is the character as drawn, and so is
## anything this body has no clothes for.
func dress(outfit_id: String) -> void:
	outfit = outfit_id if _meshes.any(func(m): return str(m.name) == "outfit_" + outfit_id) else ""
	for m in _meshes:
		if str(m.name).begins_with("outfit_"):
			(m as Node3D).visible = str(m.name) == "outfit_" + outfit


## Just over the head, in the world: for names, "!" and bars.
func head_top() -> Vector3:
	var at := global_position if is_inside_tree() else position
	var up := 0.45 if anim in ["down", "die"] else (lerpf(0.45, 1.0, clampf(_t / maxf(0.1, _len), 0.0, 1.0)) if anim == "rise" else 1.0)
	return at + Vector3(0, tall * up * scale.y, 0)
