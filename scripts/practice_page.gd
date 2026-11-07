class_name PracticePage
extends Control
## Practice: pick the part of a song to play, on a streamlined, read-only view of its chart.
##
## The whole song is a strip at the top (notes a second, the bar numbers, the part picked); under it,
## the part picked and a little either side, zoomed: the bars, their numbers and every note. The
## part is a rectangle with a grabber at each end: drag an end, or the middle to move it; drag on the
## strip to pick a new part. FROM and TO can be typed, and - / + on each make the part shorter or
## longer by the unit (1, 4 or 8 bars). LISTEN plays the part's audio, LOOP plays it again and again
## (until you leave a run with Esc), PLAY starts it. The core runs whole bars, so the units are bars.
##
## Keys: left/right move the part by the unit, Shift+left/right make it shorter/longer, Enter / F / J
## play, L listen, Esc back. Picks are kept per song and course for this session.

signal done
signal play(entry: Dictionary, course_name: String, opts: Dictionary)

const UNITS := [1, 4, 8]
const STRIP := Rect2(40.0, 96.0, 1200.0, 64.0)  ## the whole song
const ZOOM := Rect2(40.0, 196.0, 1200.0, 210.0)  ## the part, zoomed
const ROW_Y := 440.0  ## FROM / TO / unit
const ACT_Y := 560.0  ## speed, loop, listen, play
const GRAB_W := 14.0
const MARGIN_BARS := 2  ## bars shown either side of the part in the zoom

var browser: Browser  ## the speed and AUTO are the song list's
var entry := {}
var course := {}
var course_name := ""
var offset := 0.0  ## chart seconds - audio seconds (the TJA OFFSET)
var bars: Array = []  ## [{m, t}] the course's measures
var notes: Array = []  ## the course's notes (t, kind, end)
var song_end := 0.0
var from_m := 1
var to_m := 1
var unit_i := 0
var loop := false
var _picks := {}  ## "dir|course" -> [from, to]: kept for this session
var _audio := AudioStreamPlayer.new()
var _listen_end := 0.0
var _hits: Array = []
var _hover := ""
var _drag := ""  ## "", "from", "to", "move", "strip"
var _drag_anchor := 0  ## the bar the drag started on
var _drag_span := Vector2i()  ## from/to when a move started
var _view := Vector2()  ## the zoom's time span, held while dragging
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
	_audio.stop()
	_audio.stream = audio
	var pick: Array = _picks.get(_key(), [])
	if pick.size() == 2:
		from_m = pick[0]
		to_m = pick[1]
	else:  # first time on this chart: its busiest 4 bars
		from_m = _busiest(4)
		to_m = from_m + 3
	_clamp()
	_build_density()
	_reframe()
	visible = true


func _key() -> String:
	return "%s|%s" % [entry.get("dir", ""), course_name]


func _last_bar() -> int:
	return int(bars[-1].m) if not bars.is_empty() else 1


func _bar_t(m: int) -> float:
	## where bar m starts (the end of the last bar for m past it)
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
		if float(b.t) <= t + 1e-4:
			m = int(b.m)
	return m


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
	var last := _last_bar()
	from_m = clampi(from_m, 1, last)
	to_m = clampi(to_m, from_m, last)
	_picks[_key()] = [from_m, to_m]


func _unit() -> int:
	return UNITS[unit_i]


## the zoom shows the part and MARGIN_BARS either side
func _reframe() -> void:
	_view = Vector2(_bar_t(maxi(1, from_m - MARGIN_BARS)), _bar_t(mini(_last_bar() + 1, to_m + 1 + MARGIN_BARS)))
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
	if not visible or not event is InputEventKey or not event.pressed:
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
				to_m += d * _unit()
			else:
				var len := to_m - from_m
				from_m = clampi(from_m + d * _unit(), 1, maxi(1, _last_bar() - len))
				to_m = from_m + len
			_clamp()
			_reframe()
		KEY_ENTER, KEY_KP_ENTER, KEY_F, KEY_J:
			if not event.echo:
				_play()
		KEY_L:
			if not event.echo:
				_listen()
		_:
			return
	get_viewport().set_input_as_handled()


## Practice keeps the wheel for nothing: it turns the volume
func wheel_used() -> bool:
	return false


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var h = _hit_at(event.position)
		_hover = "" if h == null else "%s:%s" % [h[1], h[2]]
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h != null else Control.CURSOR_ARROW
		if h != null and h[1] == "grab":
			mouse_default_cursor_shape = Control.CURSOR_HSIZE
		if _drag != "":
			_dragged(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			var h = _hit_at(event.position)
			if h != null:
				_clicked(h, event.position)
		elif _drag != "":
			_drag = ""
			_reframe()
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


## the bar whose start is nearest a time (for an edge dragged there)
func _nearest_bar(t: float) -> int:
	var best := 1
	var bd := INF
	for b in bars:
		var d := absf(float(b.t) - t)
		if d < bd:
			bd = d
			best = int(b.m)
	if absf(song_end - t) < bd:
		best = _last_bar() + 1
	return best


func _clicked(h: Array, pos: Vector2) -> void:
	match h[1]:
		"grab":
			_drag = h[2]
		"part":
			_drag = "move"
			_drag_anchor = _bar_at(_zoom_t(pos.x))
			_drag_span = Vector2i(from_m, to_m)
		"strip":
			_drag = "strip"
			_drag_anchor = _bar_at(_strip_t(pos.x))
			from_m = _drag_anchor
			to_m = _drag_anchor
			_clamp()
		"step":  # FROM/TO - and +: shorter or longer by the unit
			var which: String = h[2].split(":")[0]
			var more: bool = h[2].ends_with("+")
			if which == "from":
				from_m += -_unit() if more else _unit()
				from_m = mini(from_m, to_m)
			else:
				to_m += _unit() if more else -_unit()
				to_m = maxi(to_m, from_m)
			_clamp()
			_reframe()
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


func _dragged(pos: Vector2) -> void:
	match _drag:
		"from":
			from_m = mini(_nearest_bar(_zoom_t(pos.x)), to_m)
		"to":
			to_m = maxi(_nearest_bar(_zoom_t(pos.x)) - 1, from_m)  # the edge is where the next bar starts
		"move":
			var d := _bar_at(_zoom_t(pos.x)) - _drag_anchor
			var len := _drag_span.y - _drag_span.x
			from_m = clampi(_drag_span.x + d, 1, maxi(1, _last_bar() - len))
			to_m = from_m + len
		"strip":
			var m := _bar_at(_strip_t(pos.x))
			from_m = mini(m, _drag_anchor)
			to_m = maxi(m, _drag_anchor)
	_clamp()
	if _drag == "strip" or _drag == "move":
		_reframe()


## a box over FROM or TO's number: type a bar, Enter sets it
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
					from_m = int(v)
					to_m = maxi(to_m, from_m)
				else:
					to_m = int(v)
					from_m = mini(from_m, to_m)
				_clamp()
				_reframe()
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
	_edit.text = str(from_m if which == "from" else to_m)
	_edit.show()
	_edit.grab_focus()
	_edit.select_all()


func _listen() -> void:
	if _audio.playing:
		_audio.stop()
		return
	if _audio.stream == null:
		return
	var sp: float = browser.speed if browser else 1.0
	_audio.pitch_scale = sp
	Settings.apply_pitch(sp)
	var a0 := maxf(0.0, _bar_t(from_m) - offset)
	_listen_end = _bar_t(to_m + 1) - offset
	_audio.play(a0)


func _play() -> void:
	_audio.stop()
	play.emit(entry, course_name, {"from": from_m, "to": to_m, "speed": browser.speed if browser else 1.0})


func _process(_delta: float) -> void:
	if not visible:
		return
	if _audio.playing and _audio.get_playback_position() >= _listen_end:
		if loop:
			_audio.play(maxf(0.0, _bar_t(from_m) - offset))
		else:
			_audio.stop()
	if Settings.render_due:
		queue_redraw()


# ---------- drawing ----------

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
	UI.text(self, UI.fit(str(entry.get("title", "")), 760.0, 22, UI.BOLD), Vector2(40.0, 72.0), 22, paper, UI.BOLD)
	var cx := 40.0 + UI.tw(UI.fit(str(entry.get("title", "")), 760.0, 22, UI.BOLD), 22, UI.BOLD) + 16.0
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
	UI.text(self, "WHOLE SONG · DRAG TO PICK A PART", Vector2(r.position.x, r.position.y - 8.0), 9, grey, UI.CAPS)
	var s0 := _strip_x(_bar_t(from_m))
	var s1 := _strip_x(_bar_t(to_m + 1))
	draw_rect(Rect2(s0, r.position.y, maxf(2.0, s1 - s0), r.size.y), Color(lc, 0.28))
	var cells := _dens.size()
	var cw := r.size.x / maxf(1.0, cells)
	for i in cells:
		var h := maxf(1.0, (r.size.y - 18.0) * clampf(_dens[i] / 14.0, 0.0, 1.0))
		var x := r.position.x + i * cw
		var inside := x >= s0 and x <= s1
		draw_rect(Rect2(x, r.end.y - 16.0 - h, cw - 1.0, h), lc if inside else Color(paper, 0.45))
	# bar numbers every 8 (or 16 on a long song)
	var every := 8 if _last_bar() <= 160 else 16
	for b in bars:
		var m := int(b.m)
		if m == 1 or m % every == 0:
			var x := _strip_x(float(b.t))
			draw_line(Vector2(x, r.end.y - 14.0), Vector2(x, r.end.y - 9.0), Color(paper, 0.4), 1.0)
			UI.text(self, str(m), Vector2(x + 2.0, r.end.y - 1.0), 9, Color(grey, 0.9), UI.NUM)
	draw_rect(Rect2(s0, r.position.y, maxf(2.0, s1 - s0), r.size.y), Color(lc, 0.9), false, 1.5)
	if _audio.playing:
		var px := _strip_x(_audio.get_playback_position() + offset)
		draw_line(Vector2(px, r.position.y), Vector2(px, r.end.y), paper, 2.0)
	_hits.append([r, "strip", ""])


func _draw_zoom(paper: Color, grey: Color, lc: Color) -> void:
	var r := ZOOM
	draw_rect(r, Color(paper, 0.05))
	var cy := r.position.y + r.size.y / 2.0 + 8.0
	draw_rect(Rect2(r.position.x, cy - 34.0, r.size.x, 68.0), Color(0, 0, 0, 0.35))  # the lane band
	# the part: a tinted rectangle, a grabber at each end
	var x0 := _zoom_x(_bar_t(from_m))
	var x1 := _zoom_x(_bar_t(to_m + 1))
	var part := Rect2(x0, r.position.y, x1 - x0, r.size.y)
	draw_rect(part, Color(lc, 0.16))
	draw_rect(part, Color(lc, 0.95), false, 2.0)
	_hits.append([part, "part", ""])
	# bars and their numbers
	for b in bars:
		var t := float(b.t)
		if t < _view.x - 0.01 or t > _view.y + 0.01:
			continue
		var x := _zoom_x(t)
		var inside := int(b.m) >= from_m and int(b.m) <= to_m
		draw_line(Vector2(x, r.position.y + 22.0), Vector2(x, r.end.y), Color(paper, 0.35 if inside else 0.18), 1.0)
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
			draw_circle(Vector2(a, cy), rr, col, true, -1, true)
	for i in range(notes.size() - 1, -1, -1):
		var nt: Dictionary = notes[i]
		var k: String = nt.kind
		if not k in ["d", "k", "D", "K"]:
			continue
		var x := _zoom_x(float(nt.t))
		if x < r.position.x - 12.0 or x > r.end.x + 12.0:
			continue
		var big := k == "D" or k == "K"
		var col: Color = Player.C_DON if k.to_lower() == "d" else Player.C_KA
		var rad := 13.0 if big else 9.0
		var inside := x >= x0 - 1.0 and x <= x1 + 1.0
		draw_circle(Vector2(x, cy), rad + 1.5, Color(0.05, 0.05, 0.08), true, -1, true)
		draw_circle(Vector2(x, cy), rad, col if inside else Color(col, 0.45), true, -1, true)
	if _audio.playing:
		var px := _zoom_x(_audio.get_playback_position() + offset)
		if px >= r.position.x and px <= r.end.x:
			draw_line(Vector2(px, r.position.y), Vector2(px, r.end.y), paper, 2.0)
	# the grabbers, last (on top)
	for spec in [["from", x0], ["to", x1]]:
		var gx: float = spec[1]
		var g := Rect2(gx - GRAB_W / 2.0, r.position.y - 6.0, GRAB_W, r.size.y + 12.0)
		var hot: bool = _hover == "grab:" + spec[0] or _drag == spec[0]
		draw_rect(g, lc if hot else Color(lc, 0.85))
		for k in 3:  # a grip
			draw_line(Vector2(g.position.x + 4.0, g.get_center().y - 8.0 + k * 8.0), Vector2(g.end.x - 4.0, g.get_center().y - 8.0 + k * 8.0), Color(Palette.PRINT_INK, 0.7), 1.5)
		_hits.append([g.grow_individual(6.0, 0.0, 6.0, 0.0), "grab", spec[0]])
	UI.text(self, "THE PART · DRAG AN END, OR THE MIDDLE TO MOVE IT", Vector2(r.position.x, r.position.y - 8.0), 9, grey, UI.CAPS)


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
		UI.text(self, "M%d" % (from_m if which == "from" else to_m), nr.get_center() + Vector2(0.0, 9.0), 24, paper, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
		_hits.append([nr, "num", which])
		_button(Rect2(x + 142.0, y + 10.0, 40.0, 44.0), "+", "step", which + ":+")
		x += 232.0
	# the unit
	UI.text(self, "STEP", Vector2(x, y), UI.LABEL, grey, UI.CAPS)
	for i in UNITS.size():
		var label := "1 BAR" if UNITS[i] == 1 else "%d BARS" % UNITS[i]
		_button(Rect2(x + i * 92.0, y + 10.0, 86.0, 44.0), label, "unit", str(i), i == unit_i, paper)
	x += UNITS.size() * 92.0 + 30.0
	# what the part is
	var n := to_m - from_m + 1
	var secs := _bar_t(to_m + 1) - _bar_t(from_m)
	var count := 0
	for nt in notes:
		if float(nt.t) >= _bar_t(from_m) and float(nt.t) < _bar_t(to_m + 1) and nt.kind in ["d", "k", "D", "K"]:
			count += 1
	UI.text(self, "%d BAR%s · %d:%02d · %d NOTES" % [n, "" if n == 1 else "S", int(secs) / 60, int(secs) % 60, count], Vector2(x, y + 40.0), UI.SMALL, paper, UI.CAPS)
	UI.text(self, "← → move the part · Shift + ← → shorter / longer", Vector2(x, y + 62.0), UI.LABEL, grey)


func _draw_actions(paper: Color, grey: Color, lc: Color) -> void:
	var y := ACT_Y
	var W := size.x
	# speed (the song list's)
	var sp: float = browser.speed if browser else 1.0
	UI.text(self, "SPEED", Vector2(40.0, y), UI.LABEL, grey, UI.CAPS)
	_button(Rect2(40.0, y + 10.0, 40.0, 54.0), "−", "speed", "-1")
	var vr := Rect2(86.0, y + 10.0, 96.0, 54.0)
	draw_rect(vr, Color(paper, 0.07))
	UI.text(self, "%s×" % ("%.2f" % sp).trim_suffix("0"), vr.get_center() + Vector2(0.0, 9.0), 24, lc if not is_equal_approx(sp, 1.0) else paper, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
	_button(Rect2(188.0, y + 10.0, 40.0, 54.0), "+", "speed", "1")
	# loop and listen
	_button(Rect2(272.0, y + 10.0, 130.0, 54.0), "LOOP", "loop", "", loop, lc)
	_button(Rect2(410.0, y + 10.0, 150.0, 54.0), "STOP" if _audio.playing else "LISTEN", "listen", "", _audio.playing, paper)
	UI.text(self, "LOOP: the part plays again and again (Esc in the run stops it)" if loop else "L listens to the part", Vector2(272.0, y + 86.0), UI.LABEL, grey)
	# play
	var pr := Rect2(W - 40.0 - 300.0, y + 4.0, 300.0, 66.0)
	var hot: bool = _hover == "play:"
	draw_rect(pr, lc if hot else paper)
	UI.icon(self, "play", Vector2(pr.position.x + 34.0, pr.get_center().y), 18.0, Palette.PRINT_INK)
	UI.text(self, "PLAY  M%d–M%d" % [from_m, to_m], Vector2(pr.position.x + 58.0, pr.get_center().y + 8.0), 22, Palette.PRINT_INK, UI.CAPS)
	_hits.append([pr, "play", ""])
	if browser and browser.autoplay:
		UI.text(self, "AUTO IS ON", Vector2(pr.end.x, pr.end.y + 18.0), UI.LABEL, lc, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
