class_name MakerWave
extends RefCounted
## Whole-song audio for the maker's TIMING mode: one TaikoAudio (the bridge's decoder), opened off the
## frame on a WorkerThreadPool task ("decoding..." until it answers), and the drawing of it —
## the waveform in every row's lane (peaks() at the zoom's level; one DOT per sample when the lane
## spans fewer than ~3 samples a pixel, with a sample ruler), and the HEAD ROW above row 1 (the audio
## from 0 to bar 1, the silence before the song when the offset is negative, bar 1's line and its
## handle, the onsets, and the hit a wrong offset leaves behind).
##
##   wave.open(path)         start decoding; poll wave.state in update() every frame
##   wave.close()            free the song (the maker is left, or another chart opens)
##   wave.paint_lane(...)    a row's lane background (MakerBody calls it)
##   wave.paint_head(...)    the head row (MakerCanvas calls it)
##   wave.nearest_onset(s, w) the onset nearest a sample, within w samples (-1 for none)
##
## Times: a position's audio time is the grid's t_of_q (the core's convention: a note's audio time is
## its chart time plus offset/rate; a .tkc's bar 1 sits at sample `offset`). Samples are TaikoAudio's.
## The four TIMING helpers (worker-2's pieces) are wired here when their files land: SNAP
## (maker_snap.gd, used by nearest_onset), and the screen's drift/suggest places read this object.

const MIN_SAMPLES := 120.0  ## the wheel's deepest zoom shows about this many samples across the lane
const DOT_LEVEL := 3.0  ## fewer samples per pixel than this and the waveform is one dot per sample
const DOT_PX := 3.0  ## px between the dots when the lane holds more samples than that: spacing them
##                     further apart draws the same curve for less (a row at a huge tempo does)
const RULER_UNDER := 12000.0  ## a window narrower than this many samples gets the sample ruler

var audio = null  ## the TaikoAudio instance while one is open
var state := "none"  ## "none" | "decoding" | "ready" | "error"
var why := ""  ## why the last open failed
var path := ""  ## the file being decoded (absolute)
var rate := 48000  ## the file's own rate (samples a second)
var length := 0  ## mono samples
var peak := 1.0  ## the loudest sample of the whole song, for the drawing's scale
var onsets := PackedInt64Array()  ## hit positions, samples
var head_tag := Rect2()  ## the head row's BAR 1 tag as last drawn (the probe reads it)
var hold_offset := -1  ## during a bar 1 drag: draw with this offset (samples), frozen
var decodes := 0  ## opens finished (the probe counts them)
var clips := 0  ## peaks()/samples() calls the drawing made (the probe counts them)

var _job := -1  ## the decode task
var _ok := false  ## what the task's open() answered
var _top := -1  ## the highest pyramid level with a pair to give (probed at open)
var _snap = null  ## worker-2's maker_snap.gd, when it is there


## Start decoding `p`. The same file already open is left alone; another song is freed first.
func open(p: String) -> void:
	if p == path and (state == "ready" or state == "decoding"):
		return
	close()
	path = p
	state = "decoding"
	why = ""
	if p == "" or not FileAccess.file_exists(p):
		state = "error"
		why = "%s is not there" % p.get_file()
		return
	audio = ClassDB.instantiate("TaikoAudio")
	if audio == null:
		state = "error"
		why = "the bridge has no TaikoAudio"
		return
	# the contract's A1: open() touches no Godot object once it has its String, so it runs off the frame
	_job = WorkerThreadPool.add_task(_decode, false, "TIMING audio decode")


func _decode() -> void:
	_ok = audio.open(path)


## Free the song (one alive at a time). A decode still running is waited for, never abandoned.
func close() -> void:
	if _job >= 0:
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1
	audio = null
	state = "none"
	why = ""
	path = ""
	length = 0
	rate = 48000
	peak = 1.0
	onsets = PackedInt64Array()
	_top = -1
	hold_offset = -1


## Once a frame: is the decode done? True the frame it lands on ready.
func update() -> bool:
	if state != "decoding" or _job < 0:
		return false
	if not WorkerThreadPool.is_task_completed(_job):
		return false
	WorkerThreadPool.wait_for_task_completion(_job)
	_job = -1
	if not _ok:
		state = "error"
		why = str(audio.error()) if audio != null else "the decode failed"
		return true
	rate = maxi(int(audio.rate()), 1)
	length = int(audio.length())
	onsets = audio.onsets()
	_probe_top()
	decodes += 1
	state = "ready"
	_snap = helper("res://scripts/maker/maker_snap.gd")
	return true


func ready() -> bool:
	return state == "ready" and audio != null


## The highest pyramid level that answers, and the song's loudest sample (level `_top` is one pair
## covering the whole song: its max is the peak).
func _probe_top() -> void:
	_top = -1
	peak = 1.0
	for l in range(48, -1, -1):
		var p: PackedFloat32Array = audio.peaks(l, 0, 1)
		if p.size() < 2:
			continue
		_top = l
		peak = maxf(maxf(absf(p[0]), absf(p[1])), 0.02)
		return


## A helper script of worker-2's, if it has landed (TIMING's pieces are separate files).
static func helper(p: String):
	if not ResourceLoader.exists(p):
		return null
	return load(p)


# ---------- time and samples ----------

## The audio time (seconds from the song's start) of a place: the chart's seconds plus the offset.
## `off` overrides the chart's own offset (a bar 1 drag draws the audio frozen at the offset it
## started from).
static func sample_at_q(g: MakerGrid, q: float, off := -1) -> float:
	var o: int = g.doc.offset if off < 0 else off
	return (g.chart_s(q) + float(o) / float(g.doc.rate)) * float(g.doc.rate)


## The offset in samples a place's audio sits at (for a bar 1 drag: the sample under the pointer).
func sample_of_time(t: float) -> int:
	return int(round(t * float(rate)))


func time_of_sample(s: float) -> float:
	return s / float(rate)


## The onset nearest `sample`, within `window` samples; -1 when there is none. worker-2's SNAP
## (maker_snap.gd) answers when it is there; the bridge's onsets are the fallback.
func nearest_onset(sample: float, window: float) -> int:
	if _snap != null and _snap.has_method("nearest"):
		var r: Variant = _snap.call("nearest", onsets, int(sample), int(window))
		if r != null:
			return int(r)
	if onsets.is_empty():
		return -1
	var lo := 0
	var hi := onsets.size()
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if float(onsets[mid]) <= sample:
			lo = mid
		else:
			hi = mid
	var best := -1.0
	var bd := window
	for k in [lo - 1, lo, lo + 1]:
		if k < 0 or k >= onsets.size():
			continue
		var d := absf(float(onsets[k]) - sample)
		if d <= bd:
			bd = d
			best = float(onsets[k])
	return int(best)


## The onset nearest `sample` but at or before it, within `window` samples: the hit a bar 1 that
## sits too late has left behind, which is what the head row marks. -1 for none.
func nearest_onset_before(sample: float, window: float) -> int:
	if onsets.is_empty():
		return -1
	var lo := 0
	var hi := onsets.size()
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if float(onsets[mid]) <= sample:
			lo = mid
		else:
			hi = mid
	if float(onsets[lo]) > sample:
		return -1
	if sample - float(onsets[lo]) <= window:
		return int(onsets[lo])
	if lo > 0 and sample - float(onsets[lo - 1]) <= window:
		return int(onsets[lo - 1])
	return -1


## How many samples one pixel covers, at a place (the zoom's depth, from the chart's own tempo).
func samples_per_px(g: MakerGrid, q: float, px_q: float) -> float:
	var a := sample_at_q(g, q)
	var b := sample_at_q(g, q + 1.0 / maxf(px_q, 1e-9))
	return absf(b - a)


# ---------- the lane ----------

## A row's lane background: the waveform of the audio the row's bars cover, in the body's
## coordinates (`w` px wide, the lane between `top` and `bot`), on the row's own x scale (the
## canvas's bx_of_q: musical length in the other modes, time in TIMING). Nothing when no song is
## open.
func paint_lane(ci: CanvasItem, cv: MakerCanvas, r: int, w: float, top: float, bot: float) -> void:
	if state == "decoding":
		UI.text(ci, "DECODING… %s" % path.get_file(), Vector2(8.0, (top + bot) * 0.5 + 4.0), UI.SMALL,
			Color(Palette.PRINT_GREY, 0.8), UI.CAPS)
		return
	if not ready():
		return
	# the visible part of the lane, in the body's own x (the body starts at column q0)
	var x0 := maxf(cv.pan_q * cv.px_q - MakerCanvas.MARGIN, 0.0)
	var x1 := minf(x0 + (cv.size.x - cv.gutter) + MakerCanvas.MARGIN, w)
	if x1 <= x0:
		return
	var q0 := cv.grid.row_q0(r)
	var fwd := func(q: float) -> float: return cv.bx_of_q(q, r)
	var inv := func(x: float) -> float: return q0 + cv.col_of_bx(x, r)
	paint_span(ci, cv.grid, fwd, inv, x0, x1, top, bot, hold_offset, true)


## The waveform between x `x0` and `x1`, drawn over `[top, bot]`. `fwd` maps a place (quarter notes
## from bar 1) to x and `inv` is its inverse: the row's own scale (the musical modes stretch the
## quarters, TIMING the time — the waveform's own axis), the head row's window, or bar 1's. `off`
## overrides the chart's offset (a drag freezes it); `ruler` draws the sample numbers under it when
## the window is narrow enough to name samples.
func paint_span(ci: CanvasItem, g: MakerGrid, fwd: Callable, inv: Callable, x0: float, x1: float,
		top: float, bot: float, off := -1, ruler := false) -> void:
	if not ready():
		return
	var paper := Palette.PRINT_PAPER
	var mid := (top + bot) * 0.5
	var hs := (bot - top) * 0.46 / maxf(peak, 0.02)
	var npx := maxi(int(ceil(x1 - x0)), 1)
	var sa := sample_at_q(g, float(inv.call(x0)), off)
	var sb := sample_at_q(g, float(inv.call(x1)), off)
	var s_first := maxf(minf(sa, sb), 0.0)
	var s_last := maxf(maxf(sa, sb), 0.0)
	var spp := absf(sb - sa) / float(npx)
	# 1. one dot per sample, joined, when the lane spans only a few samples a pixel
	if absf(sb - sa) < RULER_UNDER:
		_dots(ci, g, fwd, inv, x0, x1, mid, hs, off)
	else:
		_columns(ci, g, inv, x0, x1, mid, hs, spp, s_first, s_last, off)
	if ruler and absf(sb - sa) < RULER_UNDER:
		_ruler(ci, g, fwd, inv, x0, x1, bot, off, paper)
	# 2. the lane's ends: where the audio starts, and where it stops
	var s_end := float(length)
	if s_first > 0.0 and s_first < s_end:
		var xx := _x_of_sample(g, fwd, s_first, off)
		if xx >= x0 - 1.0 and xx <= x1 + 1.0:
			ci.draw_line(Vector2(xx, top), Vector2(xx, bot), Color(paper, 0.45), 1.0)
	if s_last >= s_end - 1.0:
		var xe := _x_of_sample(g, fwd, s_end, off)
		if xe >= x0 - 2.0 and xe <= x1 + 2.0:
			var from_x := maxf(xe, x0)
			ci.draw_rect(Rect2(from_x, top, maxf(x1 - from_x, 0.0), bot - top), Color(0, 0, 0, 0.35))


## min/max pairs per pixel column: one peaks() call for the visible range, at the level the zoom
## needs (a pair is about a pixel).
func _columns(ci: CanvasItem, g: MakerGrid, inv: Callable, x0: float, x1: float,
		mid: float, hs: float, spp: float, s_first: float, s_last: float, off: int) -> void:
	var level := clampi(int(floor(log(maxf(spp, 1.0)) / log(2.0))) - 1, 0, maxi(_top, 0))
	var pairs := PackedFloat32Array()
	var pair_len := 0.0
	var from_pair := 0
	for tries in 4:
		pair_len = pow(2.0, float(level + 1))
		from_pair = maxi(int(floor(s_first / pair_len)) - 1, 0)
		var count := int(ceil((s_last - s_first) / pair_len)) + 3
		clips += 1
		pairs = audio.peaks(level, from_pair, mini(count, 400000))
		if pairs.size() >= 2:
			break
		if level == 0:
			return
		level -= 1
	var paper := Palette.PRINT_PAPER
	var col := Color(paper, 0.55)
	var np := pairs.size() / 2
	var npx := maxi(int(ceil(x1 - x0)), 1)
	for i in npx:
		var x := x0 + float(i)
		var sa := sample_at_q(g, float(inv.call(x)), off)
		var sb := sample_at_q(g, float(inv.call(x + 1.0)), off)
		if sb <= 0.0 or sa >= float(length):
			continue
		sa = maxf(sa, 0.0)
		sb = minf(sb, float(length))
		var p0 := int(floor(sa / pair_len)) - from_pair
		var p1 := int(ceil(sb / pair_len)) - from_pair
		if p1 <= p0:
			p1 = p0 + 1
		if p0 < 0 or p0 >= np:
			continue
		p1 = mini(p1, np)
		var lo := 0.0
		var hi := 0.0
		for k in range(p0, p1):
			lo = minf(lo, pairs[k * 2])
			hi = maxf(hi, pairs[k * 2 + 1])
		if hi - lo < 0.002:
			ci.draw_line(Vector2(x, mid), Vector2(x, mid), col, 1.0)
		else:
			ci.draw_line(Vector2(x, mid - hi * hs), Vector2(x, mid - lo * hs), col, 1.0)


## The exact samples, one dot each, joined: what the deepest zoom shows. Never more than one point
## per pixel and one dot per DOT_PX px: a lane whose window spans more samples than it has pixels
## draws the same curve with fewer points (a very high tempo makes a row's 8 bars a fraction of a
## second, and one dot per sample there is hundreds of circles a frame for a line already solid).
func _dots(ci: CanvasItem, g: MakerGrid, fwd: Callable, inv: Callable, x0: float, x1: float,
		mid: float, hs: float, off: int) -> void:
	var sa := sample_at_q(g, float(inv.call(x0)), off)
	var sb := sample_at_q(g, float(inv.call(x1)), off)
	if sb < 0.0 or sa > float(length):
		return
	var from := maxi(int(floor(minf(sa, sb))) - 1, 0)
	var to := mini(int(ceil(maxf(sa, sb))) + 1, length)
	if to <= from:
		return
	var per_px := float(to - from) / maxf(x1 - x0, 1.0)
	var stride := maxi(int(ceil(per_px)), 1)
	# a dot where the samples are themselves at least DOT_PX apart; closer than that the joined line
	# is already solid, and the dots would be paint spent on nothing (a row at a huge tempo)
	var dots := per_px <= 1.0 / DOT_PX
	clips += 1
	var s = audio.samples(from, to - from)
	var paper := Palette.PRINT_PAPER
	var pts := PackedVector2Array()
	for i in range(0, s.size(), stride):
		var x := _x_of_sample(g, fwd, float(from + i), off)
		if x < x0 - 2.0 or x > x1 + 2.0:
			continue
		pts.append(Vector2(x, mid - float(s[i]) * hs))
	if pts.size() >= 2:
		ci.draw_polyline(pts, Color(paper, 0.75), 1.2, true)
	if not dots:
		return
	for p in pts:
		ci.draw_circle(p, 1.6, paper, true, -1.0, true)


## A number every so many samples under the lane, and a tick at each.
func _ruler(ci: CanvasItem, g: MakerGrid, fwd: Callable, inv: Callable, x0: float, x1: float,
		bot: float, off: int, paper: Color) -> void:
	var sa := sample_at_q(g, float(inv.call(x0)), off)
	var sb := sample_at_q(g, float(inv.call(x1)), off)
	var span := absf(sb - sa)
	if span < 1.0:
		return
	# the step: 1, 2, 5 x a power of ten, so the numbers are at least 95 px apart
	var want := span / maxf((x1 - x0) / 95.0, 1.0)
	var step := 1.0
	var p := 1.0
	while step < want:
		for m in [1.0, 2.0, 5.0]:
			step = m * p
			if step >= want:
				break
		p *= 10.0
	var s := ceilf(minf(sa, sb) / step) * step
	var guard := 0
	while s <= maxf(sa, sb) and guard < 400:
		guard += 1
		var x := _x_of_sample(g, fwd, s, off)
		if x >= x0 - 1.0 and x <= x1 + 1.0:
			ci.draw_line(Vector2(x, bot - 7.0), Vector2(x, bot), Color(paper, 0.5), 1.0)
			var label := UI.grouped(int(s))
			ci.draw_rect(Rect2(x + 2.0, bot - 15.0, UI.tw(label, 9, UI.NUM) + 4.0, 11.0), Color(Palette.PRINT_INK, 0.75))
			UI.text(ci, label, Vector2(x + 4.0, bot - 6.0), 9, Color(paper, 0.85), UI.NUM)
		s += step


## the body x of a sample on a span's mapping (`fwd`): its chart time through q_of_t
func _x_of_sample(g: MakerGrid, fwd: Callable, s: float, off: int) -> float:
	var o: int = g.doc.offset if off < 0 else off
	var t := s / float(g.doc.rate) - float(o) / float(g.doc.rate)  # chart seconds
	var q := g.q_of_t(t + float(g.doc.offset) / float(g.doc.rate))
	return float(fwd.call(q))


# ---------- the head row ----------

## The head row above row 1 (the canvas draws it on its layer, in canvas coordinates): the lane from
## bar 1 back one row's worth of bars, the audio there, the silence before the song, bar 1's line and
## handle, the onsets and the hit the chart's first note misses.
## `off`: the offset to draw with (-1: the chart's). `ghost`: a bar 1 line being dragged, at x.
func paint_head(ci: CanvasItem, cv: MakerCanvas, top: float, bot: float, off := -1, ghost := NAN) -> void:
	if state == "decoding":
		UI.text(ci, "DECODING THE SONG… %s" % path.get_file(), Vector2(cv.gutter + 10.0, top + (bot - top) * 0.5 + 4.0),
			UI.SMALL, Color(Palette.PRINT_GREY, 0.9), UI.CAPS)
		return
	if not ready():
		return
	var g := cv.grid
	var paper := Palette.PRINT_PAPER
	var ink := Palette.PRINT_INK
	var grey := Palette.PRINT_GREY
	var o: int = g.doc.offset if off < 0 else off
	# the head row is its own window: column 0 (bar 1) is the lane's right end, and the lane reaches
	# back a row's worth of bars to the left. Its scale is the canvas's reference (px_q); before bar 1
	# there is one tempo, so that is time-linear too.
	var bx0 := cv.head_right()
	var pxh := cv.px_q
	var fwd := func(q: float) -> float: return bx0 + q * pxh
	var inv := func(x: float) -> float: return (x - bx0) / pxh
	var xb := bx0  # bar 1's line
	var x0 := maxf(bx0 - MakerCanvas.HEAD_SPAN * pxh, cv.gutter + MakerCanvas.MARGIN)
	var x1 := minf(xb, cv.size.x)
	# 1. the lane's plate, and its dark face
	ci.draw_rect(Rect2(cv.gutter + MakerCanvas.MARGIN - 16.0, top, maxf(x1 - cv.gutter, 8.0) + 24.0, bot - top),
		Color(Palette.PRINT_PLATE, 0.55))
	ci.draw_rect(Rect2(cv.gutter + MakerCanvas.MARGIN, top + 3.0, maxf(x1 - cv.gutter - MakerCanvas.MARGIN, 1.0), bot - top - 6.0),
		Color(ink, 0.35))
	if x1 <= x0:
		return
	# 2. the audio before bar 1, and the silence before the song
	var before := sample_at_q(g, 0.0, o)  # the sample bar 1 sits at
	var xa := _x_of_sample(g, fwd, 0.0, o)
	if xa > x0:
		ci.draw_rect(Rect2(x0, top + 3.0, minf(xa, x1) - x0, bot - top - 6.0), Color(ink, 0.6))
		if xa <= x1:
			ci.draw_line(Vector2(xa, top + 3.0), Vector2(xa, bot - 3.0), Color(paper, 0.45), 1.0)
			if xa - x0 >= 130.0:
				UI.text(ci, "SILENCE BEFORE THE SONG", Vector2(x0 + 8.0, (top + bot) * 0.5 + 3.0), 9,
					Color(grey, 0.8), UI.CAPS)
			if xa - x0 >= 80.0:
				UI.text(ci, "AUDIO 0.000", Vector2(maxf(xa - 6.0, x0 + 40.0), top + 13.0), 8,
					Color(paper, 0.6), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	paint_span(ci, g, fwd, inv, x0, x1, top + 5.0, bot - 5.0, o, false)
	# 3. the onsets there, as small ticks at the lane's foot
	for s in onsets:
		var x := _x_of_sample(g, fwd, float(s), o)
		if x < x0 or x > x1:
			continue
		ci.draw_line(Vector2(x, bot - 12.0), Vector2(x, bot - 5.0), Color(paper, 0.8), 1.0)
	# 4. bar 1: its line, its handle and its tag (the tag is a chip on the line: at the lane's right
	#    end it leans back from the canvas's edge instead of poking past it)
	if xb >= cv.gutter and xb <= cv.size.x:
		ci.draw_line(Vector2(xb, top), Vector2(xb, bot + 3.0), paper, 2.0)
		var tx := clampf(xb - 40.0, cv.gutter, maxf(cv.size.x - 48.0, cv.gutter))
		var tag := Rect2(tx, top + 1.0, 46.0, 13.0)
		head_tag = tag  # the probe reads it: the tag must stay inside the canvas
		ci.draw_rect(tag, ink)
		ci.draw_rect(tag, Color(paper, 0.45), false, 1.0)
		UI.text(ci, "BAR 1", Vector2(tag.get_center().x, top + 11.0), 8, paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		var hd := Rect2(xb - 5.0, (top + bot) * 0.5 - 9.0, 10.0, 18.0)
		ci.draw_rect(hd, paper)
		ci.draw_rect(hd, ink, false, 1.0)
		for k in 2:
			ci.draw_line(Vector2(xb - 2.0 + float(k) * 4.0, (top + bot) * 0.5 - 4.0),
				Vector2(xb - 2.0 + float(k) * 4.0, (top + bot) * 0.5 + 5.0), ink, 1.0)
	# 5. the hit the chart's first note misses: the onset bar 1 has left behind, in this lane
	var first_note := _first_note_sample(g, o)
	if first_note >= 0.0:
		var hit := nearest_onset_before(before, 0.15 * float(rate))
		if hit >= 0.0:
			var hx := _x_of_sample(g, fwd, float(hit), o)
			if hx >= x0 and hx <= x1 and absf(float(hit) - float(before)) < 0.5 * float(rate):
				var ms := int(round((float(hit) - float(before)) * 1000.0 / float(rate)))
				if absi(ms) >= 2:
					ci.draw_rect(Rect2(hx - 3.0, bot - 17.0, 6.0, 11.0), cv.hero)
					var lbl := "THE HIT ITS NOTE MISSES  %+d ms" % ms
					var lw := UI.tw(lbl, 9, UI.CAPS) + 12.0
					var lx := clampf(hx - lw - 10.0, cv.gutter + MakerCanvas.MARGIN, maxf(xb - 50.0 - lw, cv.gutter))
					ci.draw_rect(Rect2(lx, top + 4.0, lw, 14.0), ink)
					ci.draw_rect(Rect2(lx, top + 4.0, lw, 14.0), Color(cv.hero, 0.9), false, 1.0)
					UI.text(ci, lbl, Vector2(lx + 6.0, top + 14.0), 9, paper, UI.CAPS)
	# 6. the ghost: the bar 1 line while it is dragged
	if not is_nan(ghost) and ghost >= cv.gutter - 20.0 and ghost <= cv.size.x + 20.0:
		ci.draw_line(Vector2(ghost, top), Vector2(ghost, bot + 3.0), Color(cv.hero, 0.95), 2.0)
		var hr := Rect2(ghost - 5.0, (top + bot) * 0.5 - 9.0, 10.0, 18.0)
		ci.draw_rect(hr, cv.hero)
		ci.draw_rect(hr, ink, false, 1.0)


## The audio sample of the chart's first note (its own hit, not the offset's idea of one).
func _first_note_sample(g: MakerGrid, off: int) -> float:
	var n := g.doc.expanded()
	if n.is_empty():
		return -1.0
	return sample_at_q(g, g.q_of_pos(n[0].pos), off)


## Where bar 1's handle is on the screen (canvas x), for the drag's press: NAN when the head row is
## not there.
func handle_x(cv: MakerCanvas) -> float:
	if cv.head_h <= 0.0:
		return NAN
	return cv.head_right()


