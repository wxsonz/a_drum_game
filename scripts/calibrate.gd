class_name Calibrate
extends Node2D
## Tap F/J along to 32 clicks. Taps go through the same clock and key timing as gameplay, so
## the median error is exactly the offset to use (positive = you're heard/hit late).

signal done

const BPM := 100.0
const CLICKS := 32
const SKIP := 4  # warm-up clicks not counted
const LEAD := 1.2

const POSTER_W := 1060.0
const POSTER_H := 600.0
const POSTER_ROT := -0.010  # subtle tilt like mockup E

var clock := SongClock.new()
var player := AudioStreamPlayer.new()
var errs: Array[float] = []
var state := "ready"  # ready | tapping | result
var result := {}
var font: Font

var _slab_pts: PackedVector2Array


func _ready() -> void:
	font = ThemeDB.fallback_font
	player.bus = "Drum"
	player.stream = Sounds.clicks(LEAD, 60.0 / BPM, CLICKS)
	add_child(player)
	# Hero slab on shared slant (SLANT = 0.171): y0=125, y1=485 (height 360, lean 61.5 px)
	_slab_pts = UI.slant_pts(88.0, 560.0, 125.0, 485.0)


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
	var usec := Settings.pressed_usec(int(event.physical_keycode))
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
		"spread": roundi(sd),
		"count": errs.size(),
		"text": "You hit %d ms %s on average (spread ±%d ms). Enter: use %d ms as the offset · Space: again · Esc: keep %d ms." % [
			absi(off), "late" if off >= 0 else "early", roundi(sd), off, int(Settings.get_v("offset_ms"))],
	}
	if sd > 25:
		result.text += "\nThe spread is wide, so another run may give a steadier number."
	print("calibration: median %d ms, spread %.1f ms, %d taps" % [off, sd, errs.size()])


func _draw() -> void:
	var W := get_viewport_rect().size.x
	var H := get_viewport_rect().size.y

	# 1. Dark wall background
	draw_rect(Rect2(0, 0, W, H), Palette.PRINT_INK)

	# 2. Paper poster on the wall
	var centre := Vector2(W * 0.5, H * 0.5)
	var psize := Vector2(POSTER_W, POSTER_H)
	UI.poster(self, centre, psize, POSTER_ROT, Palette.PRINT_STOCK)

	_draw_poster_content()

	UI.poster_end(self)


func _draw_poster_content() -> void:
	# Header
	UI.icon(self, "calibrate", Vector2(48, 40), 16, Palette.PRINT_INK)
	UI.text(self, "CALIBRATE", Vector2(66, 45), 13, Palette.PRINT_INK, UI.CAPS)

	match state:
		"ready":
			UI.text(self, "CALIBRATE", Vector2(48, 86), 34, Palette.PRINT_INK, UI.BOLD)
		"tapping":
			UI.text(self, "TAPPING", Vector2(48, 86), 34, Palette.PRINT_INK, UI.BOLD)
		"result":
			UI.text(self, "RESULT", Vector2(48, 86), 34, Palette.PRINT_INK, UI.BOLD)

	# Hero Slab (left / center)
	_draw_hero_slab()

	# Right-side stat panels
	_draw_side_panels()

	# Foot ink band
	_draw_foot_band()


func _draw_hero_slab() -> void:
	UI.fill(self, _slab_pts, Palette.PRINT_INK)
	# Halftone is baked into _screens once on first frame and reused
	UI.halftone_in(self, _slab_pts, 14.0, 5.0, Vector3(-0.2, 0.0015, 0.0), Color(Palette.PRINT_PLATE, 0.45))

	match state:
		"ready":
			UI.text(self, "CURRENT", Vector2(106, 162), 12, Palette.PRINT_GREY, UI.CAPS)
			var cur_off := int(Settings.get_v("offset_ms"))
			var cur_str := ("%+d" if cur_off != 0 else "%d") % cur_off
			UI.text(self, cur_str, Vector2(106, 320), UI.HERO, Palette.PRINT_PAPER, UI.NUM)
			var tw_num := UI.tw(cur_str, UI.HERO, UI.NUM)
			UI.text(self, "MS", Vector2(116 + tw_num, 305), 26, Palette.PRINT_GREY, UI.CAPS)
			UI.text(self, "IN SETTINGS", Vector2(76, 442), 12, Palette.PRINT_GREY, UI.CAPS)

		"tapping":
			UI.text(self, "TAPS", Vector2(106, 162), 12, Palette.PRINT_GREY, UI.CAPS)
			var count_str := "%d" % errs.size()
			UI.text(self, count_str, Vector2(106, 320), UI.HERO, Palette.PRINT_PAPER, UI.NUM)
			var tw_cnt := UI.tw(count_str, UI.HERO, UI.NUM)
			UI.text(self, "TAPS", Vector2(116 + tw_cnt, 305), 26, Palette.PRINT_GREY, UI.CAPS)
			UI.text(self, "OF %d MEASURED" % (CLICKS - SKIP), Vector2(76, 442), 12, Palette.PRINT_GREY, UI.CAPS)

		"result":
			if result.has("offset"):
				UI.text(self, "OFFSET", Vector2(106, 162), 12, Palette.PRINT_GREY, UI.CAPS)
				var off: int = result.offset
				var off_str := ("%+d" if off != 0 else "%d") % off
				UI.text(self, off_str, Vector2(106, 320), UI.HERO, Palette.PRINT_PAPER, UI.NUM)
				var tw_off := UI.tw(off_str, UI.HERO, UI.NUM)
				UI.text(self, "MS", Vector2(116 + tw_off, 305), 26, Palette.PRINT_GREY, UI.CAPS)
				var eval := ("%d MS LATE" % off) if off > 0 else (("%d MS EARLY" % absi(off)) if off < 0 else "ON TIME")
				UI.text(self, eval, Vector2(76, 442), 14, Palette.PRINT_PAPER, UI.BOLD)
			else:
				UI.text(self, "STATUS", Vector2(106, 162), 12, Palette.PRINT_GREY, UI.CAPS)
				UI.text(self, "<12", Vector2(106, 320), UI.HERO, Palette.PRINT_PAPER, UI.NUM)
				var tw_low := UI.tw("<12", UI.HERO, UI.NUM)
				UI.text(self, "TAPS", Vector2(116 + tw_low, 305), 26, Palette.PRINT_GREY, UI.CAPS)
				UI.text(self, "TOO FEW TAPS", Vector2(76, 442), 12, Palette.PRINT_GREY, UI.CAPS)


func _draw_side_panels() -> void:
	var px := 580.0
	var pw := 430.0
	var ph := 105.0

	var p1_r := Rect2(px, 125.0, pw, ph)
	var p2_r := Rect2(px, 245.0, pw, ph)
	var p3_r := Rect2(px, 365.0, pw, ph)

	for pr in [p1_r, p2_r, p3_r]:
		var pts := UI.cut_panel_pts(pr)
		UI.fill(self, pts, Color(Palette.PRINT_INK, 0.04))
		UI.outline(self, pts, Color(Palette.PRINT_INK, 0.22), 1.0)

	var now := clock.now()
	var current_click := 0
	if now >= LEAD:
		current_click = clamp(int((now - LEAD) / (60.0 / BPM)) + 1, 0, CLICKS)

	match state:
		"ready":
			# Panel 1: Total clicks
			UI.text(self, "CLICKS", Vector2(px + 24, 155), 11, Palette.PRINT_PLATE, UI.CAPS)
			UI.text(self, "%d" % CLICKS, Vector2(px + 24, 195), 28, Palette.PRINT_INK, UI.NUM)
			UI.text(self, "100 BPM", Vector2(px + 24, 218), 12, Palette.PRINT_PLATE)

			# Panel 2: Warm-up
			UI.text(self, "WARM-UP", Vector2(px + 24, 275), 11, Palette.PRINT_PLATE, UI.CAPS)
			UI.text(self, "%d" % SKIP, Vector2(px + 24, 315), 28, Palette.PRINT_INK, UI.NUM)
			UI.text(self, "first clicks skipped", Vector2(px + 24, 338), 12, Palette.PRINT_PLATE)

			# Panel 3: Keys
			UI.text(self, "KEYS", Vector2(px + 24, 395), 11, Palette.PRINT_PLATE, UI.CAPS)
			UI.text(self, Settings.keys_text(), Vector2(px + 24, 435), 24, Palette.PRINT_INK, UI.BOLD)

		"tapping":
			# Panel 1: Progress
			var rem := maxi(0, CLICKS - current_click)
			UI.text(self, "CLICKS", Vector2(px + 24, 155), 11, Palette.PRINT_PLATE, UI.CAPS)
			UI.text(self, "%d / %d" % [current_click, CLICKS], Vector2(px + 24, 195), 28, Palette.PRINT_INK, UI.NUM)
			UI.text(self, "%d left" % rem, Vector2(px + 24, 218), 12, Palette.PRINT_PLATE)

			# Panel 2: Pulse (monochrome: ink disc with ink ring)
			UI.text(self, "PULSE", Vector2(px + 24, 275), 11, Palette.PRINT_PLATE, UI.CAPS)
			UI.text(self, "100 BPM", Vector2(px + 24, 315), 28, Palette.PRINT_INK, UI.NUM)

			var beat := 60.0 / BPM
			var p := fposmod(now - LEAD, beat) / beat
			var r := 18.0 + 12.0 * (1.0 - minf(p * 4.0, 1.0)) if now >= LEAD - 0.05 else 18.0
			var pulse_c := Vector2(px + pw - 65, 297)
			draw_circle(pulse_c, r, Palette.PRINT_INK, true, -1, true)
			draw_arc(pulse_c, 34.0, 0.0, TAU, 32, Color(Palette.PRINT_INK, 0.3), 1.5, true)

			# Panel 3: Status
			UI.text(self, "STATUS", Vector2(px + 24, 395), 11, Palette.PRINT_PLATE, UI.CAPS)
			var status_str := "WARM-UP" if current_click <= SKIP else "MEASURING"
			UI.text(self, status_str, Vector2(px + 24, 435), 22, Palette.PRINT_INK, UI.BOLD)
			var sub_str := "clicks 1-%d" % SKIP if current_click <= SKIP else "counting taps"
			UI.text(self, sub_str, Vector2(px + 24, 458), 12, Palette.PRINT_PLATE)

		"result":
			# Panel 1: Spread
			UI.text(self, "SPREAD", Vector2(px + 24, 155), 11, Palette.PRINT_PLATE, UI.CAPS)
			if result.has("spread"):
				UI.text(self, "±%d MS" % result.spread, Vector2(px + 24, 195), 28, Palette.PRINT_INK, UI.NUM)
				if result.spread > 25:
					UI.text(self, "wide", Vector2(px + 24, 218), 12, Palette.PRINT_PLATE)
				else:
					UI.text(self, "steady", Vector2(px + 24, 218), 12, Palette.PRINT_PLATE)
			else:
				UI.text(self, "--", Vector2(px + 24, 195), 28, Palette.PRINT_INK, UI.NUM)

			# Panel 2: Taps hit
			UI.text(self, "TAPS", Vector2(px + 24, 275), 11, Palette.PRINT_PLATE, UI.CAPS)
			UI.text(self, "%d / %d" % [result.get("count", errs.size()), CLICKS - SKIP], Vector2(px + 24, 315), 28, Palette.PRINT_INK, UI.NUM)
			if result.get("count", errs.size()) < 12:
				UI.text(self, "too few", Vector2(px + 24, 338), 12, Palette.PRINT_PLATE)
			else:
				UI.text(self, "enough", Vector2(px + 24, 338), 12, Palette.PRINT_PLATE)

			# Panel 3: Previous
			UI.text(self, "KEEP", Vector2(px + 24, 395), 11, Palette.PRINT_PLATE, UI.CAPS)
			var prev := int(Settings.get_v("offset_ms"))
			UI.text(self, "%d MS" % prev, Vector2(px + 24, 435), 26, Palette.PRINT_INK, UI.NUM)
			UI.text(self, "current setting", Vector2(px + 24, 458), 12, Palette.PRINT_PLATE)


func _draw_foot_band() -> void:
	UI.ink_band(self, Rect2(0, 520, POSTER_W, 80), Palette.PRINT_INK)

	var y_text := 564.0

	match state:
		"ready":
			UI.text(self, "Tap a drum key on every click: %d clicks, first %d are a warm-up." % [CLICKS, SKIP],
				Vector2(35, y_text), 13, Palette.PRINT_GREY)
			var kx := 750.0
			kx = UI.keycap(self, "SPACE", "START", kx, y_text, Palette.PRINT_PAPER, Palette.PRINT_GREY)
			UI.keycap(self, "ESC", "BACK", kx, y_text, Palette.PRINT_PAPER, Palette.PRINT_GREY)

		"tapping":
			UI.text(self, "Tap on every click. Stops automatically.",
				Vector2(35, y_text), 13, Palette.PRINT_GREY)
			var kx := 630.0
			kx = UI.keycap(self, Settings.keys_text().replace(" ", " / "), "TAP", kx, y_text, Palette.PRINT_PAPER, Palette.PRINT_GREY)
			kx = UI.keycap(self, "SPACE", "RESTART", kx, y_text, Palette.PRINT_PAPER, Palette.PRINT_GREY)
			UI.keycap(self, "ESC", "CANCEL", kx, y_text, Palette.PRINT_PAPER, Palette.PRINT_GREY)

		"result":
			if result.has("offset"):
				if result.get("spread", 0) > 25:
					UI.text(self, "Spread is wide (±%d ms); another run may give a steadier number." % result.spread,
						Vector2(35, y_text), 13, Palette.PRINT_GREY)
				else:
					UI.text(self, "Hit %d ms %s on average (spread ±%d ms)." % [
						absi(result.offset), "late" if result.offset >= 0 else "early", result.spread],
						Vector2(35, y_text), 13, Palette.PRINT_GREY)
			else:
				UI.text(self, "Only %d taps landed near a click. Space to try again." % errs.size(),
					Vector2(35, y_text), 13, Palette.PRINT_GREY)

			var kx := 540.0
			if result.has("offset"):
				kx = UI.keycap(self, "ENTER", "USE %d MS" % result.offset, kx, y_text, Palette.PRINT_PAPER, Palette.PRINT_GREY)
			kx = UI.keycap(self, "SPACE", "AGAIN", kx, y_text, Palette.PRINT_PAPER, Palette.PRINT_GREY)
			UI.keycap(self, "ESC", "KEEP %d MS" % int(Settings.get_v("offset_ms")), kx, y_text, Palette.PRINT_PAPER, Palette.PRINT_GREY)
