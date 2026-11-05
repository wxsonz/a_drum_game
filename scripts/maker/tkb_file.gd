class_name TkbFile
extends RefCounted
## Blueprint files (game/CHART_FORMAT.md section 6c) in the editor folder: read, write, list.
##
##   var r := TkbFile.read(bytes)         # {ok, doc, line, why}, as TkcRead.read
##   var r := TkbFile.read_file(path)
##   TkbFile.text(bp)                     # the file's canonical text: read -> write -> read is
##                                        #  the same doc, write -> read -> write the same bytes
##   TkbFile.store(bp)                    # {why, path}: writes editor/blueprints/<name>-<id8>.tkb
##                                        #  (the file that holds this id already, if any)
##   TkbFile.list()                       # every *.tkb there: [{path, ok, doc, line, why}]
##
## Reading is strict like a chart's (section 1, 2, 6b rules; the block is read by the chart's
## own code, TkcBlock). Writing only ever happens inside the editor folder (`res://editor/`).

const MAGIC := "taiko-blueprint 1"
const DIR := "res://editor/blueprints"
const ROOT := "res://editor/"
const EXT := "tkb"


# ---------- reading ----------

static func read_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "doc": null, "line": 0, "why": "cannot read " + path}
	return read(FileAccess.get_file_as_bytes(path))


static func read(bytes: PackedByteArray) -> Dictionary:
	return TkbFile.new()._run(bytes)


var _err := TkcCheck.Err.new()
var _line := 1
var _head_line := 1
var _header_open := true
var _seen := {}
var _h := {}
var _extras: Array = []
var _state := 0  ## 0 before the block, 1 inside it, 2 after its `end`
var _notes: Array = []
var _cells := 0
var _block_line_no := 0


func _run(bytes: PackedByteArray) -> Dictionary:
	# 1. the magic line
	var nl := bytes.find(10)
	var first := bytes if nl < 0 else bytes.slice(0, nl)
	if first.size() > 0 and first[first.size() - 1] == 13:
		first = first.slice(0, first.size() - 1)
	var start := bytes.size() if nl < 0 else nl + 1
	if first != MAGIC.to_ascii_buffer():
		var head := "taiko-blueprint ".to_ascii_buffer()
		if first.size() > head.size() and first.slice(0, head.size()) == head \
				and first[head.size()] >= 48 and first[head.size()] <= 57:
			_err.fail(1, "the blueprint's version is not one that is read (1)")
		else:
			_err.fail(1, "not a taiko blueprint: the first line must be 'taiko-blueprint 1'")
		return _failed()
	# 2. every line after it
	var lines := TkcRead.new()
	var bad := lines._bad_lines(bytes, start)
	var last := 1
	for raw: String in lines._split(bytes, start, bad):
		_line += 1
		last = _line
		if bad.has(_line):
			_err.fail(_line, bad[_line])
			continue
		var cut := TkcDoc._comment_cut(raw)
		if cut < 0:
			_err.fail(_line, "unclosed quote")
			continue
		var line := raw.substr(0, cut).lstrip(" \t").rstrip(" \t")
		if line == "":
			continue
		if _header_open and TkcRead._header_shaped(line):
			_header_line(line)
			continue
		if _header_open:
			_header_close()
		_body_line(line)
	if _header_open:
		_header_close()
	if _state == 0:
		_err.fail(last, "no pattern block")
	elif _state == 1:
		_err.fail(_block_line_no, "the pattern has no 'end'")
	if _err.failed:
		return _failed()
	var d := TkbDoc.new()
	d.id = _h.id
	d.name = _h.name
	d.creator = _h.get("creator")
	d.extras = _extras
	d.notes = TkcBlock.sorted(_notes)
	return {"ok": true, "doc": d, "line": 0, "why": ""}


func _failed() -> Dictionary:
	return {"ok": false, "doc": null, "line": 0 if _err.is_cap else _err.line, "why": _err.text}


func _header_line(line: String) -> void:
	var colon := line.find(":")
	var key := line.substr(0, colon)
	var value := line.substr(colon + 1).lstrip(" \t")
	_head_line = _line
	if key.length() >= 2 and key.begins_with("x-"):
		_extras.append([key, value])
		return
	if not key in ["id", "name", "creator"]:
		_err.fail(_line, "unknown header key '%s'" % key)
		return
	if _seen.has(key):
		_err.fail(_line, "the header key is there twice: '%s'" % key)
		return
	_seen[key] = true
	match key:
		"id":
			if TkcDoc._hex(value, 32):
				_h.id = value
			else:
				_err.fail(_line, "id is 32 lowercase hex digits, not '%s'" % value)
		"name":
			var t := TkcRead._text(value)
			if t == "":
				_err.fail(_line, "the value is empty")
			else:
				_h.name = t
		"creator":
			_h.creator = TkcRead._text(value)


func _header_close() -> void:
	_header_open = false
	for key in ["id", "name"]:
		if not _seen.has(key):
			_err.fail(_head_line, "missing header key '%s'" % key)
			return


func _body_line(line: String) -> void:
	var w: PackedStringArray = TkcRead.words(line).w
	var first := w[0]
	if _state == 2:
		_err.fail(_line, "nothing may follow 'end', not '%s'" % first)
	elif _state == 0:
		if first != "pattern":
			_err.fail(_line, "expected the 'pattern' line, not '%s'" % first)
		elif w.size() > 1:
			_err.fail(_line, "a blueprint's pattern line has no name, not '%s'" % w[1])
		else:
			_state = 1
			_block_line_no = _line
	elif first == "end":
		if w.size() > 1:
			_err.fail(_line, "unexpected '%s'" % w[1])
		elif _notes.is_empty():
			_err.fail(_line, "the pattern has no notes")
		_state = 2
	elif first.unicode_at(0) < 48 or first.unicode_at(0) > 57:
		_err.fail(_line, "only note lines and 'end' may follow 'pattern', not '%s'" % first)
	else:
		var r := TkcBlock.parse_note(w)
		if r.has("why"):
			_err.fail(_line, r.why)
		elif _cells >= TkcCheck.CELL_CAP:
			_err.fail_cap(_line, "pattern cells", TkcCheck.CELL_CAP)
		else:
			_cells += 1
			_notes.append(r.note)


# ---------- writing ----------

## The file's text. The blueprint must be valid (validate() is "").
static func text(b: TkbDoc) -> String:
	var out := PackedStringArray()
	out.append(MAGIC)
	out.append(TkcWrite._kv("id", b.id))
	out.append(TkcWrite._kv("name", TkcWrite._form(b.name)))
	if b.creator != null:
		out.append(TkcWrite._kv("creator", TkcWrite._form(b.creator)))
	for e in b.extras:
		out.append(TkcWrite._kv(e[0], e[1]))
	out.append("")
	out.append("pattern")
	out.append_array(TkcBlock.lines(b.notes))
	out.append("end")
	out.append("")
	return "\n".join(out)


static func bytes(b: TkbDoc) -> PackedByteArray:
	return text(b).to_utf8_buffer()


# ---------- the shelf (editor/blueprints/) ----------

## Where the editor folder really is, simplified; "" when the path is not inside it.
static func _inside(path: String) -> bool:
	var root := ProjectSettings.globalize_path(ROOT).simplify_path()
	var p := ProjectSettings.globalize_path(path).simplify_path()
	return p.begins_with(root.trim_suffix("/") + "/") and not p.contains("..")


## "" when the blueprint is written to `path` (inside the editor folder only), else why not.
static func save(b: TkbDoc, path: String) -> String:
	var why := b.validate()
	if why != "":
		return why
	if not _inside(path):
		return "blueprints are written only inside the editor folder (%s)" % ROOT
	var tmp := path + ".part"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return "cannot write %s (error %d)" % [path, FileAccess.get_open_error()]
	f.store_buffer(bytes(b))
	f.close()
	var err := DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp),
		ProjectSettings.globalize_path(path))
	if err != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
		return "cannot write %s (error %d)" % [path, err]
	return ""


## Every `*.tkb` in `dir`, by file name: [{path, ok, doc, line, why}] (a file that does not
## read is listed with its reason).
static func list(dir := DIR) -> Array:
	var out: Array = []
	var names := DirAccess.get_files_at(dir)
	var sorted_names := Array(names)
	sorted_names.sort()
	for fname in sorted_names:
		if not (fname as String).ends_with("." + EXT):
			continue
		var path := dir.path_join(fname)
		var r := read_file(path)
		r.path = path
		out.append(r)
	return out


## A file name for a blueprint: its name made safe, and the first 8 digits of its id.
static func file_name(b: TkbDoc) -> String:
	var safe := ""
	for i in b.name.length():
		var c := b.name.unicode_at(i)
		var plain := (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) \
			or c == 45 or c == 95 or c == 32 or c > 127
		safe += b.name[i] if plain else "_"
	safe = safe.strip_edges()
	if safe == "":
		safe = "blueprint"
	return "%s-%s.%s" % [safe.substr(0, 40), b.id.substr(0, 8), EXT]


## Stores a blueprint on the shelf: in the file that holds its id already (a renamed
## blueprint stays in its file), else in a new one. {why, path}; why "" when written.
static func store(b: TkbDoc, dir := DIR) -> Dictionary:
	var why := b.validate()
	if why != "":
		return {"why": why, "path": ""}
	var path := dir.path_join(file_name(b))
	for r in list(dir):
		if r.ok and r.doc.id == b.id:
			path = r.path
	if not _inside(path):
		return {"why": "blueprints are written only inside the editor folder (%s)" % ROOT, "path": ""}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	return {"why": save(b, path), "path": path}


## Deletes a blueprint file (inside the editor folder only): "" or why not.
static func remove(path: String) -> String:
	if not _inside(path) or not path.ends_with("." + EXT):
		return "only a .%s file inside the editor folder is removed" % EXT
	if not FileAccess.file_exists(path):
		return "there is no file " + path
	var err := DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return "" if err == OK else "cannot remove %s (error %d)" % [path, err]
