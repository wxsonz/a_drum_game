class_name Sounds
extends RefCounted
## Generated sounds: the built-in drum (same recipe as the web player's) and the click track
## used by calibration (one stream, so click times are exact in the audio).

const RATE := 44100


static func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = bytes
	return w


## Pitch sweep with an exponential fade: don = low sine 150->60 Hz, ka = triangle 900->600 Hz.
static func drum(color: String) -> AudioStreamWAV:
	var don := color == "d"
	var f0 := 150.0 if don else 900.0
	var f1 := 60.0 if don else 600.0
	var n := int(RATE * 0.11)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := f0 * pow(f1 / f0, minf(t / 0.08, 1.0))
		phase += f / RATE
		var x := sin(TAU * phase) if don else 1.0 - 4.0 * absf(fmod(phase, 1.0) - 0.5)
		out[i] = x * 0.35 * pow(0.001 / 0.35, minf(t / 0.1, 1.0))
	return _wav(out)


## `count` clicks every `beat` seconds starting at `lead`; every 4th one higher.
static func clicks(lead: float, beat: float, count: int) -> AudioStreamWAV:
	var out := PackedFloat32Array()
	out.resize(int(RATE * (lead + beat * count + 0.5)))
	var len := int(RATE * 0.05)
	for k in count:
		var start := int(RATE * (lead + k * beat))
		var f := 1500.0 if k % 4 == 0 else 1000.0
		for i in len:
			var t := float(i) / RATE
			out[start + i] = sin(TAU * f * t) * 0.4 * pow(0.001 / 0.4, t / 0.05)
	return _wav(out)
