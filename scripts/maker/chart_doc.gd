class_name TkcDoc
extends RefCounted
## A .tkc chart in memory (game/CHART_FORMAT.md): what the maker edits.
##   TkcRead  (tkc_read.gd)   a file's bytes -> a doc, strict, with the core's line numbers
##   TkcWrite (tkc_write.gd)  a doc -> the file's canonical text
##   TkcEdit  (chart_edit.gd) the maker's commands, with undo / redo (built on TkcOps,
##                            chart_ops.gd: the checked primitive changes)
##   TkcNew   (chart_new.gd)  a new doc for a song (id, audio SHA-256 and rate, TJA title/BPM)
##   TkcCheck (tkc_check.gd)  the whole-chart rules, shared by the reader and `validate`
##   TkcPos   (tkc_pos.gd)    positions (Vector4i: bar, beat, num, den), exact
##   TkcBlock (tkc_block.gd)  a pattern's notes: offsets in beats, their file spelling
##   TkbDoc / TkbFile         a blueprint file (CHART_FORMAT.md 6c): one block on the shelf
##
## Everything a position says is exact (Vector4i, see TkcPos). Everything here is kept valid
## and canonical: lists sorted, fractions reduced, decimals normalised, so reading a file and
## writing it back gives the same doc, and a doc written twice gives the same bytes.
##
## The data (plain Dictionaries and Arrays, so a canvas can read them with no calls):
##   header: id title artist* audio audio_sha256 rate offset preview* name kind level creator*
##           source (a String, "made" / "tja" / "osu" and maybe free text) extras
##           (* = null when the file has no such line; extras = [[key, value], ...], x- lines)
##   tempos  [{pos, bpm}]   meters [{bar, num, den}]   scrolls [{pos, x, curve?}]
##           `curve` is there only on an eased line (CHART_FORMAT.md 4b): [X1, Y1, X2, Y2], the
##           numbers as the file spells them; `linear` is [0, 0, 1, 1]. No `curve` is a step.
##   gogos   [{from, to}]   barlines [{pos: bar:0, on}]   end_bar (int or null: `end BAR`)
##   sections [{label, from, to}] (bars)
##   patterns [{name, grid, cells, notes, uses: [pos...]}]   (in the order they were defined)
##           `notes` is the pattern's notes, relative (TkcBlock: [{off, kind, end_off, hits}], in
##           beats from a use's position). The pattern's FORM is `grid`: above 0 it is the short
##           form (`pattern NAME 1/grid cells`, `cells` the text, `notes` what it says), 0 it is
##           the block form (`cells` is "", `notes` is all there is). The form is remembered,
##           never worked out from the notes: reading and writing a pattern keeps its form, a
##           block that could be short stays a block, and only an edit that gives a pattern
##           new notes (TkcEdit.set_pattern_notes) turns a short one into a block.
##   notes   [{pos, kind, end, hits}]  the notes written one by one; a pattern's notes are
##           not here (see `expanded`)
## kind is the core's: 0 d, 1 k, 2 D, 3 K, 4 roll, 5 ROLL, 6 balloon. `end` is NONE for a
## hit, `hits` is 0 unless a balloon.

const KINDS := ["easy", "normal", "hard", "oni", "ura"]
const KIND_NAMES := ["Easy", "Normal", "Hard", "Oni", "Edit"]  ## as the core names the course
const NOTE_WORDS := ["d", "k", "D", "K", "roll", "ROLL", "balloon"]
const CELLS := "dkDK."
const HITS_MAX := 4294967295
const INT_MAX := 999999999999999  ## 15 digits: what the file may hold

var id := ""
var title := ""
var artist = null
var audio := ""
var audio_sha256 := ""
var rate := 48000
var offset := 0
var preview = null
var name := ""
var kind := "oni"
var level := 1
var creator = null
var source := "made"
var extras: Array = []

var tempos: Array = []
var meters: Array = []
var scrolls: Array = []
var gogos: Array = []
var barlines: Array = []
var end_bar = null  ## the `end BAR` line: an int, or null (bars run to the last note's bar, or to this)
var audio_samples = null  ## total audio samples, or null (from end_from_audio)
var sections: Array = []
var patterns: Array = []
var notes: Array = []

var revision := 0  ## goes up with every change (a view redraws when it moved)

var _beats := PackedInt32Array()  ## beats per bar, built when asked (see beats_table)
var _tm := {}  ## the timing tables, built when asked (see _timing)
var _xp: Array = []  ## the pattern notes, in time order, built when asked (see expanded)
var _xp_ok := false


# ---------- making items ----------

static func note(pos: Vector4i, kind_: int, end := TkcPos.NONE, hits := 0) -> Dictionary:
	return {"pos": pos, "kind": kind_, "end": end, "hits": hits}


static func hit_word(kind_: int) -> String:
	return NOTE_WORDS[kind_]


## A doc with a tempo at 1:0 and nothing else: valid once id, title, name, audio and audio_sha256
## are set (TkcNew.for_song does that for a song).
static func blank() -> TkcDoc:
	var d := TkcDoc.new()
	d.tempos.append({"pos": TkcPos.START, "bpm": 120.0})
	return d


# ---------- text and numbers the file can spell ----------

## `form` as the header's `key: form` line would be read: its `#` comment cut (outside quotes),
## the blanks at both ends gone, one pair of quotes around all of it removed. Null for an
## unclosed quote.
static func read_value(form: String) -> Variant:
	var cut := _comment_cut(form)
	if cut < 0:
		return null
	var v := form.substr(0, cut).strip_edges(true, true)
	if v.length() >= 2 and v[0] == "\"" and v[v.length() - 1] == "\"":
		v = v.substr(1, v.length() - 2)
	return v


## Where a line's comment starts (outside "..."); its length when there is none; -1 for a
## quote left open.
static func _comment_cut(line: String) -> int:
	if not line.contains("\"") and not line.contains("#"):
		return line.length()
	var quote := false
	for i in line.length():
		var c := line[i]
		if c == "\"":
			quote = not quote
		elif c == "#" and not quote:
			return i
	return -1 if quote else line.length()


static func _blank_edges(s: String) -> bool:
	return s.begins_with(" ") or s.begins_with("\t") or s.ends_with(" ") or s.ends_with("\t")


static func has_control(s: String) -> bool:
	for i in s.length():
		var c := s.unicode_at(i)
		if (c < 32 and c != 9) or c == 127:
			return true
	return false


## How a text value is written so the reader gives it back: as it is, or in quotes. Null when
## no spelling works (a control character; an odd number of quotes).
static func text_form(s: String) -> Variant:
	if has_control(s):
		return null
	if not _blank_edges(s) and read_value(s) == s:
		return s
	var q := "\"" + s + "\""
	if read_value(q) == s:
		return q
	return null


## How a one-word name (a section's label, a pattern's name) is written, or null.
static func word_form(s: String) -> Variant:
	if has_control(s) or s.contains("\""):
		return null
	if s != "" and not s.contains(" ") and not s.contains("\t") and not s.contains("#"):
		return s
	return "\"" + s + "\""


## A decimal as the file spells it: plain digits (no exponent), the shortest that the file's exact
## reader (TkcNum) turns back into exactly x.
static func fmt_decimal(x: float) -> String:
	return TkcNum.text(x)


## x as it will be after a trip through the file. That is x itself: fmt_decimal writes the
## shortest spelling that the core's exact reader gives back bit for bit (TkcNum), so no value a
## double can hold is lost or moved by being written.
static func norm_decimal(x: float) -> float:
	return x


static func decimal_why(x: float, what: String) -> String:
	if is_nan(x) or is_inf(x) or x < 1e-6 or x > 1e6:
		return "%s is a decimal from 0.000001 to 1000000" % what
	return ""


## Why a header value is not allowed, or "" (the same rules as the core's reader).
static func header_why(key: String, v: Variant) -> String:
	match key:
		"id":
			return "" if v is String and _hex(v, 32) else "id is 32 lowercase hex digits"
		"audio_sha256":
			return "" if v is String and _hex(v, 64) else "audio-sha256 is 64 lowercase hex digits"
		"title", "audio", "name":
			if not v is String or v == "":
				return "%s must not be empty" % key
			return "" if text_form(v) != null else "%s cannot be written (control character or an odd quote)" % key
		"artist", "creator":
			if v == null:
				return ""
			return "" if v is String and text_form(v) != null else "%s cannot be written" % key
		"rate":
			return "" if v is int and v >= 1 and v <= INT_MAX else "rate is a sample rate above 0"
		"offset":
			return "" if v is int and absi(v) <= INT_MAX else "offset is an integer"
		"preview":
			return "" if v == null or (v is int and absi(v) <= INT_MAX) else "preview is an integer"
		"kind":
			return "" if v is String and v in KINDS else "kind is easy, normal, hard, oni or ura"
		"level":
			return "" if v is int and v >= 1 and v <= 20 else "level is an integer from 1 to 20"
		"source":
			if not v is String or text_form(v) == null:
				return "source cannot be written"
			var first: String = (v as String).replace("\t", " ").split(" ")[0]
			return "" if first in ["made", "tja", "osu"] else "source starts with made, tja or osu"
	return "no such header key: " + key


static func _hex(s: String, n: int) -> bool:
	if s.length() != n:
		return false
	for i in n:
		var c := s.unicode_at(i)
		if not ((c >= 48 and c <= 57) or (c >= 97 and c <= 102)):
			return false
	return true


## Why an x- line cannot be kept, or "".
static func extra_why(e: Variant) -> String:
	if not e is Array or e.size() != 2 or not e[0] is String or not e[1] is String:
		return "an x- line is [key, value]"
	var key: String = e[0]
	if not key.begins_with("x-") or not _key_shaped(key):
		return "an x- key starts with x- and holds letters, digits and dashes"
	var v: String = e[1]
	if has_control(v) or _blank_edges(v) or read_raw(v) != v:
		return "the value of %s cannot be written as it is" % key
	return ""


static func _key_shaped(key: String) -> bool:
	for i in key.length():
		var c := key.unicode_at(i)
		var letter := (c >= 65 and c <= 90) or (c >= 97 and c <= 122)
		var other := (c >= 48 and c <= 57) or c == 45
		if i == 0 and not letter:
			return false
		if not letter and not other:
			return false
	return key.length() > 0


## An x- value as written: comment and blanks cut, quotes kept (the core ignores its value).
static func read_raw(form: String) -> Variant:
	var cut := _comment_cut(form)
	if cut < 0:
		return null
	return form.substr(0, cut).strip_edges(true, true)


# ---------- meters, bars and times ----------

## The beats of every bar: table[bar] for bars 1 .. BAR_CAP - 1.
func beats_table() -> PackedInt32Array:
	if _beats.is_empty():
		var err := TkcCheck.Err.new()
		_beats = TkcCheck.beats_table(meters, err)
	return _beats


## [num, den] of the bar's meter.
func meter_at(bar: int) -> Vector2i:
	var m := Vector2i(4, 4)
	for e in meters:
		if e.bar > bar:
			break
		m = Vector2i(e.num, e.den)
	return m


func beats_in(bar: int) -> int:
	return beats_table()[clampi(bar, 1, TkcPos.BAR_CAP - 1)]


## The last bar with a note's start (or a roll's end), or with a pattern note, or the `end`
## line's: bar 1 at least.
func last_bar() -> int:
	var last: int = 1 if end_bar == null else end_bar
	for n in notes:
		last = maxi(last, n.end.x if n.kind >= 4 else n.pos.x)
	for n in expanded():
		last = maxi(last, n.pos.x)
	return last


## The bar holding chart time `t_chart` (seconds from 1:0), from 1 to BAR_CAP - 1.
func bar_holding_time(t_chart: float) -> int:
	if t_chart <= 0.0:
		return 1
	var lo := 1
	var hi := TkcPos.BAR_CAP - 1
	while lo < hi:
		var mid := (lo + hi + 1) >> 1
		if chart_time(Vector4i(mid, 0, 0, 1)) <= t_chart:
			lo = mid
		else:
			hi = mid - 1
	return lo


func _touch(timing := true) -> void:
	revision += 1
	if timing:
		_tm = {}


## The timing tables: each bar's start in quarter notes, each bar's note value, each tempo
## line's place (quarter notes, seconds). Doubles, in the core's order of operations, so a
## time here is the core's time bit for bit.
func _timing() -> Dictionary:
	if not _tm.is_empty():
		return _tm
	var bq := PackedFloat64Array()
	var bd := PackedInt32Array()
	bq.resize(TkcPos.BAR_CAP + 1)
	bd.resize(TkcPos.BAR_CAP + 1)
	var next := 0
	var run_bar := 1
	var run_q := 0.0
	var length := 4.0
	var den := 4
	for bar in range(1, TkcPos.BAR_CAP + 1):
		if next < meters.size() and meters[next].bar == bar:
			run_q = run_q + float(bar - run_bar) * length
			run_bar = bar
			den = meters[next].den
			length = float(meters[next].num) * 4.0 / float(den)
			next += 1
		bq[bar] = run_q + float(bar - run_bar) * length
		bd[bar] = den
	var tq := PackedFloat64Array()
	var tt := PackedFloat64Array()
	for i in tempos.size():
		var q := _quarters(bq, bd, tempos[i].pos)
		tq.append(q)
		tt.append(0.0 if i == 0 else tt[i - 1] + (q - tq[i - 1]) * 60.0 / tempos[i - 1].bpm)
	_tm = {"bq": bq, "bd": bd, "tq": tq, "tt": tt}
	return _tm


static func _quarters(bq: PackedFloat64Array, bd: PackedInt32Array, p: Vector4i) -> float:
	var beats := float(p.y) + float(p.z) / float(p.w)
	return bq[p.x] + beats * (4.0 / float(bd[p.x]))


## Seconds from bar 1, beat 0 (the core's note time, `t_s`).
func chart_time(p: Vector4i) -> float:
	var tm := _timing()
	var i := TkcPos.upper_bound(tempos, "pos", p) - 1
	return tm.tt[i] + (_quarters(tm.bq, tm.bd, p) - tm.tq[i]) * 60.0 / tempos[i].bpm


## The time of a position in the audio, in seconds (section 4): offset / rate + the seconds of
## everything before it.
func time_of(p: Vector4i) -> float:
	return float(offset) / float(rate) + chart_time(p)


func bpm_at(p: Vector4i) -> float:
	return tempos[TkcPos.upper_bound(tempos, "pos", p) - 1].bpm


## The speed a note (or a bar's barline) gets at a position (section 4b): a step line's X, or
## along the eased span to the next line.
func scroll_at(p: Vector4i) -> float:
	var i := TkcPos.upper_bound(scrolls, "pos", p) - 1
	if i < 0:
		return 1.0
	var s: Dictionary = scrolls[i]
	if not s.has("curve") or i + 1 >= scrolls.size():
		return s.x
	return eased_speed(s.x, scrolls[i + 1].x, s.curve, progress(s.pos, scrolls[i + 1].pos, p))


## The progress of position `p` in the span from `a` to `b` (section 4b): the exact ratio
## q(p - a) / q(b - a) of two lengths in quarter notes, as ONE division of the reduced numerator
## by the reduced denominator (the core's tkc_progress, step for step). Only when a length does
## not fit 64 bits, or a reduced number is above 2^53, is it the quotient of two doubles.
func progress(a: Vector4i, b: Vector4i, p: Vector4i) -> float:
	var up := _frac_len(a, p)
	var down := _frac_len(a, b)
	if not up.is_empty() and not down.is_empty():
		var num := _mul(up[0], down[1])
		var den := _mul(up[1], down[0])
		if not num.is_empty() and not den.is_empty():
			var n: int = num[0]
			var d: int = den[0]
			var g := _gcd64(n, d)
			n /= g
			d /= g
			if n <= 9007199254740992 and d <= 9007199254740992:
				return float(n) / float(d)
	var tm := _timing()
	var qa := _quarters(tm.bq, tm.bd, a)
	return (_quarters(tm.bq, tm.bd, p) - qa) / (_quarters(tm.bq, tm.bd, b) - qa)


static func _gcd64(a: int, b: int) -> int:
	a = absi(a)
	b = absi(b)
	while b != 0:
		var r := a % b
		a = b
		b = r
	return a


## [a * b] or [] when it does not fit 64 bits
static func _mul(a: int, b: int) -> Array:
	if absf(float(a)) * absf(float(b)) >= 9.2e18:
		return []
	return [a * b]


## [n, d] of a + b in lowest terms, or [] on overflow
static func _frac_add(a: Array, b: Array) -> Array:
	var g := _gcd64(a[1], b[1])
	var x := _mul(a[0], b[1] / g)
	var y := _mul(b[0], a[1] / g)
	var d := _mul(a[1], b[1] / g)
	if x.is_empty() or y.is_empty() or d.is_empty():
		return []
	var n: int = x[0] + y[0]
	var g2 := _gcd64(n, d[0])
	return [n / g2, d[0] / g2]


## [n, d]: a position's distance from its own bar's start, in quarter notes
func _frac_in_bar(p: Vector4i) -> Array:
	var m := meter_at(p.x)
	return [(p.y * p.w + p.z) * 4, p.w * m.y]


## [n, d]: the whole bars from bar `from` up to (not including) `to`, run by run of one meter
func _frac_bars(from: int, to: int) -> Array:
	var out := [0, 1]
	var bar := from
	while bar < to:
		var end := to
		for m in meters:
			if m.bar > bar and m.bar < end:
				end = m.bar
		var mt := meter_at(bar)
		var run := [(end - bar) * 4 * mt.x, mt.y]
		out = _frac_add(out, run)
		if out.is_empty():
			return []
		bar = end
	return out


## [n, d] of q(p - a) (p is not before a), or [] when it does not fit
func _frac_len(a: Vector4i, p: Vector4i) -> Array:
	var out := _frac_bars(a.x, p.x)
	if out.is_empty():
		return out
	out = _frac_add(out, _frac_in_bar(p))
	if out.is_empty():
		return out
	var part := _frac_in_bar(a)
	return _frac_add(out, [-part[0], part[1]])


## The cubic Bezier of section 4b: x(u) or y(u) of the curve through (0,0), (a, ya), (b, yb),
## (1,1), written as the spec writes it (a, b are the two X or the two Y numbers). Doubles, in
## this order, so every reader gets the same bits.
static func bezier(a: float, b: float, u: float) -> float:
	var w := 1.0 - u
	return 3.0 * w * w * u * a + 3.0 * w * u * u * b + u * u * u


## y(u) of the curve at progress p (0..1 along the span): u found by 64 bisections of x(u) = p.
static func ease_y(curve: Array, p: float) -> float:
	var lo := 0.0
	var hi := 1.0
	for i in 64:
		var m := (lo + hi) / 2.0
		if bezier(curve[0], curve[2], m) < p:
			lo = m
		else:
			hi = m
	return bezier(curve[1], curve[3], (lo + hi) / 2.0)


## The curve cut at progress p of the span: {left, right, y}. The curve's two halves, each stretched
## to fill 0..1 again (numbers kept inside 0..1), and y(u) at the cut (the new key's share of the
## speed change). Used when a key is added inside an eased span.
static func split_curve(c: Array, p: float) -> Dictionary:
	var lo := 0.0
	var hi := 1.0
	for i in 64:
		var m := (lo + hi) / 2.0
		if bezier(c[0], c[2], m) < p:
			lo = m
		else:
			hi = m
	var u := (lo + hi) / 2.0
	var p0 := Vector2(0.0, 0.0)
	var p1 := Vector2(c[0], c[1])
	var p2 := Vector2(c[2], c[3])
	var p3 := Vector2(1.0, 1.0)
	var a := p0.lerp(p1, u)
	var b := p1.lerp(p2, u)
	var cc := p2.lerp(p3, u)
	var d := a.lerp(b, u)
	var e := b.lerp(cc, u)
	var f := d.lerp(e, u)  # the point on the curve
	var fx := maxf(f.x, 1e-9)
	var fy := maxf(f.y, 1e-9)
	var left := [a.x / fx, a.y / fy, d.x / fx, d.y / fy]
	var rx := maxf(1.0 - f.x, 1e-9)
	var ry := maxf(1.0 - f.y, 1e-9)
	var right := [(e.x - f.x) / rx, (e.y - f.y) / ry, (cc.x - f.x) / rx, (cc.y - f.y) / ry]
	for k in 4:
		left[k] = norm_decimal(clampf(String.num(left[k], 3).to_float(), 0.0, 1.0))
		right[k] = norm_decimal(clampf(String.num(right[k], 3).to_float(), 0.0, 1.0))
	return {"left": left, "right": right, "y": f.y}


## The speed at progress p of an eased span from speed a to speed b.
static func eased_speed(a: float, b: float, curve: Array, p: float) -> float:
	return a + (b - a) * ease_y(curve, p)


## Why four numbers are not a curve the file can write, or "".
static func curve_why(c: Variant) -> String:
	if not c is Array or c.size() != 4:
		return "a curve is [X1, Y1, X2, Y2]"
	for v in c:
		if not (v is float or v is int) or is_nan(float(v)) or float(v) < 0.0 or float(v) > 1.0:
			return "the curve numbers are decimals from 0 to 1"
		if norm_decimal(float(v)) != float(v):
			return "a curve number is not a decimal the file can write"
	return ""


## A curve with its numbers as the file spells them (floats, normalised).
static func norm_curve(c: Array) -> Array:
	return [norm_decimal(float(c[0])), norm_decimal(float(c[1])), norm_decimal(float(c[2])), norm_decimal(float(c[3]))]


## `linear` is `ease 0 0 1 1`: how the writer spells a curve.
static func curve_is_linear(c: Array) -> bool:
	return c[0] == 0.0 and c[1] == 0.0 and c[2] == 1.0 and c[3] == 1.0


## The scroll line in force at a position: its index, or -1 before the first one.
func scroll_index_at(p: Vector4i) -> int:
	return TkcPos.upper_bound(scrolls, "pos", p) - 1


## Quarter notes from bar 1 of a position (what the speed curves measure in).
func quarters_of(p: Vector4i) -> float:
	var tm := _timing()
	return _quarters(tm.bq, tm.bd, p)


func gogo_at(p: Vector4i) -> bool:
	var i := TkcPos.upper_bound(gogos, "from", p) - 1
	return i >= 0 and TkcPos.cmp(p, gogos[i].to) < 0


## The grid position nearest to an audio time at a snap (1/n of a beat, n in TkcPos.SNAPS):
## what a click on the canvas means, and where an osu! note lands. A time before 1:0 gives 1:0;
## past bar 1023 gives NONE.
func snap_pos(audio_s: float, n: int) -> Vector4i:
	var tm := _timing()
	var s := audio_s - float(offset) / float(rate)
	var lo := 0
	var hi := tempos.size()
	while hi - lo > 1:  # the last tempo line that started at or before s
		var mid := (lo + hi) >> 1
		if tm.tt[mid] <= s:
			lo = mid
		else:
			hi = mid
	var q: float = tm.tq[lo] + (s - tm.tt[lo]) * tempos[lo].bpm / 60.0
	if q <= 0.0:
		return TkcPos.START
	var bq: PackedFloat64Array = tm.bq
	var a := 1
	var b := TkcPos.BAR_CAP  # the last bar that starts at or before q
	while b - a > 1:
		var mid2 := (a + b) >> 1
		if bq[mid2] <= q:
			a = mid2
		else:
			b = mid2
	var bar := b if bq[b] <= q else a
	var beats := (q - bq[bar]) / (4.0 / float(tm.bd[bar]))
	var steps := int(roundf(beats * float(n)))
	return TkcPos.add(Vector4i(bar, 0, 0, 1), steps, n, beats_table())


## How far (seconds, + = the position is later) the snapped position is from the time.
func snap_error(p: Vector4i, audio_s: float) -> float:
	return time_of(p) - audio_s


# ---------- the notes a file plays ----------

## Every note the chart plays in time order: the written ones, then the patterns', each a
## Dictionary {pos, kind, end, hits}; a pattern's also has `src` (the pattern's name) and `at`
## (where it is used). Do not change them.
func expanded() -> Array:
	_ensure_xp()
	var out: Array = []
	var i := 0
	var j := 0
	while i < notes.size() or j < _xp.size():
		if j >= _xp.size() or (i < notes.size() and TkcPos.cmp(notes[i].pos, _xp[j].pos) <= 0):
			out.append(notes[i])
			i += 1
		else:
			out.append(_xp[j])
			j += 1
	return out


## Only the patterns' notes, in time order (not to be changed).
func pattern_notes() -> Array:
	_ensure_xp()
	return _xp


func note_count() -> int:
	_ensure_xp()
	return notes.size() + _xp.size()


func _ensure_xp() -> void:
	if _xp_ok:
		return
	var err := TkcCheck.Err.new()
	err.lines = false
	var out: Array = []
	var beats := beats_table()
	for p in patterns:
		for at in p.uses:
			TkcCheck.expand_use(p, at, beats, out, 0, err)
	TkcPos.sort_by(out, "pos")
	_xp = out
	_xp_ok = true


## What the core makes of this chart, worked out here: the same fields in the same order of
## arithmetic (core/chart/chart_tkc_emit.c). `notes` in time order with t, end (0 without),
## has_end, bpm, scroll, measure, gogo, count; `measures` for bars 1 .. the last bar holding a
## note's start or a roll's end, or the `end` line's bar when that is later; end_s (the time after the last measure). Times are from bar 1
## (not the audio offset), as in the core; `offset_s` is the core's chart.offset_s.
func compile() -> Dictionary:
	var out := {"notes": [], "measures": [], "end_s": 0.0, "offset_s": 0.0 - float(offset) / float(rate),
		"bpm": tempos[0].bpm, "name": KIND_NAMES[KINDS.find(kind)], "level": level}
	var last: int = 1 if end_bar == null else end_bar
	for n in expanded():
		var has_end: bool = n.kind >= 4
		out.notes.append({"kind": n.kind, "t": chart_time(n.pos),
			"end": chart_time(n.end) if has_end else 0.0, "has_end": has_end,
			"bpm": bpm_at(n.pos), "scroll": scroll_at(n.pos), "measure": n.pos.x,
			"gogo": gogo_at(n.pos), "count": n.hits})
		last = maxi(last, n.pos.x)
		if has_end:
			last = maxi(last, n.end.x)
	for bar in range(1, last + 1):
		var p := Vector4i(bar, 0, 0, 1)
		out.measures.append({"m": bar, "t": chart_time(p), "bpm": bpm_at(p),
			"scroll": scroll_at(p), "gogo": gogo_at(p)})
	out.end_s = chart_time(Vector4i(last + 1, 0, 0, 1))
	return out


# ---------- the whole-doc check ----------

## "" when the doc is a chart the core would accept, else the first reason.
func validate() -> String:
	var err := TkcCheck.Err.new()
	err.lines = false
	err.kind_name = KIND_NAMES[maxi(KINDS.find(kind), 0)]
	for key in ["id", "title", "artist", "audio", "audio_sha256", "rate", "offset", "preview",
			"name", "kind", "level", "creator", "source"]:
		var why := header_why(key, get(key))
		if why != "":
			return why
	for e in extras:
		var why := extra_why(e)
		if why != "":
			return why
	return structure_why()


## The doc without its header: every list valid, then the checks of the whole chart (beats in
## their bars, timing lines apart, patterns expanded, notes apart).
func structure_why() -> String:
	var err := TkcCheck.Err.new()
	err.lines = false
	err.kind_name = KIND_NAMES[maxi(KINDS.find(kind), 0)]
	var why := _items_why()
	if why != "":
		return why
	var c := {"meters": meters, "tempos": tempos, "scrolls": scrolls, "barlines": barlines,
		"gogos": gogos, "notes": notes, "patterns": patterns, "uses": _all_uses(),
		"notes_open": true, "last_line": 0}
	TkcCheck.fix(c, err)
	return err.text if err.failed else ""


func _all_uses() -> Array:
	var uses: Array = []
	for p in patterns:
		for at in p.uses:
			uses.append({"name": p.name, "pos": at})
	return uses


func _pos_why(p: Vector4i, what: String) -> String:
	if not TkcPos.writable(p):
		return "%s: %s is not a position the file can write" % [what, TkcPos.text(p)]
	if p.y >= beats_in(p.x):
		return "%s: %s is past the end of bar %d (%d beats)" % [what, TkcPos.text(p), p.x, beats_in(p.x)]
	return ""


func _items_why() -> String:
	if tempos.size() > TkcCheck.TEMPO_CAP or scrolls.size() > TkcCheck.SCROLL_CAP \
			or barlines.size() > TkcCheck.BARLINE_CAP or gogos.size() > TkcCheck.GOGO_CAP \
			or sections.size() > TkcCheck.SECTION_CAP or patterns.size() > TkcCheck.PATTERN_CAP \
			or meters.size() > TkcPos.BAR_CAP - 1 or notes.size() > TkcCheck.NOTE_CAP:
		return "a list is over the core's caps"
	var cells := 0
	var uses := 0
	for t in tempos:
		var why := decimal_why(t.bpm, "tempo")
		if why != "" or norm_decimal(t.bpm) != t.bpm:
			return why if why != "" else "a tempo is not a decimal the file can write"
	for s in scrolls:
		var why := decimal_why(s.x, "scroll")
		if why != "" or norm_decimal(s.x) != s.x:
			return why if why != "" else "a scroll is not a decimal the file can write"
		if s.has("curve"):
			why = curve_why(s.curve)
			if why != "":
				return why
	for t in tempos:
		var why := _pos_in_range(t.pos)
		if why != "":
			return why
	for s in scrolls:
		var why := _pos_in_range(s.pos)
		if why != "":
			return why
	for m in meters:
		if m.bar < 1 or m.bar >= TkcPos.BAR_CAP or m.num < 1 or m.den < 1 \
				or m.num > TkcCheck.METER_MAX or m.den > TkcCheck.METER_MAX:
			return "meter %d %d/%d is not allowed" % [m.bar, m.num, m.den]
	if end_bar != null and not (end_bar is int and end_bar >= 1 and end_bar < TkcPos.BAR_CAP):
		return "end is a bar from 1 to %d" % (TkcPos.BAR_CAP - 1)
	if audio_samples != null and rate > 0:
		var dur := float(audio_samples) / float(rate)
		for n in notes:
			if time_of(n.pos) > dur:
				return "the note at %s is after the audio's end" % TkcPos.text(n.pos)
			if n.kind >= 4 and time_of(n.end) > dur:
				return "the roll at %s ends after the audio's end" % TkcPos.text(n.pos)
	for b in barlines:
		if b.pos.x < 1 or b.pos.x >= TkcPos.BAR_CAP or b.pos != Vector4i(b.pos.x, 0, 0, 1):
			return "a barline is on a bar start from 1 to 1023"
	for i in gogos.size():
		var g: Dictionary = gogos[i]
		if not TkcPos.writable(g.from) or not TkcPos.writable(g.to):
			return "a gogo has a position the file cannot write"
		if TkcPos.cmp(g.to, g.from) <= 0:
			return "gogo %s ends at or before it starts" % TkcPos.text(g.from)
		if i > 0 and TkcPos.cmp(gogos[i - 1].to, g.from) > 0:
			return "gogo %s overlaps another gogo" % TkcPos.text(g.from)
	for i in sections.size():
		var s: Dictionary = sections[i]
		if s.label == "" or word_form(s.label) == null:
			return "a section's label is empty or cannot be written"
		if s.from < 1 or s.to < s.from or s.to >= TkcPos.BAR_CAP:
			return "section %s: bars %d-%d are not a range of bars 1 to 1023" % [s.label, s.from, s.to]
		if i > 0 and sections[i - 1].to >= s.from:
			return "section %s overlaps another section" % s.label
	var seen := {}
	for p in patterns:
		if p.name == "" or word_form(p.name) == null or seen.has(p.name):
			return "pattern '%s' has no usable name, or its name is there twice" % p.name
		seen[p.name] = true
		var why := pattern_why(p)
		if why != "":
			return why
		cells += pattern_lines(p)
		uses += p.uses.size()
		for i in p.uses.size():
			if not TkcPos.writable(p.uses[i]):
				return "pattern %s is used at a position the file cannot write" % p.name
			if i > 0 and TkcPos.cmp(p.uses[i - 1], p.uses[i]) >= 0:
				return "the uses of pattern %s are not in order" % p.name
	if cells > TkcCheck.CELL_CAP or uses > TkcCheck.USE_CAP:
		return "the patterns are over the core's caps"
	for i in notes.size():
		var n: Dictionary = notes[i]
		var why := _note_shape_why(n)
		if why != "":
			return why
	return ""


## Is the pattern well formed on its own (not whether its uses fit)?
static func pattern_why(p: Dictionary) -> String:
	if not p.grid is int or not p.cells is String or not p.notes is Array:
		return "pattern %s is not {name, grid, cells, notes, uses}" % p.name
	if p.grid != 0:
		if not p.grid in TkcPos.SNAPS or p.cells == "" or not _cells_ok(p.cells):
			return "pattern %s has a bad grid or cells" % p.name
		if not _same(p.notes, TkcBlock.from_cells(p.grid, p.cells)):
			return "pattern %s: its notes are not what its cells say" % p.name
		return ""
	if p.cells != "":
		return "pattern %s is a block: it has no cells" % p.name
	if p.notes.is_empty():
		return "pattern %s has no notes" % p.name
	var why := TkcBlock.notes_why(p.notes)
	return "" if why == "" else "pattern %s: %s" % [p.name, why]


## What the pattern counts for in the cap on pattern cells (the core's CELL_CAP): a short form's
## cells (rests too), a block's note lines.
static func pattern_lines(p: Dictionary) -> int:
	return p.cells.length() if p.grid != 0 else p.notes.size()


## A pattern as the doc keeps it. `grid` > 0: the short form with `cells`, `notes` worked out;
## `grid` 0: a block of `notes` (TkcBlock; sorted here).
static func make_pattern(pname: String, grid: int, cells: String, notes: Array, uses := []) -> Dictionary:
	if grid > 0:
		return {"name": pname, "grid": grid, "cells": cells, "notes": TkcBlock.from_cells(grid, cells),
			"uses": uses}
	return {"name": pname, "grid": 0, "cells": "", "notes": TkcBlock.sorted(notes), "uses": uses}


## The pattern named `pname`, or null.
func pattern_named(pname: String) -> Variant:
	var i := _pattern_index(pname)
	return null if i < 0 else patterns[i]


## The pattern note at a position: {src, at} (the pattern and the use's position), or null.
func use_at_note(p: Vector4i) -> Variant:
	_ensure_xp()
	var j := TkcPos.lower_bound(_xp, "pos", p)
	if j < _xp.size() and TkcPos.cmp(_xp[j].pos, p) == 0:
		return {"src": _xp[j].src, "at": _xp[j].at}
	return null


func _pattern_index(pname: String) -> int:
	for i in patterns.size():
		if patterns[i].name == pname:
			return i
	return -1


func _pos_in_range(p: Vector4i) -> String:
	if not TkcPos.writable(p):
		return "%s is not a position the file can write" % TkcPos.text(p)
	return ""


static func _cells_ok(cells: String) -> bool:
	for i in cells.length():
		if CELLS.find(cells[i]) < 0:
			return false
	return true


## Is the note well formed on its own (not whether it fits among the others)?
func _note_shape_why(n: Dictionary) -> String:
	if not n.kind is int or n.kind < 0 or n.kind > 6:
		return "a note's kind is 0 to 6"
	var why := _pos_why(n.pos, "note")
	if why != "":
		return why
	if n.kind < 4:
		return "" if n.end == TkcPos.NONE and n.hits == 0 else "a hit has no end or hits"
	why = _pos_why(n.end, "end of the roll at %s" % TkcPos.text(n.pos))
	if why != "":
		return why
	if TkcPos.cmp(n.end, n.pos) <= 0:
		return "the roll at %s ends at or before it starts" % TkcPos.text(n.pos)
	if n.kind == 6:
		if n.hits < 1 or n.hits > HITS_MAX:
			return "a balloon takes 1 to 4294967295 hits"
	elif n.hits != 0:
		return "only a balloon has hits"
	return ""


# ---------- copy, compare ----------

func clone() -> TkcDoc:
	var d := TkcDoc.new()
	for key in ["id", "title", "artist", "audio", "audio_sha256", "rate", "offset", "preview",
			"name", "kind", "level", "creator", "source"]:
		d.set(key, get(key))
	d.extras = extras.duplicate(true)
	d.end_bar = end_bar
	d.audio_samples = audio_samples
	for key in ["tempos", "meters", "scrolls", "gogos", "barlines", "sections", "patterns", "notes"]:
		d.set(key, (get(key) as Array).duplicate(true))
	return d


## Same chart, field for field.
func equals(o: TkcDoc) -> bool:
	for key in ["id", "title", "artist", "audio", "audio_sha256", "rate", "offset", "preview",
			"name", "kind", "level", "creator", "source", "extras", "tempos", "meters", "scrolls",
			"gogos", "barlines", "end_bar", "sections", "patterns", "notes"]:
		if not _same(get(key), o.get(key)):
			return false
	return true


## The first field that differs, or "" (for a failing probe to say where).
func diff(o: TkcDoc) -> String:
	for key in ["id", "title", "artist", "audio", "audio_sha256", "rate", "offset", "preview",
			"name", "kind", "level", "creator", "source", "extras", "tempos", "meters", "scrolls",
			"gogos", "barlines", "end_bar", "sections", "patterns", "notes"]:
		if not _same(get(key), o.get(key)):
			return key
	return ""


static func _same(a: Variant, b: Variant) -> bool:
	if a is Array and b is Array:
		if a.size() != b.size():
			return false
		for i in a.size():
			if not _same(a[i], b[i]):
				return false
		return true
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size():
			return false
		for k in a:
			if not b.has(k) or not _same(a[k], b[k]):
				return false
		return true
	return typeof(a) == typeof(b) and a == b
