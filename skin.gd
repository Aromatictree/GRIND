extends RefCounted
## Themes ("skins") for the Party Window (A-12, 2026-11-23).
## A theme sets the colors, the fonts, panel corners and borders, the title band, the page background
## and (optionally) the hero sprites. Seven are built in; your own live in the themes folder as
##   <themes folder>/<name>/theme.json   (+ optional fonts/ and sprites/ next to it)
## Any key a theme leaves out falls back to the built-in "Dusk Realm" theme, so a partial theme still loads.
## Settings › Look › "Save current as a new theme" writes a full theme.json to start from.
##
## Palette credits: Frostline uses the Nord palette (MIT, Arctic Ice Studio).
## The others are original (Nightwatch Ops is inspired by 1990s stealth-game comms screens; no names, art or fonts from them).
## All themes are dark: much of the drawing puts light text on the panel color.

const Cfg := preload("res://cfg.gd")

const BUILTIN := {
	"world": {
		"name": "Dusk Realm", "about": "An old online world at dusk: aqua party plates, gold filigree corners, rune circles turning in a violet sky.",
		"colors": {"bg": "060B18", "panel": "0A2638", "panel_alt": "0E3550", "border": "1F5A80", "text": "F2F6F8",
			"dim": "8FB0C0", "accent": "00A6C0", "gold": "E8BA30", "teal": "6BFFFF", "good": "63FCA0",
			"warn": "F3C15E", "bad": "FC3642", "purple": "8C30FF", "title": "FCFEAB", "plate_hi": "49B4E2", "plate_mid": "007EAB"},
		"fonts": {"body": "nunito", "heading": "cinzel"},
		"shape": {"radius": 10, "border": 2, "band": "plate", "glow": true, "filigree": "E8BA30", "panel_alpha": 0.9,
			"panel_grad": true, "shadow": 4, "inner_hi": "49B4E2", "title_outline": 2, "tear": true},
		"background": {"effect": "runes"},
	},
	"crossbar": {
		"name": "Crossbar Night", "about": "Console home screen: glass panels over slow light ribbons.",
		"colors": {"bg": "0B1630", "panel": "122244", "panel_alt": "1A2E5A", "border": "2C4A80", "text": "EAF1FF",
			"dim": "8FA3C7", "accent": "4FA3FF", "gold": "FFC94A", "teal": "3FD0D4", "good": "4CD38A",
			"warn": "F2C94C", "bad": "FF5D6C", "purple": "B57BFF", "title": "EAF1FF"},
		"fonts": {"body": "inter", "heading": "rajdhani"},
		"shape": {"radius": 10, "border": 1, "band": "gradient", "glow": true, "panel_alpha": 0.8},
		"background": {"effect": "wave"},
	},
	"frostline": {
		"name": "Frostline", "about": "Calm, clean control panel on the Nord palette, with a faint aurora. The default.",
		"colors": {"bg": "242933", "panel": "3B4252", "panel_alt": "434C5E", "border": "4C566A", "text": "ECEFF4",
			"dim": "A3ADBF", "accent": "88C0D0", "gold": "EBCB8B", "teal": "8FBCBB", "good": "A3BE8C",
			"warn": "D08770", "bad": "BF616A", "purple": "B48EAD", "title": "ECEFF4"},
		"fonts": {"body": "inter", "heading": "same"},
		"shape": {"radius": 8, "border": 1, "band": "stripe", "glow": false, "shadow": 10},
		"background": {"effect": "aurora"},
	},
	"izakaya": {
		"name": "Lantern Izakaya", "about": "A Japanese tavern at night: shoji doors open on a moonlit cherry tree, paper lanterns, wooden buttons, noren curtains over each room.",
		"colors": {"bg": "1A100A", "panel": "24160E", "panel_alt": "3A2416", "border": "A8743F", "text": "F4E7D1",
			"dim": "C2A888", "accent": "D9442B", "gold": "E9B44C", "teal": "7FB59A", "good": "93BE6E",
			"warn": "F0A04B", "bad": "E2553D", "purple": "B08AC9", "title": "F4E7D1", "cloth": "26345E"},
		"fonts": {"body": "nunito", "heading": "mincho"},
		"shape": {"radius": 6, "border": 2, "band": "noren", "glow": false, "texture": "wood", "shadow": 6},
		"background": {"effect": "wood"},
	},
	"dotmatrix": {
		"name": "Code Rain", "about": "Green-phosphor terminal with katakana code falling behind every panel, CRT scanlines over the whole screen.",
		"colors": {"bg": "010603", "panel": "03110A", "panel_alt": "0A2414", "border": "1F7A3E", "text": "C8FFD0",
			"dim": "6FB283", "accent": "3BFF6E", "gold": "D6FF5A", "teal": "8CFFC1", "good": "3BFF6E",
			"warn": "E8FF5A", "bad": "FF4D4D", "purple": "9CFFB8", "title": "B6FFC8"},
		"fonts": {"body": "techmono", "heading": "techmono"},
		"shape": {"radius": 0, "border": 1, "band": "inverted", "glow": true, "corners": "3BFF6E", "panel_alpha": 0.82, "overlay": "crt"},
		"background": {"effect": "rain"},
	},
	"nightwatch": {
		"name": "Nightwatch Ops", "about": "Stealth-ops comms screen: green phosphor, radar sweep, corner brackets, red alert when a tab needs you.",
		"colors": {"bg": "020806", "panel": "06140E", "panel_alt": "0A1F16", "border": "2FA86A", "text": "C8FFE0",
			"dim": "6E9C83", "accent": "7CFFB0", "gold": "FFB000", "teal": "5FD8FF", "good": "3DFF7A",
			"warn": "E8D44D", "bad": "FF2A2A", "purple": "8A7CFF", "title": "9CFFC4"},
		"fonts": {"body": "techmono", "heading": "rajdhani"},
		"shape": {"radius": 0, "border": 1, "band": "signal", "glow": true, "corners": "7CFFB0", "panel_alpha": 0.88,
			"panel_grad": true, "overlay": "crt", "overlay_tint": "2FA86A", "alert": true},
		"background": {"effect": "radar"},
	},
	"sovereign": {
		"name": "Sovereign Window", "about": "Classic JRPG menu window: blue gradient panels, white double rim, gold for rewards.",
		"colors": {"bg": "05081A", "panel": "0E1A63", "panel_alt": "2236A8", "border": "E8E8F0", "text": "FFFFFF",
			"dim": "B3BDE6", "accent": "FFD45E", "gold": "F5B942", "teal": "6FE3FF", "good": "6EE08A",
			"warn": "FFC24B", "bad": "FF5C5C", "purple": "E07BFF", "title": "FFD45E"},
		"fonts": {"body": "readable", "heading": "cinzel"},
		"shape": {"radius": 6, "border": 2, "band": "bevel", "glow": false, "double_rim": "7A86C8", "panel_grad": true, "shadow": 6},
		"background": {"effect": "stars"},
	},
}
## What every theme starts from: Dusk Realm's colors and fonts, plain shapes (no brackets, textures or overlays).
const BASE := {
	"colors": {"bg": "050913", "panel": "0A1226", "panel_alt": "11203D", "border": "2D4A6E", "text": "E6EEF8",
		"dim": "8C9BB5", "accent": "37D6C8", "gold": "E8B84A", "teal": "2EC4A0", "good": "3DDC84",
		"warn": "F5D547", "bad": "FF5A6A", "purple": "A770FF", "title": "E8B84A", "cloth": "26345E"},
	"fonts": {"body": "readable", "heading": "same"},
	"shape": {"radius": 2, "border": 1, "band": "tint", "glow": false},
	"background": {"effect": "none"},
}
const ORDER := ["frostline", "world", "sovereign", "dotmatrix", "izakaya", "nightwatch", "crossbar"]
const DEFAULT := "frostline"
const BANDS := ["tint", "stripe", "gradient", "pill", "inverted", "underline", "bevel", "data", "noren", "signal", "plate"]
const EFFECTS := ["none", "gradient", "scanlines", "grid", "wave", "circuit", "aurora", "stars", "wood", "phosphor", "radar", "runes", "rain"]

static var id := "world"
static var t: Dictionary = {}        # the active theme, merged over "world"
static var dir := ""                 # the active theme's folder ("" for a built-in)
static var version := 0              # bumps on every change, so caches know to reload
static var _cols: Dictionary = {}
static var _sb := StyleBoxFlat.new()


## The themes folder: the setting, or a "themes" folder in the window's user data.
static func themes_dir() -> String:
	var d := str(Cfg.data.get("themes_folder", "")).strip_edges().replace("\\", "/")
	if d == "":
		d = "the-demo-reads-nothing/themes" if Cfg.demo else ProjectSettings.globalize_path("user://themes")
	return d


## [[id, display name]] for every built-in theme and every folder in the themes folder holding a theme.json.
static func list() -> Array:
	var out: Array = []
	for k in ORDER:
		out.append([k, str(BUILTIN[k]["name"])])
	var d := DirAccess.open(themes_dir())
	if d:
		for sub in d.get_directories():
			var p := themes_dir() + "/" + sub + "/theme.json"
			if FileAccess.file_exists(p):
				var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
				var nm := str(j.get("name", sub)) if j is Dictionary else sub
				out.append(["user:" + sub, nm + "  (yours)"])
	return out


static func _merge(base: Dictionary, over: Dictionary) -> Dictionary:
	var out := base.duplicate(true)
	for k in over:
		if out.get(k) is Dictionary and over[k] is Dictionary:
			out[k] = _merge(out[k], over[k])
		else:
			out[k] = over[k]
	return out


## Makes a theme active. Unknown ids fall back to "world". Returns the theme's suggested fonts.
static func use(theme_id: String) -> void:
	var over: Dictionary = {}
	dir = ""
	if theme_id == "mocha":
		theme_id = "izakaya"  # Mocha Tavern became Lantern Izakaya (2026-11-23)
	if theme_id == "midnight_ops":
		theme_id = "nightwatch"  # Midnight Ops became Nightwatch Ops (2026-11-24)
	if BUILTIN.has(theme_id):
		over = BUILTIN[theme_id]
	elif theme_id.begins_with("user:"):
		dir = themes_dir() + "/" + theme_id.substr(5)
		var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir + "/theme.json")) if FileAccess.file_exists(dir + "/theme.json") else null
		if j is Dictionary:
			over = j
		else:
			theme_id = DEFAULT
			dir = ""
	else:
		theme_id = DEFAULT
	id = theme_id
	t = _merge(BASE, over)
	_cols.clear()
	for k in t["colors"]:
		var v := str(t["colors"][k]).trim_prefix("#")
		_cols[k] = Color(v) if Color.html_is_valid(v) else Color(str(BASE["colors"].get(k, "FFFFFF")))
	version += 1


static func col(k: String) -> Color:
	if _cols.is_empty():
		use(str(Cfg.data.get("theme", DEFAULT)))
	return _cols.get(k, Color.WHITE)


static func hexc(k: String) -> String:
	return col(k).to_html(false)


## Dim text: the theme's dim color, brighter under high contrast.
static func dim() -> Color:
	return col("dim").lerp(col("text"), 0.3) if Cfg.high() else col("dim")


static func shape(k: String, fallback: Variant) -> Variant:
	if t.is_empty():
		use(str(Cfg.data.get("theme", DEFAULT)))
	return t.get("shape", {}).get(k, fallback)


static func radius() -> int:
	return int(shape("radius", 2))


static func border_w() -> float:
	return float(shape("border", 2))


static func effect() -> String:
	var o := str(Cfg.data.get("bg_effect", "theme"))
	if o != "theme":
		return o
	if t.is_empty():
		use(str(Cfg.data.get("theme", DEFAULT)))
	return str(t.get("background", {}).get("effect", "none"))


## A font id or a file. Theme fonts given as paths load from the theme folder.
static func font_choice(slot: String) -> String:
	var f := str(t.get("fonts", {}).get(slot, ""))
	if f.replace("\\", "/").begins_with("//"):   # a place on the network: a theme from someone else must not reach out
		return ""
	if f.ends_with(".ttf") or f.ends_with(".otf") or f.ends_with(".woff2") or f.ends_with(".woff"):
		return "file:" + (dir + "/" + f if dir != "" and not f.contains(":") else f)
	return f


## A panel: fill, border and the theme's corner radius. bw < 0 uses the theme's border width.
## Theme extras: shadow (px), panel_grad (lighter top), texture "wood" (grain), corners (bracket color), double_rim.
static func panel(ci: CanvasItem, r: Rect2, fill: Color, border: Color, bw := -1.0) -> void:
	var b := border_w() if bw < 0.0 else bw
	var rad := radius()
	var sh := int(shape("shadow", 0))
	_sb.bg_color = fill
	_sb.border_color = border
	_sb.set_border_width_all(int(round(b)))
	_sb.set_corner_radius_all(rad)
	_sb.corner_detail = 6 if rad > 6 else 3
	_sb.anti_aliasing = rad > 0
	_sb.shadow_size = sh
	_sb.shadow_offset = Vector2(0, sh * 0.35)
	_sb.shadow_color = Color(0, 0, 0, 0.35 * fill.a)
	ci.draw_style_box(_sb, r)
	_sb.shadow_size = 0
	var inner := Rect2(r.position + Vector2(b, rad + b), r.size - Vector2(2.0 * b, 2.0 * (rad + b)))
	if bool(shape("panel_grad", false)) and inner.size.y > 4.0:
		var top := Color(col("panel_alt"), fill.a)
		var bot := Color(fill, fill.a)
		var tb := Rect2(r.position + Vector2(b, b + rad * 0.5), Vector2(r.size.x - 2.0 * b, r.size.y - 2.0 * b - rad))
		ci.draw_polygon(PackedVector2Array([tb.position, Vector2(tb.end.x, tb.position.y), tb.end, Vector2(tb.position.x, tb.end.y)]),
			PackedColorArray([top, top, bot, bot]))
	if str(shape("texture", "")) == "wood" and inner.size.y > 8.0:
		_wood(ci, inner, fill.a)
	var rim := str(shape("double_rim", ""))
	if rim != "" and b > 0.0:
		_sb.bg_color = Color(0, 0, 0, 0)
		_sb.border_color = Color(rim) * Color(1, 1, 1, border.a)
		_sb.set_border_width_all(1)
		_sb.set_corner_radius_all(maxi(0, rad - 2))
		ci.draw_style_box(_sb, r.grow(-b - 1.0))
	var hi := str(shape("inner_hi", ""))
	if hi != "" and r.size.x > 20.0:
		var hc := Color(Color(hi), 0.55 * border.a)
		var ins := b + 2.0
		ci.draw_line(Vector2(r.position.x + rad + ins, r.position.y + ins), Vector2(r.end.x - rad - ins, r.position.y + ins), hc, 1.0)
		ci.draw_line(Vector2(r.position.x + ins, r.position.y + rad + ins), Vector2(r.position.x + ins, r.position.y + r.size.y * 0.5), hc, 1.0)
		ci.draw_line(Vector2(r.end.x - ins, r.position.y + rad + ins), Vector2(r.end.x - ins, r.position.y + r.size.y * 0.5), hc, 1.0)
	var fg := str(shape("filigree", ""))
	if fg != "" and minf(r.size.x, r.size.y) > 60.0:
		_filigree(ci, r.position + Vector2(2, 2), Vector2(1, 1), Color(Color(fg), maxf(border.a, 0.7)))
		_filigree(ci, r.end - Vector2(2, 2), Vector2(-1, -1), Color(Color(fg), maxf(border.a, 0.7)))
	var cc := str(shape("corners", ""))
	if cc != "":
		var c := Color(cc) * Color(1, 1, 1, maxf(border.a, 0.6))
		var L := minf(14.0, minf(r.size.x, r.size.y) * 0.2)
		for p in [[r.position, Vector2(1, 1)], [Vector2(r.end.x, r.position.y), Vector2(-1, 1)], [r.end, Vector2(-1, -1)], [Vector2(r.position.x, r.end.y), Vector2(1, -1)]]:
			var o: Vector2 = p[0] - p[1] * 1.0
			ci.draw_line(o, o + Vector2(p[1].x * L, 0), c, 2.0)
			ci.draw_line(o, o + Vector2(0, p[1].y * L), c, 2.0)


## Gold filigree for a corner (drawn, not copied): a small spiral, a rosette and a curl along each edge.
## d points into the panel: (1, 1) for the top-left corner, (-1, -1) for the bottom-right.
static func _filigree(ci: CanvasItem, p: Vector2, d: Vector2, c: Color) -> void:
	var o := p + d * 3.0
	var pts := PackedVector2Array()
	for i in 18:
		var t := float(i) / 17.0
		var a := t * TAU * 1.5 + (0.0 if d.x > 0 else PI)
		pts.append(o + Vector2(cos(a), sin(a)) * (1.0 + t * 4.0))
	ci.draw_polyline(pts, c, 1.5, true)
	ci.draw_circle(o, 1.8, c)
	for axis in [Vector2(d.x, 0), Vector2(0, d.y)]:
		var s: Vector2 = o + axis * 6.0
		var curl := PackedVector2Array()
		for i in 12:
			var t := float(i) / 11.0
			curl.append(s + axis * t * 22.0 - Vector2(axis.y, axis.x) * d * sin(t * PI) * 2.0)
		ci.draw_polyline(curl, Color(c, c.a * 0.85), 1.2, true)
		ci.draw_circle(s + axis * 24.0, 1.4, c)


## Wood grain: a few long wavy lines, the same every frame for a given panel (seeded by its position).
static func _wood(ci: CanvasItem, r: Rect2, a: float) -> void:
	var seed := int(r.position.x * 7.0 + r.position.y * 13.0)
	var lines := clampi(int(r.size.y / 14.0), 2, 14)
	var light := Color(col("border"), 0.07 * a)
	var dark := Color(0, 0, 0, 0.12 * a)
	for i in lines:
		var y0 := r.position.y + (i + 0.5) * r.size.y / lines
		var ph := float((seed + i * 37) % 100) / 100.0 * TAU
		var amp := 1.5 + float((seed + i * 11) % 5) * 0.5
		var pts := PackedVector2Array()
		for k in 9:
			var x := r.position.x + r.size.x * k / 8.0
			pts.append(Vector2(x, y0 + sin(ph + k * 0.9) * amp))
		ci.draw_polyline(pts, light if i % 2 == 0 else dark, 1.0)


## A soft glow under a panel (themes with "glow"); cheap: three widening translucent rounds.
## A heading: themes with "title_outline" (Dusk Realm) draw a dark outline under it first.
static func title(ci: CanvasItem, font: Font, pos: Vector2, text: String, align: HorizontalAlignment, width: float, fs: float, c: Color) -> void:
	var o := int(shape("title_outline", 0))
	if o > 0:
		ci.draw_string_outline(font, pos, text, align, width, int(fs), o * 2, Color(0.0, 0.05, 0.12, 0.9 * c.a))
	ci.draw_string(font, pos, text, align, width, int(fs), c)


static func glow(ci: CanvasItem, r: Rect2, c: Color) -> void:
	if not bool(shape("glow", false)):
		return
	_sb.border_color = Color(0, 0, 0, 0)
	_sb.set_border_width_all(0)
	for i in 3:
		_sb.bg_color = Color(c, 0.05)
		_sb.set_corner_radius_all(radius() + 4 * (i + 1))
		ci.draw_style_box(_sb, r.grow(2.0 * (i + 1)))


## The band behind a title. Styles: tint, stripe, gradient, pill, inverted, underline, bevel.
## Returns the text color to use on it.
static func band(ci: CanvasItem, r: Rect2, accent: Color, hover: bool) -> Color:
	var st := str(shape("band", "tint"))
	var text := col("text")
	match st:
		"stripe":
			ci.draw_rect(r, Color(col("panel_alt"), 0.9), true)
			ci.draw_rect(Rect2(r.position, Vector2(3, r.size.y)), accent, true)
		"gradient":
			var a := Color(accent, 0.30 if hover else 0.22)
			var z := Color(accent, 0.0)
			ci.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
				PackedColorArray([a, z, z, a]))
			ci.draw_line(r.position + Vector2(radius(), 0.5), Vector2(r.end.x - radius(), r.position.y + 0.5), Color(1, 1, 1, 0.18), 1.0)
		"pill":
			_sb.bg_color = Color(col("panel_alt"), 1.0 if hover else 0.85)
			_sb.border_color = Color(0, 0, 0, 0)
			_sb.set_border_width_all(0)
			_sb.set_corner_radius_all(int(r.size.y / 2.0))
			ci.draw_style_box(_sb, r.grow(-3.0))
		"inverted":
			ci.draw_rect(r, Color(accent, 0.95 if hover else 0.85), true)
			text = col("bg")
		"underline":
			ci.draw_rect(r, Color(1, 1, 1, 0.03 if hover else 0.0), true)
			ci.draw_line(Vector2(r.position.x + 8, r.end.y - 0.5), Vector2(r.end.x - 8, r.end.y - 0.5), Color(col("border"), 0.9), 1.0)
		"data":
			var a2 := Color(accent, 0.28 if hover else 0.18)
			var z2 := Color(accent, 0.0)
			ci.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
				PackedColorArray([a2, z2, z2, a2]))
			ci.draw_line(Vector2(r.position.x + 6, r.end.y - 0.5), Vector2(r.end.x - 6, r.end.y - 0.5), Color(col("gold"), 0.45), 1.0)
			var d := Vector2(r.position.x + 5.0, r.position.y + r.size.y * 0.5)
			ci.draw_colored_polygon(PackedVector2Array([d + Vector2(0, -3), d + Vector2(3, 0), d + Vector2(0, 3), d + Vector2(-3, 0)]), Color(col("gold"), 0.9))
		"plate":
			var top := Color(str(t["colors"].get("plate_hi", "49B4E2")))
			var mid := Color(str(t["colors"].get("plate_mid", "007EAB")))
			var low := col("accent")
			if accent != col("border") and accent != col("accent"):
				low = accent  # fight color while in battle
			var rr := r.grow(-2.0)
			var hh := rr.size.y
			var cut := minf(hh * 0.6, 18.0)
			var y1 := rr.position.y + hh * 0.25
			var poly := PackedVector2Array([Vector2(rr.position.x + hh * 0.5, rr.position.y), Vector2(rr.end.x, rr.position.y),
				Vector2(rr.end.x - cut, rr.end.y), Vector2(rr.position.x + hh * 0.5, rr.end.y)])
			var a2 := 0.95 if hover else 0.85
			ci.draw_polygon(PackedVector2Array([poly[0], poly[1], Vector2(rr.end.x - cut * 0.25, y1), Vector2(poly[0].x, y1)]),
				PackedColorArray([Color(top, a2), Color(top, a2), Color(mid, a2), Color(mid, a2)]))
			ci.draw_polygon(PackedVector2Array([Vector2(poly[0].x, y1), Vector2(rr.end.x - cut * 0.25, y1), poly[2], poly[3]]),
				PackedColorArray([Color(mid, a2), Color(mid, a2), Color(low, a2), Color(low, a2)]))
			var cap := Vector2(rr.position.x + hh * 0.5, rr.position.y + hh * 0.5)
			ci.draw_circle(cap, hh * 0.5, Color(mid, a2))
			ci.draw_polyline(PackedVector2Array([poly[0], poly[1], poly[2], poly[3]]), Color(col("border").darkened(0.4), 0.9), 1.0, true)
			ci.draw_circle(cap, hh * 0.34, Color("04121C"))
			ci.draw_arc(cap, hh * 0.34, 0.0, TAU, 20, col("gold"), 1.5, true)
			ci.draw_colored_polygon(PackedVector2Array([cap + Vector2(0, -3.5), cap + Vector2(3.5, 0), cap + Vector2(0, 3.5), cap + Vector2(-3.5, 0)]), col("gold"))
		"signal":
			ci.draw_rect(r, Color(col("bg"), 0.85 if hover else 0.7), true)
			ci.draw_line(Vector2(r.position.x + 4, r.end.y - 0.5), Vector2(r.end.x - 4, r.end.y - 0.5), Color(accent, 0.7), 1.0)
			ci.draw_line(Vector2(r.position.x + 4, r.position.y + 0.5), Vector2(r.position.x + 40, r.position.y + 0.5), Color(accent, 0.9), 2.0)
			ci.draw_line(Vector2(r.end.x - 40, r.position.y + 0.5), Vector2(r.end.x - 4, r.position.y + 0.5), Color(accent, 0.9), 2.0)
		"noren":
			# A shop curtain: indigo cloth (red while fighting), split into panels, a small crest at the right
			var cloth := accent if accent != col("border") else col("cloth")
			cloth = Color(cloth.darkened(0.15), 0.95 if hover else 0.88)
			ci.draw_rect(r, cloth, true)
			var panels := clampi(int(r.size.x / 120.0), 2, 6)
			for i in range(1, panels):
				var x := r.position.x + r.size.x * i / panels
				ci.draw_line(Vector2(x, r.position.y + r.size.y * 0.35), Vector2(x, r.end.y), Color(0, 0, 0, 0.35), 2.0)
			ci.draw_line(Vector2(r.position.x, r.position.y + 1.5), Vector2(r.end.x, r.position.y + 1.5), Color(col("border"), 0.9), 3.0)
			text = Color("F4E7D1")
		"bevel":
			var top := col("panel_alt").lightened(0.12)
			var bot := col("panel_alt").darkened(0.15)
			ci.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
				PackedColorArray([top, top, bot, bot]))
			ci.draw_line(r.position + Vector2(2, 1), Vector2(r.end.x - 2, r.position.y + 1), Color(1, 1, 1, 0.35), 1.0)
		_:
			ci.draw_rect(r, Color(1, 1, 1, 0.075 if hover else 0.045), true)
	return text


## Tonzoffun's original characters (delivered 2026-12-11): which setting picks the hero for each slot.
const HERO_SLOT_KEY := {"stranger": ["hero_ranger", "ping"], "kite": ["hero_attacker", "patch-knight"], "abe": ["hero_healer", "rubber-duck"],
	"mage": ["hero_mage", "voidcast"], "summoner": ["hero_summoner", "lady-latency"]}
## Every hero slot, back row to front (2026-12-16: Mage = shell commands, Summoner = agent calls).
const SLOTS := ["stranger", "mage", "abe", "summoner", "kite"]
const HERO_NAMES := {"redline": "Redline", "patch-knight": "Patch Knight", "query": "Query", "ping": "Ping", "voidcast": "Voidcast",
	"saint-failsafe": "Saint Failsafe", "lady-latency": "Lady Latency", "tether": "Tether", "rubber-duck": "Rubber Duck",
	"restore-point": "Restore Point", "stranger": "Ranger", "kite": "Attacker", "abe": "Healer"}
## The classic (fan art) sheets: res://sprites/<id>.png. Personal use only; they can't ship in a release.
const CLASSIC := ["stranger", "kite", "abe"]


const HERO_ABOUT := {"redline": "A twin-blade fighter who cuts in red and green.", "patch-knight": "A black-rose knight with a slab of a sword and one bright patch.",
	"query": "A hooded archer; every arrow is a question.", "ping": "A scout whose hand cannon fires echo rings.",
	"voidcast": "A hooded mage with nothing under the hood but two lights.", "saint-failsafe": "A white mage who catches whatever falls.",
	"lady-latency": "She always arrives late, and exactly when needed.", "tether": "A beast-tamer who never travels without a fox.",
	"rubber-duck": "A duck-hood druid who heals by listening.", "restore-point": "A calm cleric with a save-icon lantern."}
const CLASSIC_NAMES := {"stranger": "Ranger", "kite": "Attacker", "abe": "Healer", "mage": "Mage", "summoner": "Summoner", "lead": "Claude"}


## The name shown for a slot ("kite" -> "Patch Knight" with Tonzoffun's art, "Attacker" with Classic). "lead" is always Claude.
static func hero_name(slot: String) -> String:
	var pick := hero_pick(slot)
	return str(HERO_NAMES[pick]) if pick != "" else str(CLASSIC_NAMES.get(slot, "Claude"))


## {slot: shown name} for every slot, lead included.
static func hero_names() -> Dictionary:
	var out := {}
	for k in CLASSIC_NAMES:
		out[k] = hero_name(k)
	return out


## One line about the original hero in a slot, or "" with Classic art.
static func hero_about(slot: String) -> String:
	var pick := hero_pick(slot)
	return str(HERO_ABOUT.get(pick, "")) if pick != "" else ""


## True when Settings › Battles › Character art is "Originals (by Tonzoffun)".
static func originals() -> bool:
	return str(Cfg.data.get("hero_art", "tonzoffun")) == "tonzoffun"


## The original hero file id drawn in a slot ("kite" -> "patch-knight"), or "" with Classic art.
static func hero_pick(slot: String) -> String:
	if not HERO_SLOT_KEY.has(slot) or (not originals() and slot in CLASSIC):
		return ""   # the new jobs have no classic sheet, so they always use a picked one
	var kd: Array = HERO_SLOT_KEY[slot]
	var v := str(Cfg.data.get(kd[0], kd[1]))
	return v if HERO_NAMES.has(v) else str(kd[1])


## ---- sheet layouts (2026-12-25) ----
## v1 (classic sheets and themes): 8 x 5 cells. v2 (Tonzoffun's second delivery): 8 x 9 cells, with run, sit, attack, cast,
## hit and KO of their own. Each pose: [row, frames]. A v1 sheet answers a v2 pose with its nearest one.
const CELL := Vector2i(96, 104)
const POSES_V1 := {"idle": [0, 6], "walk": [1, 8], "wave": [2, 4], "jump": [3, 5], "act": [4, 6],
	"run": [1, 8], "attack": [4, 6], "cast": [4, 6], "cheer": [2, 4], "hit": [0, 1], "ko": [0, 1], "sit": [0, 6]}
const POSES_V2 := {"idle": [0, 6], "walk": [1, 8], "run": [2, 8], "sit": [3, 4], "attack": [4, 6], "cast": [5, 6], "hit": [6, 3],
	"cheer": [7, 4], "ko": [8, 4], "wave": [7, 4], "jump": [4, 6], "act": [5, 6]}


static func is_v2(tex: Texture2D) -> bool:
	return tex != null and tex.get_height() >= CELL.y * 9


static func pose(tex: Texture2D, name: String) -> Array:
	return (POSES_V2 if is_v2(tex) else POSES_V1).get(name, [0, 6])


## The summons: which sheet an ally's name brings. Tonzoffun's five, or the classic sheets where one exists.
const SUMMONS := ["finder", "worker", "planner", "twin", "wildcard"]


static func summon_id(ally: String) -> String:
	var a := ally.to_lower()
	var i := 0 if a.contains("stranger") or a.contains("explore") or a.contains("finder") else 1 if a.contains("abe") or a.contains("general") or a.contains("worker") else 3 if a.contains("zero") or a.contains("fork") or a.contains("twin") else 2 if a.contains("kite") or a.contains("plan") else 4
	if str(Cfg.data.get("summon_art", "tonzoffun")) == "classic":
		return "s:" + ["stranger", "abe", "kite", "kite", "wildcard"][i]
	return "s:" + SUMMONS[i]


static func summon_sheet(id: String) -> Image:
	var n := id.trim_prefix("s:")
	return load_image(("res://sprites/%s.png" if n in CLASSIC else "res://sprites/tonzoffun/%s.png") % n)


## Tonzoffun's other art (sprites/tonzoffun/extras/<path>.png), kept once loaded. px > 0: scaled to that height, smoothly.
## Null when the file isn't there, so every caller keeps its drawn shape as a fallback.
static var _extras := {}


static func extra(path: String, px := 0) -> Texture2D:
	var k := path + str(px)
	if not _extras.has(k):
		var img: Image = load_image("res://sprites/tonzoffun/extras/%s.png" % path)
		if img and px > 0 and px != img.get_height():
			img.resize(maxi(1, roundi(img.get_width() * float(px) / img.get_height())), px, Image.INTERPOLATE_LANCZOS if px < img.get_height() * 2 else Image.INTERPOLATE_NEAREST)
		_extras[k] = ImageTexture.create_from_image(img) if img else null
	return _extras[k]


## Draw one of Tonzoffun's icons centred on c, side px high. False when there is none.
static func icon(ci: CanvasItem, path: String, c: Vector2, side: float, tint := Color.WHITE) -> bool:
	var tex := extra(path, clampi(roundi(side), 8, 128))
	if tex == null:
		return false
	ci.draw_texture(tex, (c - tex.get_size() * 0.5).round(), tint)
	return true


## A hero sprite sheet: the theme's own if its theme.json names one for this slot (or Classic art and the
## theme folder has sprites/<name>.png), else Tonzoffun's original for the slot, else the classic built-in.
static func sprite(name: String) -> Image:
	var p := sprite_path(name)
	return load_image(p)


## A PNG from a disk path or from res:// (read through FileAccess, so it also works inside an exported .pck,
## where res:// files are not on disk). Null if it can't be read.
static func load_image(p: String) -> Image:
	if not p.begins_with("res://"):
		return Image.load_from_file(p)
	if FileAccess.file_exists(p):
		var img := Image.new()
		if img.load_png_from_buffer(FileAccess.get_file_as_bytes(p)) == OK:
			return img
	# Exported: the PNG was imported into a texture, so read the image back from that
	if ResourceLoader.exists(p):
		var tex: Variant = load(p)
		if tex is Texture2D:
			return (tex as Texture2D).get_image()
	return null


## Where a hero sprite loads from (see sprite()).
static func sprite_path(name: String) -> String:
	var pick := hero_pick(name)
	if dir != "":
		var listed: bool = t.get("sprites", {}).has(name)
		if listed or pick == "":
			var sp := str(t.get("sprites", {}).get(name, "sprites/%s.png" % name))
			var p := sp if sp.contains(":") and not sp.replace("\\", "/").begins_with("//") else dir + "/" + sp
			if FileAccess.file_exists(p):
				return p
	if pick != "":
		return ("res://sprites/%s.png" if pick in CLASSIC else "res://sprites/tonzoffun/%s.png") % pick
	return "res://sprites/%s.png" % name


## Style the stock controls (buttons, option lists, check boxes, scroll bars) to match.
static func style_ui(th: Theme) -> void:
	var rad := mini(radius(), 8)
	var mk := func(fill: Color, border: Color, bw: int) -> StyleBoxFlat:
		var s := StyleBoxFlat.new()
		s.bg_color = fill
		s.border_color = border
		s.set_border_width_all(bw)
		s.set_corner_radius_all(rad)
		s.content_margin_left = 10
		s.content_margin_right = 10
		s.content_margin_top = 4
		s.content_margin_bottom = 4
		s.anti_aliasing = rad > 0
		return s
	var pa := col("panel_alt")
	var acc := col("accent")
	for cls in ["Button", "OptionButton", "MenuButton"]:
		th.set_stylebox("normal", cls, mk.call(pa, Color(col("border"), 0.8), 1))
		th.set_stylebox("hover", cls, mk.call(pa.lightened(0.08), acc, 1))
		th.set_stylebox("pressed", cls, mk.call(Color(acc, 0.28), acc, 1))
		th.set_stylebox("hover_pressed", cls, mk.call(Color(acc, 0.36), acc, 1))
		th.set_stylebox("disabled", cls, mk.call(Color(pa, 0.5), Color(col("border"), 0.3), 1))
		th.set_stylebox("focus", cls, StyleBoxEmpty.new())
		th.set_color("font_color", cls, col("text"))
		th.set_color("font_hover_color", cls, col("text").lightened(0.2))
		th.set_color("font_pressed_color", cls, acc.lightened(0.35))
		th.set_color("font_hover_pressed_color", cls, acc.lightened(0.45))
		th.set_color("font_disabled_color", cls, Color(col("dim"), 0.5))
	if str(shape("texture", "")) == "wood":
		# Wooden plank buttons (Lantern Izakaya): a grain texture drawn once, tinted per state
		var wt := wood_texture()
		for cls in ["Button", "OptionButton", "MenuButton"]:
			for st in [["normal", Color(1, 1, 1)], ["hover", Color(1.25, 1.18, 1.1)], ["disabled", Color(0.6, 0.6, 0.6)],
					["pressed", Color(1, 1, 1).lerp(acc, 0.45) * 1.25], ["hover_pressed", Color(1, 1, 1).lerp(acc, 0.55) * 1.35]]:
				var tb := StyleBoxTexture.new()
				tb.texture = wt
				tb.set_texture_margin_all(4)
				tb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
				tb.modulate_color = st[1]
				tb.content_margin_left = 12
				tb.content_margin_right = 12
				tb.content_margin_top = 5
				tb.content_margin_bottom = 5
				th.set_stylebox(st[0], cls, tb)
	th.set_color("font_color", "Label", col("text"))
	th.set_color("default_color", "RichTextLabel", col("text"))
	var pop: StyleBoxFlat = mk.call(col("panel"), col("border"), 1)
	th.set_stylebox("panel", "PopupMenu", pop)
	th.set_color("font_color", "PopupMenu", col("text"))
	th.set_color("font_hover_color", "PopupMenu", acc.lightened(0.3))
	th.set_stylebox("hover", "PopupMenu", mk.call(Color(acc, 0.25), Color(0, 0, 0, 0), 0))
	var le: StyleBoxFlat = mk.call(col("panel"), col("border"), 1)
	th.set_stylebox("normal", "LineEdit", le)
	th.set_stylebox("focus", "LineEdit", mk.call(col("panel"), acc, 1))
	th.set_color("font_color", "LineEdit", col("text"))
	var grab: StyleBoxFlat = mk.call(Color(col("border"), 0.9), Color(0, 0, 0, 0), 0)
	var track: StyleBoxFlat = mk.call(Color(col("panel"), 0.6), Color(0, 0, 0, 0), 0)
	for sc in ["VScrollBar", "HScrollBar"]:
		th.set_stylebox("scroll", sc, track)
		th.set_stylebox("grabber", sc, grab)
		th.set_stylebox("grabber_highlight", sc, mk.call(acc, Color(0, 0, 0, 0), 0))
		th.set_stylebox("grabber_pressed", sc, mk.call(acc.lightened(0.2), Color(0, 0, 0, 0), 0))
	th.set_stylebox("panel", "TooltipPanel", mk.call(col("panel_alt"), col("border"), 1))
	th.set_color("font_color", "TooltipLabel", col("text"))


## Writes the active theme as a new folder in the themes folder, to edit by hand. Returns the folder or "".
static func save_copy(display_name: String) -> String:
	var base := themes_dir()
	DirAccess.make_dir_recursive_absolute(base)
	var slug := display_name.to_lower().replace(" ", "_").validate_filename()
	var folder := base + "/" + slug
	var n := 2
	while DirAccess.dir_exists_absolute(folder):  # never overwrite a theme
		folder = base + "/" + slug + "_" + str(n)
		n += 1
	DirAccess.make_dir_recursive_absolute(folder + "/fonts")
	DirAccess.make_dir_recursive_absolute(folder + "/sprites")
	var out := t.duplicate(true)
	out["name"] = display_name
	out["about"] = "Made from " + str(t.get("name", "a theme")) + ". Edit any value; leave a key out to use the default."
	out["schema_version"] = 1
	out["fonts"] = {"body": str(Cfg.data.get("font", "readable")), "heading": str(Cfg.data.get("heading_font", "pixel"))}
	out["sprites"] = {}
	out["help"] = {
		"colors": "hex RRGGBB. bg page, panel boxes, panel_alt bands and tiles, border, text, dim, accent, gold (EXP), teal, good, warn, bad, purple, title (page heading)",
		"fonts": "a built-in id (readable, clean, retro, inter, nunito, rajdhani, cinzel, pixel; heading may be 'same') or a file in this folder, e.g. fonts/MyFont.ttf",
		"shape": "radius px, border px, panel_alpha 0-1 (see the background through rooms), band: " + ", ".join(BANDS) + ", glow true/false, double_rim hex (optional)",
		"background": "effect: " + ", ".join(EFFECTS),
		"sprites": "optional: put kite.png, stranger.png, abe.png (same sheet layout as the built-ins) in sprites/, or map a name to a file: {\"kite\": \"sprites/my_kite.png\"}",
	}
	var f := FileAccess.open(folder + "/theme.json", FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(JSON.stringify(out, "  "))
	f.close()
	return folder


## Copies a theme (a theme.json file, or a folder holding one) into the themes folder. Returns the new id or "".
static func import_from(path: String) -> String:
	path = path.replace("\\", "/")
	var src := path.get_base_dir() if path.ends_with(".json") else path
	if not FileAccess.file_exists(src + "/theme.json"):
		return ""
	var base := themes_dir()
	DirAccess.make_dir_recursive_absolute(base)
	var name := src.get_file().validate_filename()
	var dest := base + "/" + name
	var n := 2
	while DirAccess.dir_exists_absolute(dest):
		dest = base + "/" + name + "_" + str(n)
		n += 1
	_copy_tree(src, dest)
	return "user:" + dest.get_file()


static func _copy_tree(src: String, dest: String) -> void:
	DirAccess.make_dir_recursive_absolute(dest)
	var d := DirAccess.open(src)
	if d == null:
		return
	for f in d.get_files():
		DirAccess.copy_absolute(src + "/" + f, dest + "/" + f)
	for sub in d.get_directories():
		_copy_tree(src + "/" + sub, dest + "/" + sub)


static var _wood_tex: ImageTexture
static var _wood_ver := -1


## A small wood plank (grain, a darker rim, a light top edge), made once per theme and used for buttons.
static func wood_texture() -> ImageTexture:
	if _wood_tex and _wood_ver == version:
		return _wood_tex
	var W := 192
	var H := 40
	var img := Image.create_empty(W, H, false, Image.FORMAT_RGBA8)
	var base := col("panel_alt")
	var dark := base.darkened(0.35)
	var light := base.lightened(0.18)
	for y in H:
		for x in W:
			var g := sin(y * 0.85 + sin(x * 0.045 + y * 0.12) * 2.4 + sin(x * 0.011) * 3.0)
			var c := base.lerp(dark if g < 0.0 else light, absf(g) * 0.35)
			if x < 2 or y < 2 or x >= W - 2 or y >= H - 2:
				c = Color("140B06")
			elif y == 2:
				c = light.lightened(0.15)
			img.set_pixel(x, y, c)
	_wood_tex = ImageTexture.create_from_image(img)
	_wood_ver = version
	return _wood_tex
