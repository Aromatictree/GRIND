extends Control
## The moving part of a page on its own layer (2026-12-30): heroes breathing, the campfire, the hover card. Only this small
## piece is drawn again for each movement; the page under it (text, bars, cards) stays as it was drawn. Clicks pass through.

var paint := Callable()   # paint.call(this layer): draws in the page's own coordinates


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # as big as the page: without a size it isn't shown once the page is scrolled


func _draw() -> void:
	if paint.is_valid():
		paint.call(self)
