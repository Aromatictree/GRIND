extends RefCounted
## Reads the summary block Claude ends long replies with (Result, Changed, Checked, Your move…), and the links and files a
## reply points at. Pure text work: main.gd hands it the last reply, commsview.gd shows it.

## [key, mark, name]. The marks are what a line must start with.
const PARTS := [["result", "✅", "Result"], ["changed", "🔧", "Changed"], ["checked", "🔍", "Checked"], ["sent", "📬", "Sent"], ["move", "👉", "Your move"],
	["decide", "❓", "Decide"], ["open", "🔁", "Still open"], ["waiting", "⏳", "Waiting on"], ["watch", "⚠", "Watch out"], ["ideas", "💡", "Ideas"], ["next", "⏭", "Next"]]
const SafeCfg := preload("res://cfg.gd")
const FILES := "png|jpe?g|gif|webp|bmp|svg|pdf|md|txt|html?|docx?|xlsx?|pptx?|csv|mp4|webm|mov|mp3|wav|zip"
const IMAGES := ["png", "jpg", "jpeg", "webp", "bmp"]


## {key: text} for the parts present, {} when the reply has no block.
static func parse(reply: String) -> Dictionary:
	var lines := reply.replace("\r", "").replace("\uFE0F", "").split("\n")
	var from := 0
	for i in lines.size():   # the block sits after the last rule
		if lines[i].strip_edges() == "---":
			from = i + 1
	var label := RegEx.create_from_string("(?i)^\\*{0,2}(result|changed|checked|sent|your move|decide|still open|waiting on|watch out|ideas|next)( \\([^)]*\\))?\\s*:?\\*{0,2}\\s*:?\\s*")
	var out := {}
	var cur := ""
	for i in range(from, lines.size()):
		var t := lines[i].strip_edges()
		var bare := t.lstrip("-*#> ")
		var hit := ""
		for p in PARTS:
			if bare.begins_with(p[1]):
				hit = p[0]
				bare = bare.trim_prefix(p[1]).lstrip("* ")
				break
		if hit != "":
			cur = hit
			out[cur] = label.sub(bare, "").trim_prefix("**").strip_edges()
		elif cur != "":
			out[cur] += "\n" + lines[i]
	for k in out.keys():
		out[k] = str(out[k]).strip_edges()
		if out[k] == "":
			out.erase(k)
	return out if out.has("result") or out.size() >= 2 else {}


static func kind_of(s: String) -> String:
	if SafeCfg.web_link(s):
		return "link"
	if s.begins_with("res://"):
		return "file"
	if not SafeCfg.local_absolute(s):
		return "blocked"
	if DirAccess.dir_exists_absolute(s):
		return "folder"
	return "image" if s.get_extension().to_lower() in IMAGES else "file"


## The links and existing files a reply names, in order, no repeats: what you may want to look at.
## bases: folders a short path like `docs/test_sheet.md` may start from (the tab's own). Written links may hold %20 for spaces.
static func finds(reply: String, most := 6, bases: Array = []) -> Array:
	var got: Array = []
	var roots := bases.filter(func(b): return str(b) != "")
	var re := RegEx.create_from_string("\\]\\(((?:[^()\\n]|\\([^()\\n]*\\))+)\\)|(https?://[^\\s<>\"'`|\\\\\\]]+)|([A-Za-z]:[\\\\/][^\\n`\"*|<>?]*?\\.(?i:" + FILES + "))(?![\\w.])|`([^`\\n]+\\.(?i:" + FILES + "))`|(?<![\\w/.:-])((?:[\\w.-]+/)+[\\w.-]+\\.(?i:" + FILES + "))(?![\\w/])")
	for m in re.search_all(reply):
		var s := m.get_string(0).replace("\\", "/")
		if m.get_string(1) != "" or m.get_string(4) != "" or m.get_string(5) != "":
			s = (m.get_string(1) + m.get_string(4) + m.get_string(5)).strip_edges().replace("\\", "/").trim_prefix("<").trim_suffix(">")
			if not s.begins_with("http"):
				s = _place(s, roots)
				if s == "":
					continue
		elif m.get_string(2) != "":
			s = s.rstrip(".,;:!*_")
			while s.ends_with(")") and s.count(")") > s.count("("):
				s = s.left(-1).rstrip(".,;:!*_")
		else:
			s = _place(s, [])
			if s == "":
				continue
		if not s.begins_with("http"):   # files named later in short may start from this one's folders
			var d := s.get_base_dir()
			for i in 3:
				if d.length() > 3 and not d in roots:
					roots.append(d)
				d = d.get_base_dir()
		if not s in got:
			got.append(s)
		if got.size() >= most:
			break
	return got


## The existing file (or folder of a written link) a path means, or "".
static func _place(raw: String, roots: Array) -> String:
	for v in [raw, raw.uri_decode(), raw.uri_decode().get_slice("#", 0)]:
		v = v.trim_prefix("file:///").replace("\\", "/")
		if v == "" or not SafeCfg.local_ref(v):
			continue
		for p in ([v] if v.substr(1, 1) == ":" else roots.map(func(r): return str(r).replace("\\", "/").path_join(v))):
			if not SafeCfg.local_absolute(p):
				continue
			p = p.simplify_path()
			if FileAccess.file_exists(p) or (raw.contains("/") and p.length() > 3 and DirAccess.dir_exists_absolute(p)):
				return p
	return ""


## "sections BD, AZ and AW of `docs/test_sheet.md`" -> ["BD", "AZ", "AW"] for that file, [] when no sections are named.
static func sections(reply: String, file: String) -> Array:
	var re := RegEx.create_from_string("(?i:sections?)\\s+((?:[A-Z]{1,3}[0-9]?)(?:(?:\\s*,\\s*(?:and\\s+)?|\\s+and\\s+|\\s*&\\s*)[A-Z]{1,3}[0-9]?\\b)*)")
	var out: Array = []
	var at := reply.find(file.get_file())
	while at >= 0:
		for m in re.search_all(reply.substr(maxi(0, at - 160), at - maxi(0, at - 160) + file.get_file().length() + 60)):
			for id in RegEx.create_from_string("\\b[A-Z]{1,3}[0-9]?\\b").search_all(m.get_string(1)):
				if not id.get_string(0) in out:
					out.append(id.get_string(0))
		at = reply.find(file.get_file(), at + 1)
	return out


## What a link or path is called in a list.
static func name_of(s: String) -> String:
	if kind_of(s) != "link":
		return s.trim_suffix("/").get_file()
	var t := s.get_slice("://", 1).trim_prefix("www.").trim_suffix("/")
	return t if t.length() <= 60 else t.left(57) + "…"
