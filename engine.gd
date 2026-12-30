extends RefCounted
## Which drawing engine GRIND starts with: Standard (Vulkan) or Light (OpenGL). Godot can only choose at the start, so the choice is
## a small file it reads then (project.godot: config/project_settings_override). Measured 2026-12-30 with finished builds on one PC, share of
## the whole PC (Standard / Light): 2D battles 1.6 / 1.5%, on Eco Light 0.8%; minimized 1.2 / 0.5%; eight 3D rooms 1.9 / 2.3%. Memory 469 / 377 MB,
## video memory 336 / 194 MB. And AMD's Vulkan driver keeps a thread spinning, which makes frame limits under 30 cost more, not less.
##
## The first start with OpenGL is a trial: GRIND starts once more with it on the command line, and the file is only written with
## "Keep it". So a black window (it happened on this PC in November) or a crash, even before GRIND's own code runs, mends itself:
## the next start is the standard one.
const Cfg := preload("res://cfg.gd")
const FILE := "user://engine.cfg"
const TEXT := "[rendering]\n\nrenderer/rendering_method=\"gl_compatibility\"\nrenderer/rendering_method.mobile=\"gl_compatibility\"\n"
static var pretend := ""   # for tests


static func light() -> bool:
	return (pretend if pretend != "" else RenderingServer.get_current_rendering_method()) == "gl_compatibility"


static func write(on: bool) -> void:
	if Cfg.read_only or Cfg.demo or Cfg.hold:   # hold: nothing is saved before you allow it
		return
	if on:
		var f := FileAccess.open(FILE, FileAccess.WRITE)
		if f:
			f.store_string(TEXT)
	elif FileAccess.file_exists(FILE):
		DirAccess.remove_absolute(FILE)


## Picked in Settings. True when it needs a restart to show.
static func pick(val: String) -> bool:
	Cfg.data["engine_ok"] = false
	Cfg.data["engine_try"] = val == "gl"
	write(false)
	return (val == "gl") != light()


## Right after the settings are read: true when this start goes over to a trial of the light engine. Tried once per pick.
static func hand_over() -> bool:
	if Cfg.read_only or Cfg.demo or str(Cfg.data.get("engine", "vulkan")) != "gl" or not bool(Cfg.data.get("engine_try", false)):
		return false
	Cfg.data["engine_try"] = false
	Cfg.save_cfg()
	if light():
		return false
	preload("res://savefile.gd")._held = null   # the new one needs the "one GRIND at a time" lock
	var args := PackedStringArray() if OS.has_feature("template") else PackedStringArray(["--path", ProjectSettings.globalize_path("res://")])
	var at := DisplayServer.window_get_position()   # where this one opened
	args.append_array(["--rendering-method", "gl_compatibility", "--position", "%d,%d" % [at.x, at.y]])
	if AudioServer.get_driver_name() == "Dummy":   # a silent test stays silent
		args.append_array(["--audio-driver", "Dummy"])
	args.append("--")
	args.append_array(OS.get_cmdline_user_args())
	tried = args
	return Cfg.launch(OS.get_executable_path(), args) > 0


static var tried := PackedStringArray()   # for tests: what hand_over started


## At every start: "" (nothing to do), "ask" (a first try, still to be confirmed) or "back" (it didn't hold; now standard again).
static func at_start() -> String:
	if Cfg.read_only or Cfg.demo:
		return ""
	if str(Cfg.data.get("engine", "vulkan")) != "gl":
		write(false)
		return ""
	if not light():
		Cfg.data["engine"] = "vulkan"
		Cfg.data["engine_ok"] = false
		write(false)
		Cfg.save_cfg()
		return "back"
	if bool(Cfg.data.get("engine_ok", false)):
		return ""
	write(false)
	return "ask"


static func answer(keep: bool) -> void:
	Cfg.data["engine"] = "gl" if keep else "vulkan"
	Cfg.data["engine_ok"] = keep
	write(keep)
	Cfg.save_cfg()
