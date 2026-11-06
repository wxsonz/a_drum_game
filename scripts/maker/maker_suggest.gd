class_name MakerSuggest
extends RefCounted
## SUGGEST: a BPM and an offset the audio's onsets point at, with a confidence, and never
## applied by itself — the TIMING mode shows it and the mapper accepts it or not. Two ways in:
## a chart that has notes gives the fit (each note is matched to the onset its own time names,
## a line through the pairs says how the tempo and the offset should move); a chart without
## notes (new from an audio file) gets the answer off the onsets alone: the beat period is the
## loudest interval between hits, the phase the loudest fold of the hits over it, then the same
## line fit on the onsets as their own notes. A chart with tempo changes is suggested for the
## span under the cursor: the caller passes that span, only what plays inside it is used.
## Everything static and pure: inputs -> an answer, no screen state.
##
##   suggest(onsets, t0, t1, notes, seed_bpm, seed_off_s) -> Dictionary
##       onsets: the hit times in seconds (TaikoAudio.onsets() over the rate).
##       t0, t1: the span to suggest for, audio seconds.
##       notes: the chart's notes as {q, t} — q quarter notes from bar 1, t the note's time as
##              the chart holds it now (chart_notes() builds this; [] for a chart without notes).
##       seed_bpm, seed_off_s: the tempo the span sits under and the chart's offset, as the
##              chart holds them now (the fit corrects them; the onsets-only path answers off
##              the onsets alone and only falls back to the seed's offset when it cannot fit).
##       Returns {ok, bpm, offset_s, confidence, matched, total, rms_ms, why}:
##              ok false when the span is empty or the answer is not a sane tempo (why says why).
##              bpm is the span's tempo; offset_s is bar 1's offset as the audio wants it —
##              exact when the span is the chart's first tempo segment (the common case: the
##              pair replaces the chart's own); under a later tempo line, take bpm and move
##              that span's tempo line by the same ms offset_s moved.
##              confidence 0..1: the matched share of notes (or onsets) times how tight the
##              residuals sit (1.0 at 0 ms rms, 0.0 at CONF_FLOOR ms and beyond).
##   chart_notes(doc, t0, t1) -> Array
##       The chart's notes as suggest() takes them, those that play inside [t0, t1].

const MIN_NOTES := 6  ## fewer notes than this in the span: the onsets-only path
const MIN_ONSETS := 8  ## fewer hits than this: no suggestion (a chart from silence)
const MIN_FIT := 20  ## fewer matched pairs than this: no suggestion (the mockup's rule)
const BPM_LO := 40.0
const BPM_HI := 400.0  ## a suggestion outside this is refused (the file allows more; ears don't)
const CONF_FLOOR_MS := 40.0  ## rms beyond this reads as no confidence
const WIN_WIDE := 0.10  ## s: the first match's window — the chart's map may be off by this
##                        much (an offset typed late, a tempo a hair slow); past it the mapper
##                        nudges first, no pairing can tell a beat from its neighbour
const WIN_TIGHT := 0.045  ## s: the last match's window (the fit has caught the hits)
const TRIM_S := 0.08  ## s: matched pairs further than this from the line are dropped and the
##                      line is fit again (an onset from a fill, a note whose own hit is gone)
const P_LO := 60.0 / BPM_HI
const P_HI := 60.0 / BPM_LO  ## the beat periods the onsets-only path searches


## The suggestion for a span. See the API note above.
static func suggest(onsets: PackedFloat64Array, t0: float, t1: float, notes: Array,
		seed_bpm: float, seed_off_s: float) -> Dictionary:
	var os := PackedFloat64Array()
	for o in onsets:
		if o >= t0 - WIN_WIDE and o <= t1 + WIN_WIDE:
			os.append(o)
	if os.size() < MIN_ONSETS:
		return _refused(0, 0, 0.0, seed_off_s, "%d onsets in the span, %d needed" % [os.size(), MIN_ONSETS])
	var ns: Array = []
	for n in notes:
		if n.t >= t0 - WIN_WIDE and n.t <= t1 + WIN_WIDE:
			ns.append(n)
	if ns.size() >= MIN_NOTES:
		return _from_notes(os, ns, seed_bpm, seed_off_s)
	return _from_onsets(os, seed_bpm, seed_off_s)


static func _refused(matched: int, total: int, rms_ms: float, off_s: float, why: String) -> Dictionary:
	return {"ok": false, "bpm": 0.0, "offset_s": off_s, "confidence": 0.0,
		"matched": matched, "total": total, "rms_ms": rms_ms, "why": why}


## The chart's notes as {q, t}, those that play inside [t0, t1] (t: doc.time_of, so the file's
## offset and tempo map stand behind it; q: quarter notes from bar 1).
static func chart_notes(doc: TkcDoc, t0: float, t1: float) -> Array:
	var out: Array = []
	for n in doc.expanded():
		if n.kind >= TkcCheck.KIND_ROLL:
			continue
		var t := doc.time_of(n.pos)
		if t < t0 or t > t1:
			continue
		out.append({"q": doc.quarters_of(n.pos), "t": t})
	return out


# ---------- the fit: notes matched to onsets, a line through the pairs ----------

static func _from_notes(os: PackedFloat64Array, ns: Array, seed_bpm: float,
		seed_off_s: float) -> Dictionary:
	var total := ns.size()
	if seed_bpm <= 0.0:
		seed_bpm = 124.0
	if total < 2:
		return _refused(total, total, 0.0, seed_off_s, "fewer than two notes in the span")
	# res = hit - the note's own time (the chart's map, wherever the span sits), fit by a line
	# a + slope * q: a is the constant the map is off by, slope the s per quarter note the
	# tempo is off by. The seed's BPM turns slope into the suggested one. Each note matches the
	# onset nearest where the map puts it (the last pass's correction folded in), a wide window
	# first and a tight one at the end, and pairs far off the line are trimmed away before the
	# line is fit again — an onset from a fill or a note whose own hit was never detected must
	# not drag it.
	var a := 0.0
	var slope := 0.0
	var matched := 0
	var rms := 0.0
	var r := {"ok": false}
	var win := WIN_WIDE
	while true:
		r = _fit_pass(os, ns, a, slope, win)
		if r.ok:
			a = r.a
			slope = r.slope
			matched = r.matched
			rms = r.rms
		if win <= WIN_TIGHT:
			break
		win = WIN_TIGHT
	var per_q := 60.0 / seed_bpm + slope
	if not r.ok or matched < MIN_FIT or matched * 2 < total \
			or per_q < 60.0 / BPM_HI or per_q > 60.0 / BPM_LO:
		return _refused(matched, total, rms * 1000.0, seed_off_s,
			"" if r.ok else "the notes match no line through the onsets")
	return {"ok": true, "bpm": 60.0 / per_q, "offset_s": seed_off_s + a,
		"confidence": _conf(matched, total, rms),
		"matched": matched, "total": total, "rms_ms": rms * 1000.0, "why": ""}


## One pass: every note matched to the onset nearest where the chart's own time — with the
## correction (a, slope) from the last pass — puts it, inside the pass's window; a
## least-squares line through the pairs, the pairs far off it trimmed, and the line fit again.
static func _fit_pass(os: PackedFloat64Array, ns: Array, a: float, slope: float,
		win: float) -> Dictionary:
	var mq := PackedFloat64Array()
	var mr := PackedFloat64Array()
	for note in ns:
		var q: float = note.q
		var t: float = note.t
		var hit := _nearest(os, t + a + slope * q, win)
		if hit < 0.0:
			continue  # no onset near this note (a rest beat, or its hit was not detected)
		mq.append(q)
		mr.append(hit - t)
	if mq.size() < 2:
		return {"ok": false}
	var r := _line(mq, mr)
	var kq := PackedFloat64Array()
	var kr := PackedFloat64Array()
	for k in mq.size():
		if absf(mr[k] - (r.a + r.slope * mq[k])) <= TRIM_S:
			kq.append(mq[k])
			kr.append(mr[k])
	if kq.size() >= 2 and kq.size() * 2 >= mq.size():
		r = _line(kq, kr)
		mq = kq
		mr = kr
	var s := 0.0  # the kept pairs' rms about the line
	for k in mr.size():
		var d: float = mr[k] - (r.a + r.slope * mq[k])
		s += d * d
	return {"ok": true, "a": r.a, "slope": r.slope, "matched": mq.size(),
		"rms": sqrt(s / float(mr.size()))}


## A least-squares line res = a + slope * q through the pairs.
static func _line(q: PackedFloat64Array, res: PackedFloat64Array) -> Dictionary:
	var n := q.size()
	var sq := 0.0
	var sr := 0.0
	var sqq := 0.0
	var sqr := 0.0
	for k in n:
		sq += q[k]
		sr += res[k]
		sqq += q[k] * q[k]
		sqr += q[k] * res[k]
	var den := float(n) * sqq - sq * sq
	if absf(den) > 1e-9:
		var nslope := (float(n) * sqr - sq * sr) / den
		return {"a": (sr - nslope * sq) / float(n), "slope": nslope}
	return {"a": sr / float(n), "slope": 0.0}


## The onset time nearest `t` within +-`win` seconds, or -1.0. Two equally near: the earlier.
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


# ---------- the onsets alone: the loudest interval, the loudest fold, then the same fit ----------

static func _from_onsets(os: PackedFloat64Array, seed_bpm: float, seed_off_s: float) -> Dictionary:
	var period := _loudest_interval(os)
	if period <= 0.0:
		return _refused(0, os.size(), 0.0, 0.0, "no beat in the onsets")
	var off := _loudest_fold(os, period)
	var span := os[os.size() - 1] - os[0]
	# the onsets become their own notes: each one the k-th beat from the phase, a least-squares
	# line through the pairs (beat k sounds at off + k * period) tightens period and off
	for pass_i in 4:
		var n := 0
		var sk := 0.0
		var so := 0.0
		var skk := 0.0
		var sko := 0.0
		var last_k := -1
		for o in os:
			var k := int(roundf((o - off) / period))
			if k < 0 or (last_k >= 0 and k == last_k):
				continue  # two hits on one beat: the later one is an off-beat, drop it
			last_k = k
			n += 1
			sk += float(k)
			so += o
			skk += float(k) * float(k)
			sko += float(k) * o
		if n < MIN_NOTES or span <= 0.0:
			break
		var den := float(n) * skk - sk * sk
		if absf(den) < 1e-9:
			break
		var b := (float(n) * sko - sk * so) / den  ## s per beat
		var a := (so - b * sk) / float(n)  ## beat 0's time
		var s := 0.0
		for o in os:
			var k := int(roundf((o - a) / b))
			var d: float = o - (a + float(k) * b)
			s += d * d
		var rms := sqrt(s / float(n))
		period = b
		off = a
		if pass_i == 3 or rms < 0.004:
			var bpm := 60.0 / period
			if bpm < BPM_LO or bpm > BPM_HI:
				return _refused(n, os.size(), rms * 1000.0, 0.0,
					"%.1f BPM is outside %d..%d" % [bpm, int(BPM_LO), int(BPM_HI)])
			return {"ok": true, "bpm": bpm, "offset_s": _anchor(off, period, seed_off_s, os[0]),
				"confidence": _conf(n, os.size(), rms) * _tempo_prior(bpm),
				"matched": n, "total": os.size(), "rms_ms": rms * 1000.0, "why": ""}
	return _refused(0, os.size(), 0.0, seed_off_s if seed_off_s != 0.0 else off,
		"the onsets fit no beat")


## The fold and the fit put bar 1's beat on any whole period of the beat grid (the phase is
## all they know). This picks the representative: the one nearest the chart's own offset when
## it has one, else the last beat at or before the song's first hit.
static func _anchor(off: float, period: float, seed_off_s: float, first: float) -> float:
	var m := 0
	if seed_off_s > 0.0:
		m = int(roundf((seed_off_s - off) / period))
	else:
		m = int(floorf((first - off) / period + 1e-9))
	return off + float(m) * period


## The inter-onset interval the hits agree on: every gap folded into [P_LO, P_HI] (a gap of two
## or four beats, or half of one, is the same beat), voted in 5 ms bins. The vote is weighted by
## a tempo prior centred on 120 BPM (log-normal): music counts off-beats as regularly as beats,
## so the loudest raw interval is as often the eighth-note grid as the beat — the prior pulls
## the pick back to the beat's octave. The loudest bin's mean is the period.
static func _loudest_interval(os: PackedFloat64Array) -> float:
	var bins := {}
	for i in range(1, os.size()):
		var d: float = os[i] - os[i - 1]
		while d > P_HI:
			d *= 0.5
		while d < P_LO:
			d *= 2.0
		if d > P_HI:
			continue
		var b := int(d / 0.005)
		bins[b] = int(bins.get(b, 0)) + 1
	var best := -1
	var best_s := 0.0
	for b in bins:
		var d: float = (float(b) + 0.5) * 0.005
		var s := float(bins[b]) * _tempo_prior(60.0 / d)
		if s > best_s:
			best_s = s
			best = b
	if best < 0:
		return 0.0
	var sum := 0.0
	var n := 0
	for i in range(1, os.size()):
		var d: float = os[i] - os[i - 1]
		while d > P_HI:
			d *= 0.5
		while d < P_LO:
			d *= 2.0
		if absi(int(d / 0.005) - best) <= 2:  # the bin and its neighbours
			sum += d
			n += 1
	return sum / float(n) if n > 0 else 0.0


## The phase of the beat: the hits folded over the period, the loudest 1/64-period fold,
## refined to the mean offset of the hits inside it.
static func _loudest_fold(os: PackedFloat64Array, period: float) -> float:
	var bins := {}
	for o in os:
		var ph := fposmod(o, period)
		bins[int(ph / (period / 64.0))] = int(bins.get(int(ph / (period / 64.0)), 0)) + 1
	var best := -1
	var best_n := 0
	for b in bins:
		if int(bins[b]) > best_n:
			best_n = int(bins[b])
			best = b
	var centre := (float(best) + 0.5) * (period / 64.0)
	var sum := 0.0
	var n := 0
	for o in os:
		var d := fposmod(o - centre + 0.5 * period, period) - 0.5 * period
		if absf(d) <= 0.05:
			sum += centre + d  # back into [0, period)
			n += 1
	if n == 0:
		return centre
	return fposmod(sum / float(n), period)


static func _conf(matched: int, total: int, rms: float) -> float:
	var share := float(matched) / float(maxi(total, 1))
	return share * clampf(1.0 - rms * 1000.0 / CONF_FLOOR_MS, 0.0, 1.0)


## How usual a tempo is (log-normal around 120 BPM): the onsets-only fit cannot tell a beat
## from its eighth-note grid — both fit the hits — so an answer far from the usual tempos is
## an octave off more likely than right, and its confidence says so.
static func _tempo_prior(bpm: float) -> float:
	return exp(-0.5 * pow(log(bpm / 120.0) / 0.7, 2.0))
