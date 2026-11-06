class_name MakerClick
extends Node
## SLOW CLICK: the TIMING mode's metronome at 0.25x / 0.5x / 0.75x, in sync with the slowed
## audio. The beats are the chart's beats in the audio's own seconds (doc.time_of), and the
## clock (the screen's MakerAudio, SongClock under it) reports the position being *heard* —
## so the same beat times serve every speed: at 0.5x the song's second is heard over two wall
## seconds, the beat at audio time t is heard when the clock reads t, and a click started one
## output buffer early is heard on it. What METRO does today (MakerAudio.set_metronome) is the
## same schedule at the screen's speed; this piece is the TIMING mode's own click, so the mode
## can keep it on while the rest of the maker uses METRO as it always did. The clicks are the
## game's two click tones (bar starts high, the beats between low), played on this node's own
## players, one output buffer early (SongClock.latency() * speed of audio), a click further
## behind than LATE_S of wall time dropped, not played late.
##
##   setup(doc, audio)      the chart in hand, and the MakerAudio whose clock and speed it rides
##   set_on(on)             the slow click on / off
##   beats(doc, t0, t1)     static, pure: the chart's beats in [t0, t1) audio seconds
##                          -> {t: PackedFloat64Array, hi: PackedByteArray} (hi: a bar's first)
##   step(heard_s, look_ahead_s) -> Array
##       The schedule's one frame, callable by hand (the probes drive it with a fake clock):
##       every beat up to heard_s + look_ahead_s that has not sounded yet, as
##       {t, hi, late_ms} — late_ms how far past its beat the click will be heard (+ late),
##       in audio ms; the caller sounds them and counts. Beats further behind than LATE_S
##       (wall time) are dropped: they land in `dropped`, never in the return.
##   errors                 PackedFloat64Array: one late_ms per click sounded (the numbers)
##   dropped                how many clicks were given up

const LATE_S := 0.08  ## s of wall time: a click further behind than this is dropped

var errors := PackedFloat64Array()
var dropped := 0

var _doc: TkcDoc
var _audio  ## MakerAudio: the clock (now(), playing, speed) and the doc's revision
var _on := false
var _bt := PackedFloat64Array()  ## the chart's beats, in audio seconds, in order
var _bhi := PackedByteArray()  ## ... 1 where the beat is a bar's first
var _bi := 0  ## the next beat to sound
var _rev := -1
var _hi := AudioStreamPlayer.new()
var _lo := AudioStreamPlayer.new()


func setup(doc: TkcDoc, audio) -> void:
	_doc = doc
	_audio = audio
	_rev = -1
	_bi = 0


func set_on(on: bool) -> void:
	_on = on


func _ready() -> void:
	for p in [_hi, _lo]:
		p.bus = "Drum"
		p.max_polyphony = 4
		add_child(p)
	_hi.stream = MakerAudio._click(1700.0)
	_lo.stream = MakerAudio._click(1050.0)


func _process(_delta: float) -> void:
	if not _on or _audio == null or not _audio.playing:
		return
	for c in step(_audio.now(), SongClock.latency() * _audio.speed):
		(_hi if c.hi else _lo).play()
		errors.append(c.late_ms)


## One frame of the schedule, by hand or from _process. See the API note above.
func step(heard_s: float, look_ahead_s: float) -> Array:
	if _doc == null:
		return []
	if _doc.revision != _rev:
		_rev = _doc.revision
		var all := MakerClick.beats(_doc, -1e9, 1e9)
		_bt = all.t
		_bhi = all.hi
		_bi = 0
	var out: Array = []
	var upto := heard_s + look_ahead_s
	var wall_ms := 1000.0 / maxf(_audio.speed if _audio else 1.0, 0.01)
	while _bi < _bt.size() and _bt[_bi] <= upto:
		# how far past its beat the click will be heard (+ late, wall ms): started now, it is
		# heard one output buffer later — the beat is at (heard + look_ahead) of audio
		var late_ms := (heard_s + look_ahead_s - _bt[_bi]) * wall_ms
		if late_ms > LATE_S * 1000.0:
			dropped += 1  # way behind: a hitch or a seek — gone, not played late
		else:
			out.append({"t": _bt[_bi], "hi": _bhi[_bi] == 1, "late_ms": late_ms})
		_bi += 1
	return out


## The chart's beats in [t0, t1) audio seconds: {t, hi}. Pure and speed-free: the same list
## serves every speed. Before bar 1 the beat list is empty (nothing to click there).
static func beats(doc: TkcDoc, t0: float, t1: float) -> Dictionary:
	var t := PackedFloat64Array()
	var hi := PackedByteArray()
	var bar := 1
	while bar < TkcPos.BAR_CAP:
		var t0b := doc.time_of(Vector4i(bar, 0, 0, 1))
		if t0b > t1:
			break
		for i in doc.beats_in(bar):
			var bt := doc.time_of(Vector4i(bar, i, 0, 1))
			if bt < t0 or bt >= t1:
				continue
			t.append(bt)
			hi.append(1 if i == 0 else 0)
		bar += 1
	return {"t": t, "hi": hi}
