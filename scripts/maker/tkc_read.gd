class_name TkcRead
extends RefCounted
## Reads a .tkc file's bytes into a TkcDoc, strictly as game/CHART_FORMAT.md sections 1 to 6b
## say, with the rules and the line numbers of the core's reader (core/chart/chart_tkc*.c, which
## this follows function for function). A file the core refuses is refused here, at the same
## line; the doc keeps what the core drops (sections, patterns, uses) and expands nothing.
##
##   var r := TkcRead.read(bytes)    # {ok, doc, line, why}
##   var r := TkcRead.read_file(path)
## why is "line 14: two notes at 9:2" (a cap has no line: "course 'Oni' has more than 20480
## notes"); `line` is the line to show, 0 when there is none.

const MAGIC := "taiko-chart 1"
const REQUIRED := ["id", "title", "audio", "audio-sha256", "rate", "offset", "name", "kind", "level", "source"]
const KEYS := {
	"id": "id", "title": "title", "artist": "artist", "audio": "audio",
	"audio-sha256": "audio_sha256", "rate": "rate", "offset": "offset", "preview": "preview",
	"name": "name", "kind": "kind", "level": "level", "creator": "creator", "source": "source",
}

var _err := TkcCheck.Err.new()
var _line := 1  ## the line being read (line 1 is the magic line)
var _last_line := 1
var _head_line := 1
var _header_open := true
var _seen := {}
var _h := {}  ## the header's values, by the doc's field names
var _kind_idx := 3

var _extras: Array = []
var _meters: Array = []
var _tempos: Array = []
var _scrolls: Array = []
var _barlines: Array = []
var _gogos: Array = []
var _sections: Array = []
var _patterns: Array = []
var _cells := 0  ## every pattern cell read, also those of a pattern that failed (as the core)
var _uses: Array = []
var _notes: Array = []
var _notes_open := false
var _end_bar = null  ## the `end BAR` line
var _block = null  ## inside `pattern NAME` .. `end`: {name, line, notes, ok}, else null

var _w := PackedStringArray()  ## the words of the line being read
var _q: Array = []  ## whether each was written "quoted"
var _at := 0  ## the next word


static func read_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "doc": null, "line": 0, "why": "cannot read " + path}
	return read(FileAccess.get_file_as_bytes(path))


static func read(bytes: PackedByteArray) -> Dictionary:
	return TkcRead.new()._run(bytes)


func _run(bytes: PackedByteArray) -> Dictionary:
	_err.kind_name = TkcDoc.KIND_NAMES[_kind_idx]
	# 1. the magic line
	var nl := bytes.find(10)
	var first := bytes if nl < 0 else bytes.slice(0, nl)
	if first.size() > 0 and first[first.size() - 1] == 13:
		first = first.slice(0, first.size() - 1)
	var start := bytes.size() if nl < 0 else nl + 1
	if first != MAGIC.to_ascii_buffer():
		var head := "taiko-chart ".to_ascii_buffer()
		if first.size() > head.size() and first.slice(0, head.size()) == head \
				and first[head.size()] >= 48 and first[head.size()] <= 57:
			_err.fail(1, "the chart's version is not one the game reads (1)")
		else:
			_err.fail(1, "not a taiko chart: the first line must be 'taiko-chart 1'")
		return _failed()
	# 2. every line after it, in order
	var bad := _bad_lines(bytes, start)
	for raw in _split(bytes, start, bad):
		_line += 1
		_last_line = _line
		if bad.has(_line):
			_err.fail(_line, bad[_line])
			continue
		var line := _clean(raw)
		if line == "":
			continue
		if _header_open and _header_shaped(line):
			_header_line(line)
		else:
			if _header_open:
				_header_close()
			_command_line(line)
	if _header_open:
		_header_close()
	if _block != null:
		_err.fail(_block.line, "the pattern %s has no 'end'" % _block.name)
	# 3. what needs the whole file
	var c := {"meters": _meters, "tempos": _tempos, "scrolls": _scrolls, "barlines": _barlines,
		"gogos": _gogos, "notes": _notes, "patterns": _patterns, "uses": _uses,
		"notes_open": _notes_open, "last_line": _last_line}
	TkcCheck.fix(c, _err)
	if _err.failed:
		return _failed()
	return {"ok": true, "doc": _doc(), "line": 0, "why": ""}


func _failed() -> Dictionary:
	return {"ok": false, "doc": null, "line": 0 if _err.is_cap else _err.line, "why": _err.text}


# ---------- bytes and lines ----------

## The lines (numbered from 2) with a control character (a tab is fine, a CR is fine at the
## line's end) or bytes that are not UTF-8 as strict as it gets: no overlong forms, no
## surrogates, nothing past U+10FFFF. Line number -> the error text.
func _bad_lines(b: PackedByteArray, start: int) -> Dictionary:
	var bad := {}
	var n := b.size()
	var i := start
	var ln := 2
	var ctrl := false
	var utf := false
	var open := false
	while i < n:
		var c := b[i]
		open = true
		if c == 10:
			if ctrl:
				bad[ln] = "control character in the line"
			elif utf:
				bad[ln] = "the line is not valid UTF-8"
			ln += 1
			ctrl = false
			utf = false
			open = false
			i += 1
			continue
		if c < 0x80:
			if (c < 32 and c != 9) or c == 127:
				if not (c == 13 and (i + 1 >= n or b[i + 1] == 10)):
					ctrl = true
			i += 1
			continue
		var more := -1
		if c >= 0xC2 and c <= 0xDF:
			more = 1
		elif c >= 0xE0 and c <= 0xEF:
			more = 2
		elif c >= 0xF0 and c <= 0xF4:
			more = 3
		if more < 0 or i + more >= n:
			utf = true
			i += 1
			continue
		var good := true
		for k in range(1, more + 1):
			if b[i + k] & 0xC0 != 0x80:
				good = false
		var c1 := b[i + 1]
		if (c == 0xE0 and c1 < 0xA0) or (c == 0xED and c1 > 0x9F) or (c == 0xF0 and c1 < 0x90) \
				or (c == 0xF4 and c1 > 0x8F):
			good = false
		if good:
			i += 1 + more
		else:
			utf = true
			i += 1
	if open:
		if ctrl:
			bad[ln] = "control character in the line"
		elif utf:
			bad[ln] = "the line is not valid UTF-8"
	return bad


## The text of each line after the magic line (no line end; a trailing CR gone). A line
## that is bad is not decoded.
func _split(b: PackedByteArray, start: int, bad: Dictionary) -> Array:
	var out: Array = []
	if start >= b.size():
		return out
	if bad.is_empty():
		var parts := b.slice(start).get_string_from_utf8().split("\n")
		var count := parts.size()
		if parts[count - 1] == "":  # the file ends with a line end: no line after it
			count -= 1
		for i in count:
			var s := parts[i]
			out.append(s.substr(0, s.length() - 1) if s.ends_with("\r") else s)
		return out
	var from := start
	var ln := 2
	while from < b.size():
		var to := b.find(10, from)
		if to < 0:
			to = b.size()
		if bad.has(ln):
			out.append("")
		else:
			var s := b.slice(from, to).get_string_from_utf8()
			out.append(s.substr(0, s.length() - 1) if s.ends_with("\r") else s)
		from = to + 1
		ln += 1
	return out


## A line made ready: its # comment gone (outside quotes), its blanks gone. "" when the line is
## empty, or when it is refused (an unclosed quote: the error is recorded).
func _clean(raw: String) -> String:
	var cut := TkcDoc._comment_cut(raw)
	if cut < 0:
		_err.fail(_line, "unclosed quote")
		return ""
	return raw.substr(0, cut).lstrip(" \t").rstrip(" \t")


## The words of a line: runs of spaces and tabs split, "..." keeps its spaces.
func _tokenize(line: String) -> void:
	var t := words(line)
	_w = t.w
	_q = t.q
	_at = 0


## {w: the words (PackedStringArray), q: whether each was written "quoted"} of a cleaned line.
static func words(line: String) -> Dictionary:
	var w := PackedStringArray()
	var q: Array = []
	if not line.contains("\""):
		for x in line.replace("\t", " ").split(" ", false):
			w.append(x)
			q.append(false)
		return {"w": w, "q": q}
	var i := 0
	var n := line.length()
	while true:
		while i < n and (line[i] == " " or line[i] == "\t"):
			i += 1
		if i >= n:
			break
		var quoted := line[i] == "\""
		if quoted:
			i += 1
		var from := i
		while i < n:
			if quoted and line[i] == "\"":
				break
			if not quoted and (line[i] == " " or line[i] == "\t"):
				break
			i += 1
		w.append(line.substr(from, i - from))
		q.append(quoted)
		if quoted and i < n:
			i += 1
	return {"w": w, "q": q}


# ---------- errors ----------

func _fail(what: String, word = null) -> void:
	_err.fail(_line, what if word == null else "%s '%s'" % [what, word])


func _fail_cap(what: String, cap: int) -> void:
	_err.fail_cap(_line, what, cap)


## The next word, or `missing <what>`.
func _need(what: String) -> Variant:
	if _at < _w.size():
		_at += 1
		return _w[_at - 1]
	_fail(what)
	return null


## The line has nothing more in it.
func _last() -> bool:
	if _at >= _w.size():
		return true
	_fail("unexpected", _w[_at])
	return false


func _need_is(text: String) -> bool:
	var w = _need("missing " + text)
	if w == null:
		return false
	if w == text:
		return true
	_fail("missing " + text)
	return false


# ---------- numbers and positions ----------

static func _digits(s: String, max_len: int) -> int:  ## the value, or -1
	if s.length() == 0 or s.length() > max_len:
		return -1
	var v := 0
	for i in s.length():
		var c := s.unicode_at(i)
		if c < 48 or c > 57:
			return -1
		v = v * 10 + (c - 48)
	return v


## An integer: digits, with a - before them when negative. Null when it is not one.
static func _int(s: String) -> Variant:
	var neg := s.begins_with("-")
	var v := _digits(s.substr(1) if neg else s, 15)
	if v < 0:
		return null
	return -v if neg else v


## digits, then optionally a . and digits; no sign, no exponent. Null when it is not one.
static func _decimal(s: String) -> Variant:
	var dot := s.find(".")
	var whole := s if dot < 0 else s.substr(0, dot)
	if whole == "" or _digits_only(whole) == false:
		return null
	if dot >= 0:
		var frac := s.substr(dot + 1)
		if frac == "" or _digits_only(frac) == false:
			return null
	return s.to_float()


static func _digits_only(s: String) -> bool:
	for i in s.length():
		var c := s.unicode_at(i)
		if c < 48 or c > 57:
			return false
	return true


## A decimal above 0 (a tempo's BPM, a scroll's X), or null with the error recorded.
func _value(w: String, what: String) -> Variant:
	var x = _decimal(w)
	if x == null:
		_fail(what, w)
		return null
	if x <= 0.0 or x < 1e-6 or x > 1e6:
		_fail("out of range (above 0, from 1e-6 to 1e6)", w)
		return null
	return x


## A position word, or null with the error recorded.
func _pos(w: String) -> Variant:
	var colon := w.find(":")
	var format := "not a position (BAR:BEAT or BAR:BEAT+NUM/DEN)"
	if colon < 0:
		_fail(format, w)
		return null
	var plus := w.find("+", colon + 1)
	if plus < 0:
		plus = w.length()
	var bar := _digits(w.substr(0, colon), 9)
	var beat := _digits(w.substr(colon + 1, plus - colon - 1), 5)
	if bar < 0 or beat < 0:
		_fail(format, w)
		return null
	if bar == 0:
		_fail("bars count from 1, in the position", w)
		return null
	if bar >= TkcPos.BAR_CAP:
		_fail_cap("measures", TkcPos.BAR_CAP - 1)
		return null
	if plus == w.length():
		return Vector4i(bar, beat, 0, 1)
	var frac := w.substr(plus + 1)
	var slash := frac.find("/")
	if slash < 0:
		_fail(format, w)
		return null
	var num := _digits(frac.substr(0, slash), 4)
	var den := _digits(frac.substr(slash + 1), 4)
	if num < 0 or den < 0:
		_fail(format, w)
		return null
	if num == 0 or num >= den or den > TkcPos.DEN_MAX:
		_fail("the fraction must be 0 < NUM < DEN <= 192, in", w)
		return null
	if TkcPos.gcd(num, den) != 1:
		_fail("the fraction is not in lowest terms, in", w)
		return null
	return Vector4i(bar, beat, num, den)


## A bar number (`meter` and `barline`), or -1 with the error recorded.
func _bar(w: String) -> int:
	var v := _digits(w, 9)
	if v < 1:
		_fail("not a bar number", w)
		return -1
	if v >= TkcPos.BAR_CAP:
		_fail_cap("measures", TkcPos.BAR_CAP - 1)
		return -1
	return v


# ---------- the header ----------

## A line is a header line when it starts `key:` (a letter, then letters, digits and dashes,
## then the colon).
static func _header_shaped(line: String) -> bool:
	var n := line.length()
	for i in n:
		var c := line.unicode_at(i)
		var letter := (c >= 65 and c <= 90) or (c >= 97 and c <= 122)
		var other := (c >= 48 and c <= 57) or c == 45
		if i == 0 and not letter:
			return false
		if c == 58:
			return i > 0
		if not letter and not other:
			return false
	return false


## A text value may be written "quoted": the quotes are not part of it.
static func _text(v: String) -> String:
	if v.length() >= 2 and v[0] == "\"" and v[v.length() - 1] == "\"":
		return v.substr(1, v.length() - 2)
	return v


func _header_line(line: String) -> void:
	var colon := line.find(":")
	var key := line.substr(0, colon)
	var value := line.substr(colon + 1).lstrip(" \t")
	_head_line = _line
	if key.length() >= 2 and key.begins_with("x-"):
		_extras.append([key, value])
		return
	if not KEYS.has(key):
		_fail("unknown header key", key)
		return
	if _seen.has(key):
		_fail("the header key is there twice:", key)
		return
	_seen[key] = true
	_key_value(key, value)


func _key_value(key: String, value: String) -> void:
	var field: String = KEYS[key]
	match key:
		"id":
			if TkcDoc._hex(value, 32):
				_h[field] = value
			else:
				_fail("id is 32 lowercase hex digits, not", value)
		"audio-sha256":
			if TkcDoc._hex(value, 64):
				_h[field] = value
			else:
				_fail("audio-sha256 is 64 lowercase hex digits")
		"title", "audio", "name":
			var t := _text(value)
			if t == "":
				_fail("the value is empty")
			else:
				_h[field] = t
		"artist", "creator":
			_h[field] = _text(value)
		"rate", "offset", "preview":
			var v = _int(value)
			if v == null:
				_fail("not an integer", value)
			elif key == "rate" and v < 1:
				_fail("rate is a sample rate above 0, not", value)
			else:
				_h[field] = v
		"kind":
			var k := TkcDoc.KINDS.find(value)
			if k < 0:
				_fail("kind is easy, normal, hard, oni or ura, not", value)
			else:
				_kind_idx = k
				_err.kind_name = TkcDoc.KIND_NAMES[k]
				_h[field] = value
		"level":
			var v2 := _digits(value, 4)
			if v2 < 1 or v2 > 20:
				_fail("level is an integer from 1 to 20, not", value)
			else:
				_h[field] = v2
		"source":
			var s := _text(value)
			var word := s.replace("\t", " ").split(" ")[0]
			if word in ["made", "tja", "osu"]:
				_h[field] = s
			else:
				_fail("source starts with made, tja or osu, not", word)


## The first line that is not a header line (or the file's end) closes the header: every
## required key must be there. A missing one is named at the header's last line.
func _header_close() -> void:
	_header_open = false
	for key in REQUIRED:
		if not _seen.has(key):
			_err.fail(_head_line, "missing header key '%s'" % key)
			return


# ---------- the rest ----------

func _command_line(line: String) -> void:
	_tokenize(line)
	var first := _w[0] if _w.size() > 0 else ""
	_at = 1
	if _block != null:
		_block_line(first)
		return
	if _notes_open:
		if first.length() > 0 and first.unicode_at(0) >= 48 and first.unicode_at(0) <= 57:
			_note(first)
		else:
			_fail("only note lines may follow 'notes'", first)
		return
	if first == "notes" and _last():
		_notes_open = true
	elif first == "tempo" or first == "scroll" or first == "barline":
		_event_line(first)
	elif first == "meter":
		_meter()
	elif first == "end":
		_end_line()
	elif first == "gogo":
		_gogo()
	elif first == "section":
		_section()
	elif first == "pattern":
		_pattern()
	elif first == "use":
		_use()
	elif first.length() > 0 and first.unicode_at(0) >= 48 and first.unicode_at(0) <= 57:
		_fail("a note before the 'notes' line")
	elif _header_shaped(line):
		_fail("a header key after the header", first)
	else:
		_fail("unknown line", first)


## `tempo POS BPM`, `scroll POS X`, `barline BAR off|on`
func _event_line(name: String) -> void:
	var list: Array = _tempos if name == "tempo" else _scrolls if name == "scroll" else _barlines
	var cap := TkcCheck.TEMPO_CAP if name == "tempo" else TkcCheck.SCROLL_CAP if name == "scroll" else TkcCheck.BARLINE_CAP
	if list.size() >= cap:
		_fail_cap(name + " lines", cap)
		return
	var e := {"line": _line}
	var w = _need("missing bar" if name == "barline" else "missing position")
	if w == null:
		return
	if name == "barline":
		var bar := _bar(w)
		if bar < 0:
			return
		e.pos = Vector4i(bar, 0, 0, 1)
		w = _need("missing off or on")
		if w == null:
			return
		if w != "off" and w != "on":
			_fail("barline takes off or on, not", w)
			return
		e.on = w == "on"
	else:
		var p = _pos(w)
		if p == null:
			return
		e.pos = p
		w = _need("missing value")
		if w == null:
			return
		var v = _value(w, "BPM is not a decimal" if name == "tempo" else "scroll is not a decimal")
		if v == null:
			return
		e["bpm" if name == "tempo" else "x"] = v
		if name == "scroll" and not _curve(e):
			return
	if _last():
		list.append(e)


## What follows a scroll's X: nothing (a step), `linear`, or `ease X1 Y1 X2 Y2` (section 4b), as
## the core's tkc_curve. False when the line is refused.
func _curve(e: Dictionary) -> bool:
	if _at >= _w.size():
		return true
	var word := _w[_at]
	_at += 1
	if word == "linear":
		e.curve = [0.0, 0.0, 1.0, 1.0]
		return true
	if word != "ease":
		_fail("scroll takes ease or linear, not", word)
		return false
	var c: Array = []
	for i in 4:
		var w = _need("missing a curve number (ease takes four)")
		if w == null:
			return false
		var x = _decimal(w)
		if x == null:
			_fail("curve number is not a decimal", w)
			return false
		if x > 1.0:
			_fail("curve number is out of range (0 to 1)", w)
			return false
		c.append(x)
	e.curve = c
	return true


## `meter BAR NUM/DEN`
func _meter() -> void:
	if _meters.size() >= TkcPos.BAR_CAP - 1:
		_fail_cap("measures", TkcPos.BAR_CAP - 1)
		return
	var w = _need("missing bar")
	if w == null:
		return
	var bar := _bar(w)
	if bar < 0:
		return
	w = _need("missing NUM/DEN")
	if w == null:
		return
	var slash := (w as String).find("/")
	var num := -1
	var den := -1
	if slash >= 0:
		num = _digits(w.substr(0, slash), 4)
		den = _digits(w.substr(slash + 1), 4)
	if num < 1 or den < 1 or num > TkcCheck.METER_MAX or den > TkcCheck.METER_MAX:
		_fail("not a meter NUM/DEN (1 to 1000)", w)
		return
	if _last():
		_meters.append({"bar": bar, "num": num, "den": den, "line": _line})


## `end BAR` (at most one)
func _end_line() -> void:
	var w = _need("missing bar")
	if w == null:
		return
	var bar := _bar(w)
	if bar < 0 or not _last():
		return
	if _end_bar != null:
		_fail("the end line is there twice")
		return
	_end_bar = bar


## `gogo POS - POS`
func _gogo() -> void:
	if _gogos.size() >= TkcCheck.GOGO_CAP:
		_fail_cap("gogo lines", TkcCheck.GOGO_CAP)
		return
	var w = _need("missing position")
	if w == null:
		return
	var a = _pos(w)
	if a == null or not _need_is("-"):
		return
	w = _need("missing position")
	if w == null:
		return
	var b = _pos(w)
	if b == null or not _last():
		return
	if TkcPos.cmp(b, a) <= 0:
		_fail("gogo ends at or before it starts")
		return
	for g in _gogos:
		if TkcPos.cmp(a, g.to) < 0 and TkcPos.cmp(g.from, b) < 0:
			_fail("gogo overlaps another gogo")
			return
	_gogos.append({"from": a, "to": b, "line": _line})


## `section LABEL BAR-BAR`: the bars must not overlap another section
func _section() -> void:
	if _sections.size() >= TkcCheck.SECTION_CAP:
		_fail_cap("sections", TkcCheck.SECTION_CAP)
		return
	var label = _need("missing label")
	if label == null:
		return
	if label == "":
		_fail("the section's label is empty")
		return
	var w = _need("missing BAR-BAR")
	if w == null:
		return
	var dash := (w as String).find("-")
	var from := -1
	var to := -1
	if dash >= 0:
		from = _digits(w.substr(0, dash), 9)
		to = _digits(w.substr(dash + 1), 9)
	if dash < 0 or from < 1 or to < from:
		_fail("not a bar range BAR-BAR", w)
		return
	if to >= TkcPos.BAR_CAP:
		_fail_cap("measures", TkcPos.BAR_CAP - 1)
		return
	if not _last():
		return
	for s in _sections:
		if from <= s.to and to >= s.from:
			_fail("sections overlap")
			return
	_sections.append({"label": label, "from": from, "to": to, "line": _line})


## `pattern NAME GRID CELLS...` (the short form: GRID is 1/N, the cells are d k D K . and | between
## them means nothing) or `pattern NAME` (the block form: note lines follow, then `end`)
func _pattern() -> void:
	if _patterns.size() >= TkcCheck.PATTERN_CAP:
		_fail_cap("patterns", TkcCheck.PATTERN_CAP)
		return
	var pname = _need("missing pattern name")
	if pname == null:
		return
	if pname == "":
		_fail("the pattern's name is empty")
		_block_if_alone(pname, false)
		return
	for p in _patterns:
		if p.name == pname:
			_fail("the pattern is defined twice", pname)
			_block_if_alone(pname, false)
			return
	if _at >= _w.size():  # the block form
		_block = {"name": pname, "line": _line, "notes": [], "ok": true}
		return
	var w = _need("missing grid 1/N")
	var n := -1
	if (w as String).begins_with("1/"):
		n = _digits(w.substr(2), 2)
	if not n in TkcPos.SNAPS:
		_fail("grid is 1/N, N one of 1 2 3 4 6 8 12 16, not", w)
		return
	var cells := ""
	while _at < _w.size():
		var word := _w[_at]
		_at += 1
		if word == "|":
			continue
		if word.length() != 1 or TkcDoc.CELLS.find(word) < 0:
			_fail("not a cell (d k D K . or |, each its own word)", word)
			return
		if _cells >= TkcCheck.CELL_CAP:
			_fail_cap("pattern cells", TkcCheck.CELL_CAP)
			return
		_cells += 1
		cells += word
	if cells == "":
		_fail("the pattern has no cells")
		return
	_patterns.append({"name": pname, "grid": n, "cells": cells, "notes": TkcBlock.from_cells(n, cells),
		"line": _line})


## A refused `pattern NAME` line that is a block's first still opens the block, so that its
## lines are read as the block's (the first error is the one that counts).
func _block_if_alone(pname: String, ok: bool) -> void:
	if _at >= _w.size():
		_block = {"name": pname, "line": _line, "notes": [], "ok": ok}


## A line inside a block: a note line (`OFF TYPE [ARGS]`) or `end`.
func _block_line(first: String) -> void:
	if first == "end":  # closes the block, whatever else the line says
		var clean := _last()
		if clean and _block.ok and _block.notes.is_empty():
			_fail("the pattern has no notes")
			clean = false
		if clean and _block.ok:
			var notes: Array = TkcBlock.sorted(_block.notes)
			_patterns.append({"name": _block.name, "grid": 0, "cells": "", "notes": notes,
				"line": _block.line})
		_block = null
		return
	if first.length() == 0 or first.unicode_at(0) < 48 or first.unicode_at(0) > 57:
		_fail("only note lines and 'end' may follow 'pattern %s'" % _block.name, first)
		_block.ok = false
		return
	var r := TkcBlock.parse_note(_w)
	if r.has("why"):
		_fail(r.why)
		_block.ok = false
		return
	if _cells >= TkcCheck.CELL_CAP:
		_fail_cap("pattern cells", TkcCheck.CELL_CAP)
		_block.ok = false
		return
	_cells += 1
	_block.notes.append(r.note)


## `use NAME POS [POS...]`
func _use() -> void:
	var pname = _need("missing pattern name")
	if pname == null:
		return
	var first := _uses.size()
	while _at < _w.size():
		if _uses.size() >= TkcCheck.USE_CAP:
			_fail_cap("uses", TkcCheck.USE_CAP)
			return
		var p = _pos(_w[_at])
		_at += 1
		if p == null:
			return
		_uses.append({"name": pname, "pos": p, "line": _line})
	if _uses.size() == first:
		_fail("missing position")


## a note: `POS TYPE [ARGS]`
func _note(first: String) -> void:
	var p = _pos(first)
	if p == null:
		return
	var type = _need("missing the note type")
	if type == null:
		return
	var kind := TkcDoc.NOTE_WORDS.find(type)
	if kind < 0:
		_fail("unknown note type", type)
		return
	var n := {"pos": p, "kind": kind, "end": TkcPos.NONE, "hits": 0, "line": _line}
	if kind == TkcCheck.KIND_BALLOON:
		var w = _need("missing the hits of the balloon")
		if w == null:
			return
		var hits := _digits(w, 15)
		if hits < 1 or hits > TkcDoc.HITS_MAX:
			_fail("hits is an integer from 1 to 4294967295, not", w)
			return
		n.hits = hits
	if kind >= TkcCheck.KIND_ROLL:
		if not _need_is("to"):
			return
		var w2 = _need("missing position")
		if w2 == null:
			return
		var e = _pos(w2)
		if e == null:
			return
		if TkcPos.cmp(e, p) <= 0:
			_fail("a roll or balloon ends at or before it starts")
			return
		n.end = e
	if not _last():
		return
	if _notes.size() >= TkcCheck.NOTE_CAP:
		_fail_cap("notes", TkcCheck.NOTE_CAP)
		return
	_notes.append(n)


# ---------- the doc ----------

func _doc() -> TkcDoc:
	var d := TkcDoc.new()
	for field in _h:
		d.set(field, _h[field])
	d.extras = _extras
	d.end_bar = _end_bar
	for t in _tempos:
		d.tempos.append({"pos": t.pos, "bpm": TkcDoc.norm_decimal(t.bpm)})
	for s in _scrolls:
		var item := {"pos": s.pos, "x": TkcDoc.norm_decimal(s.x)}
		if s.has("curve"):
			item.curve = TkcDoc.norm_curve(s.curve)
		d.scrolls.append(item)
	for b in _barlines:
		d.barlines.append({"pos": b.pos, "on": b.on})
	for m in _meters:  # kept sorted by bar by the check; the duplicate-free list
		d.meters.append({"bar": m.bar, "num": m.num, "den": m.den})
	d.meters.sort_custom(func(a, b): return a.bar < b.bar)
	for g in _gogos:
		d.gogos.append({"from": g.from, "to": g.to})
	TkcPos.sort_by(d.gogos, "from")
	for s in _sections:
		d.sections.append({"label": s.label, "from": s.from, "to": s.to})
	d.sections.sort_custom(func(a, b): return a.from < b.from)
	var uses := {}
	for p in _patterns:
		uses[p.name] = []
		d.patterns.append({"name": p.name, "grid": p.grid, "cells": p.cells, "notes": p.notes,
			"uses": uses[p.name]})
	for u in _uses:
		uses[u.name].append(u.pos)
	for p in d.patterns:
		var list: Array = p.uses  # the same Array the doc holds
		var items: Array = []
		for pos in list:
			items.append({"pos": pos})
		TkcPos.sort_by(items, "pos")
		list.clear()
		for it in items:
			if list.is_empty() or list[list.size() - 1] != it.pos:
				list.append(it.pos)
	for n in _notes:
		d.notes.append({"pos": n.pos, "kind": n.kind, "end": n.end, "hits": n.hits})
	TkcPos.sort_by(d.notes, "pos")
	return d
