extends SceneTree

const Cfg = preload("res://cfg.gd")
const Summary = preload("res://summary.gd")
const Doc = preload("res://docview.gd")
var failed := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failed += 1
		print("FAIL ", label)

func _initialize() -> void:
	# No real targets, no external traffic, no process launch or user files.
	Cfg.sealed = true
	var root := ProjectSettings.globalize_path("user://")
	DirAccess.make_dir_recursive_absolute(root)
	var f := FileAccess.open(root.path_join("safe.md"), FileAccess.WRITE)
	f.store_string("synthetic fixture")
	f.close()
	check(Cfg.local_absolute(root.path_join("safe.md")), "local allowed")
	check(Cfg.web_link("https://example.invalid/test?q=1"), "HTTPS accepted")
	check(Cfg.web_link("http://example.invalid"), "HTTP accepted on explicit click")
	for bad in ["//audit.invalid/share/test.md", "\\\\audit.invalid\\share\\test.md", "//?/C:/test.md", "C:/test.md:alt", "file://audit.invalid/share/test.md", "ms-settings:privacy", "javascript:alert(0)"]:
		check(not Cfg.local_absolute(bad), "local block")
		check(not Cfg.web_link(bad), "web block")
		Cfg.open(bad)
		Cfg.reveal(bad)
	for bad in ["//audit.invalid/share/test.md", "%2f%2faudit.invalid/share/test.md", "file://///audit.invalid/share/test.md", "C:/test.md:alt"]:
		check(Summary._place(bad, [root]) == "", "summary rejects unsafe path")
		check(Doc.resolve(bad, root.path_join("safe.md"), root) == "", "doc rejects unsafe path")
	check(Summary._place("safe.md", [root]) == root.path_join("safe.md").simplify_path(), "summary accepts relative local")
	check(Doc.resolve("safe.md", root.path_join("safe.md"), root) != "", "doc accepts relative local")
	Cfg.open(root.path_join("do-not-run.cmd")) # must request reveal, never open
	Cfg.open(root.path_join("safe.md"))
	var view := preload("res://miniview.gd")
	var face := ThemeDB.fallback_font
	var base := "needs you 2m"
	check(view.question_status(base,"q0",false,face,11,500).contains("Can I run the tests?"),"Mini test question")
	check(view.question_status(base,"q1",false,face,11,500).contains("Which database are we migrating?"),"Mini decision")
	check(view.question_status(base,"q0",true,face,11,500)==base,"Mini streamer mode")
	check(view.question_status(base,"q1",false,face,11,90)==base,"Mini narrow")
	check(view.question_status(base,"secret",false,face,11,500)==base,"Mini unknown")
	print("SECURITY TEST: ", failed, " failed")
	quit(1 if failed else 0)
