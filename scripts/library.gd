class_name Library
extends RefCounted
## Builds song-browser entries straight from a song folder (Settings.song_folders, G-011): the
## game's own catalog (catalog.gd) is made of these. Ported from taiko_sim/tools/catalog.js;
## the same fields and numbers as its courseStats, so every song sorts and filters alike.
##
## A folder's .tkc charts (game/CHART_FORMAT.md) are read here too: a file is a chart when its
## first line is exactly `taiko-chart 1`, whatever its name, and the engine side reads its
## header and checks its audio (sections 2 and 7), then its notes for the numbers the browser
## draws — the same ones a TJA course gives (see chart_stats). A chart that fails is still
## listed, with its reason: the browser shows it and refuses to play it.

const ORDER := ["Easy", "Normal", "Hard", "Oni", "Ura"]
const BUCKETS := 48
const MAGIC := "taiko-chart 1"

## section 2: every header key, and whether it is required
const HEAD_KEYS := {
	"id": true, "title": true, "artist": false, "audio": true, "audio-sha256": true,
	"rate": true, "offset": true, "preview": false, "name": true, "kind": true,
	"level": true, "creator": false, "source": true,
}
const KINDS := ["easy", "normal", "hard", "oni", "ura"]
## section 5's note kinds, as Tja.parse names a course's (scripts/tja.gd): TkcDoc's kind 0..6.
const TJA_KINDS := ["d", "k", "D", "K", "roll", "bigroll", "balloon"]

## The scan is done once for 2,475 folders, and most of them hold no chart: every read is
## cached by what it depends on, so a second scan (a new song, the browser's own) costs the
## stats and nothing else. The game reads these from a worker while the list is up, so the
## caches are written under one lock.
static var _heads := {}  ## chart path -> [mtime, header]
static var _stats := {}  ## chart path -> [mtime, the numbers and the rating its notes give]
static var _magic := {}  ## file path -> [mtime, is a chart]
static var _shas := {}  ## audio path -> [mtime, size, sha256]
static var _lock := Mutex.new()


## {} when the folder holds no playable chart.
static func entry_for(dir: String) -> Dictionary:
	var path := Settings.song_path(dir)
	var tja := ""
	var audio := ""
	for f in DirAccess.get_files_at(path):
		match f.get_extension().to_lower():
			"tja":
				if tja == "":
					tja = f
			"ogg", "mp3":
				if audio == "":
					audio = f
	var charts := charts_at(path)
	if tja == "":
		return _chart_only_entry(dir, charts)  # a song of its own: no TJA, its charts are its courses
	var chart := Tja.parse(Tja.read_file(path.path_join(tja)))
	var wave: String = chart.get("wave", "")
	if wave != "" and FileAccess.file_exists(path.path_join(wave)):
		audio = wave
	if audio == "":
		return {}
	var courses := {}
	for c in chart.courses:
		var base: String = "Ura" if c.base == "Edit" else c.base
		if base not in ORDER or courses.has(base):
			continue  # first of P1/P2 only
		var st := course_stats(c)
		if st.is_empty():
			continue
		st.name = c.name
		var rt := Rating.rate(c, base)  # our rating (see rating.gd); [] for a chart too short to judge
		if rt.size():
			st.rt = rt
		if c.name != c.base:
			st.dbl = 1
		if c.branches.size():
			st.br = 1
		courses[base] = st
	if courses.is_empty():
		return {}
	var meta := {}
	if FileAccess.file_exists(path.path_join("meta.json")):
		var m = JSON.parse_string(FileAccess.get_file_as_string(path.path_join("meta.json")))
		if m is Dictionary:
			meta = m
	return {
		"id": _m(meta, "id", -absi(hash(dir))),  # no library id: a stable one from the folder
		"dir": dir, "title": _m(meta, "title", chart.title), "sub": str(_m(meta, "subtitle", chart.subtitle)).trim_prefix("--"),
		"cat": _m(meta, "cat", "Other"), "tja": dir.path_join(tja), "audio": dir.path_join(audio),
		"pv": _m(meta, "preview", chart.get("demostart", 0.0)), "courses": courses, "new": true,
		"tkc": charts,  # this folder's own charts, after its TJA courses (see _chart_only_entry for one with none)
	}


## A meta.json field, or `fallback` when it is missing or null ("subtitle": null is common).
static func _m(meta: Dictionary, key: String, fallback: Variant) -> Variant:
	var v = meta.get(key)
	return fallback if v == null else v


## A folder with only .tkc charts is a song of its own: its title and artist come from the
## header of its first chart (the one that will show in the list), and the audio from it too.
static func _chart_only_entry(dir: String, charts: Array) -> Dictionary:
	if charts.is_empty():
		return {}
	var named: Dictionary = {}
	for c in charts:  # a title from the first chart whose header was readable at all
		if str(c.get("title", "")) != "":
			named = c
			break
	var sound: Dictionary = named
	for c in charts:  # the first chart that can actually be played: its audio is the preview's
		if c.ok:
			sound = c
			break
	var meta := {}
	var path := Settings.song_path(dir)
	if FileAccess.file_exists(path.path_join("meta.json")):
		var m = JSON.parse_string(FileAccess.get_file_as_string(path.path_join("meta.json")))
		if m is Dictionary:
			meta = m
	return {
		"id": _m(meta, "id", -absi(hash(dir))),
		"dir": dir, "title": _m(meta, "title", named.get("title", dir)), "sub": str(_m(meta, "subtitle", named.get("artist", ""))),
		"cat": _m(meta, "cat", "Other"), "tja": "", "audio": (dir.path_join(str(sound.get("audio", ""))) if str(sound.get("audio", "")) != "" else ""),
		"pv": float(sound.get("pv", 0.0)), "courses": {}, "new": true, "tkc": charts,
	}


## The .tkc charts in one song folder (a library-relative dir), in file-name order.
static func charts_in(dir: String) -> Array:
	return charts_at(Settings.song_path(dir))


## The .tkc charts in one folder (an absolute path), in file-name order: every file whose
## first line is the magic line, each read and checked (sections 2 to 7).
static func charts_at(folder: String) -> Array:
	var out: Array = []
	if not DirAccess.dir_exists_absolute(folder):
		return out
	var files := DirAccess.get_files_at(folder)
	files.sort()
	for f in files:
		if _is_chart(folder.path_join(f)):
			out.append(_chart(folder, f))
	return out


## True when the file's first line is exactly `taiko-chart 1`: a file is a chart because of
## that line, never because of its name or its extension.
static func _is_chart(path: String) -> bool:
	var mt := FileAccess.get_modified_time(path)
	_lock.lock()
	var hit = _magic.get(path)
	_lock.unlock()
	if hit != null and hit[0] == mt:
		return hit[1]
	var f := FileAccess.open(path, FileAccess.READ)
	var yes := false
	if f != null:
		var head := f.get_buffer(MAGIC.length() + 2)  # the line and its line end, nothing more
		f.close()
		yes = head.size() >= MAGIC.length() and head.slice(0, MAGIC.length()) == MAGIC.to_utf8_buffer()
		if yes:
			var end := head.size() > MAGIC.length() and head[MAGIC.length()] in [10, 13]
			yes = end or head.size() == MAGIC.length()  # the line is the whole file
	_lock.lock()
	_magic[path] = [mt, yes]
	_lock.unlock()
	return yes


# ---------- one chart: its header, and what the game checks ----------

## The chart a file holds, as the browser lists it: the header's name, kind and level, and
## whether the game can play it (sections 2 and 7). A chart that fails keeps its place in
## the list and says why (`ok` false, `why` set).
static func _chart(folder: String, file: String) -> Dictionary:
	var path := folder.path_join(file)
	var head := read_header(path)
	# in the shape a TJA course has, so the poster, its list and its sorting take a chart and a
	# course alike; -1 and an empty density where the notes could not be read (see chart_stats)
	var c := {
		"key": "tkc:" + file, "file": file, "tkc": true, "ok": false, "why": "",
		"name": file.get_basename(), "kind": "", "lv": 0.0,
		"n": -1, "bpm": [0, 0], "avg": 0.0, "pk": 0, "st": 0, "kat": 0, "len": -1, "sky": "",
		"title": "", "artist": "", "audio": "", "pv": 0.0, "source": "",
	}
	if not head.ok:
		c.why = head.why
		return c
	c.name = head.name
	c.kind = head.kind
	c.lv = float(head.level)
	c.title = str(head.title)
	c.artist = str(head.get("artist", ""))
	c.audio = str(head.audio)
	c.pv = float(head.get("preview", head.offset)) / float(head.rate)
	c.source = str(head.get("source", ""))
	var st := chart_stats(path)
	var bad := str(st.get("bad", ""))  # the body the maker's reader refused: its line and words
	if bad == "" and not st.is_empty():
		c.n = st.n
		c.bpm = st.bpm
		c.avg = st.avg
		c.pk = st.pk
		c.st = st.st
		c.kat = st.kat
		c.len = st.len
		c.sky = st.sky
		if st.has("rt"):
			c.rt = st.rt
	var why := _audio_why(folder, head)
	if why == "":
		why = bad  # section 7: a chart the core would refuse is listed with the reason, not playable
	if why != "":
		c.why = why
		return c
	c.ok = true
	return c


## section 7.3: the audio is there, and it is still the audio the chart was made for (its
## offset only holds for those exact bytes).
static func _audio_why(folder: String, head: Dictionary) -> String:
	var path := folder.path_join(str(head.audio))
	if not FileAccess.file_exists(path):
		return "audio `%s` is not there" % head.audio
	if _sha256(path) != str(head["audio-sha256"]):
		return "audio changed since this chart was made"
	return ""


## SHA-256 of the audio file, cached by path, size and mtime: the hash of a 100 MB song is
## not made twice for one chart, let alone for the whole library's scan.
static func _sha256(path: String) -> String:
	var mt := FileAccess.get_modified_time(path)
	var size := _size(path)
	_lock.lock()
	var hit = _shas.get(path)
	_lock.unlock()
	if hit != null and hit[0] == mt and hit[1] == size:
		return hit[2]
	var sha := FileAccess.get_sha256(path)
	_lock.lock()
	_shas[path] = [mt, size, sha]
	_lock.unlock()
	return sha


static func _size(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return -1
	var n := f.get_length()
	f.close()
	return n


# ---------- the header (section 2, strict as 6b) ----------

## The header of a chart file, as {ok, why, ...the keys}. `ok` false carries the reason the
## browser shows; a header key's value is the text (unquoted), or the integer, or the kind.
## Only the header is read: the first line that isn't `key: value` closes it.
static func read_header(path: String) -> Dictionary:
	var mt := FileAccess.get_modified_time(path)
	_lock.lock()
	var hit = _heads.get(path)
	_lock.unlock()
	if hit != null and hit[0] == mt:
		return hit[1]
	var head := _header(path)
	_lock.lock()
	_heads[path] = [mt, head]
	_lock.unlock()
	return head


static func _header(path: String) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(path)
	var lines := _lines(bytes)
	if lines.size() < 2:  # the magic line and nothing else: no header at all
		return _fail(1, "missing header key '%s'" % "id")
	var seen := {}
	var out := {"ok": true, "why": "", "last": 1}
	for i in range(1, lines.size()):  # line 1 is the magic line
		var line: PackedByteArray = lines[i]
		var why := _utf8_why(line)
		if why != "":
			return _fail(i + 1, why)
		var text := _bare(line)
		if text == "":
			continue
		if not _keyed(text):
			break  # the header ends at the first line that isn't `key: value`
		out.last = i + 1
		var colon := text.find(":")
		var key := text.left(colon)
		var value := text.substr(colon + 1).strip_edges()
		if key.begins_with("x-"):
			continue  # kept by tools, ignored by the game
		if not HEAD_KEYS.has(key):
			return _fail(i + 1, "unknown header key '%s'" % key)
		if seen.has(key):
			return _fail(i + 1, "the header key '%s' is there twice" % key)
		seen[key] = true
		var bad := _value(out, key, value)
		if bad != "":
			return _fail(i + 1, bad)
	for key in HEAD_KEYS:  # a missing key is named at the header's last line
		if HEAD_KEYS[key] and not seen.has(key):
			return _fail(int(out.last), "missing header key '%s'" % key)
	out.erase("last")
	out.erase("line")
	return out


## One header line's value, checked: "" when it is fine, else the reason.
static func _value(out: Dictionary, key: String, value: String) -> String:
	match key:
		"id":
			if not _hex(value, 32):
				return "id is 32 lowercase hex digits, not '%s'" % value
			out.id = value
		"audio-sha256":
			if not _hex(value, 64):
				return "audio-sha256 is 64 lowercase hex digits, not '%s'" % value
			out["audio-sha256"] = value
		"title", "audio", "name":
			var text := _text(value)
			if text == "":
				return "%s is empty" % key
			out[key] = text
		"artist", "creator":
			out[key] = _text(value)
		"rate", "offset", "preview":
			if not _plain_int(value):
				return "%s is an integer, not '%s'" % [key, value]
			var n := int(value)
			if key == "rate" and n < 1:
				return "rate is a sample rate above 0, not '%s'" % value
			out[key] = n
		"kind":
			if value not in KINDS:
				return "kind is easy, normal, hard, oni or ura, not '%s'" % value
			out.kind = value
		"level":
			if not _plain_int(value) or int(value) < 1 or int(value) > 20:
				return "level is an integer from 1 to 20, not '%s'" % value
			out.level = int(value)
		"source":
			var word := _text(value).get_slice(" ", 0).get_slice("\t", 0)
			if word not in ["made", "tja", "osu"]:
				return "source starts with made, tja or osu, not '%s'" % value
			out.source = word
	return ""


static func _fail(line: int, why: String) -> Dictionary:
	return {"ok": false, "why": "line %d: %s" % [line, why], "last": line}


## The file's bytes as lines, the CR of a CRLF end removed: the magic line is line 1.
static func _lines(bytes: PackedByteArray) -> Array:
	var out: Array = []
	var from := 0
	for i in bytes.size():
		if bytes[i] != 10:
			continue
		var end := i
		if end > from and bytes[end - 1] == 13:
			end -= 1
		out.append(bytes.slice(from, end))
		from = i + 1
	if from < bytes.size():  # no line end at the end of the file
		var end := bytes.size()
		if end > from and bytes[end - 1] == 13:
			end -= 1
		out.append(bytes.slice(from, end))
	return out


## The line as text, without its comment (`#` outside `"..."`), trimmed.
static func _bare(line: PackedByteArray) -> String:
	var cut := line.size()
	var quote := false
	for i in line.size():
		if line[i] == 34:  # a quote: `#` inside it is text
			quote = not quote
		elif line[i] == 35 and not quote:
			cut = i
			break
	return line.slice(0, cut).get_string_from_utf8().strip_edges()


## "" when the bytes are valid UTF-8 (no overlong forms, no surrogates), else the reason.
static func _utf8_why(line: PackedByteArray) -> String:
	var i := 0
	while i < line.size():
		var c := line[i]
		var need := 0
		if c < 0x80:
			if (c < 32 and c != 9) or c == 127:
				return "control character in the line"
			i += 1
			continue
		elif c >= 0xC2 and c <= 0xDF:
			need = 1
		elif c >= 0xE0 and c <= 0xEF:
			need = 2
		elif c >= 0xF0 and c <= 0xF4:
			need = 3
		else:
			return "the line is not valid UTF-8"
		if i + need >= line.size():
			return "the line is not valid UTF-8"
		var cp := c & (0x1F >> need)
		for k in range(1, need + 1):
			var b := line[i + k]
			if b < 0x80 or b > 0xBF:
				return "the line is not valid UTF-8"
			cp = (cp << 6) | (b & 0x3F)
		# overlong forms and surrogates have their own smallest encoding
		if (need == 2 and cp < 0x800) or (need == 3 and cp < 0x10000) or (need == 1 and cp < 0x80):
			return "the line is not valid UTF-8"
		if cp >= 0xD800 and cp <= 0xDFFF:
			return "the line is not valid UTF-8"
		if cp > 0x10FFFF:
			return "the line is not valid UTF-8"
		i += need + 1
	return ""


## `key: value`: a letter, then letters, digits and dashes, then the colon
static func _keyed(text: String) -> bool:
	if text == "":
		return false
	var c := text.unicode_at(0)
	if not ((c >= 65 and c <= 90) or (c >= 97 and c <= 122)):
		return false
	var i := 1
	while i < text.length():
		c = text.unicode_at(i)
		if not ((c >= 65 and c <= 90) or (c >= 97 and c <= 122) or (c >= 48 and c <= 57) or c == 45):
			break
		i += 1
	return i < text.length() and text.unicode_at(i) == 58


## A text value may be written "quoted": the quotes are not part of it.
static func _text(value: String) -> String:
	if value.length() >= 2 and value.begins_with("\"") and value.ends_with("\""):
		return value.substr(1, value.length() - 2)
	return value


## An integer: digits, with a - before them when negative (no +, no exponent).
static func _plain_int(value: String) -> bool:
	var i := 1 if value.begins_with("-") else 0
	if i >= value.length() or value.length() - i > 15:
		return false
	while i < value.length():
		var c := value.unicode_at(i)
		if c < 48 or c > 57:
			return false
		i += 1
	return true


static func _hex(value: String, len: int) -> bool:
	if value.length() != len:
		return false
	for i in value.length():
		var c := value.unicode_at(i)
		if not ((c >= 48 and c <= 57) or (c >= 97 and c <= 102)):
			return false
	return true


# ---------- a .tkc chart's numbers: what its notes give a course ----------

## The numbers the browser draws of a .tkc chart, the ones a TJA course gives it: length, BPM
## range, notes, average / peak / longest stream, the density bins, and our rating (rating.gd)
## as [overall, six factors]. The maker's own model reads the file (TkcRead -> TkcDoc) and
## doc.compile() gives the notes the core would play, with their times; course_stats and
## Rating.rate then work them out exactly as they do a TJA course. {} when the notes cannot be
## read (a broken body: {"bad": TkcRead's reason, "line 14: two notes at 9:2"}, which _chart
## lists as the chart's reason; it keeps its place, with — where its numbers would be).
## Cached by path and mtime like the header: this runs on the scan's worker thread, never a frame.
static func chart_stats(path: String) -> Dictionary:
	var mt := FileAccess.get_modified_time(path)
	_lock.lock()
	var hit = _stats.get(path)
	_lock.unlock()
	if hit != null and hit[0] == mt:
		return hit[1]
	var out := _stats_of(path)
	_lock.lock()
	_stats[path] = [mt, out]
	_lock.unlock()
	return out


static func _stats_of(path: String) -> Dictionary:
	var r := TkcRead.read_file(path)
	if not r.ok:
		return {"bad": str(r.why)}
	var course := course_numbers(r.doc.compile())
	var st := course_stats(course)
	if st.is_empty():  # no notes at all: the truth is zero, and the chart's own end
		st = {"n": 0, "bpm": [roundi(course.bpm), roundi(course.bpm)], "avg": 0.0, "pk": 0,
			"st": 0, "kat": 0, "len": roundi(course.end), "sky": ""}
	var rt := Rating.rate(course)
	if rt.size():
		st.rt = rt
	return st


## doc.compile()'s notes in the shape Tja.parse gives a course, so course_stats and Rating take
## them unchanged: the kind in TJA's words, `m` the note's bar, `end` on a roll or balloon. A
## .tkc chart has no branches (version 1 has none) and its scroll is always above 0 (section 4),
## which is what the rating reads there.
static func course_numbers(c: Dictionary) -> Dictionary:
	var hits: Array = []
	var notes: Array = []
	for n in c.notes:
		var kind: String = TJA_KINDS[int(n.kind)]
		var item := {"t": n.t, "m": n.measure, "bpm": n.bpm, "scroll": n.scroll,
			"gogo": n.gogo, "kind": kind}
		if n.has_end:
			item["end"] = n.end
		if kind == "balloon":
			item["count"] = int(n.count)
		notes.append(item)
		if int(n.kind) < 4:  # d k D K: what Tja.parse calls a course's hits
			hits.append(item)
	return {"name": c.name, "base": "", "level": c.level, "bpm": c.bpm, "hits": hits,
		"notes": notes, "measures": c.measures, "branches": [], "end": c.end_s}


# ---------- a TJA course's numbers ----------

static func course_stats(c: Dictionary) -> Dictionary:
	var hs: Array = c.hits
	if hs.is_empty():
		return {}
	var t0: float = hs[0].t
	var dur := maxf(hs[-1].t - t0, 1.0)
	var peak := 0
	var j := 0
	for i in hs.size():
		while hs[i].t - hs[j].t > 1.0:
			j += 1
		peak = maxi(peak, i - j + 1)
	var stream := 1
	var run := 1
	for i in range(1, hs.size()):  # longest run of 1/4-or-faster notes
		run = run + 1 if (hs[i].t - hs[i - 1].t) / (60.0 / hs[i].bpm) < 0.3 - 1e-6 else 1
		stream = maxi(stream, run)
	var counts := []
	counts.resize(BUCKETS)
	counts.fill(0)
	for n in hs:
		counts[mini(BUCKETS - 1, int((n.t - t0) / dur * BUCKETS))] += 1
	var sky := ""
	for k in counts:  # notes/s per slice, as base-36 digits of nps*2
		sky += "0123456789abcdefghijklmnopqrstuvwxyz"[mini(35, roundi(k / (dur / BUCKETS) * 2.0))]
	var bpms: Array = hs.map(func(n): return roundi(n.bpm))
	var kat := hs.filter(func(n): return n.kind == "k" or n.kind == "K").size()
	return {
		"lv": str(c.level).to_float(), "n": hs.size(), "bpm": [bpms.min(), bpms.max()],
		"avg": snappedf(hs.size() / dur, 0.1), "pk": peak, "st": stream,
		"kat": roundi(100.0 * kat / hs.size()), "len": roundi(c.end), "sky": sky,
	}
