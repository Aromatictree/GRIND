extends RefCounted
## Every save of GRIND's own goes through here (2026-12-27). It is written beside the old file first and only then swapped in,
## so closing or crashing half way can't ruin it; and the last good copy stays next to it as <name>.bak (refreshed at most
## every 10 minutes). A damaged save is read from that copy, and the damaged one is kept as <name>.broken. Only a whole file of
## the right kind ever replaces the .bak (2026-12-30: a "[]" in place of the settings did, and a second damage left nothing).

const BAK_EVERY := 600000   # ms
const LISTS := ["armory.json", "mp-samples.json"]   # the saves that are a list; all others are an object
static var _bak := {}       # path -> when its .bak was last refreshed


## One GRIND per save folder: two windows would write over each other's quests and loot (2026-12-29). Windows won't delete a file
## another program holds open, and lets go of it by itself when that program ends, also after a crash.
static var _held: FileAccess


static func alone() -> bool:
	var full := ProjectSettings.globalize_path("user://open.lock")
	for i in 5:   # a virus scanner can hold it for a moment
		if not FileAccess.file_exists(full) or DirAccess.remove_absolute(full) == OK:
			_held = FileAccess.open(full, FileAccess.WRITE)
			return true
		OS.delay_msec(100)
	return false


## Saves that were there but stayed locked: never written over before the file itself is put aside (.kept-...).
static var _unread := {}
static var old_used: Array = []   # the names of those, for main.gd to say so


static func _parse(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var f: FileAccess
	for i in 40:   # there, but held by another program (a virus scanner, cloud sync): wait, or the older copy would be saved over it
		f = FileAccess.open(path, FileAccess.READ)
		if f != null:
			break
		OS.delay_msec(50)
	if f == null:
		_unread[path] = true
	var j := JSON.new()
	return j.data if f != null and j.parse(f.get_as_text()) == OK else null


## The kind this save must be.
static func _kind(path: String) -> int:
	return TYPE_ARRAY if path.get_file() in LISTS else TYPE_DICTIONARY


## Puts a copy of a save aside as <name>.<what>, or with the time behind it when that name is taken by something else.
static func _aside(full: String, what: String) -> bool:
	var to := full + what
	var n := int(Time.get_unix_time_from_system())
	while FileAccess.file_exists(to):
		if FileAccess.get_md5(to) == FileAccess.get_md5(full):
			return true   # the very same one is there already
		to = "%s%s-%d" % [full, what, n]
		n += 1
	return DirAccess.copy_absolute(full, to) == OK


## Renews <name>.bak. Written beside it and swapped in only when whole: a full disk or a locked file can't ruin the last good copy (2026-12-30).
static func _backup(full: String) -> bool:
	var fresh := full + ".bak.tmp"
	if DirAccess.copy_absolute(full, fresh) == OK and FileAccess.get_md5(fresh) == FileAccess.get_md5(full) and DirAccess.rename_absolute(fresh, full + ".bak") == OK:
		return true
	DirAccess.remove_absolute(fresh)
	return false


## What a save holds: the file, or else the newest good copy of it. null when there is none.
static func read(path: String) -> Variant:
	var v: Variant = _parse(path)
	if v == null and _unread.has(path) and not path.get_file() in old_used:
		old_used.append(path.get_file())
	if typeof(v) == _kind(path):
		return v
	_bak.erase(path)   # damaged, locked or gone: the next save looks at the file again, whatever the ten minutes say
	if v != null:   # a list or a bare word where the good copy holds something else: damaged too
		var b: Variant = _parse(path + ".bak")
		return v if typeof(b) != _kind(path) else b
	# No file at all but a finished .tmp: it stopped between writing and swapping. Without the file itself, .bak doesn't
	# count: whoever deletes a save wants to start over.
	if not FileAccess.file_exists(path):
		return _parse(path + ".tmp")
	return _parse(path + ".bak")


static func write(path: String, text: String) -> bool:
	if load("res://cfg.gd").hold:   # the first-run setup is still open: nothing is saved until it's done
		return false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var full := ProjectSettings.globalize_path(path)
	var there := FileAccess.file_exists(path)
	var renew := false   # the file was no good: if the .bak isn't either, the save being written now replaces it
	if there and not _unread.has(path) and (not _bak.has(path) or Time.get_ticks_msec() - int(_bak[path]) >= BAK_EVERY):
		if typeof(_parse(path)) == _kind(path):
			if not _backup(full):   # the good copy that is there stays; try again in half a minute, the save itself goes on
				_bak[path] = Time.get_ticks_msec() - BAK_EVERY + 30000
		elif not _unread.has(path):
			if not _aside(full, ".broken"):   # never lose what couldn't be read
				return false
			renew = true
		if not _unread.has(path) and (not _bak.has(path) or Time.get_ticks_msec() - int(_bak[path]) >= BAK_EVERY):
			_bak[path] = Time.get_ticks_msec()
	if there and _unread.has(path):
		if FileAccess.open(path, FileAccess.READ) == null or not _aside(full, ".kept-%d" % int(Time.get_unix_time_from_system())):
			return false   # still locked: try again with the next save
		_unread.erase(path)
		renew = true
		_bak[path] = Time.get_ticks_msec()   # what is saved now comes from the .bak: that stays for ten more minutes
	if not there and FileAccess.file_exists(path + ".bak"):   # the save is gone, so this may be a fresh start: its last copy stays, under a name nothing writes to
		_aside(full + ".bak", ".kept")
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	var good := f.get_error() == OK
	f.close()
	good = good and DirAccess.rename_absolute(full + ".tmp", full) == OK
	if good and (not FileAccess.file_exists(path + ".bak") or renew and typeof(_parse(path + ".bak")) != _kind(path)):   # the very first save has a copy at once, not only ten minutes later
		_backup(full)
	return good
