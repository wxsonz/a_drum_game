class_name MakerAudio
extends Node
## The maker's sound: the song, driven by the game's song clock (scripts/song_clock.gd), the
## game's drum sounds for the notes as they pass, and a metronome click on every beat of the
## chart's timing. `now()` is the audio time (seconds) being heard: the playhead.
##
## Sounds are started `SongClock.latency()` early, as the clock starts the song: a sound played at
## clock time t is heard one output buffer later, so it is played when the clock reaches t minus
## that. One that is already more than LATE seconds behind (a hitch, a seek) is dropped, not played
## late. A change to the chart while playing (an edit, a timing nudge) rebuilds the lists and
## carries on from where the clock is.

signal ended

const LATE := 0.08

var doc: TkcDoc
var grid: MakerGrid
var length := 0.0  ## seconds of audio
var rest_t := 0.0  ## where the playhead rests when not playing
var speed := 1.0
var metronome := false
var click_off := false  ## TIMING's own slow click sounds the beats: this one stays silent
var playing := false
var clock := SongClock.new()

var _song := AudioStreamPlayer.new()
var _drums := {}  ## 0 d, 1 k -> player
var _hi := AudioStreamPlayer.new()
var _lo := AudioStreamPlayer.new()
var _ev_t := PackedFloat64Array()  ## the notes' times, in order
var _ev_k := PackedByteArray()  ## 0 don, 1 ka
var _ei := 0  ## the next note to sound
var _rev := -1
var _cut := 0.0  ## the clock time everything before has been dealt with
var _bb := 1  ## the next beat: bar, beat, time
var _bk := 0
var _bt := 0.0
var played := 0  ## sounds started (the probe counts them)
var clicks := 0


func _ready() -> void:
	_song.bus = "Song"
	add_child(_song)
	for c in [0, 1]:
		var p := AudioStreamPlayer.new()
		p.bus = "Drum"
		p.max_polyphony = 8
		p.stream = Sounds.drum("d" if c == 0 else "k")
		add_child(p)
		_drums[c] = p
	for pair in [[_hi, 1700.0], [_lo, 1050.0]]:
		var p: AudioStreamPlayer = pair[0]
		p.bus = "Drum"
		p.max_polyphony = 4
		p.stream = _click(pair[1])
		add_child(p)


func setup(d: TkcDoc, g: MakerGrid, stream: AudioStream) -> void:
	stop()
	doc = d
	grid = g
	_song.stream = stream
	length = stream.get_length() if stream else 0.0
	rest_t = 0.0
	_rev = -1


## a short decaying click
static func _click(freq: float) -> AudioStreamWAV:
	var rate := Sounds.RATE
	var n := int(rate * 0.045)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in n:
		var t := float(i) / rate
		bytes.encode_s16(i * 2, int(sin(TAU * freq * t) * 0.5 * pow(0.002 / 0.5, t / 0.045) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = bytes
	return w


## the audio time heard now
func now() -> float:
	return clock.now() if playing else rest_t


## Hear the song from `t` (negative: that many seconds of silence first).
func play_from(t: float) -> void:
	if _song.stream == null:
		return
	clock.stop()
	playing = true
	_cut = t
	clock.start(_song, t, speed)
	_rev = doc.revision
	_build_events()
	_seek_beats(t)


func pause() -> void:
	if not playing:
		return
	rest_t = clampf(clock.now(), 0.0, length)
	stop()


func stop() -> void:
	clock.stop()
	playing = false


func set_speed(v: float) -> void:
	if is_equal_approx(v, speed):
		return
	speed = v
	if playing:
		play_from(clock.now())


func set_metronome(on: bool) -> void:
	metronome = on
	if on and playing:
		_seek_beats(_cut)


## TIMING's slow click (MakerClick) is sounding the beats: this one is held silent, so a beat is
## not clicked twice, and the beat cursor goes back on the clock when the hold is lifted.
func set_click_off(off: bool) -> void:
	if off == click_off:
		return
	click_off = off
	if playing:
		_seek_beats(clock.now())


## once per frame
func update(delta: float) -> void:
	if not playing:
		return
	clock.update(delta)
	var h := clock.now()
	var upto := h + SongClock.latency() * speed
	if doc.revision != _rev:
		_rev = doc.revision
		_build_events()
		_seek_beats(_cut)
	while _ei < _ev_t.size() and _ev_t[_ei] <= upto:
		if upto - _ev_t[_ei] < LATE:
			(_drums[_ev_k[_ei]] as AudioStreamPlayer).play()
			played += 1
		_ei += 1
	while metronome and not click_off and _bt <= upto:
		if (upto - _bt) / maxf(speed, 0.01) < LATE:  # wall time: LATE is in audio seconds, so
			# at 0.25x it let a click sound up to 0.32 s of wall late (the slow click's fix)
			(_hi if _bk == 0 else _lo).play()
			clicks += 1
		_next_beat()
	_cut = upto
	if h >= length + 0.2 or (h >= length and not _song.playing):
		rest_t = length
		stop()
		ended.emit()


## the don and ka the chart plays, with their times (the notes written one by one, then a
## pattern's: the doc's own order is the time order)
func _build_events() -> void:
	_ev_t.clear()
	_ev_k.clear()
	for n in doc.expanded():
		if n.kind < TkcCheck.KIND_ROLL:
			_ev_t.append(doc.time_of(n.pos))
			_ev_k.append(0 if n.kind == TkcCheck.KIND_DON or n.kind == TkcCheck.KIND_DON_BIG else 1)
	_ei = _ev_t.bsearch(_cut)


## the first beat at or after audio time t
func _seek_beats(t: float) -> void:
	var q := grid.q_of_t(t)
	if q <= 0.0:
		_bb = 1
		_bk = 0
	else:
		_bb = grid.bar_of_q(q)
		var span := 4.0 / float(grid.bar_den[_bb])
		_bk = int(ceil((q - grid.bar_q[_bb]) / span - 1e-9))
		if _bk >= grid.beats(_bb):
			_bb += 1
			_bk = 0
	_beat_time()


func _next_beat() -> void:
	_bk += 1
	if _bk >= grid.beats(_bb):
		_bk = 0
		_bb += 1
	_beat_time()


func _beat_time() -> void:
	_bt = INF if _bb >= TkcPos.BAR_CAP else doc.time_of(Vector4i(_bb, _bk, 0, 1))
