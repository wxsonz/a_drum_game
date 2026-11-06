class_name MakerTop
extends Control
## The maker's frame, top: the paper header band (y 0..64) and the mode line (y 72..112). It only
## draws what the screen tells it (`set_info`, `set_clock`) and says what was clicked (`act`); the
## screen decides what that does.
##
## The header: the song's skewed title slab at x 0..330 (the one shape in the maker that keeps its
## skew: title, course chip, level), then the mode bar: four plain tabs TIMING F1 · NOTES F2 ·
## SECTIONS F3 · BLUEPRINT F4, 150x36 six apart, the active one filled with the course colour and
## every tab showing its F-key, "TAB CYCLES" once after them, and the two global switches the
## header still holds (FILES, AUTOPLAY) at its right end.
##
## The mode line: the mode's name in the kit's TITLE size, its one-line hint beside it, the clock,
## and the transport at the RIGHT END of the line (PLAY/PAUSE, TEST PLAY, PREVIEW (V),
## SAVE/UNSAVED), in one row. The header had no room for the transport: the human agreed to move it.
##
## Retained: drawn when the info changes; the clock text is on its own layer, because it changes
## every frame while the song plays.

signal act(id: String, arg: int)  ## arg: +1 a left click or a step up, -1 a right click or a step down

const H := 112.0  ## the whole top: the header band and the mode line
const BAND_H := 64.0  ## the paper header band
const SLAB_W := 330.0  ## the title slab's right edge, where its lean starts
const TAB_X := 350.0
const TAB_W := 150.0
const TAB_H := 36.0
const TAB_Y := 14.0
const TAB_GAP := 6.0
const LINE_Y := 72.0  ## the mode line's top

var info := {}
var hover := ""
var hover_arg := 0
var clock_text := ""
var clock_sub := ""
var clock_layer: MakerLayer
var _hits: Array = []  ## [Rect2, id, arg]


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clock_layer = MakerLayer.new()
	clock_layer.painter = _paint_clock
	add_child(clock_layer)


func set_info(d: Dictionary) -> void:
	if d != info:
		info = d
		queue_redraw()


## the time, and (smaller, right) the bar and beat it falls in
func set_clock(text: String, sub: String) -> void:
	if text != clock_text or sub != clock_sub:
		clock_text = text
		clock_sub = sub
		clock_layer.queue_redraw()


## where a control is, in this control's coordinates (the screen puts its text editor on it)
func rect_of(id: String) -> Rect2:
	for h in _hits:
		if h[1] == id:
			return h[0]
	return Rect2()


func _paint_clock(ci: MakerLayer) -> void:
	UI.text(ci, clock_text, Vector2(ci.size.x, 18.0), 12, Palette.PRINT_PAPER, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
	if clock_sub != "":
		UI.text(ci, clock_sub, Vector2(ci.size.x, 32.0), 10, Palette.PRINT_GREY, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw() -> void:
	if info.is_empty():
		return
	_hits.clear()
	_header()
	_mode_line()
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hover != "" else Control.CURSOR_ARROW


# ---------- the header band ----------

func _header() -> void:
	var ink := Palette.PRINT_INK
	var paper := Palette.PRINT_PAPER
	var hero: Color = info.hero
	# 1. the paper band
	draw_rect(Rect2(0, 0, size.x, BAND_H), paper)
	# 2. the title slab: ink on the paper, its right side leaning on the kit's slant (the one skewed
	#    shape left in the maker: every other one is a plain rectangle)
	var lean := UI.SLANT * BAND_H
	UI.fill(self, PackedVector2Array([Vector2(0, 0), Vector2(SLAB_W, 0), Vector2(SLAB_W - lean, BAND_H), Vector2(0, BAND_H)]), ink)
	_plain_text("name", Rect2(14, 6, 300, 26), UI.fit(str(info.title), 288.0, 20, UI.BOLD), 16, 27, 20, paper, UI.BOLD)
	var kind: String = str(info.kind).to_upper()
	var kw := UI.tw(kind, 10, UI.CAPS) + 18.0
	var kr := Rect2(16, 36, kw, 17)
	draw_rect(kr, hero)
	UI.text(self, kind, Vector2(kr.get_center().x, 48.0), 10, ink, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	_hits.append([kr, "kind", 0])
	var lv := "LV %d" % int(info.level)
	var lx := 16.0 + kw + 10.0
	_plain_text("level", Rect2(lx - 3, 38, UI.tw(lv, 13, UI.NUM) + 6, 16), lv, lx, 49.0, 13, paper, UI.NUM)
	# the tempo and the bars of the song, small under the level: a click types the tempo
	var line := "%s BPM  ·  %d BARS" % [str(info.bpm), int(info.bars)]
	_plain_text("bpm", Rect2(14, 50, SLAB_W - lean - 24.0, 13), line, 16, 60.0, 7, Color(paper, 0.55), UI.CAPS)
	# 3. the mode bar: four plain tabs, the active one filled with the course colour
	var active: int = int(info.mode_i)
	var x := TAB_X
	for i in MakerModes.ORDER.size():
		var m: String = MakerModes.ORDER[i]
		var on: bool = i == active
		var r := Rect2(x, TAB_Y, TAB_W, TAB_H)
		var lit := hover == "mode" and hover_arg == i
		if on:
			draw_rect(r, hero)
		else:
			draw_rect(r, Color(paper, 0.10) if lit else Color(paper, 0.0))
			draw_rect(r, Color(ink, 0.32), false, 1.0)
		var fg := ink if on else Color(ink, 0.55)
		UI.text(self, MakerModes.NAME[m], Vector2(x + 14.0, 36.0), 12, fg, UI.CAPS)
		var cap := Rect2(x + TAB_W - 40.0, 23.0, 26.0, 18.0)
		draw_rect(cap, Color(fg, 0.12))
		draw_rect(cap, Color(fg, 0.42), false, 1.0)
		UI.text(self, MakerModes.FKEY[m], Vector2(cap.get_center().x, 36.0), 10, fg, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		_hits.append([r, "mode", i])
		x += TAB_W + TAB_GAP
	var tap_hit := Rect2(x + 8.0, 14.0, UI.tw("TAB CYCLES", 12, UI.CAPS) + 8.0, 36.0)
	UI.text(self, "TAB CYCLES", Vector2(x + 12.0, 38.0), 12, Color(ink, 0.55), UI.CAPS)
	_hits.append([tap_hit, "cycle", 0])
	# 4. the header's right end: the chart's files (G) and the autoplay switch
	_chip_right("auto", "AUTOPLAY" + (" ON" if info.get("auto", false) else ""), bool(info.get("auto", false)), size.x - 8.0, 21.0)
	var aw := UI.tw("AUTOPLAY ON", 10, UI.CAPS) + 20.0
	var fx := size.x - 8.0 - aw - 6.0
	_chip_right("menu", "FILES  G", false, fx, 21.0)


## a chip drawn so its right edge is at `right`
func _chip_right(id: String, label: String, on: bool, right: float, y: float) -> void:
	var ink := Palette.PRINT_INK
	var paper := Palette.PRINT_PAPER
	var hero: Color = info.hero
	var w := UI.tw(label, 10, UI.CAPS) + 20.0
	var r := Rect2(right - w, y, w, 22.0)
	if on:
		draw_rect(r, hero)
	else:
		draw_rect(r, Color(paper, 0.12 if hover == id else 0.0))
		draw_rect(r, Color(ink, 0.45 if hover == id else 0.32), false, 1.0)
	UI.text(self, label, Vector2(r.get_center().x, r.position.y + 15.0), 10, ink if on else Color(ink, 0.75), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	_hits.append([r, id, 0])


# ---------- the mode line ----------

func _mode_line() -> void:
	var paper := Palette.PRINT_PAPER
	var grey := Palette.PRINT_GREY
	var mode: String = str(info.mode)
	var name: String = MakerModes.NAME.get(mode, "TIMING")
	UI.text(self, name, Vector2(16.0, 110.0), UI.TITLE, paper, UI.BOLD)
	# 1. the transport at the right end of the line, in one row
	var tx := _transport()
	# 2. the clock just before it
	var cw := maxf(UI.tw(clock_text, 12, UI.NUM), UI.tw(clock_sub, 10, UI.NUM)) + 16.0
	clock_layer.position = Vector2(tx - cw - 10.0, LINE_Y)
	clock_layer.size = Vector2(cw, H - LINE_Y - 4.0)
	clock_layer.queue_redraw()
	# 3. the hint between the name and the clock, one line, cut to fit between whole words
	var hx := 16.0 + UI.tw(name, UI.TITLE, UI.BOLD) + 26.0
	var room := maxf(tx - cw - 30.0 - hx, 40.0)
	var hint_text: String = str(info.get("hint", MakerModes.HINT.get(mode, "")))
	UI.text(self, _fit_words(hint_text, room, UI.SMALL), Vector2(hx, 104.0), UI.SMALL, Color(grey, 0.85))


## The hint cut to `room`: whole words only, so it never ends mid-word. The ellipsis is the last
## resort and only when it fits with the words that stayed; a hint that already fits is untouched.
static func _fit_words(s: String, room: float, size_px: int) -> String:
	if UI.tw(s, size_px) <= room:
		return s
	var words := s.split(" ")
	var out := ""
	var i := 0
	while i < words.size():
		var trial: String = words[i] if out == "" else out + " " + words[i]
		if UI.tw(trial, size_px) > room:
			break
		out = trial
		i += 1
	if out == "":
		return words[0] if words.size() > 0 else s  # not even the first word: nothing to cut at
	if UI.tw(out + "…", size_px) <= room:
		return out + "…"
	return out


## PLAY/PAUSE, TEST PLAY, PREVIEW (V), SAVE/UNSAVED: one row at the right end of the mode line.
## Returns the row's left edge.
func _transport() -> float:
	var ink := Palette.PRINT_INK
	var paper := Palette.PRINT_PAPER
	var hero: Color = info.hero
	var y := 80.0
	var h := 24.0
	var save_text: String = str(info.save_text)
	var state: String = str(info.save_state)
	var widths := [
		UI.tw("PLAY / PAUSE", 10, UI.CAPS) + 38.0,
		UI.tw("TEST PLAY", 10, UI.CAPS) + 20.0,
		UI.tw("PREVIEW", 10, UI.CAPS) + 40.0,
		UI.tw(save_text, 10, UI.CAPS) + 20.0,
	]
	var gap := 4.0
	var x := size.x - 8.0
	for i in range(widths.size() - 1, -1, -1):
		x -= float(widths[i])
		if i < widths.size() - 1:
			x -= gap
	var left := x
	var ids := ["play", "test", "preview", "save"]
	for i in ids.size():
		var r := Rect2(x, y, float(widths[i]), h)
		_button(ids[i], r, ink, paper, hero)
		x += float(widths[i]) + gap
	return left


## one transport button, by id
func _button(id: String, r: Rect2, ink: Color, paper: Color, hero: Color) -> void:
	var lit := hover == id
	match id:
		"play":
			draw_rect(r, hero if info.playing else (Color(paper, 0.14) if lit else Color(paper, 0.06)))
			draw_rect(r, Color(paper, 0.35), false, 1.0)
			if info.playing:
				draw_rect(Rect2(r.get_center() + Vector2(-5, -6), Vector2(4, 12)), ink)
				draw_rect(Rect2(r.get_center() + Vector2(1, -6), Vector2(4, 12)), ink)
			else:
				draw_colored_polygon(PackedVector2Array([Vector2(r.position.x + 10.0, r.position.y + 7.0),
					Vector2(r.position.x + 20.0, r.position.y + 12.0), Vector2(r.position.x + 10.0, r.position.y + 17.0)]), paper)
			UI.text(self, "PLAY / PAUSE", Vector2(r.position.x + 26.0, r.position.y + 16.0), 10, ink if info.playing else paper, UI.CAPS)
		"preview":
			var on := bool(info.get("preview", false))
			draw_rect(r, Color(hero, 0.22) if on else (Color(paper, 0.12) if lit else Color(paper, 0.06)))
			draw_rect(r, Color(hero if on else paper, 0.5 if on else 0.32), false, 1.0)
			UI.text(self, "PREVIEW", Vector2(r.position.x + 10.0, r.position.y + 16.0), 10, paper, UI.CAPS)
			var cap := Rect2(r.end.x - 22.0, r.position.y + 4.0, 16.0, 16.0)
			draw_rect(cap, Color(paper, 0.12))
			draw_rect(cap, Color(paper, 0.4), false, 1.0)
			UI.text(self, "V", Vector2(cap.get_center().x, cap.position.y + 12.0), 9, paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		"save":
			var col: Color = hero if info.save_state == "dirty" else (Color("#ff6b5a") if info.save_state == "error" else Palette.PRINT_GREY)
			draw_rect(r, Color(col, 0.16))
			draw_rect(r, Color(col, 0.95 if lit else 0.7), false, 1.0)
			UI.text(self, str(info.save_text), Vector2(r.get_center().x, r.position.y + 16.0), 10, col if info.save_state != "clean" else paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		_:
			draw_rect(r, Color(paper, 0.12) if lit else Color(paper, 0.0))
			draw_rect(r, Color(paper, 0.5 if lit else 0.32), false, 1.0)
			UI.text(self, "TEST PLAY", Vector2(r.get_center().x, r.position.y + 16.0), 10, paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	_hits.append([r, id, 0])


# ---------- drawing helpers ----------

## a line of text that can be clicked, underlined while the pointer is on it
func _plain_text(id: String, r: Rect2, text: String, x: float, y: float, size_px: int, col: Color, face: int) -> void:
	if hover == id:
		draw_line(Vector2(r.position.x + 2.0, y + 3.0), Vector2(maxf(r.end.x - 2.0, x + 6.0), y + 3.0), col, 1.0)
	UI.text(self, text, Vector2(x, y), size_px, col, face)
	_hits.append([r, id, 0])


# ---------- the mouse ----------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var h := _hit_at(event.position)
		var id: String = h[1] if not h.is_empty() else ""
		var arg: int = h[2] if not h.is_empty() else 0
		if id != hover or arg != hover_arg:
			hover = id
			hover_arg = arg
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed:
		var h := _hit_at(event.position)
		if h.is_empty():
			return
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				act.emit(h[1], h[2])
			MOUSE_BUTTON_RIGHT:
				act.emit(h[1], -1)
			MOUSE_BUTTON_WHEEL_UP:
				act.emit(h[1], h[2])
			MOUSE_BUTTON_WHEEL_DOWN:
				act.emit(h[1], h[2])
		accept_event()


func _hit_at(p: Vector2) -> Array:
	for h in _hits:
		if h[0].has_point(p):
			return h
	return []


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and hover != "":
		hover = ""
		queue_redraw()
