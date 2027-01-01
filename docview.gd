extends PanelContainer
## The reader inside Comms . Shows a note (.md), a text, a picture or a folder of pictures in place of the page.
## - Long notes come one section at a time, with a list of contents; "sections BD and AZ of ..." opens on just those.
## - Test rows (| # | Do this | Expect |) get Works / Not right / Confusing and a note; decision rows get their options.
## - "Send to <tab>" puts your answers in that tab's inbox as one line. The file itself is never changed.

signal closed
signal page(p: String)        # a "grind:usage" link in the guide
signal done(it: String)

const Cfg := preload("res://cfg.gd")
const Look := preload("res://skin.gd")
const Plate := preload("res://plateview.gd")
static var PATH: String:
	get: return Cfg.at("user://docs.json")
const PICS := ["png", "jpg", "jpeg", "webp", "bmp"]
const LONG := 9000            # longer than this: one section at a time

var read_only := false
var inbox_of: Callable        # a tab's name -> its inbox file, or ""
var roots: Callable           # every tab's folder: a note often names files of another project
var item := {}                # {it, tab, cwd, sec}
var sections: Array = []      # [{id, title, lv, blocks}]
var at := -1                  # section shown; -1 = all of it
var marks := {}               # path -> {row key: {v, note}}
var _back: Array = []         # where a link was clicked from: [item, at]
var _note := ""
var _only := false            # the contents list shows just the sections you were asked to look at
var _load: Array = []         # pictures still to load: [TextureRect, path, width]
var _width := 0.0
var _refs := {}               # what the page on screen names: text -> its place, "" when it isn't there
var _found := {}              # the same, kept while this file is open
var _find := ""               # what you typed in the notes list
var _scroll: ScrollContainer


# ---------- reading ----------

static func parse(md: String) -> Array:
	var out: Array = []
	var cur := {"id": "", "title": "", "lv": 0, "blocks": []}
	var id_re := RegEx.create_from_string("^(?:Section\\s+)?([A-Z]{1,3}[0-9]?)[.:]\\s")
	var li_re := RegEx.create_from_string("^(\\s*)(?:[-*+]|(\\d+[.)]))\\s+(.*)$")
	var pic_re := RegEx.create_from_string("^!\\[([^\\]]*)\\]\\((.+?)\\)$")
	var lines := RegEx.create_from_string("(?s)<!--.*?-->").sub(md.replace("\r", ""), "", true).split("\n")
	var i := 0
	if lines.size() > 0 and lines[0].strip_edges() == "---":   # the note's properties: not for reading
		for k in range(1, mini(lines.size(), 60)):
			if lines[k].strip_edges() == "---":
				i = k + 1
				break
	while i < lines.size():
		var ln := lines[i]
		var st := ln.strip_edges()
		var bl: Array = cur["blocks"]
		i += 1
		if st.begins_with("```"):
			var code: PackedStringArray = []
			while i < lines.size() and not lines[i].strip_edges().begins_with("```"):
				code.append(lines[i])
				i += 1
			i += 1
			bl.append({"t": "code", "text": "\n".join(code)})
			continue
		var lv := st.length() - st.lstrip("#").length()
		if lv > 0 and lv <= 6 and st.substr(lv, 1) == " ":
			var title := st.substr(lv).strip_edges().trim_suffix("#").strip_edges()
			if lv <= 2:
				if not bl.is_empty() or cur["title"] != "":
					out.append(cur)
				var m := id_re.search(title)
				cur = {"id": m.get_string(1) if m else "", "title": title, "lv": lv, "blocks": []}
			else:
				bl.append({"t": "h", "text": title})
			continue
		if st.begins_with("|") and i < lines.size() and lines[i].strip_edges().begins_with("|") and lines[i].replace("|", "").replace("-", "").replace(":", "").strip_edges() == "" and lines[i].contains("-"):
			var tb := {"t": "table", "head": cells(st), "rows": []}
			i += 1
			while i < lines.size() and lines[i].strip_edges().begins_with("|"):
				tb["rows"].append(cells(lines[i].strip_edges()))
				i += 1
			bl.append(tb)
			continue
		if st == "":
			bl.append({"t": "gap"})
		elif st in ["---", "***", "___"]:
			bl.append({"t": "hr"})
		elif st.begins_with(">"):
			bl.append({"t": "q", "text": st.lstrip("> ")})
		elif pic_re.search(st):
			var pm := pic_re.search(st)
			bl.append({"t": "img", "alt": pm.get_string(1), "src": pm.get_string(2)})
		else:
			var l := li_re.search(ln)
			if l:
				var tx := l.get_string(3)
				var b := {"t": "li", "ind": int(l.get_string(1).replace("\t", "  ").length() / 2.0), "num": l.get_string(2), "text": tx}
				if tx.begins_with("[ ] ") or tx.to_lower().begins_with("[x] "):
					b["tick"] = tx[1] != " "
					b["text"] = tx.substr(4)
				bl.append(b)
			elif not bl.is_empty() and bl[-1]["t"] in ["p", "li"] and (bl[-1]["t"] == "p" or ln.begins_with("  ")):
				bl[-1]["text"] += "\n" + st
			else:
				bl.append({"t": "p", "text": st})
	if not (cur["blocks"] as Array).is_empty() or cur["title"] != "":
		out.append(cur)
	return out


static func _cut(h: String, a: String, b: String) -> String:
	var out: PackedStringArray = []
	var at_c := 0
	while true:
		var i := h.findn(a, at_c)
		if i < 0:
			break
		out.append(h.substr(at_c, i - at_c))
		var j := h.findn(b, i + a.length())
		if j < 0:
			at_c = h.length()
			break
		at_c = j + b.length()
	out.append(h.substr(at_c))
	return "".join(out)


## A web page as a note: its words, pictures, links, lists and tables. Scripts, forms and styles are dropped, never run, so a
## page with moving parts reads as plain text here (the button beside its name opens the real thing).
static func html_md(h: String) -> String:
	var sub := func(t: String, pat: String, to: String) -> String: return RegEx.create_from_string("(?is)" + pat).sub(t, to, true)
	var full := h.length()
	var tt := RegEx.create_from_string("(?is)<title[^>]*>(.{0,200}?)</title>").search(h.left(20000))
	var moving := h.findn("<canvas") >= 0 or h.findn("<input") >= 0 or h.findn("<button") >= 0
	# Cut by hand, not by pattern: one page here carries 6 MB of pictures and code, which took a pattern minutes
	for x in [["<!--", "-->"], ["<script", "</script>"], ["<style", "</style>"], ["<svg", "</svg>"], ["<template", "</template>"], ["<noscript", "</noscript>"], ["<head>", "</head>"], ["<select", "</select>"], ["<textarea", "</textarea>"], ["\"data:", "\""], ["'data:", "'"]]:
		h = _cut(h, x[0], x[1])
	h = h.left(300000)
	h = sub.call(h, "\\s+", " ")
	# A check written as <article id="AS1"><strong>AS1</strong> do this <p><b>Expect</b> ... : the reader's own test rows
	var rows := RegEx.create_from_string("(?i)<article[^>]*>\\s*<(?:strong|b|h\\d)[^>]*>\\s*([A-Z]{1,3}[0-9]{1,3})\\s*</[a-z0-9]+>(.*?)<(?:b|strong)>\\s*Expect\\s*</(?:b|strong)>[\\s·:]*(.*?)</article>")
	var out := ""
	var last := 0
	var cell := func(t: String) -> String: return sub.call(sub.call(t, "</?(p|div|br|li|ul|ol)[^>]*>", " "), "\\|", "/").strip_edges()
	for m in rows.search_all(h):
		var gap := h.substr(last, m.get_start() - last)
		out += gap + ("" if last > 0 and gap.strip_edges() == "" else "\n\n| # | Do this | Expect |\n|---|---|---|") + "\n| %s | %s | %s |" % [m.get_string(1), cell.call(m.get_string(2)), cell.call(m.get_string(3))]
		last = m.get_end()
	h = out + ("\n\n" if last > 0 else "") + h.substr(last)
	for t in RegEx.create_from_string("(?is)<table.*?</table>").search_all(h):
		var md := ""
		var n := 0
		for r in RegEx.create_from_string("(?is)<tr.*?</tr>").search_all(t.get_string()):
			var cs: Array = []
			for c in RegEx.create_from_string("(?is)<t[hd][^>]*>(.*?)</t[hd]>").search_all(r.get_string()):
				cs.append(cell.call(c.get_string(1)))
			if not cs.is_empty():
				md += "\n| " + " | ".join(cs) + " |" + ("\n|" + "---|".repeat(cs.size()) if n == 0 else "")
				n += 1
		h = h.replace(t.get_string(), "\n\n" + md + "\n\n")
	h = sub.call(h, "<h1[^>]*>(.*?)</h1>", "\n\n# $1\n\n")
	h = sub.call(h, "<h2[^>]*>(.*?)</h2>", "\n\n## $1\n\n")
	h = sub.call(h, "<h[3-6][^>]*>(.*?)</h[3-6]>|<summary[^>]*>(.*?)</summary>", "\n\n### $1$2\n\n")
	h = sub.call(h, "<img[^>]*?\\ssrc=[\"']?data:[^>]*>", "")
	h = sub.call(h, "<img[^>]*?\\ssrc=[\"']?([^\"'\\s>]+)[^>]*>", "\n\n![]($1)\n\n")
	h = sub.call(h, "<a[^>]*?\\shref=[\"']?([^\"'\\s>]+)[^>]*>\\s*(\\n\\n!\\[\\]\\([^)]*\\)\\n\\n)\\s*</a>", "$2")
	h = sub.call(h, "<a[^>]*?\\shref=[\"']?(#[^\"'\\s>]*|javascript:[^\"'>]*)[\"']?[^>]*>(.*?)</a>", "$2 ")
	h = sub.call(h, "<a[^>]*?\\shref=[\"']?([^\"'\\s>]+)[^>]*>(.*?)</a>", "[$2]($1)")
	h = sub.call(h, "<(b|strong)\\b[^>]*>\\s*(.*?)\\s*</\\1>", "**$2**")
	h = sub.call(h, "<code[^>]*>(.*?)</code>", "`$1`")
	h = sub.call(h, "<li[^>]*>\\s*", "\n- ")
	h = sub.call(h, "<br[^>]*>", "\n")
	h = sub.call(h, "<hr[^>]*>", "\n\n---\n\n")
	h = sub.call(h, "</?(p|div|section|article|figure|figcaption|ul|ol|header|footer|main|nav|details|blockquote|small)\\b[^>]*>", "\n\n")
	h = sub.call(h, "<[^>]+>", "")
	for e in [["&nbsp;", " "], ["&quot;", "\""], ["&#39;", "'"], ["&rsquo;", "’"], ["&lsquo;", "‘"], ["&ldquo;", "“"], ["&rdquo;", "”"], ["&middot;", "·"], ["&ndash;", "–"], ["&mdash;", "—"], ["&rarr;", "→"], ["&times;", "×"], ["&hellip;", "…"], ["&lt;", "<"], ["&gt;", ">"], ["&amp;", "&"]]:
		h = h.replace(e[0], e[1])
	h = RegEx.create_from_string("(?m)^[ \\t]+").sub(h, "", true)
	h = RegEx.create_from_string("\\n{3,}").sub(h, "\n\n", true).strip_edges()
	if not h.contains("\n# ") and not h.begins_with("# ") and tt:
		h = "# %s\n\n%s" % [tt.get_string(1).strip_edges().replace("&amp;", "&"), h]
	var thin := full > 20000 and h.length() < 1500   # nearly everything on it is made by its script
	return ("> **This page is built by a script, so there's little to show here.** Press Open in your browser above.\n\n" if thin else ("> This page has moving parts that only work in a browser. Here are its words and pictures.\n\n" if moving else "")) + h


## A table row's cells; a | written as \| or inside `code` belongs to the cell.
static func cells(row: String) -> Array:
	var out: Array = []
	var cur := ""
	var code := false
	var s := row.strip_edges().trim_prefix("|").trim_suffix("|")
	var i := 0
	while i < s.length():
		if s[i] == "\\" and s.substr(i + 1, 1) == "|":
			cur += "|"
			i += 1
		elif s[i] == "|" and not code:
			out.append(cur.strip_edges())
			cur = ""
		else:
			if s[i] == "`":
				code = not code
			cur += s[i]
		i += 1
	out.append(cur.strip_edges())
	return out


## One line's bold, italics, code and links as BBCode.
## find(text) -> the real place a path in the text means, or "": those become links too.
static func inline(t: String, find := Callable()) -> String:
	var out := ""
	var last := 0
	for m in RegEx.create_from_string("`([^`]+)`|!?\\[([^\\]]*)\\]\\(((?:[^()]|\\([^()]*\\))+)\\)|\\[\\[([^\\]|]+)(?:\\|([^\\]]+))?\\]\\]|(https?://[^\\s<>)\"]+)|((?:[A-Za-z]:[\\\\/]|%[A-Za-z]+%[\\\\/])[^\\s|*\"<>`]+)").search_all(t):
		out += t.substr(last, m.get_start() - last).replace("[", "[lb]")
		last = m.get_end()
		if m.get_string(1) != "":
			var there := str(find.call(m.get_string(1))) if find.is_valid() and pathy(m.get_string(1)) else ""
			out += "[color=#B9E3C6]%s[/color]" % m.get_string(1).replace("[", "[lb]") if there == "" else _place_link(there, m.get_string(1))
		elif m.get_string(3) != "":
			out += "[url=%s][color=#%s]%s[/color][/url]" % [m.get_string(3).replace("]", "%5D").replace("[", "%5B"), Look.hexc("accent"), (m.get_string(2) if m.get_string(2) != "" else m.get_string(3)).replace("[", "[lb]")]
		elif m.get_string(4) != "":
			out += "[i]%s[/i]" % (m.get_string(5) if m.get_string(5) != "" else m.get_string(4)).replace("[", "[lb]")
		elif m.get_string(7) != "":
			var bare := m.get_string(7).rstrip(".,;:)!")
			var at7 := str(find.call(bare)) if find.is_valid() else ""
			out += (bare.replace("[", "[lb]") if at7 == "" else _place_link(at7, bare)) + m.get_string(7).substr(bare.length())
		else:
			# never raw: a link holding [img] or [font] would make Godot load that file, and a resource file can run a script
			var web := m.get_string(6).replace("]", "%5D").replace("[", "%5B")
			out += "[url=%s][color=#%s]%s[/color][/url]" % [web, Look.hexc("accent"), web]
	out += t.substr(last).replace("[", "[lb]")
	out = RegEx.create_from_string("\\*\\*(.+?)\\*\\*").sub(out, "[b]$1[/b]", true)
	out = RegEx.create_from_string("(^|[\\s(])[*_]([^*_\\s][^*_]*)[*_](?=$|[\\s).,;:])").sub(out, "$1[i]$2[/i]", true)
	return out.replace("<br>", "\n")


static func _place_link(p: String, text: String) -> String:
	return "[url=%s][color=#B9E3C6][u]%s[/u][/color][/url]" % [p.uri_encode().replace("%3A", ":").replace("%2F", "/"), text.replace("[", "[lb]")]


## Does this bit of `code` look like a file or a folder? (`F8`, `A / Enter` and `x = 1` don't.)
static func pathy(t: String) -> bool:
	return not t.contains(" / ") and not t.contains("://") and t.length() < 260 and (RegEx.create_from_string("[\\\\/]").search(t) != null or RegEx.create_from_string("^[\\w .()-]+\\.[A-Za-z][A-Za-z0-9]{1,8}$").search(t) != null)


## The way File Explorer wants it.
static func windows(p: String) -> String:
	return p.replace("/", "\\")


## Where a link in a note leads: a web address, an existing file or folder, or "".
static func resolve(link: String, file: String, cwd: String) -> String:
	var s := link.strip_edges().trim_prefix("<").trim_suffix(">")
	if s.begins_with("http://") or s.begins_with("https://"):
		return s
	s = s.trim_prefix("file:///").replace("\\", "/")
	var env := RegEx.create_from_string("^%([A-Za-z]+)%").search(s)
	if env and OS.get_environment(env.get_string(1)) != "":
		s = OS.get_environment(env.get_string(1)).replace("\\", "/") + s.substr(env.get_end())
	for v in [s, s.uri_decode(), s.get_slice("#", 0).uri_decode(), s.get_slice(" \"", 0).uri_decode()]:
		if not Cfg.local_ref(v):
			continue
		for p in ([v] if v.substr(1, 1) == ":" else [file.get_base_dir().path_join(v), cwd.path_join(v)] if cwd != "" else [file.get_base_dir().path_join(v)]):
			if not (Cfg.local_absolute(p) or (Cfg.local_ref(p) and p.begins_with("res://"))):
				continue
			p = p.simplify_path()
			if v != "" and Cfg.local_ref(v) and (Cfg.local_absolute(p) or p.begins_with("res://")) and (FileAccess.file_exists(p) or DirAccess.dir_exists_absolute(p)):
				return p
	return ""


static func pictures(dir: String) -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(dir):
		if f.get_extension().to_lower() in PICS:
			out.append(dir.path_join(f))
	return out


static func can_read(it: String) -> bool:
	return (Cfg.local_absolute(it) or it.begins_with("res://")) and (it.get_extension().to_lower() in PICS or Plate.is_text(it) or DirAccess.dir_exists_absolute(it))


## Which buttons a table's rows get: "test", "pick" or "".
static func table_kind(head: Array) -> String:
	var h := " | ".join(head).to_lower()
	if not str(head[0]).strip_edges().to_lower() in ["#", "id", "nr", "no", "no."]:
		return ""
	return "pick" if h.contains("option") else ("test" if h.contains("expect") or h.contains("do this") or h.contains("should") else "")


## "A always there · B appear later" -> [["A", "always there"], ["B", "appear later"]]
static func options(t: String) -> Array:
	var out: Array = []
	for m in RegEx.create_from_string("(?:^|[·;/]\\s*|\\s)\\(?([A-F])[).:]?\\s+(.+?)(?=\\s*(?:[·;/]\\s*|\\s)\\(?[A-F][).:]?\\s+|$)").search_all(t.replace("**", "")):
		if m.get_string(1) == char(65 + out.size()):
			out.append([m.get_string(1), m.get_string(2).strip_edges().trim_suffix("·").strip_edges()])
	return out if out.size() >= 2 else []


# ---------- opening ----------

func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var v: Variant = preload("res://savefile.gd").read(PATH)
	marks = preload("res://shape.gd").file(v, {"*": {"*": {"v": "", "note": ""}}})
	resized.connect(func():
		if visible and absf(size.x - _width) > 60.0:
			build.call_deferred())   # after the resize, not during it (see commsview.gd _new_width)


func open(x: Dictionary, keep_back := false) -> void:
	if not keep_back:
		_back = []
	item = x
	_note = ""
	_found = {}
	var it := str(x["it"])
	sections = []
	if FileAccess.file_exists(it) and Plate.is_text(it):
		var is_web := it.get_extension().to_lower() in ["html", "htm"]
		var text := FileAccess.get_file_as_string(it).left(20000000 if is_web else 600000)
		if is_web:
			text = html_md(text)
		sections = parse(text) if it.get_extension().to_lower() in ["md", "html", "htm"] else [{"id": "", "title": "", "lv": 0, "blocks": [{"t": "code", "text": text}]}]
		var want := asked()
		_only = not want.is_empty()
		at = -1 if text.length() < LONG or sections.size() < 3 else (want[0] if _only else 0)
	visible = true
	build()


## The sections you were pointed at ("sections BD, AZ ..."), as places in the list.
func asked() -> Array:
	var out: Array = []
	for id in item.get("sec", []):
		for i in sections.size():
			if sections[i]["id"] == id:
				out.append(i)
	return out


func leave() -> void:
	if not _back.is_empty():
		var b: Array = _back.pop_back()
		var keep := _back
		open(b[0], true)
		_back = keep
		at = b[1]
		build()
		return
	visible = false
	closed.emit()


## Opens the section whose title starts with this.
func to_title(part: String) -> void:
	for i in sections.size():
		if str(sections[i]["title"]).begins_with(part):
			_to(i)
			return


func _go(link: String) -> void:
	if link.begins_with("grind:"):
		page.emit(link.trim_prefix("grind:"))
		return
	var p := resolve(link, str(item["it"]), str(item.get("cwd", "")))
	if p == "" and not link.begins_with("http"):
		p = _seek(link)
	if p == "":
		_note = "That link leads nowhere on this PC: %s" % link.uri_decode()
		build()
	elif can_read(p):
		_back.append([item, at])
		open({"it": p, "tab": item.get("tab", ""), "cwd": item.get("cwd", "")}, true)
	else:
		launch(p)


## Pages and documents open in their own app; what could run is only shown in its folder.
func launch(p: String) -> void:
	if read_only:
		return
	if p.begins_with("http") or p.get_extension().to_lower() in ["html", "htm", "md", "txt", "pdf", "docx", "xlsx", "pptx", "csv", "mp4", "webm", "mov", "mp3", "wav", "gif", "svg"] + PICS or DirAccess.dir_exists_absolute(p):
		Cfg.open(p)
	else:
		Cfg.reveal(p)


# ---------- your answers ----------

func _mine() -> Dictionary:
	if not marks.has(item["it"]):
		marks[item["it"]] = {}
	return marks[item["it"]]


func mark(key: String, v: String, note: Variant = null) -> void:
	var e: Dictionary = _mine().get(key, {"v": "", "note": ""})
	e["v"] = "" if e["v"] == v and note == null else v
	if note != null:
		e["note"] = str(note)
	_mine()[key] = e
	if e["v"] == "" and e["note"] == "":
		_mine().erase(key)
	if not read_only:
		preload("res://savefile.gd").write(PATH, JSON.stringify(marks))


## Your answers as one line: "BD1 works · BD3 not right: the pop-up covers the name".
func summary() -> String:
	var out: Array = []
	for k in _mine():
		var e: Dictionary = _mine()[k]
		var n := " ".join(str(e["note"]).split("\n", false)).strip_edges()
		if str(e["v"]) == "" and n == "":
			continue
		out.append(("%s%s%s" % [k + " " if k != "note" else "", e["v"], (": " if e["v"] != "" else "") + n if n != "" else ""]).strip_edges())
	return " · ".join(out)


func send() -> void:
	var tab := str(item.get("tab", ""))
	var file := str(inbox_of.call(tab)) if inbox_of.is_valid() and tab != "" else ""
	var s := summary()
	if s == "" or file == "":
		_note = "Nothing to send yet: press a button on a row, or write a note." if s == "" else "That tab has no inbox. Copy your answers instead."
		build()
		return
	var line := "- [ ] %s from the user, sent from GRIND: answers on `%s`: **%s**" % [Time.get_date_string_from_system(), item["it"], s.replace("**", "")]
	var bad := "" if read_only else Plate.append_line(file, file.get_file().get_basename(), line)
	_note = "Not sent: " + bad if bad != "" else "Sent to %s's inbox. It reads them at its next Gate in." % tab
	build()


# ---------- drawing ----------

func _box(bg: Color, border: Color, pad := 10, left := 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.border_width_left = left
	sb.set_corner_radius_all(mini(Look.radius(), 10))
	sb.set_content_margin_all(pad)
	return sb


func _button(t: String, tip: String, cb: Callable, c := Color.TRANSPARENT) -> Button:
	var b := Button.new()
	b.text = t
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", Cfg.fs(13))
	if c.a > 0.0:
		for st in [["normal", 0.35], ["hover", 0.5], ["pressed", 0.6]]:
			b.add_theme_stylebox_override(st[0], _box(Color(c, st[1]), c, 7))
	b.pressed.connect(cb)
	return b


func _flow(parent: Control) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 8)
	f.add_theme_constant_override("v_separation", 6)
	parent.add_child(f)
	return f


func _text(bb: String, fs: int, c: Color) -> RichTextLabel:
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.scroll_active = false
	rt.selection_enabled = true
	rt.mouse_filter = Control.MOUSE_FILTER_PASS
	rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rt.add_theme_color_override("default_color", c)
	for k in ["normal_font_size", "bold_font_size", "italics_font_size", "mono_font_size"]:
		rt.add_theme_font_size_override(k, Cfg.fs(fs))
	rt.add_theme_font_override("bold_font", Cfg.bold_font())
	rt.add_theme_constant_override("line_separation", 4)
	rt.text = bb
	rt.meta_clicked.connect(func(m): _go(str(m)))
	return rt


## A path as written -> where it is on this PC; remembered for the "named here" list.
func _seek(t: String) -> String:
	if not _found.has(t):
		var s := t.rstrip("/\\") if t.length() > 3 else t
		var p := resolve(s, str(item["it"]), str(item.get("cwd", "")))
		if p == "" and (s.contains("/") or s.contains("\\")) and roots.is_valid():
			for r in roots.call():
				p = resolve(s, str(r) + "/x", "")
				if p != "":
					break
		_found[t] = p
	if _found[t] != "" or t.contains("/") or t.contains("\\"):
		_refs[t] = _found[t]
	return _found[t]


func build() -> void:
	_refs = {}
	var was := _scroll.scroll_vertical if is_instance_valid(_scroll) and _scroll.has_meta("of") and _scroll.get_meta("of") == [item.get("it"), at] else 0
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()
	_load = []
	_width = size.x
	if item.is_empty():
		return
	add_theme_stylebox_override("panel", _box(Color(Look.col("panel"), 0.98), Color(Look.col("border"), 0.8), 12))
	var it := str(item["it"])
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	add_child(v)
	var bar := _flow(v)
	bar.add_child(_button("‹  Back", "To where you clicked from", leave, Look.col("accent")))
	var nm := Label.new()
	nm.text = it.trim_suffix("/").get_file()
	nm.tooltip_text = it
	nm.mouse_filter = Control.MOUSE_FILTER_PASS
	nm.add_theme_font_override("font", Cfg.bold_font())
	nm.add_theme_font_size_override("font_size", Cfg.fs(16))
	nm.add_theme_color_override("font_color", Look.col("gold"))
	bar.add_child(nm)
	var web := it.get_extension().to_lower() in ["html", "htm"]
	if it.begins_with("res://"):   # GRIND's own guide: it has no place of its own to show
		bar.add_child(_button("Hide it from To review", "Settings > Files & tools always has it", func():
			visible = false
			done.emit(it)
			closed.emit()))
	else:
		bar.add_child(_button("Open in your browser" if web else "Open in its own app", "For pages with moving parts, which only a browser can run" if web else "", func(): launch(it), Look.col("accent") if web else Color.TRANSPARENT))
		bar.add_child(_button("Show in folder", "", func():
			if not read_only:
				Cfg.reveal(it)))
	if not it.begins_with("res://"): bar.add_child(_button("Copy its location", "To paste into File Explorer or a chat", func():
		DisplayServer.clipboard_set(windows(it))
		_note = "Copied."
		build()))
	if _back.is_empty() and not it.begins_with("res://"):
		bar.add_child(_button("Done with it", "Takes it off To review. The file stays.", func():
			visible = false
			done.emit(it)
			closed.emit()))
	if _note != "":
		v.add_child(_text(inline(_note), 13, Look.col("good") if _note.begins_with("Sent") or _note == "Copied." else Look.col("warn")))
	var body := BoxContainer.new()
	body.vertical = size.x < 760.0
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	v.add_child(body)
	if sections.size() > 2:
		_contents(body)
	_scroll = preload("res://smoothscroll.gd").new()
	_scroll.set_meta("of", [it, at])
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_stretch_ratio = 3.0
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(_scroll)
	var pg := VBoxContainer.new()
	pg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pg.add_theme_constant_override("separation", 9)
	_scroll.add_child(pg)
	if item.get("notes", false):
		_notes(pg, it)
	elif DirAccess.dir_exists_absolute(it):
		_gallery(pg, it)
	elif it.get_extension().to_lower() in PICS:
		_picture(pg, it, maxf(200.0, size.x - 60.0))
	elif sections.is_empty():
		pg.add_child(_text("This file is empty, or it's gone.", 14, Look.dim()))
	else:
		for i in sections.size() if at < 0 else [at]:
			_section(pg, sections[i])
		_named(pg)
		if at >= 0:
			var nx := _next(1)
			var pv := _next(-1)
			var f := _flow(pg)
			if pv >= 0:
				f.add_child(_button("‹  " + _name(pv).left(40), "", _to.bind(pv)))
			if nx >= 0:
				f.add_child(_button(_name(nx).left(40) + "  ›", "", _to.bind(nx), Look.col("accent")))
	if not item.get("notes", false) and not it.begins_with("res://") and (not DirAccess.dir_exists_absolute(it) or str(item.get("tab", "")) != ""):
		_answers(v)
	_scroll.set_deferred("scroll_vertical", was)


func _name(i: int) -> String:
	return str(sections[i]["title"]).replace("`", "").replace("**", "").trim_prefix("Section ") if str(sections[i]["title"]) != "" else "Start"


func _to(i: int) -> void:
	at = i
	_note = ""
	build()


func _next(d: int) -> int:
	var l: Array = asked() if _only else range(sections.size())
	var k := l.find(at) + d
	return l[k] if k >= 0 and k < l.size() else -1


func _contents(body: Control) -> void:
	var sc: ScrollContainer = preload("res://smoothscroll.gd").new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if (body as BoxContainer).vertical:
		sc.size_flags_stretch_ratio = 0.7
	body.add_child(sc)
	var c := VBoxContainer.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.add_theme_constant_override("separation", 4)
	sc.add_child(c)
	var want := asked()
	if not want.is_empty():
		c.add_child(_button("Show every section" if _only else "Only what I was asked to look at", "", func():
			_only = not _only
			build()))
	if at >= 0:
		c.add_child(_button("Show it all on one page", "", func():
			at = -1
			build()))
	for i in want if _only else range(sections.size()):
		var n := _marked(i)
		var b := _button("%s%s%s" % ["★ " if i in want and not _only else "", n + "  " if n != "" else "", _name(i)], _name(i) + ("\n%s rows answered" % n if n != "" else ""), func(): _to(i))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if i == at:
			for k in ["font_color", "font_hover_color"]:
				b.add_theme_color_override(k, Look.col("gold"))
		c.add_child(b)


## "3/8" for a section with test or decision rows, "" for the rest.
func _marked(i: int) -> String:
	var n := 0
	var have := 0
	for b in sections[i]["blocks"]:
		if b["t"] == "table" and table_kind(b["head"]) != "":
			for r in b["rows"]:
				n += 1
				have += 1 if _mine().has(_key(sections[i], r)) else 0
	return "%d/%d" % [have, n] if n > 0 else ""


## A row's name in your answers: its own number, with the section's letters when the number has none.
static func _key(s: Dictionary, r: Array) -> String:
	var k := str(r[0]).replace("*", "").replace("`", "").strip_edges()
	return k if not k.is_valid_int() else (str(s["id"]) + k if s["id"] != "" else str(s["title"]).left(30) + " " + k).strip_edges()


func inline_here(t: String) -> String:
	for m in RegEx.create_from_string("\\]\\(((?:[^()]|\\([^()]*\\))+)\\)").search_all(t):
		if not m.get_string(1).begins_with("http") and not m.get_string(1).begins_with("#") and not m.get_string(1).begins_with("grind:"):
			_seek(m.get_string(1))
	return inline(t, _seek)


func _section(pg: Control, s: Dictionary) -> void:
	if s["title"] != "":
		pg.add_child(_text("[b]%s[/b]" % inline_here(s["title"]), 20 if s["lv"] == 1 else 17, Look.col("gold")))
	for b in s["blocks"]:
		match b["t"]:
			"h":
				pg.add_child(_text("[b]%s[/b]" % inline_here(b["text"]), 15, Look.col("gold")))
			"p":
				pg.add_child(_text(inline_here(b["text"]), 14, Look.col("text")))
			"q":
				var qp := PanelContainer.new()
				qp.add_theme_stylebox_override("panel", _box(Color(Look.col("panel_alt"), 0.5), Color(Look.col("accent"), 0.6), 8, 4))
				qp.add_child(_text(inline_here(b["text"]), 14, Look.col("text")))
				pg.add_child(qp)
			"code":
				var cp := PanelContainer.new()
				cp.add_theme_stylebox_override("panel", _box(Look.col("bg").darkened(0.25), Color(Look.col("border"), 0.5), 9))
				cp.add_child(_text("[code]%s[/code]" % str(b["text"]).replace("[", "[lb]"), 13, Color("B9E3C6")))
				pg.add_child(cp)
			"hr":
				var h := HSeparator.new()
				pg.add_child(h)
			"img":
				var p := resolve(b["src"], str(item["it"]), str(item.get("cwd", "")))
				if p != "" and p.get_extension().to_lower() in PICS:
					_picture(pg, p, minf(760.0, maxf(200.0, size.x * 0.6)))
				else:
					pg.add_child(_text(inline_here("[%s](%s)" % [b["alt"] if b["alt"] != "" else "picture", b["src"]]), 14, Look.col("text")))
			"li":
				_bullet(pg, b)
			"table":
				_table(pg, s, b)


func _bullet(pg: Control, b: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var pad := Control.new()
	pad.custom_minimum_size.x = 8.0 + 20.0 * b["ind"]
	row.add_child(pad)
	var d := Label.new()
	d.text = ("✓" if b["tick"] else "○") if b.has("tick") else (str(b["num"]) if b["num"] != "" else "•")
	d.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	d.add_theme_font_size_override("font_size", Cfg.fs(14))
	d.add_theme_color_override("font_color", Look.col("good") if b.get("tick", false) else Look.col("accent"))
	row.add_child(d)
	row.add_child(_text(inline_here(b["text"]), 14, Look.dim() if b.get("tick", false) else Look.col("text")))
	pg.add_child(row)


func _table(pg: Control, s: Dictionary, b: Dictionary) -> void:
	var kind := table_kind(b["head"])
	var head: Array = b["head"]
	if kind == "" and head.size() <= 4 and size.x >= 620.0:
		var g := GridContainer.new()
		g.columns = head.size()
		g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_theme_constant_override("h_separation", 2)
		g.add_theme_constant_override("v_separation", 2)
		pg.add_child(g)
		var wide: Array = []
		for c in head.size():   # columns share the width by how much they hold
			var n := str(head[c]).length()
			for r in b["rows"]:
				n = maxi(n, str(r[c]).length() if c < r.size() else 0)
			wide.append(clampf(n, 6.0, 60.0))
		for r in [head] + (b["rows"] as Array):
			for c in head.size():
				var p := PanelContainer.new()
				p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				p.size_flags_stretch_ratio = wide[c]
				p.add_theme_stylebox_override("panel", _box(Color(Look.col("panel_alt"), 0.9 if r == head else 0.45), Color(Look.col("border"), 0.35), 7))
				p.add_child(_text(("[b]%s[/b]" if r == head else "%s") % inline_here(str(r[c]) if c < r.size() else ""), 13, Look.col("gold") if r == head else Look.col("text")))
				g.add_child(p)
		return
	for r in b["rows"]:   # a card a row: easier to read than thin columns, and room for buttons
		var pc := PanelContainer.new()
		var key := _key(s, r)
		var e: Dictionary = _mine().get(key, {}) if kind != "" else {}
		var col: Color = {"works": Look.col("good"), "not right": Look.col("bad"), "confusing": Look.col("warn")}.get(e.get("v", ""), Look.col("accent") if e.get("v", "") != "" else Look.col("border"))
		pc.add_theme_stylebox_override("panel", _box(Color(Look.col("panel_alt"), 0.5), Color(col, 0.7), 10, 5))
		pg.add_child(pc)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		pc.add_child(v)
		for c in r.size():
			if str(r[c]) == "":
				continue
			if c == 0:
				v.add_child(_text("[b]%s[/b]" % (inline_here(key) if kind != "" else inline_here(str(r[0]))), 14, Look.col("gold")))
			else:
				v.add_child(_text("[color=#%s]%s:[/color]  %s" % [Look.dim().to_html(false), inline_here(str(head[c]) if c < head.size() else ""), inline_here(str(r[c]))], 14, Look.col("text")))
		if kind == "":
			continue
		var f := _flow(v)
		var opts: Array = []
		if kind == "test":
			opts = [["works", "Works", Look.col("good")], ["not right", "Not right", Look.col("bad")], ["confusing", "Confusing", Look.col("warn")]]
		else:
			for c in head.size():
				if str(head[c]).to_lower().contains("option") and c < r.size():
					opts = options(str(r[c])).map(func(o): return [o[0], "%s: %s" % [o[0], o[1]], Look.col("accent")])
		for o in opts:
			var on: bool = e.get("v", "") == o[0]
			f.add_child(_button(("✓  " if on else "") + str(o[1]), "", func():
				mark(key, o[0])
				build(), o[2] if on else Color.TRANSPARENT))
		v.add_child(_note_line(key, "A note about %s (optional)" % key))


func _note_line(key: String, hint: String) -> LineEdit:
	var le := LineEdit.new()
	le.placeholder_text = hint
	le.text = str((_mine().get(key, {}) as Dictionary).get("note", ""))
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.add_theme_font_size_override("font_size", Cfg.fs(13))
	le.text_changed.connect(func(t): mark(key, str((_mine().get(key, {}) as Dictionary).get("v", "")), t))
	return le


func _answers(v: Control) -> void:
	var tab := str(item.get("tab", ""))
	v.add_child(_note_line("note", "Your thoughts on this%s…" % (", for " + tab if tab != "" else "")))
	var f := _flow(v)
	if tab != "" and inbox_of.is_valid() and str(inbox_of.call(tab)) != "":
		f.add_child(_button("Send my answers to " + tab, "One line in its inbox: every row you marked, and your notes", send, Look.col("good")))
	f.add_child(_button("Copy my answers", "To paste into a chat", func():
		var s := summary()
		if s != "":
			DisplayServer.clipboard_set("My answers on %s: %s" % [item["it"], s])
		_note = "Copied." if s != "" else "Nothing to copy yet: press a button on a row, or write a note."
		build()))


# ---------- files and folders ----------

## Every file and folder the page names, each with its buttons.
func _named(pg: Control) -> void:
	var by := {}      # place -> how it was written
	var gone: Array = []
	for t in _refs:
		if _refs[t] == "":
			if RegEx.create_from_string("^([A-Za-z]:|%\\w+%|\\.{0,2}[\\w -]*[\\\\/])").search(t) and RegEx.create_from_string("\\.[A-Za-z0-9]{1,8}$|[\\\\/]$|^[A-Za-z%]+[:%]").search(t):
				gone.append(t)
		elif not by.has(_refs[t]):
			by[_refs[t]] = t
	if by.is_empty() and gone.is_empty():
		return
	pg.add_child(HSeparator.new())
	pg.add_child(_text("[b]Files and folders named here[/b]", 15, Look.col("gold")))
	for p in by.keys().slice(0, 40):
		var dir := DirAccess.dir_exists_absolute(p)
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", _box(Color(Look.col("panel_alt"), 0.5), Color(Look.col("border"), 0.6), 8, 4))
		pg.add_child(pc)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		pc.add_child(v)
		v.add_child(_text("[b]%s[/b]  [color=#%s]%s[/color]" % [str(p).get_file().replace("[", "[lb]"), Look.dim().to_html(false), "folder" if dir else "file"], 14, Look.col("text")))
		v.add_child(_text(windows(p).replace("[", "[lb]"), 12, Look.dim()))
		var f := _flow(v)
		f.add_child(_button("Look inside" if dir else ("Read it here" if can_read(p) else "Open"), "", func(): _go(p), Look.col("accent")))
		f.add_child(_button("Open in File Explorer", "", func():
			if not read_only:
				if dir:
					Cfg.open(p)
				else:
					Cfg.reveal(p)))
		f.add_child(_button("Copy its location", "To paste into File Explorer or a chat", func():
			DisplayServer.clipboard_set(windows(p))
			_note = "Copied."
			build()))
	if not gone.is_empty():
		pg.add_child(_text("Also named, but not found on this PC: " + ", ".join(gone.slice(0, 12)).replace("[", "[lb]"), 12, Look.dim()))


const SKIP := ["node_modules", "addons", "Library", "builds", "__pycache__"]


## Notes in a tab's folder, newest first. Looks 4 folders deep and at 600 folders at most, so a big project stays quick.
static func notes_in(dir: String) -> Array:
	var out: Array = []
	var todo: Array = [[dir.trim_suffix("/"), 0]]
	var n := 0
	while not todo.is_empty() and n < 600:
		var x: Array = todo.pop_front()
		n += 1
		for f in DirAccess.get_files_at(x[0]):
			if f.get_extension().to_lower() in ["md", "html", "txt", "pdf"]:
				var p: String = str(x[0]) + "/" + f
				out.append([FileAccess.get_modified_time(p), p])
		if x[1] < 4:
			for s in DirAccess.get_directories_at(x[0]):
				if not s.begins_with(".") and not s in SKIP:
					todo.append([str(x[0]) + "/" + s, x[1] + 1])
	out.sort_custom(func(a, b): return a[0] > b[0])
	return out


var _all_notes: Array = []


func _notes(pg: Control, dir: String) -> void:
	if not item.has("listed"):
		_all_notes = notes_in(dir)
		item["listed"] = true
	pg.add_child(_text("Notes, web pages and PDFs in %s's folder, newest first. Typing a name also finds .txt files." % str(item.get("tab", "this")), 13, Look.dim()))
	var le := LineEdit.new()
	le.placeholder_text = "Type part of a name, e.g. test"
	le.text = _find
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.add_theme_font_size_override("font_size", Cfg.fs(14))
	pg.add_child(le)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	pg.add_child(box)
	le.text_changed.connect(func(t):
		_find = t
		_list_notes(box, dir))
	_list_notes(box, dir)


func _list_notes(box: Control, dir: String) -> void:
	for ch in box.get_children():
		box.remove_child(ch)
		ch.queue_free()
	var hits := _all_notes.filter(func(x): return _find.strip_edges() == "" and str(x[1]).get_extension().to_lower() != "txt" or _find.strip_edges() != "" and str(x[1]).trim_prefix(dir).to_lower().contains(_find.strip_edges().to_lower()))
	for x in hits.slice(0, 60):
		var p: String = x[1]
		var days := int((Time.get_unix_time_from_system() - float(x[0])) / 86400.0)
		var b := _button("%s     %s  ·  %s" % [p.get_file(), p.get_base_dir().trim_prefix(dir.trim_suffix("/")).trim_prefix("/") if p.get_base_dir() != dir.trim_suffix("/") else "top folder", "today" if days == 0 else "%d day%s ago" % [days, "" if days == 1 else "s"]], windows(p), func(): _go(p))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(b)
	if hits.size() > 60 or hits.is_empty():
		box.add_child(_text("+%d more: type part of the name" % (hits.size() - 60) if not hits.is_empty() else "Nothing by that name here.", 12, Look.dim()))


# ---------- pictures ----------

func _picture(pg: Control, p: String, w: float) -> void:
	var tr := TextureRect.new()
	tr.stretch_mode = TextureRect.STRETCH_KEEP
	tr.tooltip_text = p.get_file() + "\nClick: open it in your picture viewer"
	tr.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tr.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			launch(p))
	pg.add_child(tr)
	_load.append([tr, p, w])


func _gallery(pg: Control, dir: String) -> void:
	var pics := pictures(dir)
	var others: Array = Array(DirAccess.get_files_at(dir)).filter(func(f): return not f.get_extension().to_lower() in PICS + ["import", "uid"])
	pg.add_child(_text("%d pictures in this folder. Click one to see it large." % pics.size() if not pics.is_empty() else "No pictures in this folder.", 13, Look.dim()))
	var f := _flow(pg)
	for p in pics.slice(0, 80):
		var c := VBoxContainer.new()
		f.add_child(c)
		var tr := TextureRect.new()
		tr.custom_minimum_size = Vector2(240, 150)
		tr.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		tr.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tr.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				_go(p))
		c.add_child(tr)
		_load.append([tr, p, 240.0])
		var l := Label.new()
		l.text = p.get_file()
		l.clip_text = true
		l.custom_minimum_size.x = 240.0
		l.add_theme_font_size_override("font_size", Cfg.fs(11))
		c.add_child(l)
	var of := _flow(pg)
	for d in DirAccess.get_directories_at(dir):
		of.add_child(_button("▸ " + d, "A folder inside this one", func(): _go(dir.path_join(d))))
	for o in others.slice(0, 40):
		of.add_child(_button(o, "", func(): _go(dir.path_join(o))))


## One picture a frame, so a folder of big ones doesn't freeze the page.
func _process(_d: float) -> void:
	if _load.is_empty() or not is_visible_in_tree():
		return
	var x: Array = _load.pop_front()
	if not is_instance_valid(x[0]):
		return
	var f := FileAccess.open(x[1], FileAccess.READ)
	if f == null or f.get_length() > 40000000:
		return
	f.close()
	var img := Image.load_from_file(x[1])
	if img == null or img.is_empty():
		return
	var k := float(x[2]) / img.get_width()
	if x[2] <= 240.0:
		k = minf(k, 150.0 / img.get_height())
	if k < 1.0:
		img.resize(maxi(1, int(img.get_width() * k)), maxi(1, int(img.get_height() * k)), Image.INTERPOLATE_LANCZOS)
	elif k >= 2.0 and img.get_width() <= 256:   # pixel art: whole steps, sharp
		var n := mini(int(k), 6)
		img.resize(img.get_width() * n, img.get_height() * n, Image.INTERPOLATE_NEAREST)
	(x[0] as TextureRect).texture = ImageTexture.create_from_image(img)


func _unhandled_key_input(ev: InputEvent) -> void:
	if is_visible_in_tree() and ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		leave()
