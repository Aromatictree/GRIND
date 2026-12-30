extends RefCounted
## The camp's sky follows your clock (idle life 4.
## Shared by the campfire scene (campscene.gd) and the battle rooms' camps (room.gd).

## hour -> [sky top, sky bottom, stars 0..1, ground, treeline]
const KEYS := [
	[0.0, "0b1226", "2a2340", 1.0, "1d2a1c", "0f1a1c"],
	[5.0, "14183a", "4a3358", 0.7, "1f2c20", "121d20"],
	[6.5, "3b4a7a", "e59a6b", 0.1, "33442c", "1f2f2c"],
	[8.0, "4f86c0", "b9d8e6", 0.0, "47663a", "2f4f3c"],
	[16.5, "4a80bb", "c4dbe0", 0.0, "47663a", "2f4f3c"],
	[18.0, "4a3f78", "ef8a55", 0.1, "3a4630", "232f2c"],
	[19.5, "151b3c", "4d3560", 0.7, "222f22", "131f22"],
	[21.0, "0b1226", "2a2340", 1.0, "1d2a1c", "0f1a1c"],
	[24.0, "0b1226", "2a2340", 1.0, "1d2a1c", "0f1a1c"],
]
static var test_hour := -1.0   # test aid: pretend it's this time


static func hour() -> float:
	if test_hour >= 0.0:
		return test_hour
	var d := Time.get_time_dict_from_system()
	return float(d["hour"]) + float(d["minute"]) / 60.0


## {top, bottom, stars, ground, trees, night: how dark 0..1, sun: 0..1 across the sky or -1, moon: the same}
static func at(h: float) -> Dictionary:
	h = fposmod(h, 24.0)
	var a: Array = KEYS[0]
	var b: Array = KEYS[-1]
	for i in KEYS.size() - 1:
		if h >= float(KEYS[i][0]) and h <= float(KEYS[i + 1][0]):
			a = KEYS[i]
			b = KEYS[i + 1]
			break
	var u := (h - float(a[0])) / maxf(0.01, float(b[0]) - float(a[0]))
	var o := {"stars": lerpf(a[3], b[3], u), "sun": -1.0, "moon": -1.0}
	for k in [["top", 1], ["bottom", 2], ["ground", 4], ["trees", 5]]:
		o[k[0]] = Color(str(a[k[1]])).lerp(Color(str(b[k[1]])), u)
	if h >= 6.0 and h <= 18.5:
		o["sun"] = (h - 6.0) / 12.5
	else:
		o["moon"] = fposmod(h - 18.5, 24.0) / 11.5
	return o


## Sky, sun or moon and stars in v (the horizon at its bottom), faded by `a`.
static func draw(ci: CanvasItem, v: Rect2, t: float, a := 1.0) -> void:
	var s := at(hour())
	var top := Color(s["top"], a)
	var low := Color(s["bottom"], a)
	ci.draw_polygon(PackedVector2Array([v.position, Vector2(v.end.x, v.position.y), v.end, Vector2(v.position.x, v.end.y)]), PackedColorArray([top, top, low, low]))
	var disc := clampf(v.size.y * 0.075, 5.0, 26.0)
	for k in ["sun", "moon"]:
		var u: float = s[k]
		if u < 0.0:
			continue
		var c := Vector2(v.position.x + v.size.x * lerpf(0.08, 0.92, u), v.position.y + v.size.y * (0.62 - 0.46 * sin(clampf(u, 0.0, 1.0) * PI)))
		if k == "sun":
			ci.draw_circle(c, disc * 1.9, Color(1.0, 0.9, 0.6, 0.12 * a))
			ci.draw_circle(c, disc, Color(1.0, 0.93, 0.72, a))
		else:
			# A crescent: a polygon, so whatever sky is behind it shows through the dark side
			var pts := PackedVector2Array()
			for i in 13:
				pts.append(c + Vector2.from_angle(lerpf(-PI * 0.62, PI * 0.62, i / 12.0) + PI) * disc)
			for i in 13:
				pts.append(c + Vector2(disc * 0.42, 0) + Vector2.from_angle(lerpf(PI * 0.62, -PI * 0.62, i / 12.0) + PI) * disc * 0.86)
			ci.draw_colored_polygon(pts, Color(0.95, 0.93, 0.82, a))
	if float(s["stars"]) > 0.02:
		for i in 36:
			var p := Vector2(v.position.x + 3.0 + fposmod(i * 0.61803, 1.0) * (v.size.x - 6.0), v.position.y + 3.0 + fposmod(i * 0.75488, 1.0) * v.size.y * 0.62)
			ci.draw_circle(p, 0.8 + fmod(i, 3.0) * 0.35, Color(1, 1, 1, (0.35 + 0.3 * sin(t * 2.0 + i)) * float(s["stars"]) * a))


## Fireflies near the ground, only after dark.
static func fireflies(ci: CanvasItem, v: Rect2, t: float, a := 1.0) -> void:
	var n: float = at(hour())["stars"]
	if n < 0.5:
		return
	for i in clampi(int(v.size.x / 60.0), 4, 14):
		var p := Vector2(v.position.x + v.size.x * fposmod(i * 0.217 + 0.03 * sin(t * 0.31 + i * 2.1) + 0.02 * sin(t * 0.7 + i), 1.0),
			v.end.y - v.size.y * (0.08 + 0.34 * (0.5 + 0.5 * sin(t * 0.23 + i * 1.7))))
		var lit := pow(maxf(0.0, sin(t * 1.3 + i * 2.4)), 3.0) * a * n
		ci.draw_circle(p, 4.5, Color(0.8, 1.0, 0.35, 0.16 * lit))
		ci.draw_circle(p, 1.6, Color(0.92, 1.0, 0.6, 0.95 * lit))
