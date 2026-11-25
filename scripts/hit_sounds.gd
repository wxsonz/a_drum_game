class_name HitSounds
extends RefCounted
## The short sounds (drum keys, the skin's) on the bridge's own output (TaikoDrum, G-010), heard
## sooner than through Godot's mixer and its queue. Streams are decoded once, into a slot each.
## Off (not PulseAudio/PipeWire, a mixer not at 48 kHz, --no-drum-out, it didn't start): play()
## says false and the caller plays through Godot, as before.

const RATE := 48000
const SLOTS := 128
const BLOCK := 128  ## frames a block (2.7 ms): asked of the sound server
const MAX_SECS := 6.0
## The small block makes the whole sound server quicker, the song too: measured 5.8 ms less than the
## Audio delay setting's 32 (which is without it).
const SONG_SOONER := 0.0058

static var _out: TaikoDrum
static var _slots := {}  ## stream -> slot
static var _used: Array = []  ## stream in each slot, oldest first once full
static var _next := 0


static func open() -> void:
	if Settings.args.has("no-drum-out") or AudioServer.get_driver_name() != "PulseAudio" or int(AudioServer.get_mix_rate()) != RATE:
		return
	var o := TaikoDrum.new()
	if o.start(BLOCK):
		_out = o
		_used.resize(SLOTS)


static func close() -> void:
	if _out:
		_out.stop()
	_out = null
	_slots.clear()
	_used.clear()
	_next = 0


static func song_sooner() -> float:
	return SONG_SOONER if _out else 0.0


static func gain(value: float) -> void:
	if _out:
		_out.gain(value)


## the slot holding `stream`, decoding it into one first; -1 when off
static func slot(stream: AudioStream) -> int:
	if _out == null or stream == null:
		return -1
	if _slots.has(stream):
		return _slots[stream]
	var i := _next
	_next = (_next + 1) % SLOTS
	if _used[i] != null:
		_slots.erase(_used[i])
	var pb := stream.instantiate_playback()
	pb.start(0.0)
	_out.sample(i, pb.mix_audio(1.0, int(minf(stream.get_length(), MAX_SECS) * RATE) + 64))
	_used[i] = stream
	_slots[stream] = i
	return i


## false: not played here, use Godot's player
static func play(stream: AudioStream) -> bool:
	var i := slot(stream)
	if i < 0:
		return false
	_out.play(i)
	return true
