class_name MakerGrid
extends RefCounted
## Where things are on the maker's canvas: rows of 8 bars, and the time <-> place maths behind them.
## Pure numbers, no drawing, so a probe can check them.
##
## A row is 8 bars left to right. Bar widths follow the meter (a 6/8 bar is 3 quarter notes long, a
## 4/4 bar 4): a row spans `row_span(r)` quarter notes, at least 32 (eight 4/4 bars), so a row of
## shorter bars ends early and a row of longer bars is squeezed to fit. Places are floats of
## quarter notes counted from the start of bar 1 (`q`); `frac` is a place inside a row, 0..1.
##
## These are display numbers (doubles). What a click *means* stays exact: `snap_at` hands the time to
## TkcDoc.snap_pos, which answers an exact position.

const ROW_BARS := 8
const MIN_SPAN := 32.0  ## quarter notes: a row of eight 4/4 bars

var doc: TkcDoc
var audio_len := 0.0  ## seconds of audio: the canvas has rows up to the one that holds its end
var nrows := 1
var bar_q := PackedFloat64Array()  ## [bar] quarter notes from bar 1's start, bars 1 .. BAR_CAP
var bar_den := PackedInt32Array()  ## [bar] the bar's beat is a 1/den note
var _beats := PackedInt32Array()
var _seg_q := PackedFloat64Array()  ## each tempo line's place in quarter notes
var _seg_t := PackedFloat64Array()  ## and its time in chart seconds (from bar 1)
var _rev := -1
var _offset := 0
var _rate := 48000


func _init(d: TkcDoc, length: float) -> void:
	doc = d
	audio_len = length
	sync()


## Builds the tables again when the doc has changed. True when it did.
func sync() -> bool:
	if doc.revision == _rev:
		return false
	_rev = doc.revision
	_offset = doc.offset
	_rate = doc.rate
	_beats = doc.beats_table()
	bar_q.resize(TkcPos.BAR_CAP + 1)
	bar_den.resize(TkcPos.BAR_CAP + 1)
	var q := 0.0
	var mi := 0
	var den := 4
	for bar in range(1, TkcPos.BAR_CAP):
		while mi < doc.meters.size() and doc.meters[mi].bar <= bar:
			den = doc.meters[mi].den
			mi += 1
		bar_den[bar] = den
		bar_q[bar] = q
		q += float(_beats[bar]) * 4.0 / float(den)
	bar_den[TkcPos.BAR_CAP] = den
	bar_q[TkcPos.BAR_CAP] = q
	_seg_q.clear()
	_seg_t.clear()
	for i in doc.tempos.size():
		var qi := q_of_pos(doc.tempos[i].pos)
		_seg_q.append(qi)
		_seg_t.append(0.0 if i == 0 else _seg_t[i - 1] + (qi - _seg_q[i - 1]) * 60.0 / doc.tempos[i - 1].bpm)
	var last := maxi(doc.last_bar(), bar_of_q(q_of_t(audio_len)))
	nrows = clampi((last + ROW_BARS - 1) / ROW_BARS, 1, (TkcPos.BAR_CAP - 1 + ROW_BARS - 1) / ROW_BARS)
	return true


# ---------- places and times ----------

func beats(bar: int) -> int:
	return _beats[clampi(bar, 1, TkcPos.BAR_CAP - 1)]


## quarter notes from bar 1 of an exact position
func q_of_pos(p: Vector4i) -> float:
	var bar := clampi(p.x, 1, TkcPos.BAR_CAP)
	return bar_q[bar] + (float(p.y) + float(p.z) / float(p.w)) * 4.0 / float(bar_den[bar])


## the audio time (seconds) of a place; before bar 1 it runs on at the first tempo
func t_of_q(q: float) -> float:
	var i := _seg_at_q(q)
	return float(_offset) / float(_rate) + _seg_t[i] + (q - _seg_q[i]) * 60.0 / doc.tempos[i].bpm


func q_of_t(t: float) -> float:
	var s := t - float(_offset) / float(_rate)
	var lo := 0
	var hi := _seg_t.size()
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if _seg_t[mid] <= s:
			lo = mid
		else:
			hi = mid
	return _seg_q[lo] + (s - _seg_t[lo]) * doc.tempos[lo].bpm / 60.0


func _seg_at_q(q: float) -> int:
	var lo := 0
	var hi := _seg_q.size()
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if _seg_q[mid] <= q:
			lo = mid
		else:
			hi = mid
	return lo


## the bar a place falls in (bar 1 for anything before it)
func bar_of_q(q: float) -> int:
	if q <= 0.0:
		return 1
	var a := 1
	var b := TkcPos.BAR_CAP
	while b - a > 1:
		var mid := (a + b) >> 1
		if bar_q[mid] <= q:
			a = mid
		else:
			b = mid
	return a


## the bar and beat (both from 0) a time falls in, for the clock's readout: [bar, beat]
func bar_beat_of_t(t: float) -> Vector2i:
	var q := q_of_t(t)
	if q < 0.0:
		return Vector2i(0, 0)
	var bar := bar_of_q(q)
	var beat := int((q - bar_q[bar]) / (4.0 / float(bar_den[bar])))
	return Vector2i(bar, clampi(beat, 0, beats(bar) - 1))


# ---------- rows ----------

static func row_first_bar(r: int) -> int:
	return r * ROW_BARS + 1


static func row_of_bar(bar: int) -> int:
	return maxi(bar - 1, 0) / ROW_BARS


func row_q0(r: int) -> float:
	return bar_q[mini(row_first_bar(r), TkcPos.BAR_CAP)]


## the quarter notes the row's width stands for
func row_span(r: int) -> float:
	var end_q := bar_q[mini(row_first_bar(r) + ROW_BARS, TkcPos.BAR_CAP)]
	return maxf(MIN_SPAN, end_q - row_q0(r))


func frac_of_q(q: float, r: int) -> float:
	return (q - row_q0(r)) / row_span(r)


func q_at_frac(r: int, f: float) -> float:
	return row_q0(r) + f * row_span(r)


## where a time is drawn: x = the row (an int, clamped to the canvas), y = how far along it, 0..1.
## Before bar 1 it is the start of row 0.
func locate(t: float) -> Vector2:
	var q := q_of_t(t)
	if q <= 0.0:
		return Vector2(0.0, 0.0)
	var r := clampi(row_of_bar(bar_of_q(q)), 0, nrows - 1)
	return Vector2(float(r), clampf(frac_of_q(q, r), 0.0, 1.0))


## The exact position nearest to a place in a row, at a snap (1/n of a beat). The row's right
## end (the next row's first bar) is the furthest it goes.
func snap_at(r: int, f: float, snap: int) -> Vector4i:
	var t := t_of_q(q_at_frac(r, clampf(f, 0.0, 1.0)))
	var p := doc.snap_pos(t, snap)
	if TkcPos.is_none(p):
		return Vector4i(row_first_bar(r) + ROW_BARS, 0, 0, 1)
	var last := row_first_bar(r) + ROW_BARS - 1
	if p.x > last:
		return Vector4i(last + 1, 0, 0, 1)
	return p
