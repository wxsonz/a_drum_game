class_name PracticePage
extends Control
## Practice: pick the part of a song to play, on a streamlined, read-only view of its chart. The page
## sits between the song list and the play screen: PLAY comes back here when the run ends (or is left
## with Esc); only Esc here, or BACK, goes back to the song list.
##
## The whole song is a strip at the top (notes a second, the bar numbers, the part); under it, the
## part and a little either side, zoomed: the bars, beats, their numbers and every note. The part is a
## rectangle with a grabber at each end. Drag an end, or the middle to move it, freely to any time;
## hold Shift to snap to the grid (beats with STEP on BEAT, else bars): SNAP shows while it does.
## Dragging past either side of the zoom keeps panning that way. A click on the strip moves the part
## there (same length), and dragging on it carries it along.
## FROM and TO: click to type a bar; - / + make the part shorter or longer by the step (a beat, 1 bar
## or 4 bars, to the next grid line). LISTEN plays the part's audio, LOOP plays it again after each
## run (until a run is left with Esc), PLAY starts it: the core runs the exact time span.
##
## Keys: left/right move the part by the step, Shift+left/right make it shorter/longer, Enter / F / J
## play, L listen, Esc back. Picks are kept per song and course for this session.

signal done
signal play(entry: Dictionary, course_name: String, opts: Dictionary)

const UNITS := [["BEAT", 0], ["1 BAR", 1], ["4 BARS", 4]]  ## [label, bars] (0 = a beat)
const STRIP := Rect2(40.0, 96.0, 1200.0, 64.0)  ## the whole song
const ZOOM := Rect2(40.0, 196.0, 1200.0, 210.0)  ## the part, zoomed
const ROW_Y := 440.0  ## FROM / TO / step
const ACT_Y := 560.0  ## speed, loop, listen, play
const GRAB_W := 14.0
const MARGIN_BARS := 2  ## bars shown either side of the part in the zoom
const PAN_EDGE := 36.0  ## px from the zoom's side where a drag starts panning
const PAN_SPEED := 2.5  ## zoom widths a second at full push

var browser: Browser  ## the speed and AUTO are the song list's
var entry := {}
var course := {}
var course_name := ""
var offset := 0.0  ## chart seconds - audio seconds (the TJA OFFSET)
var bars: Array = []  ## [{m, t, bpm}] the course's measures
var notes: Array = []  ## the course's notes (t, kind, end)
var song_end := 0.0
var from_t := 0.0  ## the part, chart seconds
var to_t := 1.0
var unit_i := 1
var loop := false
var _beats := PackedFloat64Array()  ## every beat's time (the snap grid on BEAT)
var _picks := {}  ## "dir|course" -> [from_t, to_t]: kept for this session
var _audio := AudioStreamPlayer.new()
var _song: AudioStream  ## the song as it is (LISTEN at 1x, or with SPEED; TEMPO plays a stretched copy)
var _scale := 1.0  ## song seconds per second of what _audio plays (the stretch's rate, else 1)
var _listen_end := 0.0
var _hits: Array = []
var _hover := ""
var _drag := ""  ## "", "from", "to", "move", "strip"
var _grab_dt := 0.0  ## a move: where in the part it was grabbed (s from from_t)
var _view := Vector2()  ## the zoom's time span (held while dragging; it pans at the sides)
var _dens := PackedFloat32Array()
var _edit: LineEdit
var _edit_which := ""


func _ready() -> void:
	_audio.bus = "Song"
	add_child(_audio)
	var vp := get_viewport()
	size = vp.get_visible_rect().size
	vp.size_changed.connect(func(): size = vp.get_visible_rect().size)


## main: the song's chart is read (and its audio, for LISTEN): show it, with the part last picked
func open(e: Dictionary, parsed: Dictionary, cname: String, audio: AudioStream) -> void:
	entry = e
	course_name = cname
	course = parsed.courses[0]
	for c in parsed.courses:
		if c.name == cname or (cname == "Ura" and c.name == "Edit"):
			course = c
	offset = float(parsed.get("offset", 0.0))
	bars = course.get("measures", [])
	notes = course.get("notes", [])
	song_end = float(course.get("end", 0.0))
	if not bars.is_empty():
		song_end = maxf(song_end, float(bars[-1].t) + 2.0)
	_build_beats()
	_audio.stop()
	_audio.stream = audio
	_song = audio
	_scale = 1.0
	var pick: Array = _picks.get(_key(), [])
	if pick.size() == 2:
		from_t = pick[0]
		to_t = pick[1]
	else:  # first time on this chart: its busiest 4 bars
		var m := _busiest(4)
		from_t = _bar_t(m)
		to_t = _bar_t(m + 4)
	_clamp()
	_build_density()
	_reframe()  # the first look: the part and a little either side
	visible = true


## back from a run: the page as it was
func come_back() -> void:
	visible = true


func _key() -> String:
	return "%s|%s" % [entry.get("dir", ""), course_name]


func _last_bar() -> int:
	return int(bars[-1].m) if not bars.is_empty() else 1


func _bar_t(m: int) -> float:
	## where bar m starts (the song's end for m past the last bar)
	if bars.is_empty():
		return 0.0
	if m > _last_bar():
		return song_end
	for b in bars:
		if int(b.m) >= m:
			return float(b.t)
	return song_end


func _bar_at(t: float) -> int:
	var m := 1
	for b in bars:
		if float(b.t) <= t + 1e-6:
			m = int(b.m)
	return m


func _build_beats() -> void:
	_beats.clear()
	for i in bars.size():
		var t0 := float(bars[i].t)
		var t1 := float(bars[i + 1].t) if i + 1 < bars.size() else song_end
		var beat := 60.0 / maxf(1.0, float(bars[i].get("bpm", 120.0)))
		var t := t0
		while t < t1 - beat * 0.25:
			_beats.append(t)
			t += beat
	_beats.append(song_end)


func _busiest(n: int) -> int:
	var best := 1
	var most := -1
	for b in bars:
		var m := int(b.m)
		var t0 := _bar_t(m)
		var t1 := _bar_t(m + n)
		var c := 0
		for nt in notes:
			if float(nt.t) >= t0 and float(nt.t) < t1:
				c += 1
		if c > most:
			most = c
			best = m
	return best


func _clamp() -> void:
	from_t = clampf(from_t, 0.0, song_end - 0.25)
	to_t = clampf(to_t, from_t + 0.25, song_end)  # at least a quarter second
	_picks[_key()] = [from_t, to_t]


## the snap grid: every beat on BEAT, else every bar start
func _grid() -> PackedFloat64Array:
	if UNITS[unit_i][1] == 0:
		return _beats
	var g := PackedFloat64Array()
	for b in bars:
		g.append(float(b.t))
	g.append(song_end)
	return g


func _snap(t: float) -> float:
	var g := _grid()
	var best := t
	var bd := INF
	for x in g:
		if absf(x - t) < bd:
			bd = absf(x - t)
			best = x
	return best


## the next grid line past t, n lines on, in direction d (+1 later, -1 earlier)
func _step_t(t: float, d: int, n: int) -> float:
	var g := _grid()
	var at := t
	for k in n:
		var nxt := at
		if d > 0:
			for x in g:
				if x > at + 1e-6:
					nxt = x
					break
		else:
			for i in range(g.size() - 1, -1, -1):
				if g[i] < at - 1e-6:
					nxt = g[i]
					break
		at = nxt
	return at


func _step_n() -> int:
	return maxi(1, UNITS[unit_i][1])


## the zoom shows the part and MARGIN_BARS either side
## after the part changed: the zoom keeps its scale and only slides so the part is in view (if the
## part is wider than the zoom, the zoom shows its start)
func _keep_in_view() -> void:
	var w := _view.y - _view.x
	var pad := w * 0.06
	if to_t - from_t > w - 2.0 * pad:
		_view = Vector2(from_t - pad, from_t - pad + w)
	elif from_t < _view.x + pad:
		_view = Vector2(from_t - pad, from_t - pad + w)
	elif to_t > _view.y - pad:
		_view = Vector2(to_t + pad - w, to_t + pad)


func _reframe() -> void:
	_view = Vector2(_bar_t(maxi(1, _bar_at(from_t) - MARGIN_BARS)), _bar_t(mini(_last_bar() + 1, _bar_at(to_t - 1e-6) + 1 + MARGIN_BARS)))
	if _view.y - _view.x < 2.0:
		_view.y = _view.x + 2.0


func _build_density() -> void:
	var cells := int(STRIP.size.x / 4.0)
	_dens.resize(cells)
	_dens.fill(0.0)
	if song_end <= 0.0:
		return
	for nt in notes:
		var i := clampi(int(float(nt.t) / song_end * cells), 0, cells - 1)
		_dens[i] += 1.0
	var w := song_end / cells  # seconds a cell
	for i in cells:
		_dens[i] = _dens[i] / w  # notes a second


# ---------- input ----------

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.physical_keycode == KEY_SHIFT:
		queue_redraw()  # SNAP shows while Shift is held
	if not event is InputEventKey or not event.pressed:
		return
	if _edit and _edit.has_focus():
		return
	var shift: bool = event.shift_pressed
	match event.physical_keycode:
		KEY_ESCAPE:
			if event.echo:
				return
			_audio.stop()
			visible = false
			done.emit()
		KEY_LEFT, KEY_RIGHT:
			var d := -1 if event.physical_keycode == KEY_LEFT else 1
			if shift:
				to_t = _step_t(to_t, d, _step_n())
			else:
				var len := to_t - from_t
				var nf := _step_t(from_t, d, _step_n())
				if nf + len <= song_end:
					from_t = nf
					to_t = nf + len
			_clamp()
			_keep_in_view()
		KEY_ENTER, KEY_KP_ENTER, KEY_F, KEY_J:
			if not event.echo:
				_play()
		KEY_L:
			if not event.echo:
				_listen()
		_:
			return
	get_viewport().set_input_as_handled()


## The wheel is the timelines' while the pointer is on one (zoom / pan); elsewhere it turns the volume
func wheel_used() -> bool:
	var m := get_local_mouse_position()
	return STRIP.grow(8.0).has_point(m) or ZOOM.grow(8.0).has_point(m)


const ZOOM_MIN_S := 1.0  ## the closest the zoom goes: a second across
const WHEEL_ZOOM := 1.18  ## a notch zooms by this
const WHEEL_PAN := 0.12  ## a notch pans this much of the zoom's width


## Wheel on either timeline: zoom the main one around the time under the pointer (Ctrl too), Shift
## (or a sideways wheel / swipe) pans it.
func _wheel(event: InputEventMouseButton) -> void:
	var m := event.position
	var pan := event.shift_pressed and not event.ctrl_pressed
	var dir := 0.0
	var f: float = event.factor if event.factor > 0.0 else 1.0
	match event.button_index:
		MOUSE_BUTTON_WHEEL_UP: dir = -f
		MOUSE_BUTTON_WHEEL_DOWN: dir = f
		MOUSE_BUTTON_WHEEL_LEFT:
			dir = -f
			pan = true
		MOUSE_BUTTON_WHEEL_RIGHT:
			dir = f
			pan = true
	if dir == 0.0:
		return
	var w := _view.y - _view.x
	if pan:
		_set_view(_view.x + dir * WHEEL_PAN * w, w)
		return
	# the time under the pointer stays put: on the strip, the strip's time
	var at := _strip_t(m.x) if STRIP.grow(8.0).has_point(m) else _zoom_t(m.x)
	var k := (at - _view.x) / w if ZOOM.grow(8.0).has_point(m) else 0.5
	var nw := clampf(w * pow(WHEEL_ZOOM, dir), ZOOM_MIN_S, maxf(ZOOM_MIN_S, song_end + 4.0))
	_set_view(at - k * nw, nw)


## the zoom at x0, w wide, kept within the song (a little past either end)
func _set_view(x0: float, w: float) -> void:
	x0 = clampf(x0, -w * 0.25, maxf(-w * 0.25, song_end + w * 0.25 - w))
	_view = Vector2(x0, x0 + w)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var h = _hit_at(event.position)
		_hover = "" if h == null else "%s:%s" % [h[1], h[2]]
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h != null else Control.CURSOR_ARROW
		if (h != null and h[1] == "grab") or _drag in ["from", "to"]:
			mouse_default_cursor_shape = Control.CURSOR_HSIZE
		if _drag != "":
			_dragged(event.position, event.shift_pressed)
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
		if wheel_used():
			_wheel(event)
			if _drag != "":
				_dragged(event.position, event.shift_pressed)
		accept_event()
	elif event is InputEventPanGesture:  # a two-finger swipe: sideways pans
		if wheel_used() and absf(event.delta.x) > absf(event.delta.y):
			var w := _view.y - _view.x
			_set_view(_view.x + event.delta.x * WHEEL_PAN * w * 0.5, w)
		accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			var h = _hit_at(event.position)
			if h != null:
				_clicked(h, event.position, event.shift_pressed)
		elif _drag != "":
			var was := _drag
			_drag = ""
			if was == "strip":
				_keep_in_view()
		accept_event()


func _hit_at(pos: Vector2):
	for i in range(_hits.size() - 1, -1, -1):
		if _hits[i][0].has_point(pos):
			return _hits[i]
	return null


func _zoom_t(x: float) -> float:
	return _view.x + (x - ZOOM.position.x) / ZOOM.size.x * (_view.y - _view.x)


func _zoom_x(t: float) -> float:
	return ZOOM.position.x + (t - _view.x) / (_view.y - _view.x) * ZOOM.size.x


func _strip_t(x: float) -> float:
	return clampf((x - STRIP.position.x) / STRIP.size.x, 0.0, 1.0) * song_end


func _strip_x(t: float) -> float:
	return STRIP.position.x + t / maxf(0.001, song_end) * STRIP.size.x


func _clicked(h: Array, pos: Vector2, shift: bool) -> void:
	match h[1]:
		"grab":
			_drag = h[2]
		"part":
			_drag = "move"
			_grab_dt = _zoom_t(pos.x) - from_t
		"strip":  # the part moves here, the same length, centred on the click; a drag carries it
			_drag = "strip"
			_grab_dt = (to_t - from_t) / 2.0
			_dragged(pos, shift)
		"step":  # FROM/TO - and +: shorter or longer by the step, to the next grid line
			var which: String = h[2].split(":")[0]
			var more: bool = h[2].ends_with("+")
			if which == "from":
				from_t = minf(_step_t(from_t, -1 if more else 1, _step_n()), to_t - 0.25)
			else:
				to_t = maxf(_step_t(to_t, 1 if more else -1, _step_n()), from_t + 0.25)
			_clamp()
			_keep_in_view()
		"num":
			_type_bar(h[2], h[0])
		"unit":
			unit_i = int(h[2])
		"loop":
			loop = not loop
		"listen":
			_listen()
		"play":
			_play()
		"speed":
			browser.set_speed(browser.speed + int(h[2]) * Browser.SPEED_STEP)
		"back":
			_audio.stop()
			visible = false
			done.emit()


## a drag, at the pointer: free, or on the grid with Shift
func _dragged(pos: Vector2, shift: bool) -> void:
	var t := _zoom_t(pos.x)
	match _drag:
		"from":
			from_t = minf(_snap(t) if shift else t, to_t - 0.25)
		"to":
			to_t = maxf(_snap(t) if shift else t, from_t + 0.25)
		"move", "strip":
			if _drag == "strip":
				t = _strip_t(pos.x)
			var len := to_t - from_t
			var nf := t - _grab_dt
			if shift:
				nf = _snap(nf)
			nf = clampf(nf, 0.0, song_end - len)
			from_t = nf
			to_t = nf + len
	_clamp()
	if _drag == "strip":
		_keep_in_view()


## while an end or the part is dragged against a side of the zoom, the zoom keeps panning that way
func _pan(delta: float) -> void:
	if not _drag in ["from", "to", "move"]:
		return
	var m := get_local_mouse_position()
	var push := 0.0
	if m.x < ZOOM.position.x + PAN_EDGE:
		push = -clampf((ZOOM.position.x + PAN_EDGE - m.x) / PAN_EDGE, 0.0, 3.0)
	elif m.x > ZOOM.end.x - PAN_EDGE:
		push = clampf((m.x - (ZOOM.end.x - PAN_EDGE)) / PAN_EDGE, 0.0, 3.0)
	if push == 0.0:
		return
	var w := _view.y - _view.x
	var dt := push * PAN_SPEED * w * delta / 3.0
	dt = clampf(dt, -_view.x - w * 0.25, song_end + w * 0.25 - _view.y)
	_view += Vector2(dt, dt)
	_dragged(m, Input.is_key_pressed(KEY_SHIFT))


## a box over FROM or TO's number: type a bar, Enter puts that end on the bar's start (TO: its end)
func _type_bar(which: String, r: Rect2) -> void:
	if _edit == null:
		_edit = LineEdit.new()
		_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
		_edit.add_theme_font_size_override("font_size", 22)
		_edit.add_theme_font_override("font", UI.face(UI.NUM))
		var sb := StyleBoxFlat.new()
		sb.bg_color = Palette.PRINT_INK
		sb.border_color = Palette.PRINT_PAPER
		sb.set_border_width_all(1)
		_edit.add_theme_stylebox_override("normal", sb)
		_edit.add_theme_stylebox_override("focus", sb)
		_edit.add_theme_color_override("font_color", Palette.PRINT_PAPER)
		_edit.text_submitted.connect(func(t: String):
			var v := t.strip_edges().trim_prefix("m").trim_prefix("M")
			if v.is_valid_int():
				if _edit_which == "from":
					from_t = _bar_t(int(v))
					to_t = maxf(to_t, from_t + 0.25)
				else:
					to_t = _bar_t(int(v) + 1)
					from_t = minf(from_t, to_t - 0.25)
				_clamp()
				_keep_in_view()
			_edit.hide())
		_edit.focus_exited.connect(func(): _edit.hide())
		_edit.gui_input.connect(func(e):
			if e is InputEventKey and e.pressed and e.physical_keycode == KEY_ESCAPE:
				_edit.hide()
				_edit.accept_event())
		add_child(_edit)
	_edit_which = which
	_edit.position = r.position
	_edit.size = r.size
	_edit.text = str(_bar_at(from_t) if which == "from" else _bar_at(to_t - 1e-6))
	_edit.show()
	_edit.grab_focus()
	_edit.select_all()


func _listen() -> void:
	if _audio.playing:
		_audio.stop()
		return
	if _song == null:
		return
	var sp: float = browser.speed if browser else 1.0
	_audio.stream = _song
	_scale = 1.0
	_audio.pitch_scale = sp
	if Settings.get_v("keep_pitch") and not is_equal_approx(sp, 1.0) and str(entry.get("audio", "")) != "":
		var w: AudioStreamWAV = await Stretch.make(Settings.library.path_join(str(entry.audio)), sp)
		if w != null:  # TEMPO: the stretched song at 1x (clean); its position times sp is the song's
			_audio.stream = w
			_scale = sp
			_audio.pitch_scale = 1.0
	Settings.apply_pitch(1.0 if _scale != 1.0 else sp)
	_listen_end = (to_t - offset) / _scale
	_audio.play(maxf(0.0, from_t - offset) / _scale)


## where LISTEN is in the song (audio seconds)
func _heard() -> float:
	return _audio.get_playback_position() * _scale


func _play() -> void:
	_audio.stop()
	play.emit(entry, course_name, {"from": _bar_at(from_t), "to": _bar_at(to_t - 1e-6),
		"speed": browser.speed if browser else 1.0, "from_s": from_t, "to_s": to_t})


func _process(delta: float) -> void:
	if not visible:
		return
	_pan(delta)
	if _audio.playing and _audio.get_playback_position() >= _listen_end:
		if loop:
			_audio.play(maxf(0.0, from_t - offset) / _scale)
		else:
			_audio.stop()
	if Settings.render_due:
		queue_redraw()


# ---------- drawing ----------

## "M14" on a bar's start, else "M14 + 1.5" (beats into the bar)
func _where(t: float) -> Array:
	var m := _bar_at(t)
	var b0 := _bar_t(m)
	var bpm := 120.0
	for b in bars:
		if int(b.m) == m:
			bpm = float(b.get("bpm", 120.0))
	var beats := (t - b0) / (60.0 / bpm)
	if beats < 0.02:
		return ["M%d" % m, ""]
	return ["M%d" % m, "+ %s BEAT%s" % [("%.2f" % beats).trim_suffix("0").trim_suffix("0").trim_suffix("."), "" if absf(beats - 1.0) < 0.01 else "S"]]


func _draw() -> void:
	var W := size.x
	var ink := Palette.PRINT_INK
	var paper := Palette.PRINT_PAPER
	var grey := Palette.PRINT_GREY
	var lc := Browser.level_color(float(course.get("level", 0)))
	draw_rect(Rect2(Vector2.ZERO, size), ink)
	_hits.clear()
	# the head
	UI.text(self, "PRACTICE", Vector2(40.0, 40.0), UI.LABEL, Color(paper, 0.8), UI.CAPS)
	var title := UI.fit(str(entry.get("title", "")), 760.0, 22, UI.BOLD)
	UI.text(self, title, Vector2(40.0, 72.0), 22, paper, UI.BOLD)
	var cx := 40.0 + UI.tw(title, 22, UI.BOLD) + 16.0
	var chip := "%s  ★%s" % [course_name.to_upper(), course.get("level", "?")]
	var cw := UI.tw(chip, UI.LABEL, UI.CAPS) + 18.0
	draw_rect(Rect2(cx, 54.0, cw, 22.0), lc)
	UI.text(self, chip, Vector2(cx + cw / 2.0, 70.0), UI.LABEL, ink, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	var back := Rect2(W - 150.0, 20.0, 110.0, 38.0)
	draw_rect(back, Color(paper, 0.22 if _hover == "back:" else 0.1))
	UI.text(self, "BACK", back.get_center() + Vector2(0.0, 5.0), UI.SMALL, paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	_hits.append([back, "back", ""])
	_draw_strip(paper, grey, lc)
	_draw_zoom(paper, grey, lc)
	_draw_range_row(paper, grey, lc)
	_draw_actions(paper, grey, lc)


func _draw_strip(paper: Color, grey: Color, lc: Color) -> void:
	var r := STRIP
	draw_rect(r, Color(paper, 0.05))
	UI.text(self, "WHOLE SONG · CLICK OR DRAG TO MOVE THE PART", Vector2(r.position.x, r.position.y - 8.0), 9, grey, UI.CAPS)
	var s0 := _strip_x(from_t)
	var s1 := _strip_x(to_t)
	draw_rect(Rect2(s0, r.position.y, maxf(2.0, s1 - s0), r.size.y), Color(lc, 0.28))
	var cells := _dens.size()
	var cw := r.size.x / maxf(1.0, cells)
	for i in cells:
		var h := maxf(1.0, (r.size.y - 18.0) * clampf(_dens[i] / 14.0, 0.0, 1.0))
		var x := r.position.x + i * cw
		var inside := x >= s0 and x <= s1
		draw_rect(Rect2(x, r.end.y - 16.0 - h, cw - 1.0, h), lc if inside else Color(paper, 0.45))
	var every := 8 if _last_bar() <= 160 else 16
	for b in bars:
		var m := int(b.m)
		if m == 1 or m % every == 0:
			var x := _strip_x(float(b.t))
			draw_line(Vector2(x, r.end.y - 14.0), Vector2(x, r.end.y - 9.0), Color(paper, 0.4), 1.0)
			UI.text(self, str(m), Vector2(x + 2.0, r.end.y - 1.0), 9, Color(grey, 0.9), UI.NUM)
	draw_rect(Rect2(s0, r.position.y, maxf(2.0, s1 - s0), r.size.y), Color(lc, 0.9), false, 1.5)
	# the zoom's window on the strip
	var v0 := _strip_x(maxf(0.0, _view.x))
	var v1 := _strip_x(minf(song_end, _view.y))
	draw_line(Vector2(v0, r.end.y + 3.0), Vector2(v1, r.end.y + 3.0), Color(paper, 0.5), 2.0)
	if _audio.playing:
		var px := _strip_x(_heard() + offset)
		draw_line(Vector2(px, r.position.y), Vector2(px, r.end.y), paper, 2.0)
	_hits.append([r, "strip", ""])


func _draw_zoom(paper: Color, grey: Color, lc: Color) -> void:
	var r := ZOOM
	var snapping := Input.is_key_pressed(KEY_SHIFT)
	draw_rect(r, Color(paper, 0.05))
	var cy := r.position.y + r.size.y / 2.0 + 8.0
	draw_rect(Rect2(r.position.x, cy - 34.0, r.size.x, 68.0), Color(0, 0, 0, 0.35))  # the lane band
	var x0 := _zoom_x(from_t)
	var x1 := _zoom_x(to_t)
	var part := Rect2(x0, r.position.y, x1 - x0, r.size.y)
	var pc := part.intersection(r)
	if pc.size.x > 0.0:
		draw_rect(pc, Color(lc, 0.16))
	_hits.append([part.intersection(r), "part", ""])
	# beats (faint; lit while snapping on BEAT), then bars and their numbers
	var on_beat: bool = UNITS[unit_i][1] == 0
	for bt in _beats:
		if bt < _view.x or bt > _view.y:
			continue
		var x := _zoom_x(bt)
		draw_line(Vector2(x, r.position.y + 28.0), Vector2(x, r.end.y - 6.0), Color(lc if snapping and on_beat else paper, 0.4 if snapping and on_beat else 0.07), 1.0)
	for b in bars:
		var t := float(b.t)
		if t < _view.x - 0.01 or t > _view.y + 0.01:
			continue
		var x := _zoom_x(t)
		var inside := t >= from_t - 1e-6 and t < to_t
		var lit := snapping and not on_beat
		draw_line(Vector2(x, r.position.y + 22.0), Vector2(x, r.end.y), Color(lc, 0.7) if lit else Color(paper, 0.35 if inside else 0.18), 1.5 if lit else 1.0)
		UI.text(self, str(b.m), Vector2(x + 4.0, r.position.y + 16.0), UI.LABEL, paper if inside else Color(grey, 0.8), UI.NUM)
	# notes: rolls first (under), then the hits, later notes under earlier ones
	for nt in notes:
		var k: String = nt.kind
		if k in ["roll", "bigroll", "balloon"] and nt.get("end") != null:
			var a := _zoom_x(float(nt.t))
			var e := _zoom_x(float(nt.end))
			if e < r.position.x or a > r.end.x:
				continue
			var col: Color = Player.C_ROLL if k != "balloon" else Color("#e05ab0")
			var rr := 9.0 if k != "bigroll" else 13.0
			draw_rect(Rect2(maxf(a, r.position.x), cy - rr, minf(e, r.end.x) - maxf(a, r.position.x), rr * 2.0), Color(col, 0.8))
			if a >= r.position.x:
				draw_circle(Vector2(a, cy), rr, col, true, -1, true)
	for i in range(notes.size() - 1, -1, -1):
		var nt: Dictionary = notes[i]
		var k: String = nt.kind
		if not k in ["d", "k", "D", "K"]:
			continue
		var x := _zoom_x(float(nt.t))
		if x < r.position.x or x > r.end.x:
			continue
		var big := k == "D" or k == "K"
		var col: Color = Player.C_DON if k.to_lower() == "d" else Player.C_KA
		var rad := 13.0 if big else 9.0
		var inside := float(nt.t) >= from_t - 1e-6 and float(nt.t) < to_t
		draw_circle(Vector2(x, cy), rad + 1.5, Color(0.05, 0.05, 0.08), true, -1, true)
		draw_circle(Vector2(x, cy), rad, col if inside else Color(col, 0.4), true, -1, true)
	if _audio.playing:
		var px := _zoom_x(_heard() + offset)
		if px >= r.position.x and px <= r.end.x:
			draw_line(Vector2(px, r.position.y), Vector2(px, r.end.y), paper, 2.0)
	# the part's outline and grabbers, last (on top); an end off the zoom isn't drawn
	if pc.size.x > 0.0:
		draw_rect(pc, Color(lc, 0.95), false, 2.0)
	for spec in [["from", x0], ["to", x1]]:
		var gx: float = spec[1]
		if gx < r.position.x - 1.0 or gx > r.end.x + 1.0:
			continue
		var g := Rect2(gx - GRAB_W / 2.0, r.position.y - 6.0, GRAB_W, r.size.y + 12.0)
		var hot: bool = _hover == "grab:" + spec[0] or _drag == spec[0]
		draw_rect(g, lc if hot else Color(lc, 0.85))
		for k in 3:  # a grip
			draw_line(Vector2(g.position.x + 4.0, g.get_center().y - 8.0 + k * 8.0), Vector2(g.end.x - 4.0, g.get_center().y - 8.0 + k * 8.0), Color(Palette.PRINT_INK, 0.7), 1.5)
		_hits.append([g.grow_individual(6.0, 0.0, 6.0, 0.0), "grab", spec[0]])
	# the panning cue at a side while a drag pushes against it
	if _drag in ["from", "to", "move"]:
		var m := get_local_mouse_position()
		if m.x < r.position.x + PAN_EDGE:
			draw_rect(Rect2(r.position.x, r.position.y, 4.0, r.size.y), Color(paper, 0.6))
		elif m.x > r.end.x - PAN_EDGE:
			draw_rect(Rect2(r.end.x - 4.0, r.position.y, 4.0, r.size.y), Color(paper, 0.6))
	UI.text(self, "THE PART · DRAG AN END OR THE MIDDLE · SHIFT SNAPS · WHEEL ZOOMS · SHIFT + WHEEL PANS", Vector2(r.position.x, r.position.y - 8.0), 9, grey, UI.CAPS)
	# SNAP: on while Shift is held, saying what to
	var sr := Rect2(r.end.x - 150.0, r.position.y - 26.0, 150.0, 20.0)
	draw_rect(sr, lc if snapping else Color(paper, 0.07))
	UI.text(self, ("SNAP: " + ("BEATS" if on_beat else "BARS")) if snapping else "SHIFT: SNAP", sr.get_center() + Vector2(0.0, 4.0), 9, Palette.PRINT_INK if snapping else grey, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)


## a small square button with a label
func _button(r: Rect2, label: String, kind: String, arg: String, lit := false, lit_col := Color.WHITE) -> void:
	var paper := Palette.PRINT_PAPER
	var hot: bool = _hover == "%s:%s" % [kind, arg]
	draw_rect(r, lit_col if lit else Color(paper, 0.22 if hot else 0.1))
	UI.text(self, label, r.get_center() + Vector2(0.0, 5.0), UI.SMALL, Palette.PRINT_INK if lit else paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	_hits.append([r, kind, arg])


func _draw_range_row(paper: Color, grey: Color, lc: Color) -> void:
	var y := ROW_Y
	var x := 40.0
	for which in ["from", "to"]:
		UI.text(self, which.to_upper(), Vector2(x, y), UI.LABEL, grey, UI.CAPS)
		_button(Rect2(x, y + 10.0, 40.0, 44.0), "−", "step", which + ":-")
		var nr := Rect2(x + 46.0, y + 10.0, 90.0, 44.0)
		var hot: bool = _hover == "num:" + which
		draw_rect(nr, Color(paper, 0.16 if hot else 0.07))
		draw_rect(nr, Color(paper, 0.3), false, 1.0)
		var w := _where(from_t if which == "from" else to_t)
		UI.text(self, w[0], nr.get_center() + Vector2(0.0, 9.0 if w[1] == "" else 3.0), 24 if w[1] == "" else 20, paper, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
		if w[1] != "":
			UI.text(self, w[1], nr.get_center() + Vector2(0.0, 18.0), 8, grey, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		_hits.append([nr, "num", which])
		_button(Rect2(x + 142.0, y + 10.0, 40.0, 44.0), "+", "step", which + ":+")
		x += 232.0
	UI.text(self, "STEP", Vector2(x, y), UI.LABEL, grey, UI.CAPS)
	for i in UNITS.size():
		_button(Rect2(x + i * 92.0, y + 10.0, 86.0, 44.0), UNITS[i][0], "unit", str(i), i == unit_i, paper)
	x += UNITS.size() * 92.0 + 30.0
	var secs := to_t - from_t
	var count := 0
	for nt in notes:
		if float(nt.t) >= from_t - 1e-6 and float(nt.t) < to_t and nt.kind in ["d", "k", "D", "K"]:
			count += 1
	UI.text(self, "%d:%04.1f · %d NOTES" % [int(secs) / 60, fmod(secs, 60.0), count], Vector2(x, y + 40.0), UI.SMALL, paper, UI.CAPS)
	UI.text(self, "← → move the part · Shift + ← → shorter / longer", Vector2(x, y + 62.0), UI.LABEL, grey)


func _draw_actions(paper: Color, grey: Color, lc: Color) -> void:
	var y := ACT_Y
	var W := size.x
	var sp: float = browser.speed if browser else 1.0
	UI.text(self, "SPEED", Vector2(40.0, y), UI.LABEL, grey, UI.CAPS)
	_button(Rect2(40.0, y + 10.0, 40.0, 54.0), "−", "speed", "-1")
	var vr := Rect2(86.0, y + 10.0, 96.0, 54.0)
	draw_rect(vr, Color(paper, 0.07))
	UI.text(self, "%s×" % ("%.2f" % sp).trim_suffix("0"), vr.get_center() + Vector2(0.0, 9.0), 24, lc if not is_equal_approx(sp, 1.0) else paper, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
	_button(Rect2(188.0, y + 10.0, 40.0, 54.0), "+", "speed", "1")
	_button(Rect2(272.0, y + 10.0, 130.0, 54.0), "LOOP", "loop", "", loop, lc)
	_button(Rect2(410.0, y + 10.0, 150.0, 54.0), "STOP" if _audio.playing else "LISTEN", "listen", "", _audio.playing, paper)
	UI.text(self, "LOOP: after a run the part plays again (Esc in the run comes back here)" if loop else "A run comes back here when it ends · L listens to the part", Vector2(272.0, y + 86.0), UI.LABEL, grey)
	var pr := Rect2(W - 40.0 - 300.0, y + 4.0, 300.0, 66.0)
	var hot: bool = _hover == "play:"
	draw_rect(pr, lc if hot else paper)
	UI.icon(self, "play", Vector2(pr.position.x + 34.0, pr.get_center().y), 18.0, Palette.PRINT_INK)
	UI.text(self, "PLAY THE PART", Vector2(pr.position.x + 58.0, pr.get_center().y + 8.0), 22, Palette.PRINT_INK, UI.CAPS)
	_hits.append([pr, "play", ""])
	if browser and browser.autoplay:
		UI.text(self, "AUTO IS ON", Vector2(pr.end.x, pr.end.y + 18.0), UI.LABEL, lc, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
