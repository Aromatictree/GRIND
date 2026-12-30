extends RefCounted
## Who crafts, and what each hero wears and carries. Looks only: nothing here changes a fight, a craft or a reward.
## Kept with the other settings (cfg.gd, "wardrobe"): {"crafter": "ping", "outfits": {"ping": "..."}, "weapons": {"ping": "bow"}}.

const Cfg := preload("res://cfg.gd")
const Models := preload("res://realm/models.gd")
const HEROES := ["patch-knight", "redline", "voidcast", "saint-failsafe", "query", "ping", "lady-latency"]
const WEAPONS := [["", "Their own"], ["sword-iron", "Iron sword"], ["sword-ember", "Ember sword"], ["bow", "Bow"], ["staff", "Staff"], ["lantern-staff", "Lantern staff"], ["wrench", "Wrench"]]


## The chosen crafter's hero id, "master" for the Guild Master. Nobody chosen: the Attacker you picked in Settings.
static func crafter() -> String:
	var c: Variant = _all().get("crafter", "")
	if c is String and (c in HEROES or c == "master"):
		return c
	var a := str(Cfg.data.get("hero_attacker", ""))
	return a if a in HEROES else "patch-knight"


static func set_crafter(hero: String) -> void:
	_put("crafter", "", hero)


## "" = the character as drawn. The Guild Master starts in the guild coat; choosing plain clothes is remembered as "".
static func outfit(hero: String) -> String:
	return _of("outfits", hero, "guild-coat" if hero == "master" else "")


static func set_outfit(hero: String, outfit_id: String) -> void:
	_put("outfits", hero, outfit_id)


## "" = the hero's own weapon.
static func weapon(hero: String) -> String:
	var w := _of("weapons", hero, "")
	return w if choices(hero).any(func(x): return x[0] == w) else ""


## The weapons this hero can carry, as WEAPONS has them. models.json names those whose poses don't fit ("not_for"): a two-handed
## swordsman doesn't draw a bow.
static func choices(hero: String) -> Array:
	return WEAPONS.filter(func(x): return not x[0] in Models.names("hero_" + hero, "not_for"))


static func set_weapon(hero: String, item_id: String) -> void:
	_put("weapons", hero, item_id)


## Puts this hero's clothes and weapon on an actor.
static func fit(actor: Node3D, hero: String) -> void:
	actor.dress(outfit(hero))
	actor.hold(weapon(hero))


static func _all() -> Dictionary:
	var w: Variant = Cfg.data.get("wardrobe", {})
	return w if w is Dictionary else {}


static func _of(part: String, hero: String, fallback: String) -> String:
	var d: Variant = _all().get(part, {})
	var v: Variant = (d as Dictionary).get(hero, fallback) if d is Dictionary else fallback
	return v if v is String else fallback


static func _put(part: String, hero: String, value: String) -> void:
	var w := _all().duplicate(true)
	if hero == "":
		w[part] = value
	else:
		if not w.get(part) is Dictionary:
			w[part] = {}
		w[part][hero] = value
	Cfg.data["wardrobe"] = w
	Cfg.save_cfg()
