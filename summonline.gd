extends Control
## The summon timeline: a bar for each helper, from when it was sent out to when it was done, on the fight's own clock.
## Used on a tab's card and under a replay. Hover a bar for its whole job.

const Cfg := preload("res://cfg.gd")
const Look := preload("res://skin.gd")
const BattleLog := preload("res://battlelog.gd")
const NAMES := {"finder": "Finder", "worker": "Worker", "planner": "Planner", "twin": "Twin", "wildcard": "Wildcard"}
static var _faces := {}

var data := {}        # what replaydata.gd read
var head := -1.0      # a replay's play head, on the fight's clock; -1 = none
var most := 40        # rows shown


func set_data(d: Dictionary) -> void:
	data = d
	custom_minimum_size.y = _rh() * mini(most, (d.get("helpers", []) as Array).size()) + float(Cfg.fs(11)) + 12.0
	queue_redraw()


static func color(state: String) -> Color:
	return {"done": Look.col("good"), "failed": Look.col("bad"), "working": Look.col("gold")}.get(state, Look.dim())


func _rh() -> float:
	return float(Cfg.fs(12) + Cfg.fs(10)) + 14.0


func _range() -> Array:
	var a := float(data.get("start", 0.0))
	var b := float(data.get("end", 0.0))
	for h in data.get("helpers", []):
		b = maxf(b, float(h["end"]))
	return [a, maxf(b, a + 1000.0)]


static func _face(ally: String) -> Texture2D:
	var id := Look.SUMMONS[["finder", "worker", "planner", "twin", "wildcard"].find(_who(ally))] as String
	if not _faces.has(id):
		var img := Look.load_image("res://sprites/tonzoffun/portraits/%s-portrait.png" % id)
		_faces[id] = ImageTexture.create_from_image(img) if img else null
	return _faces[id]


static func _who(ally: String) -> String:
	var a := ally.to_lower()
	return "finder" if a.contains("explore") or a.contains("stranger") or a.contains("finder") else ("worker" if a.contains("general") or a.contains("abe") or a.contains("worker") else ("twin" if a.contains("fork") or a.contains("zero") or a.contains("twin") else ("planner" if a.contains("plan") or a.contains("kite") else "wildcard")))


static func span(ms: float) -> String:
	var s := int(ms / 1000.0)
	return "%ds" % s if s < 60 else ("%dm %02ds" % [s / 60, s % 60] if s < 3600 else "%dh %02dm" % [s / 3600, s / 60 % 60])


func _get_tooltip(at: Vector2) -> String:
	var i := int(at.y / _rh())
	var hs: Array = data.get("helpers", [])
	if i < 0 or i >= mini(most, hs.size()):
		return ""
	var h: Dictionary = hs[i]
	return "%s (%s)\n%s\n%s  ·  %s  ·  %s tokens  ·  %s" % [NAMES[_who(h["ally"])], h["ally"], h["task"], span(h["end"] - h["start"]), BattleLog.many(int(h["calls"]), "step"), BattleLog.tok(h["tokens"]), h["state"]]


func _draw() -> void:
	var hs: Array = data.get("helpers", [])
	if hs.is_empty():
		return
	var font := Cfg.font()
	var bold := Cfg.bold_font()
	var rg := _range()
	var f1 := Cfg.fs(12)
	var f2 := Cfg.fs(10)
	var rh := _rh()
	var n := mini(most, hs.size())
	var pic := rh - 8.0
	var x0 := pic + 8.0
	var w := size.x - x0 - 4.0
	for i in n:
		var h: Dictionary = hs[i]
		var y := i * rh
		var c := color(h["state"])
		if i % 2 == 0:
			draw_rect(Rect2(0, y, size.x, rh - 2.0), Color(1, 1, 1, 0.03), true)
		var hidden: bool = head >= 0.0 and head < float(h["start"])
		var face := _face(str(h["ally"]))
		if face:
			draw_texture_rect(face, Rect2(2.0 + float(h["depth"]) * 6.0, y + 2.0, pic, pic), false, Color(1, 1, 1, 0.25 if hidden else 1.0))
		var a: float = x0 + w * (maxf(rg[0], float(h["start"])) - rg[0]) / (rg[1] - rg[0])
		var stop := minf(float(h["end"]), head) if head >= 0.0 else float(h["end"])
		var b: float = x0 + w * (stop - rg[0]) / (rg[1] - rg[0])
		var by := y + float(f1 + f2) + 3.0
		draw_rect(Rect2(x0, by, w, 6.0), Color(1, 1, 1, 0.06), true)
		if not hidden:
			draw_rect(Rect2(a, by, maxf(3.0, b - a), 6.0), c, true)
		var right := "%s · %s" % [span(float(h["end"]) - float(h["start"])), {"done": "done", "failed": "failed", "working": "working", "stopped": "stopped"}[h["state"]]]
		var rw := font.get_string_size(right, HORIZONTAL_ALIGNMENT_LEFT, -1, f2).x
		var dimmed := Color(1, 1, 1, 0.35 if hidden else 1.0)
		draw_string(bold, Vector2(x0, y + f1), str(h.get("role", NAMES[_who(h["ally"])])) + "  " + str(h["task"]), HORIZONTAL_ALIGNMENT_LEFT, maxf(20.0, w - rw - 12.0), f1, Look.col("text") * dimmed, TextServer.JUSTIFICATION_NONE)
		draw_string(font, Vector2(size.x - rw - 6.0, y + f1), right, HORIZONTAL_ALIGNMENT_LEFT, -1, f2, c * dimmed)
	var fy := n * rh + float(f2) + 2.0
	draw_string(font, Vector2(x0, fy), ("start" if hs[0].has("role") else "fight starts") if hs.size() <= n else "%d more not shown" % (hs.size() - n), HORIZONTAL_ALIGNMENT_LEFT, -1, f2, Look.dim())
	draw_string(font, Vector2(x0, fy), "after " + span(rg[1] - rg[0]), HORIZONTAL_ALIGNMENT_RIGHT, w, f2, Look.dim())
	if head >= 0.0:
		var hx: float = x0 + w * clampf((head - rg[0]) / (rg[1] - rg[0]), 0.0, 1.0)
		draw_line(Vector2(hx, 0), Vector2(hx, n * rh), Look.col("gold"), 2.0)
