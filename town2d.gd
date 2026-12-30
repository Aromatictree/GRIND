extends ScrollContainer
## A still picture and direct routes to the existing guild and battle controls.
## No 3D dependencies, physics or per-frame updates.
signal leave(to: String)
signal to_battle(sid: String)
signal open_tab(sid: String)
signal dressed

const Cfg := preload("res://cfg.gd")
const Look := preload("res://skin.gd")
const ART := "res://sprites/tonzoffun/extras/"
var guild: Control
var _content := VBoxContainer.new()
var _live: VBoxContainer
var _back: Button
var _caption: Label
var _tabs: Array = []
var _icons := {}
var _places: GridContainer     # the shortcuts: two beside each other where there is room

func _ready() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	follow_focus = true
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 10)
	add_child(_content)
	resized.connect(_columns)

func _icon(id: String) -> Texture2D:
	if not _icons.has(id):
		var img := Look.load_image(ART + id + ".png")
		if img == null or img.is_empty():
			return null
		# On a square of its own, small ones doubled: every shortcut's picture is then equally wide, and the names line up
		var side := maxi(img.get_width(), img.get_height())
		var pad := Image.create_empty(side, side, false, Image.FORMAT_RGBA8)
		img.convert(Image.FORMAT_RGBA8)
		pad.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(side - img.get_width(), side - img.get_height()) / 2)
		if side < 72:
			pad.resize(side * ceili(72.0 / side), side * ceili(72.0 / side), Image.INTERPOLATE_NEAREST)
		_icons[id] = ImageTexture.create_from_image(pad)
	return _icons[id]

func _button(parent: Control, title: String, action: Callable, art := "") -> Button:
	var b := Button.new()
	b.text = title
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y = Cfg.fs(48 if art != "" else 36)
	b.add_theme_font_override("font", Cfg.bold_font())
	b.add_theme_font_size_override("font_size", Cfg.fs(15))
	b.add_theme_color_override("font_color", Look.col("text"))
	b.add_theme_color_override("font_hover_color", Look.col("text"))
	if art != "":
		b.icon = _icon(art)
		b.add_theme_constant_override("icon_max_width", Cfg.fs(36))
		b.add_theme_constant_override("h_separation", 14)
		b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for key in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Look.col("panel").lerp(Look.col("accent"), 0.0 if key == "normal" else 0.15)
		sb.border_color = Look.col("border") if key == "normal" else Look.col("accent")
		sb.draw_center = key != "focus"
		sb.set_border_width_all(2 if key == "focus" else 1)
		sb.set_corner_radius_all(7)
		sb.set_content_margin_all(10)
		b.add_theme_stylebox_override(key, sb)
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func _label(parent: Control, title: String, fs: int) -> Label:
	var text := Label.new()
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.text = title
	text.add_theme_font_override("font", Cfg.bold_font())
	text.add_theme_font_size_override("font_size", Cfg.fs(fs))
	text.add_theme_color_override("font_color", Look.col("gold") if fs >= 18 else Look.col("text"))
	parent.add_child(text)
	return text

func _clear(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

func apply_cfg() -> void:
	if not is_node_ready():
		return
	_clear(_content)
	_back = _button(_content, "Leave town  (Esc)", func(): leave.emit(""))
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	_content.add_child(head)
	var town := TextureRect.new()
	town.texture = _icon("landmarks/hub-town")
	town.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	town.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	town.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	town.custom_minimum_size = Vector2(104, 96)
	head.add_child(town)
	var title := VBoxContainer.new()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(title)
	_label(title, "Town square", 22)
	_caption = _label(title, "Choose a destination.", 14)
	_places = GridContainer.new()
	_places.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_places.add_theme_constant_override("h_separation", 10)
	_places.add_theme_constant_override("v_separation", 10)
	if bool(Cfg.data.get("guild_page", true)):
		_button(_places, "Guild hall   ·   Heroes and equipment", func(): leave.emit("guild"), "landmarks/castle")
		_button(_places, "Workshop   ·   Craft, cook and recycle", func(): leave.emit("workshop"), "camp/cooking-pot")
		_button(_places, "Collection   ·   Dice and bestiary", func(): leave.emit("collection"), "icons/gold-d20")
	else:
		_label(_content, "Enable the Guild page in Settings to visit the hall, Workshop and collection.", 14)
	_content.add_child(_places)
	_columns()
	_button(_places, "Town gate   ·   View battles", func(): to_battle.emit(""), "landmarks/tower")
	_live = VBoxContainer.new()
	_live.add_theme_constant_override("separation", 6)
	_content.add_child(_live)
	_draw_tabs()

func _columns() -> void:
	if _places != null and is_instance_valid(_places):
		_places.columns = 2 if size.x >= 620.0 * Cfg.scale() else 1


func _say(message: String) -> void:
	_caption.text = message

func enter(_from := "") -> void:
	scroll_vertical = 0
	_back.grab_focus()

func set_tabs(list: Array) -> void:
	if list == _tabs:
		return
	_tabs = list.duplicate(true)
	_draw_tabs()

func _inspect(sid: String) -> void:
	open_tab.emit(sid)

func _watch(sid: String) -> void:
	to_battle.emit(sid)

func _draw_tabs() -> void:
	var held := get_viewport().gui_get_focus_owner() if is_inside_tree() else null   # keyboard: stay on the chat you were on
	var on := str(held.get_meta("sid", "")) if held != null and _live.is_ancestor_of(held) else ""
	_clear(_live)
	var pending := _tabs.filter(func(x): return x.get("needsAt", 0) > 0)
	pending.sort_custom(func(a, b): return a["needsAt"] < b["needsAt"])
	if not pending.is_empty():
		_label(_live, "Needs you", 18)
		for item in pending:
			_button(_live, str(item.get("name", "Open tab")).left(60), _inspect.bind(str(item.get("sid", "")))).set_meta("sid", str(item.get("sid", "")))
	var fights := _tabs.filter(func(x): return x.get("state") == "working" and x.get("needsAt", 0) <= 0)
	if not fights.is_empty():
		_label(_live, "In battle", 18)
		for item in fights:
			_button(_live, str(item.get("name", "Watch battle")).left(60), _watch.bind(str(item.get("sid", "")))).set_meta("sid", str(item.get("sid", "")))
	if on != "":
		for b in _live.get_children():
			if b is Button and b.get_meta("sid", "") == on:
				b.grab_focus()
				return
		_back.grab_focus()

func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		leave.emit("")
