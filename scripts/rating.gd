class_name Rating
extends RefCounted
## Our own difficulty rating, next to the official stars. The official number is one editor's
## judgement on one scale; this one is computed from the chart itself, from several separate
## sides of difficulty (see docs/rating.md):
##
##   speed    how fast the notes come (peak and typical busy stretches)
##   stamina  how long the busy stretches last
##   rhythm   how hard the timing is to read: triplets, odd subdivisions, changing intervals,
##            and how much of the chart sits on 1/4-beat (16th) notes
##   colour   how often it switches don/ka at speed, and how varied the patterns are
##   reading  gimmicks: tempo and scroll changes, odd time signatures, branches
##   special  drumrolls and balloons: how long, how fast a balloon must be mashed
##
## features() measures a chart; score() turns the measurements into the factor scores and an
## overall rating on a star-like scale (so 8.0 reads like an official ★8). The tables it uses
## (scripts/rating_table.gd) come from tools/rating_calibrate.py.

const VERSION := 1
const FACTORS := ["speed", "stamina", "rhythm", "colour", "reading", "special"]
const GRID := [[0.0, 0.0], [0.5, 0.10], [0.25, 0.25], [0.75, 0.25], [1.0 / 3.0, 0.8], [2.0 / 3.0, 0.8],
	[1.0 / 6.0, 1.0], [5.0 / 6.0, 1.0], [0.125, 0.6], [0.375, 0.6], [0.625, 0.6], [0.875, 0.6], [1.0, 0.0]]


## Raw measurements of one course (as Tja parses it): {} when it has too few notes.
static func features(c: Dictionary) -> Dictionary:
	var hits: Array = c.hits
	var n := hits.size()
	if n < 8:
		return {}
	var t := PackedFloat64Array()
	var col := PackedInt32Array()  # 0 don, 1 ka
	for h in hits:
		t.append(h.t)
		col.append(1 if h.kind == "k" or h.kind == "K" else 0)
	var dur := maxf(t[n - 1] - t[0], 1.0)
	var f := {"n": n, "dur": dur, "len": c.end}

	# ---- speed and stamina: note density in windows ----
	var one := _window_counts(t, 1.0)  # notes in the second starting at each note
	var two := _window_counts(t, 2.0)
	var two_nps := PackedFloat64Array()
	for x in two:
		two_nps.append(x / 2.0)
	two_nps.sort()
	f.peak1 = _max_of(one)
	f.nps_p90 = _pct(two_nps, 0.90)
	f.nps_p50 = _pct(two_nps, 0.50)
	f.avg_nps = n / dur
	var dt := PackedFloat64Array()
	for i in range(1, n):
		dt.append(t[i] - t[i - 1])
	var fast := 0
	var fast_run := 0
	var longest_fast := 0
	for d in dt:
		if d <= 0.2:  # 5 notes/s or quicker
			fast += 1
			fast_run += 1
			longest_fast = maxi(longest_fast, fast_run)
		else:
			fast_run = 0
	f.fast_frac = float(fast) / dt.size()
	f.fast_run = longest_fast + 1
	f.sustain10 = _max_of(_window_counts(t, 10.0)) / 10.0
	f.sustain30 = _max_of(_window_counts(t, minf(30.0, dur))) / minf(30.0, dur)

	# ---- rhythm: where notes sit in their beat, and how the gaps change ----
	var starts := {}
	for m in c.measures:
		if not starts.has(m.m):
			starts[m.m] = m
	var weight_sum := 0.0
	var off := 0
	var trip := 0
	var counted := 0
	for h in hits:
		var m = starts.get(h.m)
		if m == null:
			continue
		var phi := fposmod((h.t - m.t) * h.bpm / 60.0, 1.0)
		var best := 99.0
		var wgrid := 1.2
		for g in GRID:
			var dd := absf(phi - g[0])
			if dd < best:
				best = dd
				wgrid = g[1]
		if best > 0.04:  # on none of the usual subdivisions
			wgrid = 1.2
			off += 1
		elif wgrid >= 0.8 and wgrid < 1.1:
			trip += 1
		weight_sum += wgrid
		counted += 1
	f.grid_w = weight_sum / maxi(counted, 1)
	f.off_frac = float(off) / maxi(counted, 1)
	f.trip_frac = float(trip) / maxi(counted, 1)
	var irregular := 0
	var pairs := 0
	for i in range(1, dt.size()):
		if dt[i] > 0.5 or dt[i - 1] > 0.5:
			continue  # rests are not rhythm
		pairs += 1
		var lr := absf(log(dt[i] / maxf(dt[i - 1], 1e-4)) / log(2.0))
		if minf(lr, absf(lr - 1.0)) > 0.12:  # not the same gap, and not double / half
			irregular += 1
	f.irregular = float(irregular) / maxi(pairs, 1)

	# ---- subdivision density: how much of the chart is 1/2-beat (8th) and 1/4-beat (16th) notes ----
	var s8 := 0
	var s16 := 0
	var run16 := 0
	var longest16 := 0
	for i in range(1, n):
		var beats: float = dt[i - 1] * float(hits[i].bpm) / 60.0  # the gap in beats
		if beats < 0.3 - 1e-6:
			s16 += 1
			run16 += 1
			longest16 = maxi(longest16, run16)
		else:
			run16 = 0
			if beats < 0.7:
				s8 += 1
	f.sub16_frac = float(s16) / dt.size()
	f.sub8_frac = float(s8) / dt.size()
	f.run16 = longest16 + 1

	# ---- colour: don/ka switching at speed, how varied the patterns are ----
	var sw_fast := 0
	var fast_pairs := 0
	var sw_all := 0
	var ka := 0
	for i in n:
		ka += col[i]
	for i in range(1, n):
		var sw := col[i] != col[i - 1]
		if sw:
			sw_all += 1
		if dt[i - 1] <= 0.25:
			fast_pairs += 1
			if sw:
				sw_fast += 1
	f.ka_frac = float(ka) / n
	f.switch_frac = float(sw_all) / (n - 1)
	f.switch_fast_per_s = float(sw_fast) / dur
	f.switch_fast_frac = float(sw_fast) / maxi(fast_pairs, 1)
	var grams := {}
	var gram_n := 0
	for i in range(0, n - 6):
		var key := ""
		for k in 6:
			var g := 0 if k == 5 else clampi(roundi(log(maxf(dt[i + k], 0.04)) / log(2.0) * 2.0), -10, 6)  # a gap class
			key += "%d%d," % [col[i + k], g]
		grams[key] = true
		gram_n += 1
	f.variety = float(grams.size()) / maxi(gram_n, 1)

	# ---- reading: tempo and scroll gimmicks ----
	var v_prev := -1.0
	var v_changes := 0
	var logs := PackedFloat64Array()
	var bpm_prev := -1.0
	var bpm_changes := 0
	var neg := 0
	for h in hits:
		var v := absf(h.bpm * h.scroll)
		if v_prev > 0.0 and absf(log(maxf(v, 1e-3) / v_prev) / log(2.0)) > 0.15:
			v_changes += 1
		v_prev = maxf(v, 1e-3)
		logs.append(log(maxf(v, 1e-3)) / log(2.0))
		if bpm_prev > 0.0 and absf(h.bpm - bpm_prev) > 0.5:
			bpm_changes += 1
		bpm_prev = h.bpm
		if h.scroll < 0.0:
			neg += 1
	logs.sort()
	f.v_changes = v_changes
	f.v_range = _pct(logs, 0.95) - _pct(logs, 0.05)  # octaves of on-screen speed
	f.bpm_changes = bpm_changes
	f.neg_frac = float(neg) / n
	var odd := 0
	for i in range(0, c.measures.size() - 1):
		var a: Dictionary = c.measures[i]
		var b: Dictionary = c.measures[i + 1]
		if b.t > a.t and absf((b.t - a.t) * a.bpm / 60.0 - 4.0) > 0.02:
			odd += 1
	f.odd_meter = float(odd) / maxi(c.measures.size() - 1, 1)
	f.branches = c.branches.size()

	# ---- specials: drumrolls and balloons ----
	var roll_time := 0.0
	var longest_roll := 0.0
	var balloon_hps := 0.0
	var balloon_hits := 0
	var big := 0
	for h in hits:
		if h.kind == "D" or h.kind == "K":
			big += 1
	for x in c.notes:
		if x.get("end") == null:
			continue
		var len_t: float = x.end - x.t
		if x.kind == "balloon":
			balloon_hits += int(x.get("count", 5))
			balloon_hps = maxf(balloon_hps, float(x.get("count", 5)) / maxf(len_t, 0.05))
		else:
			roll_time += len_t
			longest_roll = maxf(longest_roll, len_t)
	f.roll_frac = roll_time / maxf(c.end, 1.0)
	f.longest_roll = longest_roll
	f.balloon_hps = balloon_hps
	f.balloon_hits = balloon_hits
	f.big_frac = float(big) / n
	return f


## how many notes start within `span` seconds after each note (t sorted)
static func _window_counts(t: PackedFloat64Array, span: float) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	var j := 0
	for i in t.size():
		while j < t.size() and t[j] < t[i] + span:
			j += 1
		out.append(j - i)
	return out


static func _max_of(a: PackedFloat64Array) -> float:
	var m := 0.0
	for x in a:
		m = maxf(m, x)
	return m


## percentile of a sorted array
static func _pct(sorted: PackedFloat64Array, p: float) -> float:
	if sorted.is_empty():
		return 0.0
	return sorted[clampi(int(p * (sorted.size() - 1) + 0.5), 0, sorted.size() - 1)]


# ---------- from measurements to the rating ----------

## [overall, speed, stamina, rhythm, colour, reading, special]: the overall rating on one star
## scale shared by every course (an Easy and an Oni chart are directly comparable), then each factor as 0-10 (a percentile among Oni/Ura charts: 8.0 = busier,
## trickier ... than 80% of them). [] when the chart is too short to judge.
static func rate(c: Dictionary, _base: String = "") -> Array:
	var f := features(c)
	if f.is_empty():
		return []
	var s := score(f)
	return [s.overall] + s.factors


static func score(f: Dictionary, _base: String = "") -> Dictionary:
	var speed: float = 0.6 * f.nps_p90 + 0.28 * minf(f.peak1, 30.0)
	var stam: float = 0.55 * minf(f.sustain30, 20.0) + 0.25 * minf(f.sustain10, 22.0)
	var rh := _zmean([f.grid_w, f.irregular, f.trip_frac, log(1.0 + 10.0 * f.off_frac), f.sub16_frac], RatingTable.Z_RHYTHM)
	var co := _zmean([f.switch_fast_per_s, f.switch_fast_frac, f.variety, f.ka_frac], RatingTable.Z_COLOUR)
	var reading: float = log(1.0 + f.v_changes) + 1.5 * log(1.0 + f.bpm_changes) + 2.0 * minf(f.v_range, 4.0) \
		+ 3.0 * f.odd_meter + 2.0 * log(1.0 + f.branches) + 5.0 * f.neg_frac
	var special: float = maxf(0.0, minf(f.balloon_hps, 30.0) - 8.0) / 4.0 + maxf(0.0, f.longest_roll - 3.0) / 2.0
	var q: Dictionary = RatingTable.QUANTILES
	var p := {
		"speed": _ecdf(q.speed, speed), "stamina": _ecdf(q.stamina, stam),
		"rhythm": _ecdf(q.rhythm, rh), "colour": _ecdf(q.colour, co),
		"reading": _ecdf(q.reading, reading) if reading > 0.5 else 0.0,
		"special": _ecdf(q.special, special) if special > 0.0 else 0.0,
	}
	var w: Dictionary = RatingTable.WEIGHTS
	var density: float = w.speed * _star(RatingTable.SPEED, speed) + w.stamina * _star(RatingTable.STAMINA, stam)
	# complexity counts in full on a hard base and fades on an easy one (see rating_calibrate.py)
	var g := minf(1.0, maxf(0.15, density / 6.0))
	var raw: float = density + g * (w.rhythm * (p.rhythm - 0.5) + w.colour * (p.colour - 0.5) + w.reading * p.reading + w.special * p.special)
	var overall := _star(RatingTable.CALIBRATION, raw)
	var factors := []
	for k in FACTORS:
		factors.append(snappedf(p[k] * 10.0, 0.1))
	var top: float = RatingTable.CALIBRATION[1][-1]
	return {"overall": snappedf(clampf(overall, 0.0, top + 3.0), 0.1), "factors": factors}  # an off-scale chart stays readable


static func _zmean(vals: Array, params: Array) -> float:
	var sum := 0.0
	for i in vals.size():
		sum += (vals[i] - params[i][0]) / params[i][1]
	return sum / vals.size()


## anchors table [[x...], [stars...]] read as a line from (0, 0) through the anchors, carried
## on past the last one at its slope
static func _star(table: Array, v: float) -> float:
	var xs: Array = table[0]
	var ys: Array = table[1]
	if v <= 0.0:
		return 0.0
	if v <= xs[0]:
		return ys[0] * v / xs[0]
	for i in range(1, xs.size()):
		if v <= xs[i]:
			return lerpf(ys[i - 1], ys[i], (v - xs[i - 1]) / (xs[i] - xs[i - 1]))
	var n := xs.size()
	return ys[n - 1] + (ys[n - 1] - ys[n - 2]) / (xs[n - 1] - xs[n - 2]) * (v - xs[n - 1])


## the share of the population at or below v, from a table of 101 quantiles
static func _ecdf(q: Array, v: float) -> float:
	if v <= q[0]:
		return 0.0
	var n := q.size()
	if v >= q[n - 1]:
		return 1.0
	var i := 0
	for k in n - 1:  # last quantile at or below v
		if q[k] <= v:
			i = k
	if q[i + 1] <= q[i]:
		return float(i) / (n - 1)
	return (i + (v - q[i]) / (q[i + 1] - q[i])) / (n - 1)

