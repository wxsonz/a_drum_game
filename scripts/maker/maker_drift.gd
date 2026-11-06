class_name MakerDrift
extends RefCounted
## DRIFT: for every beat of the song, the signed ms between the beat and the audio's nearest
## onset — the beat's time (the doc's tempo map and offset) minus the hit's (TaikoAudio.onsets(),
## CONTRACT A6). Read flat on zero = the timing is right; flat off zero = the offset is wrong
## (the graph sits at the offset's error); a slope = the BPM is wrong; a break = no hit within
## +-RANGE_MS of the beat (a gap: the graph lifts the pen). Everything static is pure: inputs ->
## arrays; the view is a small Control the TIMING mode drops under its rows.
##
##   beats(doc, onsets, length_s, rate) -> Dictionary {q, t, ms}
##       One entry per beat of the song, in time order, for every bar whose first beat falls
##       before `length_s` (the audio's seconds; the doc's bars stop it at BAR_CAP). Entries:
##       `q` the beat's quarter notes from bar 1, `t` its audio time in seconds, `ms` the signed
##       distance to the nearest onset within +-RANGE_MS (NAN: a gap). `rate` 0 = the doc's rate.
##   fit(ms, q) -> Dictionary {a_ms, slope_ms_q, n}
##       The straight line through the beats that have a hit (least squares, gaps skipped):
##       `a_ms` the line at bar 1 (a wrong offset puts a flat graph here), `slope_ms_q` ms per
##       quarter note (a wrong BPM tilts the graph; -60/BPM of a quarter-note error each second).
##   view() -> MakerDriftView
##       A fresh strip Control; feed it the dictionary's arrays (see its fields) and it draws
##       the mockup's drift graph: the zero line, +-RANGE_MS, and the beats.

const RANGE_MS := 250.0  ## the graph's top and bottom: no onset inside +-this is a gap


## A fresh strip Control; feed it the dictionary's arrays.
static func view() -> MakerDriftView:
	return MakerDriftView.new()


## Every beat of the song and its distance to its hit. See the API note above.
static func beats(doc: TkcDoc, onsets: PackedInt64Array, length_s: float, rate := 0) -> Dictionary:
	var r := float(doc.rate) if rate <= 0 else float(rate)
	var os := PackedFloat64Array()
	os.resize(onsets.size())
	for i in onsets.size():
		os[i] = float(onsets[i]) / r
	var q := PackedFloat64Array()
	var t := PackedFloat64Array()
	var ms := PackedFloat64Array()
	if os.is_empty():
		return {"q": q, "t": t, "ms": ms}

	var trend := _find_trend(doc, os, length_s)
	var est_a: float = trend.a
	var est_slope: float = trend.slope
	var win := 0.035

	var bar := 1
	while bar < TkcPos.BAR_CAP:
		var t0 := doc.time_of(Vector4i(bar, 0, 0, 1))
		if t0 > length_s:
			break
		for i in doc.beats_in(bar):
			var bt := doc.time_of(Vector4i(bar, i, 0, 1))
			if bt > length_s:
				break
			var bq := doc.quarters_of(Vector4i(bar, i, 0, 1))
			var expected_hit: float = bt - (est_a + est_slope * bq)
			var hit := _nearest(os, expected_hit, win)
			q.append(bq)
			t.append(bt)
			ms.append(NAN if hit < 0.0 else (bt - hit) * 1000.0)
		bar += 1
	return {"q": q, "t": t, "ms": ms}


static func _find_trend(doc: TkcDoc, os: PackedFloat64Array, length_s: float) -> Dictionary:
	var notes: Array = []
	for n in doc.expanded():
		if n.kind >= TkcCheck.KIND_ROLL:
			continue
		var nt: float = doc.time_of(n.pos)
		if nt >= 0.0 and nt <= length_s:
			notes.append({"t": nt, "q": doc.quarters_of(n.pos)})

	var pts: Array = notes
	if pts.size() < 10:
		pts = []
		var bar := 1
		while bar < TkcPos.BAR_CAP:
			var t0 := doc.time_of(Vector4i(bar, 0, 0, 1))
			if t0 > length_s:
				break
			for i in doc.beats_in(bar):
				var bt := doc.time_of(Vector4i(bar, i, 0, 1))
				if bt > length_s:
					break
				pts.append({"t": bt, "q": doc.quarters_of(Vector4i(bar, i, 0, 1))})
			bar += 1

	if pts.is_empty():
		return {"a": 0.0, "slope": 0.0}

	var sampled: Array = []
	var step_n: int = maxi(1, pts.size() / 100)
	for i in range(0, pts.size(), step_n):
		sampled.append(pts[i])

	var M := sampled.size()
	var sq := PackedFloat64Array()
	var st := PackedFloat64Array()
	sq.resize(M)
	st.resize(M)
	for i in M:
		sq[i] = sampled[i].q
		st[i] = sampled[i].t

	var os_sz := os.size()
	var best_a := 0.0
	var best_slope := 0.0
	var best_score := -1.0

	for a_i in range(-40, 41):
		var ca: float = float(a_i) * 0.0025
		for s_i in range(-40, 41):
			var cs: float = float(s_i) * 0.0002
			var score := 0.0
			for i in M:
				var target: float = st[i] - (ca + cs * sq[i])
				var lo := 0
				var hi := os_sz
				while hi - lo > 1:
					var mid := (lo + hi) >> 1
					if os[mid] <= target:
						lo = mid
					else:
						hi = mid
				var best_d := 0.025
				if lo >= 0 and lo < os_sz:
					var d := absf(os[lo] - target)
					if d < best_d:
						best_d = d
				if lo + 1 < os_sz:
					var d2 := absf(os[lo + 1] - target)
					if d2 < best_d:
						best_d = d2
				if best_d < 0.025:
					score += 1.0 - best_d / 0.025
			score *= (1.0 - 0.04 * (absf(ca) / 0.10) - 0.04 * (absf(cs) / 0.008))
			if score > best_score:
				best_score = score
				best_a = ca
				best_slope = cs

	# Refine using least squares on all points
	var a: float = best_a
	var slope: float = best_slope
	var win := 0.030
	for pass_i in 3:
		var mq := PackedFloat64Array()
		var mr := PackedFloat64Array()
		for p in pts:
			var target: float = p.t - (a + slope * p.q)
			var hit: float = _nearest(os, target, win)
			if hit < 0.0:
				continue
			mq.append(p.q)
			mr.append((p.t - hit) * 1000.0)
		if mq.size() < 6:
			break
		var line: Dictionary = fit(mr, mq)
		a = line.a_ms / 1000.0
		slope = line.slope_ms_q / 1000.0
		win = 0.020

	return {"a": a, "slope": slope}


## The straight line through the beats that have a hit: a wrong offset shows as `a_ms`
## (flat off zero), a wrong BPM as `slope_ms_q` (a tilt). n = the beats the line was fit on.
static func fit(ms: PackedFloat64Array, q: PackedFloat64Array) -> Dictionary:
	var n := 0
	var sq := 0.0
	var sr := 0.0
	var sqq := 0.0
	var sqr := 0.0
	var mean := 0.0
	for i in ms.size():
		if is_nan(ms[i]):
			continue
		n += 1
		mean += ms[i]
		sq += q[i]
		sr += ms[i]
		sqq += q[i] * q[i]
		sqr += q[i] * ms[i]
	if n == 0:
		return {"a_ms": 0.0, "slope_ms_q": 0.0, "n": 0}
	mean /= float(n)
	var den := float(n) * sqq - sq * sq
	if absf(den) < 1e-9:  # one beat with a hit, or all at the same quarter: a flat graph
		return {"a_ms": mean, "slope_ms_q": 0.0, "n": n}
	var slope := (float(n) * sqr - sq * sr) / den
	var a := (sr - slope * sq) / float(n)
	return {"a_ms": a, "slope_ms_q": slope, "n": n}


## The onset time nearest `t` within +-`win` seconds, or -1.0.
static func _nearest(os: PackedFloat64Array, t: float, win: float) -> float:
	if os.is_empty():
		return -1.0
	var lo := 0
	var hi := os.size()
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if os[mid] <= t:
			lo = mid
		else:
			hi = mid
	var best := -1.0
	var bd := win
	for k in [lo, lo + 1]:
		if k < 0 or k >= os.size():
			continue
		var d := absf(os[k] - t)
		if d < bd:
			bd = d
			best = os[k]
	return best


## The TIMING mode's drift strip: the beats as a line over a zero line, the +-RANGE_MS edges
## labelled, and the rows on screen bracketed at the foot. Colours come in as properties (the
## screen hands the theme over), so the piece compiles and draws with no autoload in reach.
class MakerDriftView extends Control:

	var ms := PackedFloat64Array()  ## beats(drift)'s ms (NAN: a gap — the line breaks)
	var q := PackedFloat64Array()  ## ... its quarter notes (the x axis of fit())
	var t := PackedFloat64Array()  ## ... its audio times in seconds (the strip's x axis)
	var length_s := 1.0  ## the audio's seconds: t maps onto the strip's width by it
	var view_t0 := 0.0  ## the first bar on screen (the bracket at the foot)
	var view_t1 := 1.0  ## ... and the bar after the last one on screen
	var hero := Color(0.9, 0.5, 0.2)  ## the course colour: the beats and the bracket
	var ink := Color(0.06, 0.06, 0.06)
	var paper := Color(0.94, 0.92, 0.88)
	var grey := Color(0.45, 0.45, 0.45)
	var plate := Color(0.22, 0.22, 0.22)

	const RANGE := MakerDrift.RANGE_MS

	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_rect(Rect2(0, 0, w, h), Color(plate, 0.55))
		draw_rect(Rect2(0, 0, w, h), Color(paper, 0.12), false, 1.0)
		var lane := Rect2(44.0, 3.0, maxf(w - 50.0, 10.0), h - 6.0)
		draw_rect(lane, Color(ink, 0.45))
		var mid := lane.position.y + lane.size.y * 0.5
		var k := (lane.size.y * 0.5 - 4.0) / RANGE  # px per ms
		# the zero line, dashed, and the +-RANGE edges
		var xx := lane.position.x
		while xx < lane.end.x:
			draw_line(Vector2(xx, mid), Vector2(xx + 4.0, mid), Color(paper, 0.45), 1.0)
			xx += 9.0
		for edge in [mid - RANGE * k, mid + RANGE * k]:
			draw_line(Vector2(lane.position.x, edge), Vector2(lane.end.x, edge), Color(paper, 0.14), 1.0)
		# the beats: a line that lifts at a gap, and a dot per beat
		var pts := PackedVector2Array()
		for i in ms.size():
			if is_nan(ms[i]):
				_flush(pts)
				continue
			var x := lane.position.x + clampf(t[i] / maxf(length_s, 0.001), 0.0, 1.0) * lane.size.x
			var y := mid - clampf(ms[i], -RANGE, RANGE) * k
			pts.append(Vector2(x, y))
		_flush(pts)
		for i in ms.size():
			if is_nan(ms[i]):
				continue
			var x := lane.position.x + clampf(t[i] / maxf(length_s, 0.001), 0.0, 1.0) * lane.size.x
			var y := mid - clampf(ms[i], -RANGE, RANGE) * k
			draw_circle(Vector2(x, y), 1.2, hero, true, -1.0, true)
		# the scale: +250 / 0 / -250 ms, inside the lane's right edge
		var f := ThemeDB.fallback_font
		for lab in [["+%d" % int(RANGE), lane.position.y + 9.0], ["0", mid + 3.0],
				["-%d" % int(RANGE), lane.end.y - 2.0]]:
			draw_string(f, Vector2(lane.end.x - 32.0, float(lab[1])), str(lab[0]),
				HORIZONTAL_ALIGNMENT_RIGHT, 30.0, 8, Color(grey, 0.9))
		draw_string(f, Vector2(4.0, mid + 3.0), "DRIFT ms", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 8,
			Color(grey, 0.9))
		# the rows on screen, bracketed at the foot
		var a := lane.position.x + clampf(view_t0 / maxf(length_s, 0.001), 0.0, 1.0) * lane.size.x
		var b := lane.position.x + clampf(view_t1 / maxf(length_s, 0.001), 0.0, 1.0) * lane.size.x
		draw_line(Vector2(a, lane.end.y - 1.0), Vector2(b, lane.end.y - 1.0), Color(paper, 0.5), 2.0)

	## the line so far, drawn, and the pen lifted
	func _flush(pts: PackedVector2Array) -> void:
		for i in range(1, pts.size()):
			draw_line(pts[i - 1], pts[i], hero, 1.4)
		pts.clear()
