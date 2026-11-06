class_name MakerSnap
extends RefCounted
## SNAP: the audio's onset (a hit) nearest a place, inside a window. The TIMING mode snaps a
## dragged bar line to it when the drag ends (a key frees the line again). The onsets are
## TaikoAudio.onsets() (CONTRACT A6): sample positions of hits, counted at the audio's own rate —
## the same samples a .tkc's `offset` and `rate` count in. Everything is static and pure:
## inputs -> an answer, no screen state, no drawing.
##
##   nearest(onsets, sample, window) -> int
##       The onset sample nearest `sample` when it is within `window` samples either way,
##       else NONE. Two onsets equally near: the earlier one wins (a hit is what was played).
##   for_time(doc, onsets, audio_s, window_ms) -> int
##       The same for an audio time in seconds (`window_ms` at the doc's rate).
##   for_pos(doc, onsets, p, window_ms) -> int
##       The same for a chart position: where the beat line `p` stands in the audio now
##       (doc.time_of: the file's offset and tempo map). A time before the audio's 0 is
##       measured as sample 0.
##   ms_of(doc, sample, audio_s) -> float
##       A found onset's distance to the time it snapped, in signed ms (+ = the hit is later
##       than the place): the "+N ms" the drag's label shows. NONE-safe: NONE gives 0.0.

const NONE := -1  ## no onset in the window (onset samples are never negative)


## The onset nearest `sample` within +-`window` samples, or NONE.
static func nearest(onsets: PackedInt64Array, sample: int, window: int) -> int:
	if onsets.is_empty() or window < 0:
		return NONE
	var lo := 0
	var hi := onsets.size()
	while hi - lo > 1:  # the last onset at or before sample
		var mid := (lo + hi) >> 1
		if onsets[mid] <= sample:
			lo = mid
		else:
			hi = mid
	var best := NONE
	var bd := window + 1  # beyond the window: not a match
	for k in [lo, lo + 1]:  # the nearest on either side; ties: the earlier (k = lo) keeps it
		if k < 0 or k >= onsets.size():
			continue
		var d := absi(int(onsets[k]) - sample)
		if d < bd:
			bd = d
			best = int(onsets[k])
	return best


## The onset nearest the audio time `audio_s` within +-`window_ms`, or NONE.
static func for_time(doc: TkcDoc, onsets: PackedInt64Array, audio_s: float, window_ms: float) -> int:
	var sample := int(round(audio_s * float(doc.rate)))
	return nearest(onsets, sample, int(round(window_ms * float(doc.rate) / 1000.0)))


## The onset nearest where the chart holds position `p` now, within +-`window_ms`, or NONE.
static func for_pos(doc: TkcDoc, onsets: PackedInt64Array, p: Vector4i, window_ms: float) -> int:
	return for_time(doc, onsets, doc.time_of(p), window_ms)


## A found onset's distance to the time it snapped to, in signed ms (+ = the hit is later).
static func ms_of(doc: TkcDoc, sample: int, audio_s: float) -> float:
	if sample == NONE:
		return 0.0
	return (float(sample) / float(doc.rate) - audio_s) * 1000.0
