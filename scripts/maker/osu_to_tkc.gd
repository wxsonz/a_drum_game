class_name OsuToTkc
extends RefCounted
## Reads an osu! beatmap (mode 1, osu!taiko) and builds a `.tkc` (game/CHART_FORMAT.md section
## 8: "From osu!"). Each hit object's millisecond time is snapped to the nearest position of
## section 6's grids (1/N of a beat, N in 1 2 3 4 6 8 12 16) under its timing point; a note
## further than 2 ms from every snap is reported. don/ka/big come from the hit sounds, rolls
## from sliders (their length and the slider velocity give the span; finish marks a big roll),
## balloons from spinners (hits: one per 100 ms, at least 1, since osu! has no hit count), kiai
## from the timing points' effects bit, and inherited points are `scroll` (-100 / beatLength).
##
##   var r := OsuToTkc.from_file("/lib/Song/song.osu")     # {ok, doc, why, warnings}
##   var r := OsuToTkc.from_osz("/lib/Song/song.osz")      # {ok, docs, why, warnings}
##
## The `.tkc` needs its audio (name, SHA-256, sample rate) and the game checks it: without an
## audio file beside the `.osu` (or in `opts.audio`) the import fails instead of inventing one.

const OFF_MS := 2.0  ## a note this far from every snap is reported
const HITS_MS := 100.0  ## a spinner's balloon: one hit per this many ms, at least 1
const AUDIO_EXT := ["ogg", "mp3", "wav", "flac"]
const KIND_WORDS := [["easy", "easy"], ["normal", "normal"], ["hard", "hard"],
	["ura", "ura"], ["edit", "ura"], ["oni", "oni"], ["inner", "ura"], ["muzukashii", "hard"],
	["futsuu", "normal"], ["kantan", "easy"]]


## Reads a `.osu` file. opts: `audio` (the audio to use), `source` (the name in the report).
static func from_file(path: String, opts := {}) -> Dictionary:
	if not FileAccess.file_exists(path):
		return _no("cannot read " + path)
	var o := opts.duplicate()
	if not o.has("source"):
		o["source"] = path.get_file()
	if not o.has("folder"):
		o["folder"] = path.get_base_dir()
	return from_text(_text(path), o)


## The same, from the beatmap's text.
static func from_text(text: String, opts := {}) -> Dictionary:
	var f := _parse(text)
	if not f.ok:
		return _no(f.why)
	var warns: Array = f.warnings
	# 1. the timing: the first uninherited point is bar 1, beat 0
	var first = null
	var first_at := -1
	for i in f.points.size():
		if f.points[i].uninh:
			first = f.points[i]
			first_at = i
			break
	if first == null:
		return _no("the .osu has no uninherited timing point (no tempo)")
	var bpm0 := 60000.0 / float(first.bl)
	if bpm0 < 1e-6 or bpm0 > 1e6:
		return _no("the first timing point's beat length %s is not a tempo" % str(first.bl))
	var meter0: int = maxi(1, int(first.meter)) if first.meter > 0 else 4
	var m := _Map.new(float(first.time) / 1000.0, bpm0, meter0)
	var scroll := 1.0
	var kiai := false
	var tempo_events: Array = []
	var scroll_events: Array = []
	var meter_events: Array = []
	var gogos: Array = []
	var open := Vector4i.ZERO
	for i in range(first_at, f.points.size()):
		var p: Dictionary = f.points[i]
		if i == first_at:
			continue
		var s: Dictionary = m.best(float(p.time) / 1000.0, warns, "a timing point")
		if p.uninh:
			var bpm := 60000.0 / float(p.bl)
			if bpm >= 1e-6 and bpm <= 1e6 and bpm != m.bpm_now():
				m.add_tempo(s.pos, bpm)
				tempo_events.append({"pos": s.pos, "bpm": bpm})
			if int(p.meter) > 0 and int(p.meter) != m.meter_at(s.pos.x).x:
				if s.pos.y == 0 and s.pos.z == 0:
					m.set_meter(s.pos.x, maxi(1, int(p.meter)), 4)
					meter_events.append({"bar": s.pos.x, "num": maxi(1, int(p.meter)), "den": 4})
				else:
					warns.append("a meter change inside bar %d: a .tkc meter starts at a bar"
						% s.pos.x)
		else:
			if float(p.bl) < 0.0:
				var x := -100.0 / float(p.bl)
				if absf(x - scroll) > 1e-9:
					scroll = x
					scroll_events.append({"pos": s.pos, "x": x})
			else:
				warns.append("an inherited point with a positive beat length at %d ms: left out"
					% p.time)
		var want: bool = (int(p.effects) & 1) == 1
		if want != kiai:
			kiai = want
			if want:
				open = s.pos
			elif TkcPos.cmp(s.pos, open) > 0:
				gogos.append({"from": open, "to": s.pos})
			else:
				warns.append("a kiai that ends before it starts at %d ms: left out" % p.time)
	if kiai:
		warns.append("a kiai that never ends: the gogo ends where the notes do")
	# 2. the notes
	var notes: Array = []
	var off := 0
	for h in f.hits:
		var s2: Dictionary = m.best(float(h.time) / 1000.0, warns, "a note")
		if s2.err > OFF_MS / 1000.0:
			off += 1
		var kind := TkcCheck.KIND_DON
		var end := TkcPos.NONE
		var hits := 0
		if h.type & 2:
			var e := m.best((float(h.time) + _slide_ms(h, f)) / 1000.0, warns, "a roll's end")
			if TkcPos.cmp(e.pos, s2.pos) <= 0:
				warns.append("a roll at %s ends where it starts: left out" % TkcPos.text(s2.pos))
				continue
			kind = TkcCheck.KIND_ROLL_BIG if (int(h.sound) & 4) == 4 else TkcCheck.KIND_ROLL
			end = e.pos
		elif h.type & 8:
			var e2 := m.best(float(h.end_time) / 1000.0, warns, "a balloon's end")
			if TkcPos.cmp(e2.pos, s2.pos) <= 0:
				warns.append("a balloon at %s ends where it starts: left out" % TkcPos.text(s2.pos))
				continue
			kind = TkcCheck.KIND_BALLOON
			end = e2.pos
			hits = maxi(1, int(roundf((float(h.end_time) - float(h.time)) / HITS_MS)))
		else:
			if (int(h.sound) & 10) != 0:  ## whistle or clap: a kat (the wiki's osu!taiko rules)
				kind = TkcCheck.KIND_KA
			if (int(h.sound) & 4) == 4:
				kind += 2
		notes.append({"pos": s2.pos, "kind": kind, "end": end, "hits": hits})
	TkcPos.sort_by(notes, "pos")
	notes = _apart(notes, warns)
	if off > 0:
		warns.append("%d notes are further than %s ms from every snap" % [off, str(OFF_MS)])
	# 3. the header
	var title := str(f.meta.get("Title", f.meta.get("TitleUnicode", ""))).strip_edges()
	if title == "" or TkcDoc.text_form(title) == null:
		title = str(opts.get("source", "")).get_basename()
	if title == "" or TkcDoc.text_form(title) == null:
		title = "Untitled"
	var artist := str(f.meta.get("Artist", f.meta.get("ArtistUnicode", ""))).strip_edges()
	var audio := _audio(str(opts.get("folder", "")), str(f.general.get("AudioFilename", "")),
		str(opts.get("audio", "")))
	if audio == "":
		return _no("no audio file for %s (its AudioFilename is '%s'): the .tkc needs its SHA-256"
			% [str(opts.get("source", "the .osu")), str(f.general.get("AudioFilename", ""))])
	var rate := TkcNew.audio_rate(audio)
	if rate < 1:
		return _no("cannot read the sample rate of %s" % audio)
	var d := TkcDoc.new()
	d.id = TkcNew.new_id()
	d.title = title
	d.artist = null if artist == "" or TkcDoc.text_form(artist) == null else artist
	d.audio = audio.get_file()
	d.audio_sha256 = FileAccess.get_sha256(audio)
	d.rate = rate
	d.offset = int(round(m.offset_s * float(rate)))
	d.name = str(f.meta.get("Version", "")).strip_edges()
	if d.name == "":
		d.name = "Oni"
	d.kind = _kind_of(str(f.meta.get("Version", "")))
	d.level = 1
	warns.append("osu! has no LEVEL: written as 1")
	d.creator = null if str(f.meta.get("Creator", "")) == "" else str(f.meta.get("Creator"))
	d.source = "osu " + str(opts.get("source", ""))
	d.tempos.append({"pos": TkcPos.START, "bpm": TkcDoc.norm_decimal(bpm0)})
	d.tempos.append_array(tempo_events)
	d.meters = meter_events
	d.scrolls = scroll_events
	d.gogos = gogos
	d.notes = notes
	TkcPos.sort_by(d.tempos, "pos")
	TkcPos.sort_by(d.scrolls, "pos")
	# the gogo the notes do not reach (a kiai with no end): end it at the last bar
	var last := d.last_bar()
	for g in d.gogos:
		if g.to.x < 1:
			g.to = Vector4i(last + 1, 0, 0, 1)
	var why := d.validate()
	if why != "":
		return _no(why)
	if first_at > 0:
		warns.append("%d timing points before the first uninherited one are left out" % first_at)
	return {"ok": true, "doc": d, "why": "", "warnings": warns}


## Every chart in an `.osz`: the audio is written to `opts.out_dir` (default: beside the
## `.osz`) and each `.osu` is imported against it. {ok, docs, why, warnings}
static func from_osz(path: String, opts := {}) -> Dictionary:
	var z := Osz.read(path)
	if not z.ok:
		return {"ok": false, "docs": [], "why": z.why, "warnings": []}
	var files: Dictionary = z.files
	var out_dir := str(opts.get("out_dir", path.get_base_dir()))
	var names: Array = []
	for name in files:
		if str(name).to_lower().ends_with(".osu"):
			names.append(name)
	if names.is_empty():
		return {"ok": false, "docs": [], "why": "the .osz has no .osu file", "warnings": []}
	var audio := ""
	for name in files:
		var ext := str(name).get_extension().to_lower()
		if opts.has("audio_name"):
			if str(name) == str(opts["audio_name"]):
				audio = str(name)
		elif ext in AUDIO_EXT and audio == "":
			audio = str(name)
	if audio == "":
		return {"ok": false, "docs": [], "why": "the .osz has no audio", "warnings": []}
	DirAccess.make_dir_recursive_absolute(out_dir)
	var audio_path := out_dir.path_join(audio)
	var f := FileAccess.open(audio_path, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "docs": [], "why": "cannot write %s" % audio_path, "warnings": []}
	f.store_buffer(files[audio])
	f.close()
	names.sort()
	var docs: Array = []
	var warns: Array = z.dups.duplicate()
	for name in names:
		var o := opts.duplicate()
		o["folder"] = out_dir
		o["audio"] = audio_path
		o["source"] = str(name)
		var r := from_text((files[name] as PackedByteArray).get_string_from_utf8(), o)
		warns.append_array(r.warnings)
		if not r.ok:
			return {"ok": false, "docs": docs, "why": "%s: %s" % [name, r.why], "warnings": warns}
		docs.append(r.doc)
	return {"ok": true, "docs": docs, "why": "", "warnings": warns}


# ---------- the file's words ----------

static func _text(path: String) -> String:
	var b := FileAccess.get_file_as_bytes(path)
	var s := b.get_string_from_utf8()
	return s.trim_prefix("\ufeff")


static func _parse(text: String) -> Dictionary:
	var f := {"ok": false, "why": "", "general": {}, "meta": {}, "diff": {}, "points": [],
		"hits": [], "warnings": []}
	var section := ""
	var version := 0
	var hits_section := false
	for raw in text.split("\n"):
		var blank := raw.strip_edges()
		if blank == "" or blank.begins_with("//"):
			continue
		if blank.begins_with("osu file format v"):
			version = int(blank.substr(17))
			continue
		if blank.begins_with("["):
			section = blank.trim_prefix("[").trim_suffix("]")
			continue
		match section:
			"General", "Metadata", "Difficulty":
				var at := blank.find(":")
				if at <= 0:
					continue
				var key := blank.substr(0, at).strip_edges()
				var value := blank.substr(at + 1).strip_edges()
				if section == "General":
					f.general[key] = value
				elif section == "Metadata":
					f.meta[key] = value
				else:
					f.diff[key] = value
			"TimingPoints":
				var p = _point(blank)
				if p == null:
					f.warnings.append("a timing point line is not a timing point: " + blank)
				else:
					f.points.append(p)
			"HitObjects":
				hits_section = true
				var h = _hit(blank, f.warnings)
				if h != null:
					f.hits.append(h)
	if version < 3:
		f.why = "not an osu! beatmap (no 'osu file format vN' line)"
		return f
	var mode := 0
	if f.general.has("Mode"):
		mode = int(f.general["Mode"])
	if mode != 1:
		f.why = "the .osu is mode %d, not 1 (osu!taiko)" % mode
		return f
	if f.points.is_empty():
		f.why = "the .osu has no [TimingPoints]"
		return f
	if not hits_section:
		f.why = "the .osu has no [HitObjects]"
		return f
	f.points.sort_custom(func(a, b):
		if float(a.time) != float(b.time):
			return float(a.time) < float(b.time)
		return a.uninh and not b.uninh)
	f.ok = true
	return f


static func _point(line: String) -> Variant:
	var w := line.split(",")
	if w.size() < 2:
		return null
	var uninh := true
	if w.size() > 6:
		uninh = int(w[6]) != 0
	else:
		uninh = float(w[1]) >= 0.0
	return {"time": float(w[0]), "bl": float(w[1]), "meter": int(w[2]) if w.size() > 2 else 4,
		"effects": int(w[7]) if w.size() > 7 else 0, "uninh": uninh, "line": line}


static func _hit(line: String, warns: Array) -> Variant:
	var w := line.split(",")
	if w.size() < 5:
		warns.append("a hit object line is not one: " + line)
		return null
	var h := {"x": float(w[0]), "y": float(w[1]), "time": float(w[2]), "type": int(w[3]),
		"sound": int(w[4]), "curve": "", "slides": 1, "length": 0.0, "end_time": 0.0}
	if h.type & 128:
		warns.append("a mania hold at %d ms: left out (mode 1 has no holds)" % h.time)
		return null
	if h.type & 2:
		if w.size() < 8:
			warns.append("a slider at %d ms without its length: left out" % h.time)
			return null
		h.curve = w[5]
		h.slides = int(w[6])
		h.length = float(w[7])
	elif h.type & 8:
		if w.size() < 6:
			warns.append("a spinner at %d ms without its end time: left out" % h.time)
			return null
		h.end_time = float(w[5])
	return h


## A slider's duration in ms: its length over the velocity at its time (100 * SM pixels per
## beat, beat = the uninherited beat length, times the inherited multiplier).
static func _slide_ms(h: Dictionary, f: Dictionary) -> float:
	var sm := 1.4
	if f.diff.has("SliderMultiplier"):
		sm = float(f.diff["SliderMultiplier"])
	var bl := 0.0
	var mult := 1.0
	for p in f.points:
		if float(p.time) <= float(h.time) + 0.0001:
			if p.uninh:
				bl = float(p.bl)
			elif float(p.bl) < 0.0:
				mult = -100.0 / float(p.bl)
	if bl <= 0.0:
		return 0.0
	return float(h.length) * bl * maxi(int(h.slides), 1) / (100.0 * sm * mult)


static func _audio(folder: String, name: String, override: String) -> String:
	if override != "" and FileAccess.file_exists(override):
		return override
	if folder != "" and name != "":
		var p := folder.path_join(name.replace("\\", "/"))
		if FileAccess.file_exists(p):
			return p
	if folder == "" or not DirAccess.dir_exists_absolute(folder):
		return ""
	var found := PackedStringArray()
	for x in DirAccess.get_files_at(folder):
		if x.get_extension().to_lower() in AUDIO_EXT:
			found.append(folder.path_join(x))
	if found.size() == 1:
		return found[0]
	if name != "":
		for p in found:
			if p.get_file().to_lower() == name.get_file().to_lower():
				return p
	return ""


static func _kind_of(version: String) -> String:
	var low := version.to_lower()
	for pair in KIND_WORDS:
		if low.contains(str(pair[0])):
			return pair[1]
	return "oni"


## The notes with the ones a roll or balloon swallows taken out, and its ends after it.
static func _apart(notes: Array, warns: Array) -> Array:
	var out: Array = []
	var roll_end = null
	for n in notes:
		if roll_end != null:
			if TkcPos.cmp(n.pos, roll_end) < 0:
				warns.append("a note at %s is inside a roll: left out" % TkcPos.text(n.pos))
				continue
			roll_end = null
		if out.size() > 0 and TkcPos.cmp(out[out.size() - 1].pos, n.pos) == 0:
			warns.append("two notes at %s: one left out" % TkcPos.text(n.pos))
			continue
		out.append(n)
		if n.kind >= TkcCheck.KIND_ROLL:
			roll_end = n.end
	return out


static func _no(why: String) -> Dictionary:
	return {"ok": false, "doc": null, "why": why, "warnings": []}


# ---------- times and positions ----------

## The chart's grid: each bar's meter, its start in quarter notes, and the tempo segments; the
## same arithmetic as TkcDoc's `_timing` and `chart_time`, so a time here is the core's time.
class _Map extends RefCounted:
	var offset_s := 0.0
	var meters: Array = []
	var qbar := PackedFloat64Array()
	var beats := PackedInt32Array()
	var dens := PackedInt32Array()
	var segs: Array = []

	func _init(off: float, bpm: float, meter: int) -> void:
		offset_s = off
		meters = [{"bar": 1, "num": maxi(1, meter), "den": 4}]
		qbar.resize(TkcPos.BAR_CAP + 1)
		beats.resize(TkcPos.BAR_CAP + 1)
		dens.resize(TkcPos.BAR_CAP + 1)
		_rebuild()
		segs = [{"pos": TkcPos.START, "q": 0.0, "t": 0.0, "bpm": bpm}]

	func _rebuild() -> void:
		var next := 0
		var run_bar := 1
		var run_q := 0.0
		var length := 4.0
		var d := 4
		var b := 4
		for bar in range(1, TkcPos.BAR_CAP + 1):
			if next < meters.size() and meters[next].bar == bar:
				run_q += float(bar - run_bar) * length
				run_bar = bar
				d = meters[next].den
				b = meters[next].num
				length = float(b) * 4.0 / float(d)
				next += 1
			qbar[bar] = run_q + float(bar - run_bar) * length
			beats[bar] = b
			dens[bar] = d

	func set_meter(bar: int, num: int, den: int) -> void:
		if bar < 1 or bar >= TkcPos.BAR_CAP:
			return
		for m in meters:
			if m.bar == bar:
				m.num = num
				m.den = den
				_rebuild()
				return
		meters.append({"bar": bar, "num": num, "den": den})
		meters.sort_custom(func(a, b2): return a.bar < b2.bar)
		_rebuild()

	func meter_at(bar: int) -> Vector2i:
		var m := Vector2i(4, 4)
		for e in meters:
			if e.bar > bar:
				break
			m = Vector2i(e.num, e.den)
		return m

	func bpm_now() -> float:
		return segs[segs.size() - 1].bpm

	func _q_of_pos(p: Vector4i) -> float:
		var beats_in := float(p.y) + float(p.z) / float(p.w)
		return qbar[p.x] + beats_in * (4.0 / float(dens[p.x]))

	func time_of(p: Vector4i) -> float:
		var q := _q_of_pos(p)
		var i := segs.size() - 1
		while i > 0 and segs[i].q > q:
			i -= 1
		return segs[i].t + (q - segs[i].q) * 60.0 / segs[i].bpm

	func _q_of_t(t: float) -> float:
		var i := segs.size() - 1
		while i > 0 and segs[i].t > t:
			i -= 1
		return segs[i].q + (t - segs[i].t) * segs[i].bpm / 60.0

	func add_tempo(pos: Vector4i, bpm: float) -> void:
		var q := _q_of_pos(pos)
		var t := time_of(pos)
		segs.append({"pos": pos, "q": q, "t": t, "bpm": bpm})

	func _bar_of(q: float) -> int:
		var a := 1
		var b := TkcPos.BAR_CAP
		while b - a > 1:
			var mid := (a + b) >> 1
			if qbar[mid] <= q:
				a = mid
			else:
				b = mid
		return b if qbar[b] <= q else a

	## The position of `audio_s` on the 1/n grid nearest to it, and how far off it is.
	func snap(audio_s: float, n: int) -> Dictionary:
		var q := _q_of_t(audio_s - offset_s)
		if q <= 0.0:
			return {"pos": TkcPos.START, "err": absf(time_of(TkcPos.START) - (audio_s - offset_s))}
		var bar := _bar_of(q)
		var k := int(roundf((q - qbar[bar]) * float(dens[bar]) * float(n) / 4.0))
		var pos := TkcPos.add(Vector4i(bar, 0, 0, 1), k, n, beats)
		if TkcPos.is_none(pos):
			return {"pos": Vector4i(TkcPos.BAR_CAP - 1, 0, 0, 1), "err": INF}
		return {"pos": pos, "err": absf(time_of(pos) - (audio_s - offset_s))}

	## The nearest position over all of section 6's grids.
	func best(audio_s: float, warns: Array, what: String) -> Dictionary:
		var out: Dictionary = {}
		for n in TkcPos.SNAPS:
			var s: Dictionary = snap(audio_s, n)
			if out.is_empty() or s.err < out.err or (s.err == out.err and int(n) < int(out.n)):
				out = s
				out["n"] = n
		if out.err > OFF_MS / 1000.0:
			warns.append("%s at %.3f s is %.1f ms from every snap" % [what, audio_s, out.err * 1000.0])
		return out
