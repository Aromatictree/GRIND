extends PanelContainer
## Tips . One small card in the corner, for the page you're on. Got it = never again; it takes no room from the page.

signal guide(section: String)

const Cfg := preload("res://cfg.gd")
const Look := preload("res://skin.gd")
## page -> [[id, text]]. The id is what's remembered, so a text can be reworded without coming back.
const TIPS := {
	"home": [["home1", "Click any tab under Needs You to read its last message without switching windows."], ["home2", "Drag a panel by its title to move it, or pull an edge to resize it. Undo is at the top."], ["home3", "Press M for a small window that stays beside your work."]],
	"battles": [["bat1", "Click a battle report to watch the whole fight again in under a minute."], ["bat2", "Click a hero or a monster for a close-up. The arrows flip through the whole cast."], ["bat3", "HP is how much room a chat has left. At 30% it's time to think about a new one."]],
	"map": [["map1", "Every tab is a place here. Click one to see its next step."]],
	"usage": [["use1", "What It Went To shows tokens per quest and hours per project."], ["use2", "Do This always has one suggestion for the limits you have left."]],
	"board": [["brd1", "Type a quest at the top. Press Start when you begin and Done when it's finished: that's what gives EXP and loot."]],
	"party": [["gld1", "Finished quests drop loot. The Workshop tab turns it into dice, potions and food."], ["gld2", "Collection has a 3D table to roll your dice on."]],
	"tavern": [["com1", "To Review keeps the notes and pictures your tabs mention. Press Read and they open right here."], ["com2", "Crew sends several agents on one job. You see the plan before anything starts."], ["com3", "Too many files under To Review? Set Aside folds up a tab you're not working on."], ["com4", "Finished crew? Copy For A Chat is the quickest way to get its report into a Claude tab."]],
	"settings": [["set1", "Look has seven themes, and the two rooms at the top show every change at once."], ["set2", "Files & Tools has the tour, a setup check and Updates."], ["set3", "Too heavy for this PC? Pick Eco under Performance. 2D and 3D are chosen there too."]]}
const PART := {"home": "Home", "battles": "Battles", "map": "Radar", "usage": "Usage", "board": "Board", "party": "Guild", "tavern": "Crew", "settings": "Something"}

var read_only := false
var page := ""
var _id := ""
var _drawn_at := 0      # the letter size the card was built with
var _shut := false      # closed for now (until GRIND starts again)


static func next_for(p: String, seen: Array) -> Array:
	for t in TIPS.get(p, []):
		if not t[0] in seen:
			return t
	return []


## In a small window with big letters the card would cover the page it is about.
func _roomy() -> bool:
	return get_viewport_rect().size.y >= 300.0 * Cfg.scale()


## Called when the page changes; allowed = nothing else is covering the window.
func show_for(p: String, allowed: bool) -> void:
	page = p
	var t: Array = next_for(p, Cfg.data.get("tips_seen", [])) if allowed and not _shut and bool(Cfg.data.get("tips", true)) and _roomy() else []
	visible = not t.is_empty()
	if not visible or (t[0] == _id and _drawn_at == Cfg.fs(13) and get_child_count() > 0):
		return
	_id = t[0]
	_drawn_at = Cfg.fs(13)
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(Look.col("panel").darkened(0.1), 0.98)
	sb.border_color = Look.col("gold")
	sb.set_border_width_all(1)
	sb.border_width_left = 5
	sb.set_corner_radius_all(mini(Look.radius(), 10))
	sb.set_content_margin_all(12)
	add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	add_child(v)
	var l := Label.new()
	l.text = "TIP   " + str(t[1])
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 330.0
	l.add_theme_font_size_override("font_size", Cfg.fs(13))
	l.add_theme_color_override("font_color", Look.col("text"))
	v.add_child(l)
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 8)
	v.add_child(f)
	for b in [["Got it", "Don't show this one again", _got], ["Read more", "Opens the guide at this page", func(): guide.emit(PART.get(page, ""))], ["Not now", "No tips until GRIND starts again", func():
			_shut = true
			visible = false], ["Turn tips off", "Settings > Files & tools turns them back on", func():
			Cfg.data["tips"] = false
			_save()
			visible = false]]:
		var bt := Button.new()
		bt.text = b[0]
		bt.tooltip_text = b[1]
		bt.focus_mode = Control.FOCUS_NONE
		bt.add_theme_font_size_override("font_size", Cfg.fs(12))
		bt.pressed.connect(b[2])
		f.add_child(bt)
	reset_size()
	place()


func place() -> void:
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)   # grows up and left, whatever its text needs
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_right = -18.0
	offset_bottom = -18.0
	offset_left = -18.0
	offset_top = -18.0


func _got() -> void:
	var seen: Array = (Cfg.data.get("tips_seen", []) as Array).duplicate()
	seen.append(_id)
	Cfg.data["tips_seen"] = seen
	_save()
	show_for(page, true)


func _save() -> void:
	if not read_only:
		Cfg.save_cfg()
