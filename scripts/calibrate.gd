class_name Calibrate
extends Node2D
## Tap F/J along to 32 clicks. Taps go through the same clock and key timing as gameplay, so
## the median error is exactly the offset to use (positive = you're heard/hit late).

signal done

const BPM := 100.0
const CLICKS := 32
const SKIP := 4  # warm-up clicks not counted
const LEAD := 1.2

var clock := SongClock.new()
var player := AudioStreamPlayer.new()
var errs: Array[float] = []
var state := "ready"  # ready | tapping | result
var result := {}
var font: Font


func _ready() -> void:
	font = ThemeDB.fallback_font
	player.bus = "Drum"
	player.stream = Sounds.clicks(LEAD, 60.0 / BPM, CLICKS)
	add_child(player)


func begin() -> void:
	errs.clear()
	result = {}
	state = "tapping"
	clock.start(player, 0.0)


func _process(delta: float) -> void:
	clock.update(delta)
	if state == "tapping" and clock.now() > LEAD + CLICKS * 60.0 / BPM + 0.4:
		_finish()
	if Settings.render_due:
		queue_redraw()


func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	var usec := Time.get_ticks_usec()
	get_viewport().set_input_as_handled()
	if Settings.keymap().has(int(event.physical_keycode)):  # any drum key
		if state == "tapping":
			var beat := 60.0 / BPM
			var t := clock.heard(usec)
			var k := roundi((t - LEAD) / beat)
			if k >= SKIP and k < CLICKS:
				errs.append(t - (LEAD + k * beat))
		elif state == "ready":
			begin()
		return
	match event.physical_keycode:
		KEY_SPACE, KEY_R:
			begin()
		KEY_ENTER, KEY_KP_ENTER:
			if state == "result" and result.has("offset"):
				Settings.set_v("offset_ms", result.offset)
			clock.stop()
			done.emit()
		KEY_ESCAPE:
			clock.stop()
			done.emit()


func _finish() -> void:
	state = "result"
	clock.stop()
	if errs.size() < 12:
		result = {"text": "Only %d taps landed near a click. Space to try again; tap on every click." % errs.size()}
		return
	var ms: Array = errs.map(func(x): return x * 1000.0)
	ms.sort()
	var med: float = ms[ms.size() / 2]
	var mid := ms.slice(int(ms.size() * 0.1), int(ceil(ms.size() * 0.9)))
	var mean := 0.0
	for x in mid:
		mean += x
	mean /= mid.size()
	var sd := 0.0
	for x in mid:
		sd += (x - mean) ** 2
	sd = sqrt(sd / mid.size())
	var off := roundi(med)
	result = {
		"offset": off,
		"text": "You hit %d ms %s on average (spread ±%d ms). Enter: use %d ms as the offset · Space: again · Esc: keep %d ms." % [
			absi(off), "late" if off >= 0 else "early", roundi(sd), off, int(Settings.get_v("offset_ms"))],
	}
	if sd > 25:
		result.text += "\nThe spread is wide, so another run may give a steadier number."
	print("calibration: median %d ms, spread %.1f ms, %d taps" % [off, sd, errs.size()])


func _draw() -> void:
	var W := get_viewport_rect().size.x
	var H := get_viewport_rect().size.y
	draw_rect(Rect2(0, 0, W, H), Palette.bg)
	var c := Vector2(W / 2.0, H / 2.0)
	draw_string(font, Vector2(0, 150), "Calibrate", HORIZONTAL_ALIGNMENT_CENTER, W, 40, Palette.paper)
	var text := ""
	match state:
		"ready": text = "Tap a drum key on every click: %d clicks, the first %d are a warm-up.\nPress a drum key to begin. Esc to go back." % [CLICKS, SKIP]
		"tapping": text = "%d taps" % errs.size()
		"result": text = result.text
	draw_multiline_string(font, Vector2(W * 0.15, 230), text, HORIZONTAL_ALIGNMENT_CENTER, W * 0.7, 22, -1, Palette.mist)
	if state == "tapping":
		# pulse on the beat, from the same clock
		var beat := 60.0 / BPM
		var p := fposmod(clock.now() - LEAD, beat) / beat
		var r := 40.0 + 30.0 * (1.0 - minf(p * 4.0, 1.0)) if clock.now() >= LEAD - 0.05 else 40.0
		draw_circle(c + Vector2(0, 80), r, Color("#ff5b3a"), true, -1, true)
