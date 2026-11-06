class_name MakerTap
extends RefCounted
## Tap tempo: the BPM of the last taps. A tap is a quarter note. A pause of more than GAP seconds
## starts a new count; only the last MAX taps are used, so a slip early on is forgotten. The
## BPM is (taps - 1) quarter notes over the time from the first of those taps to the last.

const MAX := 8
const GAP := 2.0  ## s: a longer pause than this and the next tap is the first of a new count
const MIN_GAP := 0.06  ## s: a tap this soon after the last one is the same beat, not a new one (a
##                            1 ms span would be a 60000 BPM tempo, and the canvas would paint it)

var times := PackedFloat64Array()  ## seconds, any clock that only goes forward


func tap(now: float) -> void:
	if not times.is_empty():
		var last: float = times[times.size() - 1]
		if now - last < MIN_GAP:
			return  # two taps inside one frame (or a mash): one beat, so the span is not 1 ms
		if now - last > GAP:
			times.clear()
	times.append(now)
	if times.size() > MAX:
		times.remove_at(0)


func clear() -> void:
	times.clear()


func count() -> int:
	return times.size()


## 0 until there are two taps. Rounded to 2 decimals, as it would be written in a chart.
func bpm() -> float:
	var n := times.size()
	if n < 2:
		return 0.0
	var span := times[n - 1] - times[0]
	if span <= 0.0:
		return 0.0
	return roundf(float(n - 1) * 60.0 / span * 100.0) / 100.0


## seconds since the last tap (a card showing the taps fades after a while)
func since(now: float) -> float:
	return 1e9 if times.is_empty() else now - times[times.size() - 1]
