class_name MakerGrid
extends RefCounted
## Where things are on the maker's canvas: rows of 8 bars, and the time <-> place maths behind them.
## Pure numbers, no drawing, so a probe can check them.
##
## A row is up to 8 bars left to right, and a section always starts a new row: inside a section the
## rows are 8 bars and a section that is not a multiple of 8 ends with a short row; bars outside
## sections group by 8 from the end of the last section. Bar widths follow the meter (a 6/8 bar is 3
## quarter notes long, a 4/4 bar 4), and every row has the same scale, so a short row is drawn as
## long as its bars and the bar columns line up from row to row. Places are floats of quarter notes
## counted from the start of bar 1 (`q`); a `col` is a place inside a row, quarter notes from its
## first bar.
##
## These are display numbers (doubles). What a click *means* stays exact: `snap_at` hands the time to
## TkcDoc.snap_pos, which answers an exact position.

const ROW_BARS := 8  ## the most bars a row holds
const MIN_SPAN := 32.0  ## quarter notes: eight 4/4 bars, what the screen's width is at least

var doc: TkcDoc
var audio_len := 0.0  ## seconds of audio: the canvas has rows up to the one that holds its end
var nrows := 1
var fit_q := MIN_SPAN  ## the widest row in quarter notes (at least MIN_SPAN): what one screen is at zoom 1
var bar_q := PackedFloat64Array()  ## [bar] quarter notes from bar 1's start, bars 1 .. BAR_CAP
var bar_den := PackedInt32Array()  ## [bar] the bar's beat is a 1/den note
var _row_first := PackedInt32Array()  ## [row] its first bar
var _row_n := PackedInt32Array()  ## [row] how many bars it holds
var _bar_row := PackedInt32Array()  ## [bar] the row that holds it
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
	_build_rows(last)
	return true


# ---------- places and times ----------

func beats(bar: int) -> int:
	return _beats[clampi(bar, 1, TkcPos.BAR_CAP - 1)]


## quarter notes from bar 1 of an exact position
func q_of_pos(p: Vector4i) -> float:
	var bar := clampi(p.x, 1, TkcPos.BAR_CAP)
	return bar_q[bar] + (float(p.y) + float(p.z) / float(p.w)) * 4.0 / float(bar_den[bar])


## The chart's own seconds at a place (from bar 1, no offset): the tempo map alone, so a value worked
## out while the offset is being dragged does not go stale when the grid's offset lags a frame.
func chart_s(q: float) -> float:
	var i := _seg_at_q(q)
	return _seg_t[i] + (q - _seg_q[i]) * 60.0 / doc.tempos[i].bpm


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

## The rows that hold bars 1..last: a section's first bar and the bar after its last each start a row.
func _build_rows(last: int) -> void:
	var breaks := {}
	for sec in doc.sections:
		breaks[sec.from] = true
		breaks[sec.to + 1] = true
	_row_first.clear()
	_row_n.clear()
	_bar_row.resize(TkcPos.BAR_CAP + 1)
	var cur := 1
	last = clampi(last, 1, TkcPos.BAR_CAP - 1)
	while cur <= last:
		var n := ROW_BARS
		for k in range(1, ROW_BARS):
			if breaks.has(cur + k):
				n = k
				break
		n = mini(n, TkcPos.BAR_CAP - cur)
		_row_first.append(cur)
		_row_n.append(n)
		cur += n
	nrows = _row_first.size()
	_bar_row.fill(nrows - 1)
	fit_q = MIN_SPAN
	for r in nrows:
		for b in range(_row_first[r], _row_first[r] + _row_n[r]):
			_bar_row[b] = r
		fit_q = maxf(fit_q, row_span(r))


func row_first_bar(r: int) -> int:
	return _row_first[clampi(r, 0, nrows - 1)]


func row_bars(r: int) -> int:
	return _row_n[clampi(r, 0, nrows - 1)]


func row_last_bar(r: int) -> int:
	return row_first_bar(r) + row_bars(r) - 1


## the row that holds a bar (the last row for a bar past them)
func row_of_bar(bar: int) -> int:
	return _bar_row[clampi(bar, 1, TkcPos.BAR_CAP)]


func row_q0(r: int) -> float:
	return bar_q[row_first_bar(r)]


## the quarter notes the row's bars are long
func row_span(r: int) -> float:
	return bar_q[row_first_bar(r) + row_bars(r)] - bar_q[row_first_bar(r)]


## a place in quarter notes from the row's first bar
func col_of_q(q: float, r: int) -> float:
	return q - row_q0(r)


func col_of_pos(p: Vector4i, r: int) -> float:
	return q_of_pos(p) - row_q0(r)


## where a time is drawn: x = the row (an int, clamped to the canvas), y = its column (quarter notes
## from the row's first bar). Before bar 1 it is the start of row 0.
func locate(t: float) -> Vector2:
	var q := q_of_t(t)
	if q <= 0.0:
		return Vector2(0.0, 0.0)
	var r := clampi(row_of_bar(bar_of_q(q)), 0, nrows - 1)
	return Vector2(float(r), clampf(col_of_q(q, r), 0.0, row_span(r)))


## The exact position nearest to a place in a row (col: quarter notes from its first bar). The row's
## right end (the next row's first bar) is the furthest it goes.
func snap_at(r: int, col: float, snap: int) -> Vector4i:
	var q := row_q0(r) + clampf(col, 0.0, row_span(r))
	var p := doc.snap_pos(t_of_q(q), snap)
	var last := row_last_bar(r)
	if TkcPos.is_none(p) or p.x > last:
		return Vector4i(last + 1, 0, 0, 1)
	if p.x < row_first_bar(r):
		return Vector4i(row_first_bar(r), 0, 0, 1)
	return p
