class_name SongClock
extends RefCounted
## Maps the system microsecond clock to the audio position being *heard*.
##
## Output latency is the fixed size of Godot's audio buffer plus the audio delay setting, the rest
## of the way to the speaker (see latency()), not
## AudioServer.get_output_latency(): with PulseAudio/PipeWire that reported anywhere from 0 to
## 670 ms from frame to frame (median 264 ms, for an 11 ms buffer), and the notes stuttered
## with it. The setting is 32 ms, measured (PipeWire, the laptop's own output); without it the notes
## ran 55 ms ahead of the music. Calibration can't give it: its offset moves the judging only.
##
## heard(usec) = pos0 + (usec - t0) * speed runs on Time.get_ticks_usec(), which is smooth and
## is also what key presses are stamped with. It is checked every frame against the mixer
## (playback position + time since the last mix - output latency), but single mixer readings
## can't be trusted: some come out tens of ms off (measured: 1 frame in ~350, up to 270 ms),
## and following them made the notes stutter. So:
## - at the start, readings are collected for LOCK seconds and the clock lines up on their
##   median, eased in at up to LOCK_SLEW (an instant 20 ms jump showed when notes were
##   already on screen, e.g. practice starting mid-song);
## - after that it keeps a smoothed estimate, ignores readings far from it, and corrects by
##   running at most MAX_SLEW faster or slower, never by jumping;
## - only a real stall (estimate off by more than STALL for STALL_TIME) jumps.

var player: AudioStreamPlayer
var speed := 1.0
var pos0 := 0.0  ## audio position heard at t0
var t0 := 0  ## usec
var playing := false  ## audio started (it waits while the position is still negative)
var running := false  ## between start() and stop(); stopped clocks never restart the audio
var since_start := 0.0  ## seconds of audio played
var err_ms := 0.0  ## last raw clock-vs-mixer difference, for the debug overlay
var drift_ms := 0.0  ## smoothed difference (what the clock is correcting)
var rejected := 0  ## readings ignored as glitches, for the debug overlay
var log_frames := false  ## --clock-log: print every frame's reading
var step_ms := 0.0  ## how far the clock was moved since the debug report last read it
var was_rejected := false  ## a reading was ignored since then
var on_event := Callable()  ## (kind, text) for the debug report: lock-in, stalls

const LOCK := 0.3  ## s of readings before lining up
const LOCK_SLEW := 0.1  ## lining up runs the clock at most 10% faster/slower
var _lining := 0.0  ## s still to move for the line-up
const OUTLIER := 0.015  ## s from the estimate = ignored
const MAX_SLEW := 0.005  ## at most 0.5% faster/slower while correcting
const STALL := 0.05
const STALL_TIME := 0.3
var _lock: Array[float] = []
var _est := 0.0
var _off_for := 0.0  ## how long readings have been consistently far off
## the player's stream is the song already stretched to `speed` (Stretch: tempo only, pitch kept): it
## plays at 1x, and its position times speed is the song's. Set before start().
var stretched := false


## Hear audio position `from` right away; negative = that many seconds of lead-in first.
func start(p: AudioStreamPlayer, from: float, rate := 1.0) -> void:
	player = p
	speed = rate
	player.pitch_scale = 1.0 if stretched else rate
	Settings.apply_pitch(1.0 if stretched else rate)  # a stretched song needs no shift (and its delay)
	t0 = Time.get_ticks_usec()
	pos0 = from
	running = true
	playing = false
	since_start = 0.0
	_lock.clear()
	_lining = 0.0
	_est = 0.0
	_off_for = 0.0
	rejected = 0
	if from >= 0.0:
		_play(from)


func stop() -> void:
	# without `running`, the next update() took the stopped clock for one still in its
	# lead-in and started the audio again (song playing on under the menu, calibration beeps)
	running = false
	if player:
		player.stop()
	playing = false


func heard(usec: int) -> float:
	return pos0 + (usec - t0) / 1e6 * speed


func now() -> float:
	return heard(Time.get_ticks_usec())


## How long after it is mixed sound is heard, in seconds: Godot's output buffer
## (audio/driver/output_latency rounded to a power-of-two frame count, as the driver does: 5 ms at
## 48 kHz -> 256 frames), then the audio delay setting: the driver's queue, the sound server and
## the sound card.
static func latency() -> float:
	var rate := AudioServer.get_mix_rate()
	var want := float(ProjectSettings.get_setting("audio/driver/output_latency", 15)) * rate / 1000.0
	return nearest_po2(int(want)) / rate + float(Settings.get_v("audio_delay_ms")) / 1000.0 - HitSounds.song_sooner() + Settings.pitch_delay  # + the tempo-only shift's delay, when it is on


## The mixer's idea of what is heard right now (only while playing).
func mixer_heard() -> float:
	var behind := AudioServer.get_time_since_last_mix() - latency()
	if stretched:
		return (player.get_playback_position() + behind) * speed
	return player.get_playback_position() + behind * speed


func _play(at: float) -> void:
	# play() takes effect at the next mix and is heard after the output latency, so start
	# that far ahead; the update loop corrects what's left.
	if stretched:
		player.play(maxf(0.0, at / speed + latency()))
	else:
		player.play(maxf(0.0, at + latency() * speed))
	playing = true


## Once per frame.
func update(delta: float) -> void:
	if not player or not running:
		return
	var h := now()
	if not playing:
		if h >= -latency() * speed and player.stream and h < player.stream.get_length() * (speed if stretched else 1.0):
			_play(h)  # that early, so the song's first moment is heard at 0, not cut
		return
	if not player.playing:
		return
	since_start += delta
	var err := mixer_heard() - h
	err_ms = err * 1000.0
	if log_frames:
		print("clk %d %.6f %.3f" % [Time.get_ticks_usec(), h, err_ms])
	if since_start < 0.05:
		return  # first mixes after play() aren't settled yet
	if since_start < 0.05 + LOCK:
		_lock.append(err)
		return
	if not _lock.is_empty():  # line up once, on the median of the start readings
		_lock.sort()
		_lining = _lock[_lock.size() / 2]
		if on_event.is_valid():
			on_event.call("CLOCK", "lining up on the audio: %+.1f ms, eased in over ~%.0f ms" % [_lining * 1000.0, absf(_lining) / LOCK_SLEW * 1000.0])
		_lock.clear()
		_est = 0.0
		return
	if _lining != 0.0:
		var step_l := clampf(_lining, -LOCK_SLEW * delta, LOCK_SLEW * delta)
		_shift(step_l)
		_est += step_l  # still-pending part shouldn't count as drift
		_lining -= step_l
		return
	if absf(err - _est) > OUTLIER:
		rejected += 1
		was_rejected = true
		_off_for += delta
		if _off_for > STALL_TIME and absf(err) > STALL:  # consistently off: a real stall
			if on_event.is_valid():
				on_event.call("CLOCK", "audio stalled or skipped: jumped %+.1f ms" % (err * 1000.0))
			_shift(err)
			_est = 0.0
			_off_for = 0.0
		return
	_off_for = 0.0
	_est = lerpf(_est, err, minf(1.0, delta * 3.0))  # ~0.3 s smoothing
	var step := clampf(_est, -MAX_SLEW * delta, MAX_SLEW * delta)
	_shift(step)
	drift_ms = _est * 1000.0


## Move the clock by `by` seconds of audio (positive = later); readings move the other way.
func _shift(by: float) -> void:
	step_ms += by * 1000.0
	pos0 += by
	_est -= by
