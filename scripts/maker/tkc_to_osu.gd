class_name TkcToOsu
extends RefCounted
## Writes a `.tkc` as an osu! beatmap (mode 1, osu!taiko; file format v14), and a song's charts
## as one `.osz` (game/CHART_FORMAT.md section 8).
##
##   var r := TkcToOsu.text(doc)                    # {ok, text, why, warnings}
##   TkcToOsu.save(doc, "/lib/Song/my Oni.osu")     # "" or why not
##   TkcToOsu.osz([a, b], "/lib/Song/song.ogg", "/lib/Song/song.osz")   # "" or why not
##
## Times are whole milliseconds here (the only place the maker rounds): `t_ms = round(audio s *
## 1000)`. A don is a circle with hitSound 0, a ka whistle (2), a big note finish (4), a big ka
## both (6); a roll is a slider and a big roll a slider with finish (the maker's own mark, since
## osu!taiko has one drumroll); a balloon is a spinner over the balloon's span. `tempo` and
## `meter` are uninherited timing points, `scroll` inherited ones (beat length -100/X), `gogo`
## the kiai flag; an eased `scroll` also writes an inherited point per note inside the span,
## so what each note flies at is kept (see _points). A meter that is not a whole number of
## quarter notes cannot be written: osu!'s meter counts quarter notes in a bar.
##
## The notes are the ones the chart plays (`TkcDoc.expanded`: the written notes plus every use
## of a pattern), never the patterns themselves. `end BAR` (CHART_FORMAT 4) cannot be a note:
## osu! stops the play at its last object, so the empty bars are carried by one more
## uninherited timing point at the position just after the chart's bars, with the tempo and
## meter the chart has there. It changes no note and no time; it says where the chart ended.

const FORMAT := 14
const SM := 1.4  ## SliderMultiplier: 100 * SM osu! pixels per beat at scroll 1
const SOUND := [0, 2, 4, 6]  ## don, ka, big don, big ka
const SOUND_ROLL := [0, 4]  ## roll, big roll


## The `.osu` text of one chart. `audio_name` is the AudioFilename to write (default: the
## chart's own audio file name).
static func text(d: TkcDoc, audio_name := "") -> Dictionary:
	var why := d.validate()
	if why != "":
		return _no(why)
	var warnings: Array = []
	var audio := audio_name if audio_name != "" else d.audio.get_file()
	if audio == "":
		audio = "audio.ogg"
	var out := PackedStringArray()
	out.append("osu file format v" + str(FORMAT))
	out.append("")
	out.append("[General]")
	out.append("AudioFilename: " + audio)
	out.append("AudioLeadIn: 0")
	out.append("PreviewTime: " + str(_preview_ms(d)))
	out.append("Countdown: 0")
	out.append("SampleSet: Soft")
	out.append("StackLeniency: 0.7")
	out.append("Mode: 1")
	out.append("LetterboxInBreaks: 0")
	out.append("SpecialStyle: 0")
	out.append("WidescreenStoryboard: 0")
	out.append("")
	out.append("[Editor]")
	out.append("DistanceSpacing: 1")
	out.append("BeatDivisor: 4")
	out.append("GridSize: 4")
	out.append("TimelineZoom: 1")
	out.append("")
	out.append("[Metadata]")
	var title := d.title
	var artist := "" if d.artist == null else str(d.artist)
	out.append("Title:" + title)
	out.append("TitleUnicode:" + title)
	out.append("Artist:" + artist)
	out.append("ArtistUnicode:" + artist)
	out.append("Creator:" + ("" if d.creator == null else str(d.creator)))
	out.append("Version:" + d.name)
	out.append("Source:" + d.source)
	out.append("Tags:taiko chart maker")
	out.append("BeatmapID:0")
	out.append("BeatmapSetID:-1")
	out.append("")
	out.append("[Difficulty]")
	out.append("HPDrainRate:5")
	out.append("CircleSize:5")
	out.append("OverallDifficulty:5")
	out.append("ApproachRate:5")
	out.append("SliderMultiplier:" + TkcDoc.fmt_decimal(SM))
	out.append("SliderTickRate:1")
	out.append("")
	out.append("[Events]")
	out.append("//Background and Video events")
	out.append("//Break Periods")
	out.append("//Storyboard Layer 0 (Background)")
	out.append("//Storyboard Layer 1 (Fail)")
	out.append("//Storyboard Layer 2 (Pass)")
	out.append("//Storyboard Layer 3 (Foreground)")
	out.append("//Storyboard Sound Samples")
	out.append("")
	out.append("[TimingPoints]")
	var points := _points(d, warnings)
	for p in points:
		out.append(_point_line(p))
	out.append("")
	out.append("[HitObjects]")
	for n in d.expanded():
		var line := _hit(d, n, warnings)
		if line != "":
			out.append(line)
	out.append("")
	return {"ok": true, "text": "\n".join(out), "why": "", "warnings": warnings}


## Writes one chart as `path` (a `.osu`). "" or why not.
static func save(d: TkcDoc, path: String, audio_name := "") -> String:
	var r := text(d, audio_name)
	if not r.ok:
		return r.why
	return _write(path, r.text)


## Writes a song's charts and its audio as one `.osz` at `path`. "" or why not.
static func osz(docs: Array, audio_path: String, path: String) -> String:
	if docs.is_empty():
		return "no chart to write"
	if not FileAccess.file_exists(audio_path):
		return "the audio %s is not there" % audio_path
	var first: TkcDoc = docs[0]
	for d in docs:
		var why := (d as TkcDoc).validate()
		if why != "":
			return why
		for key in ["title", "artist", "audio", "rate", "offset"]:
			if (d as TkcDoc).get(key) != first.get(key):
				var line := "%s and %s are not one song: their %s differs"
				return line % [first.name, (d as TkcDoc).name, key]
	var audio := audio_path.get_file()
	var files := {audio: FileAccess.get_file_as_bytes(audio_path)}
	var used := {}
	for d in docs:
		var doc: TkcDoc = d
		var name := osu_name(doc)
		var n := 1
		while used.has(name.to_lower()):
			n += 1
			name = osu_name(doc) + " (%d).osu" % n
		used[name.to_lower()] = true
		var r := text(doc, audio)
		if not r.ok:
			return r.why
		files[name] = (r.text as String).to_utf8_buffer()
	return Osz.write(path, files)


## The `.osu` file name of a chart: artist - title (creator) [name].
static func osu_name(d: TkcDoc) -> String:
	var artist := "" if d.artist == null else str(d.artist)
	var creator := "" if d.creator == null else str(d.creator)
	var base := d.title
	if artist != "":
		base = artist + " - " + base
	if creator != "":
		base += " (" + creator + ")"
	base += " [" + d.name + "]"
	return _safe(base, 150) + ".osu"


static func _safe(s: String, max_len: int) -> String:
	var out := ""
	for i in s.length():
		var c := s[i]
		out += "_" if c in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|", "\n", "\r", "\t"] else c
	return out.substr(0, max_len).strip_edges()


static func _write(path: String, text: String) -> String:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return "cannot write %s (error %d)" % [path, FileAccess.get_open_error()]
	f.store_string(text)
	f.close()
	return ""


static func _no(why: String) -> Dictionary:
	return {"ok": false, "text": "", "why": why, "warnings": []}


static func _preview_ms(d: TkcDoc) -> int:
	if d.preview == null or d.rate <= 0:
		return -1
	return int(round(float(d.preview) * 1000.0 / float(d.rate)))


static func _ms(d: TkcDoc, pos: Vector4i) -> int:
	return int(round(d.time_of(pos) * 1000.0))


# ---------- timing points ----------

## Every timing point, by time: its position, beat length, meter and whether it is uninherited.
## A tempo/meter change is an uninherited point, a scroll change an inherited one, and a gogo
## start/end a point whose only change is the kiai flag. An eased `scroll` (CHART_FORMAT 4b)
## moves the speed between its line and the next one, so every note inside the span gets its
## own inherited point: the speed the model gives it (`TkcDoc.scroll_at`, the arithmetic
## `compile` plays); a note at the span's first line's speed needs no point of its own.
## osu!'s slider velocity (an inherited point's -100/beatLength) is kept by osu! only within
## about 0.01 to 40: outside that band the exact number is written anyway, and warned once.
static func _points(d: TkcDoc, warnings: Array) -> Array:
	var raw: Array = []
	for t in d.tempos:
		raw.append({"pos": t.pos, "bl": 60000.0 / t.bpm,
			"meter": _meter_of(d, t.pos.x, warnings), "uninh": true})
	for m in d.meters:
		var pos := Vector4i(m.bar, 0, 0, 1)
		if _has_tempo_at(d, pos):
			continue  ## the tempo point at this bar writes its meter too
		raw.append({"pos": pos, "bl": 60000.0 / d.bpm_at(pos),
			"meter": _meter_of(d, m.bar, warnings), "uninh": true})
	# the `end` line: one more point where the chart's bars end, so the timing map runs to
	# the chart's end, empty bars and all (osu! itself stops the play at the last note)
	var tail := _end_pos(d)
	if not TkcPos.is_none(tail):
		raw.append({"pos": tail, "bl": 60000.0 / d.bpm_at(tail),
			"meter": _meter_of(d, tail.x, warnings), "uninh": true})
	var out_of_range := 0
	for i in d.scrolls.size():
		var s: Dictionary = d.scrolls[i]
		raw.append({"pos": s.pos, "bl": -100.0 / s.x, "meter": 4, "uninh": false})
		if not s.has("curve") or i + 1 >= d.scrolls.size():
			continue  ## no later line: not a span (TkcCheck refuses it at read time)
		var nxt: Vector4i = d.scrolls[i + 1].pos
		for n in d.expanded():
			var p: Vector4i = n.pos
			if TkcPos.cmp(p, s.pos) <= 0:
				continue
			if TkcPos.cmp(p, nxt) >= 0:
				break
			var x := d.scroll_at(p)
			if x == s.x:
				continue  ## the line's own point already holds this speed
			if x < 0.01 or x > 40.0:
				out_of_range += 1
			raw.append({"pos": p, "bl": -100.0 / x, "bl_text": _speed_text(-100.0 / x),
				"meter": 4, "uninh": false})
	if out_of_range > 0:
		warnings.append("%d note speeds are outside osu!'s slider velocity range (about "
			% out_of_range + "0.01 to 40): written exactly; osu! clamps them")
	for g in d.gogos:
		raw.append({"pos": g.from, "bl": -100.0 / d.scroll_at(g.from), "meter": 4, "uninh": false})
		raw.append({"pos": g.to, "bl": -100.0 / d.scroll_at(g.to), "meter": 4, "uninh": false})
	for p in raw:
		p["ms"] = _ms(d, p.pos)
		p["effects"] = 1 if d.gogo_at(p.pos) else 0
	raw.sort_custom(func(a, b):
		if a.ms != b.ms:
			return a.ms < b.ms
		if a.uninh != b.uninh:
			return a.uninh
		return TkcPos.cmp(a.pos, b.pos) < 0)
	var out: Array = []
	for p in raw:
		if out.size() > 0:
			var q: Dictionary = out[out.size() - 1]
			if q.ms == p.ms and q.uninh == p.uninh:
				p["effects"] = q.effects if p.pos == q.pos else p.effects
				out[out.size() - 1] = p
				continue
		out.append(p)
	return out


static func _has_tempo_at(d: TkcDoc, pos: Vector4i) -> bool:
	for t in d.tempos:
		if TkcPos.cmp(t.pos, pos) == 0:
			return true
	return false


## Where the chart's bars end when `end` is set: the first position after them, or NONE when
## that is not past every note (the chart already plays that far) or cannot be written.
static func _end_pos(d: TkcDoc) -> Vector4i:
	if d.end_bar == null or d.end_bar + 1 >= TkcPos.BAR_CAP:
		return TkcPos.NONE
	var p := Vector4i(d.end_bar + 1, 0, 0, 1)
	var last := TkcPos.START
	for n in d.expanded():
		var q: Vector4i = n.end if n.kind >= TkcCheck.KIND_ROLL else n.pos
		if TkcPos.cmp(q, last) > 0:
			last = q
	return TkcPos.NONE if TkcPos.cmp(p, last) <= 0 else p


static func _meter_of(d: TkcDoc, bar: int, warnings: Array) -> int:
	var m := d.meter_at(bar)
	var q := float(m.x) * 4.0 / float(m.y)
	if q != floorf(q) or q < 1.0:
		var line := "bar %d is %d/%d: osu! counts quarter notes in a bar, so its meter " % [bar, m.x, m.y]
		warnings.append(line + "is written as %d" % maxi(1, int(roundf(q))))
		return maxi(1, int(roundf(q)))
	return int(q)


static func _point_line(p: Dictionary) -> String:
	var bl: String = p["bl_text"] if p.has("bl_text") else _num(p.bl)
	return "%d,%s,%d,0,0,100,%d,%d" % [p.ms, bl, p.meter, 1 if p.uninh else 0,
		p.effects]


# ---------- hit objects ----------

static func _hit(d: TkcDoc, n: Dictionary, warnings: Array) -> String:
	var ms := _ms(d, n.pos)
	if n.kind <= TkcCheck.KIND_KA_BIG:
		return "256,192,%d,1,%d" % [ms, SOUND[n.kind]]
	if n.kind == TkcCheck.KIND_BALLOON:
		return "256,192,%d,8,0,%d,0:0:0:0:" % [ms, _ms(d, n.end)]
	var end_ms := _ms(d, n.end)
	var dur := end_ms - ms
	if dur <= 0:
		warnings.append("the roll at %s lasts under a millisecond" % TkcPos.text(n.pos))
		dur = 1
		end_ms = ms + 1
	var bl := 60000.0 / d.bpm_at(n.pos)
	var len := float(dur) * 100.0 * SM * d.scroll_at(n.pos) / bl
	var sound: int = SOUND_ROLL[1] if n.kind == TkcCheck.KIND_ROLL_BIG else SOUND_ROLL[0]
	return "%d,192,%d,2,%d,L|%s:192,1,%s,0|0,0:0|0:0,0:0:0:0:" % [256, ms, sound,
		_num(256.0 + len), _num(len)]


## A number the .osu reads back: no exponent, the shortest decimal that reads back as `x`.
static func _num(x: float) -> String:
	if x == floorf(x) and absf(x) < 1e15:
		return str(int(x))
	var s := str(x)
	if s.contains("e") or s.contains("E"):
		s = ("%.12f" % x).rstrip("0").rstrip(".")
	if s == "-0" or s == "":
		s = "0"
	return s


## A speed the file's exact decimal readers take back bit for bit: the double's decimal
## expansion to 25 places (17 significant digits and more at every size a beat length can
## take here), its trailing zeros gone. The model's own arithmetic decides the bits.
static func _speed_text(x: float) -> String:
	var s := "%.25f" % x
	if s.contains("."):
		s = s.rstrip("0")
		if s.ends_with("."):
			s += "0"
	return s
