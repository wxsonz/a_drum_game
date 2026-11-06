class_name MakerSide
extends Control
## The side panel at the left of the rows: today's tools, sorted into the mode (MakerModes). It
## draws one card for the mode in hand and says which control was clicked (`act`); the screen
## decides what that does. The keys it lists at its foot are only the current mode's.
##
##   TIMING     the tempo, the offset, TAP, METRO with the slow clicks, SET BAR 1 HERE, the tempo
##              changes, and where the waveform card will put its drift and suggestion
##   NOTES      the brush (its cells, the tool, the snaps), the zoom, the selection
##   SECTIONS   the bars of the song, the bar under the cursor (its meter, its barline, its go-go)
##              and the sections as a list
##   BLUEPRINT  the chart's blueprints, to pick one (its card fills the rest)
##
## The panel's plate is the screen's (a plain rectangle; it used to lean on the shared slant).

signal act(id: String, arg: int)

const TOOLS := ["brush", "roll", "balloon"]  ## what the NOTES tool buttons pick, by arg
const METERS := [[4, 4], [3, 4], [2, 4], [6, 8]]  ## the SECTIONS meter chips, by arg
const DRIFT_LEGEND_H := 14.5  ## one row of the TIMING panel's drift lesson, px

var info := {}  ## what the screen fills, see refresh()
var hover := ""
var hover_arg := 0
var _hits: Array = []  ## [Rect2, id, arg]
var _bsc := 0.0  ## px the BLUEPRINT list is scrolled by


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true  # the BLUEPRINT list scrolls: a card does not draw over the frame


func refresh() -> void:
	queue_redraw()


func rect_of(id: String) -> Rect2:
	for h in _hits:
		if h[1] == id:
			return h[0]
	return Rect2()


func _draw() -> void:
	if info.is_empty():
		return
	_hits.clear()
	match str(info.get("mode", "notes")):
		"timing":
			_timing()
		"sections":
			_sections()
		"blueprint":
			_blueprint()
		_:
			_notes()
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hover != "" else Control.CURSOR_ARROW


# ---------- the pieces every card has ----------

func _x0() -> float:
	return 12.0


func _wide() -> float:
	return size.x - 24.0


func _hero() -> Color:
	return info.get("hero", Color.WHITE)


func _head(text: String, y: float, right := "") -> void:
	UI.text(self, text, Vector2(_x0(), y), 10, Palette.PRINT_GREY, UI.CAPS)
	if right != "":
		UI.text(self, right, Vector2(_x0() + _wide(), y), 9, Color(Palette.PRINT_GREY, 0.8), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)


## a plain button: a rectangle, lit when `on`, and a hit
func _btn(id: String, arg: int, r: Rect2, label: String, on: bool, size_px := 10) -> void:
	var lit := hover == id and hover_arg == arg
	if on:
		draw_rect(r, _hero())
	else:
		draw_rect(r, Color(Palette.PRINT_PAPER, 0.13 if lit else 0.05))
		draw_rect(r, Color(Palette.PRINT_PAPER, 0.5 if lit else 0.25), false, 1.0)
	UI.text(self, label, Vector2(r.get_center().x, r.get_center().y + size_px * 0.36), size_px,
		Palette.PRINT_INK if on else Palette.PRINT_PAPER, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	_hits.append([r, id, arg])


## a value that can be clicked to type a new one, underlined while the pointer is on it
func _value(id: String, r: Rect2, text: String, x: float, y: float, size_px: int, face: int) -> void:
	var col := Palette.PRINT_PAPER
	if hover == id:
		draw_line(Vector2(x, y + 4.0), Vector2(x + UI.tw(text, size_px, face), y + 4.0), col, 1.0)
	UI.text(self, text, Vector2(x, y), size_px, col, face)
	_hits.append([r, id, 0])


## the mode's keys, as far down the panel as it goes
func _keys(y: float) -> void:
	var keys: Array = MakerModes.KEYS.get(str(info.get("mode", "notes")), [])
	for k in keys:
		if y > size.y - 12.0:
			break
		var kw := UI.tw(k[0], 9, UI.CAPS) + 10.0
		if kw > 40.0:  # a long key: no cap, its name then what it does
			UI.text(self, k[0], Vector2(_x0(), y), 9, Palette.PRINT_PAPER, UI.CAPS)
			UI.text(self, k[1], Vector2(_x0() + kw, y), 9, Palette.PRINT_GREY, UI.CAPS)
		else:
			var cap := Rect2(_x0(), y - 10.0, kw, 14.0)
			draw_rect(cap, Color(Palette.PRINT_PAPER, 0.08))
			draw_rect(cap, Color(Palette.PRINT_PAPER, 0.28), false, 1.0)
			UI.text(self, k[0], Vector2(cap.get_center().x, y), 9, Palette.PRINT_PAPER, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
			UI.text(self, k[1], Vector2(_x0() + kw + 4.0, y), 9, Palette.PRINT_GREY, UI.CAPS)
		y += 17.0


# ---------- TIMING ----------

## The mockup's panel: the tempo and the offset big and editable, TAP and METRO with the slow clicks,
## where the tempo changes go (and the list of them), the suggestion (nothing changes until it is
## accepted) and the drift lesson the helpers fill in.
func _timing() -> void:
	var x := _x0()
	var wide := _wide()
	var y := 22.0
	# 1. the tempo, big and clickable
	_head("TEMPO", y)
	y += 26.0
	var bpm: String = str(info.get("bpm", "—"))
	_value("bpm", Rect2(x - 2.0, y - 22.0, wide, 28.0), bpm, x, y, 26, UI.NUM)
	UI.text(self, "BPM · CLICK TO TYPE", Vector2(x, y + 12.0), 8, Palette.PRINT_GREY, UI.CAPS)
	y += 40.0
	# 2. the offset, in seconds, milliseconds and samples
	_head("OFFSET", y)
	y += 22.0
	var off: String = str(info.get("offset_s", "—"))
	_value("offset", Rect2(x - 2.0, y - 18.0, wide, 24.0), off, x, y, 20, UI.NUM)
	UI.text(self, "%s ms · %s smp" % [str(info.get("offset_ms", "")), str(info.get("offset_smp", ""))],
		Vector2(x, y + 13.0), 9, Palette.PRINT_GREY, UI.NUM)
	y += 30.0
	# 3. tap, and the metro with its slow clicks
	var bw := (wide - 6.0) * 0.5
	_btn("tap", 0, Rect2(x, y, bw, 22.0), "TAP", int(info.get("tap_count", 0)) > 0)
	_btn("metro", 0, Rect2(x + bw + 6.0, y, bw, 22.0), "METRO", bool(info.get("metro", false)))
	y += 28.0
	var sx := x
	for s in [25, 50, 75]:
		var label := "%s×" % TkcDoc.fmt_decimal(float(s) / 100.0)
		var sw := (wide - 12.0) / 3.0
		_btn("speed", s, Rect2(sx, y, sw, 18.0), label, is_equal_approx(float(info.get("speed", 1.0)), float(s) / 100.0), 9)
		sx += sw + 6.0
	y += 34.0
	# 4. the tempo changes, and where a new one goes
	var ch: Array = info.get("tempo_changes", [])
	_head("TEMPO CHANGES", y, "%d" % (ch.size() + 1))
	y += 2.0
	y += 16.0
	var r0 := Rect2(x, y, wide, 16.0)
	_hits.append([r0, "tempo", 0])
	UI.text(self, "BAR 1", Vector2(x + 2.0, y + 11.0), 9, Palette.PRINT_PAPER, UI.CAPS)
	UI.text(self, "%s BPM" % bpm, Vector2(x + wide - 2.0, y + 11.0), 9, Palette.PRINT_GREY, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
	y += 17.0
	for i in ch.size():
		var t: Dictionary = ch[i]
		var r := Rect2(x, y, wide, 14.0)
		if hover == "tempo" and hover_arg == i + 1:
			draw_rect(r, Color(Palette.PRINT_PAPER, 0.1))
		_hits.append([r, "tempo", i + 1])
		UI.text(self, "BAR %d" % int(t.bar), Vector2(x + 2.0, y + 10.0), 9, Palette.PRINT_PAPER, UI.CAPS)
		UI.text(self, "%s BPM" % TkcDoc.fmt_decimal(t.bpm), Vector2(x + wide - 2.0, y + 10.0), 9,
			Palette.PRINT_GREY, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
		y += 15.0
	# the bar the cursor is on: where a tempo change would go
	var add_label := "+ TEMPO AT BAR %d" % maxi(int(info.get("cur_bar", 0)), 1)
	_btn("tempo_add", maxi(int(info.get("cur_bar", 0)), 1), Rect2(x, y + 3.0, wide, 18.0),
		UI.fit(add_label, wide - 12.0, 9, UI.CAPS), false, 9)
	y += 40.0
	# 5. the suggestion (nothing changes until it is accepted)
	_head("SUGGESTED", y, str(info.get("suggest_span", "")))
	y += 18.0
	var sug: Dictionary = info.get("suggest", {})
	if sug.is_empty():
		var why := str(info.get("suggest_why", ""))
		if why == "":
			why = "MEASURING THE SONG" if str(info.get("wave_state", "")) == "decoding" \
				else "NOTHING MEASURED YET"
		for line in UI.wrap(why, wide - 4.0, 8, UI.CAPS):
			UI.text(self, line, Vector2(x, y), 8, Color(Palette.PRINT_GREY, 0.65), UI.CAPS)
			y += 11.0
		y += 10.0
	else:
		var sv := "%.2f BPM" % float(sug.get("bpm", 0.0))
		UI.text(self, sv, Vector2(x, y + 4.0), 16, Color(Palette.PRINT_PAPER, 0.78), UI.NUM)
		UI.text(self, "%.3f s" % float(sug.get("offset_s", 0.0)),
			Vector2(x + UI.tw(sv, 16, UI.NUM) + 8.0, y + 4.0), 10, Color(Palette.PRINT_GREY, 0.9), UI.NUM)
		y += 17.0
		UI.text(self, UI.fit("CONF %d%% · %d/%d · %s" % [
			int(round(float(sug.get("confidence", 0.0)) * 100.0)), int(sug.get("matched", 0)),
			int(sug.get("total", 0)), str(info.get("suggest_from", ""))],
			wide, 7, UI.CAPS), Vector2(x, y), 7, Color(Palette.PRINT_GREY, 0.9), UI.CAPS)
		y += 11.0
		_btn("accept", 0, Rect2(x, y, wide, 18.0), "ACCEPT", false, 9)
		y += 23.0
		UI.text(self, UI.fit("NOTHING CHANGES UNTIL ACCEPTED", wide, 6, UI.CAPS),
			Vector2(x, y), 6, Color(Palette.PRINT_GREY, 0.7), UI.CAPS)
		y += 14.0
	# 6. the drift lesson (never pushed off the panel's foot by a long suggestion)
	y = minf(y, size.y - (3.0 * DRIFT_LEGEND_H + 40.0))
	_head("DRIFT", y, "±250 ms")
	y += 12.0
	var lessons := [[[0.0, 0.0, 0.0, 0.0, 0.0], "ON ZERO: RIGHT"],
		[[0.6, 0.6, 0.6, 0.6, 0.6], "FLAT: OFFSET"],
		[[0.7, 0.45, 0.2, -0.05, -0.3], "SLOPE: BPM"]]
	for row in lessons:
		draw_rect(Rect2(x, y, 46.0, 12.0), Color(Palette.PRINT_PAPER, 0.05))
		draw_rect(Rect2(x, y, 46.0, 12.0), Color(Palette.PRINT_PAPER, 0.12), false, 1.0)
		draw_line(Vector2(x, y + 6.0), Vector2(x + 46.0, y + 6.0), Color(Palette.PRINT_PAPER, 0.22), 1.0)
		var pts := PackedVector2Array()
		for k in 5:
			pts.append(Vector2(x + 4.0 + k * 9.5, y + 6.0 - float(row[0][k]) * 5.0))
		draw_polyline(pts, _hero(), 1.2, true)
		UI.cut_text(self, row[1], x + 52.0, y + 9.0, wide - 52.0, 7, Color(Palette.PRINT_GREY, 0.9), UI.CAPS)
		y += DRIFT_LEGEND_H
	# 7. the zoom, and how deep it is
	y += 6.0
	_head("ZOOM", y, "NO LIMIT")
	y += 14.0
	UI.text(self, str(info.get("zoom_text", "1×")), Vector2(x, y + 12.0), 15, Palette.PRINT_PAPER, UI.NUM)
	var span := float(info.get("smp_span", 0.0))
	var depth := ("%s SMP" % UI.grouped(int(round(span)))) if span < 4000.0 else ""
	UI.text(self, depth, Vector2(x + wide, y + 11.0), 9, Palette.PRINT_GREY, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	y += 22.0
	if str(info.get("wave_why", "")) != "":
		for line in UI.wrap(str(info.get("wave_why", "")), wide, 8, UI.CAPS):
			UI.text(self, line, Vector2(x, y), 8, Color(Palette.PRINT_GREY, 0.8), UI.CAPS)
			y += 11.0
	elif str(info.get("wave_state", "")) == "decoding":
		UI.text(self, "DECODING THE SONG…", Vector2(x, y), 9, _hero(), UI.CAPS)
		y += 12.0
	_keys(y + 6.0)


# ---------- NOTES ----------

func _notes() -> void:
	var x := _x0()
	var wide := _wide()
	var y := 22.0
	# 1. the brush: its cells as they would lie, at the snap
	var cells: String = info.big if info.get("shift", false) else str(info.get("cells", "d"))
	_head("BRUSH", y, "1/%d BEAT" % int(info.get("snap", 4)))
	y += 24.0
	var n := cells.length()
	var sp := minf(20.0, (wide - 10.0) / float(maxi(n, 1)))
	var rad := clampf(sp * 0.42, 3.0, 8.0)
	for k in n:
		var p := Vector2(x + 7.0 + float(k) * sp, y)
		var ch := cells[k]
		if ch == ".":
			draw_arc(p, 2.5, 0.0, TAU, 10, Color(Palette.PRINT_PAPER, 0.55), 1.0, true)
			continue
		var big := ch == "D" or ch == "K"
		var col := MakerLook.DON if (ch == "d" or ch == "D") else MakerLook.KA
		var rr := minf(rad * (1.3 if big else 1.0), sp * 0.5)
		draw_circle(p, rr, col, true, -1.0, true)
		draw_arc(p, rr, 0.0, TAU, 20, Palette.PRINT_PAPER, 1.4, true)
	y += 24.0
	UI.cut_text(self, cells, x, y, wide, 16, Palette.PRINT_PAPER, UI.NUM)
	y += 24.0
	# 2. the tool
	_head("TOOL", y)
	y += 10.0
	var tw := (wide - 10.0) / 3.0
	for i in TOOLS.size():
		_btn("tool", i, Rect2(x + float(i) * (tw + 5.0), y, tw, 20.0), TOOLS[i].to_upper(),
			str(info.get("tool", "brush")) == TOOLS[i], 9)
	y += 30.0
	# 3. the snap
	_head("SNAP  1/N", y)
	y += 10.0
	var sx := x
	for s in [1, 2, 3, 4, 6, 8, 12, 16]:
		if sx + 30.0 > x + wide:
			sx = x
			y += 24.0
		var sw := 26.0 if s < 10 else 30.0
		_btn("snap", int(s), Rect2(sx, y, sw, 19.0), str(s), int(info.get("snap", 4)) == s, 10)
		sx += sw + 4.0
	y += 30.0
	# 4. the zoom, and the selection
	var zi: int = int(info.get("zoom_i", 0))
	_head("ZOOM", y, str(info.get("zoom_text", "1x")))
	y += 12.0
	var steps := MakerCanvas.ZOOMS.size()
	var zw := (wide - 4.0) / float(steps)
	for i in steps:
		_btn("zoom", i, Rect2(x + float(i) * zw, y, zw - 3.0, 5.0), "", i <= zi, 9)
	y += 24.0
	var picked: int = int(info.get("picked", 0))
	var clip: int = int(info.get("clip", 0))
	UI.text(self, "NOTHING SELECTED" if picked == 0 else "%d NOTE%s SELECTED" % [picked, "" if picked == 1 else "S"],
		Vector2(x, y), 9, _hero() if picked > 0 else Palette.PRINT_GREY, UI.CAPS)
	if clip > 0:
		UI.text(self, "%d COPIED" % clip, Vector2(x, y + 13.0), 9, Palette.PRINT_GREY, UI.CAPS)
	_keys(y + 26.0)


# ---------- SECTIONS ----------

func _sections() -> void:
	var x := _x0()
	var wide := _wide()
	var y := 24.0
	# 1. the song, in bars
	_head("MACRO ARRANGEMENT", y)
	y += 24.0
	UI.text(self, "%d BARS" % int(info.get("bars", 0)), Vector2(x, y), 22, Palette.PRINT_PAPER, UI.NUM)
	var sec_txt := ("%s s" % TkcDoc.fmt_decimal(float(info.get("audio_s", 0.0)))) if float(info.get("audio_s", 0.0)) < 36000.0 else "— s"
	UI.text(self, UI.fit(sec_txt, wide * 0.48, 10, UI.NUM), Vector2(x + wide, y), 10, Palette.PRINT_GREY, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
	y += 8.0
	draw_line(Vector2(x, y), Vector2(x + wide, y), Color(Palette.PRINT_PAPER, 0.15), 1.0)
	y += 22.0
	# 2. the bar under the cursor: its meter, its barline, its go-go
	var cur: int = maxi(int(info.get("cur_bar", 0)), 1)
	_head("BAR UNDER THE CURSOR" if int(info.get("cur_bar", 0)) > 0 else "BAR 1 (NO CURSOR)", y)
	y += 10.0
	var box := Rect2(x, y, wide, 100.0)
	draw_rect(box, Color(Palette.PRINT_PAPER, 0.04))
	draw_rect(box, Color(_hero(), 0.8), false, 1.0)
	UI.text(self, "BAR %d" % cur, Vector2(x + 8.0, y + 20.0), 15, _hero(), UI.NUM)
	UI.text(self, "%d/%d · %d NOTES" % [int(info.get("meter_num", 4)), int(info.get("meter_den", 4)), int(info.get("bar_notes", 0))],
		Vector2(x + 8.0, y + 33.0), 9, Palette.PRINT_GREY, UI.CAPS)
	UI.text(self, "METER", Vector2(x + 8.0, y + 48.0), 8, Palette.PRINT_GREY, UI.CAPS)
	var mw := (wide - 16.0 - 12.0) / 4.0
	for i in METERS.size():
		var on: bool = METERS[i][0] == int(info.get("meter_num", 4)) and METERS[i][1] == int(info.get("meter_den", 4))
		_btn("meter", i, Rect2(x + 8.0 + float(i) * (mw + 4.0), y + 52.0, mw, 18.0), "%d/%d" % METERS[i], on, 9)
	var hw := (wide - 22.0) * 0.5
	_btn("barline", 0, Rect2(x + 8.0, y + 76.0, hw, 18.0), "BARLINE", bool(info.get("barline_on", true)), 9)
	_btn("gogo", 0, Rect2(x + 8.0 + hw + 6.0, y + 76.0, hw, 18.0), "GO-GO", bool(info.get("gogo", false)), 9)
	y += 110.0
	# 3. the sections of the song, as a list
	var secs: Array = info.get("sections", [])
	_head("SECTIONS IN SONG", y, "%d" % secs.size())
	y += 14.0
	var cur_sec := str(info.get("cur_section", ""))
	for i in secs.size():
		var s: Dictionary = secs[i]
		var r := Rect2(x, y, wide, 15.0)
		var here := str(s.label) == cur_sec and cur_sec != ""
		if here:
			draw_rect(r, Color(_hero(), 0.16))
		elif hover == "section" and hover_arg == i:
			draw_rect(r, Color(Palette.PRINT_PAPER, 0.1))
		_hits.append([r, "section", i])
		UI.text(self, UI.fit(str(s.label), wide - 56.0, 9, UI.CAPS), Vector2(x + 4.0, y + 11.0), 9,
			_hero() if here else Palette.PRINT_PAPER, UI.CAPS)
		UI.text(self, "%d–%d" % [int(s.from), int(s.to)], Vector2(x + wide - 4.0, y + 11.0), 9,
			Palette.PRINT_GREY, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
		y += 16.0
	if secs.is_empty():
		UI.text(self, "NONE YET: DOUBLE-CLICK", Vector2(x + 2.0, y + 11.0), 9, Palette.PRINT_GREY, UI.CAPS)
		UI.text(self, "THE STRIP'S TAPE TRACK", Vector2(x + 2.0, y + 23.0), 9, Palette.PRINT_GREY, UI.CAPS)
		y += 30.0
	y += 12.0
	var hint := "THE BAR-BLOCK VIEW COMES IN ITS OWN CARD: FOR NOW THE BARS AND THEIR TAPES ARE THE ROWS"
	for line in UI.wrap(hint, wide, 9, UI.CAPS):
		UI.text(self, line, Vector2(x, y), 9, Color(Palette.PRINT_GREY, 0.7), UI.CAPS)
		y += 12.0
	_keys(y + 10.0)


# ---------- BLUEPRINT ----------

func _blueprint() -> void:
	var x := _x0()
	var wide := _wide()
	var pats: Array = info.get("patterns", [])
	var globs: Array = info.get("globals", [])
	var y := 22.0
	_head("BLUEPRINTS", y, "%d" % (pats.size() + globs.size()))
	y += 16.0
	_bsc = clampf(_bsc, 0.0, _max_bscroll(pats.size(), globs.size()))
	y -= _bsc
	y = _bp_group("SONG", pats, y, wide, "song")
	y = _bp_group("GLOBAL", globs, y, wide, "global")
	if pats.is_empty() and globs.is_empty():
		UI.text(self, "NONE YET: IN NOTES", Vector2(x + 2.0, y + 12.0), 9, Palette.PRINT_GREY, UI.CAPS)
		UI.text(self, "SELECT NOTES AND DRAG", Vector2(x + 2.0, y + 24.0), 9, Palette.PRINT_GREY, UI.CAPS)
		UI.text(self, "THEM ONTO SONG", Vector2(x + 2.0, y + 36.0), 9, Palette.PRINT_GREY, UI.CAPS)
		y += 46.0
	if y + _bsc > size.y - 6.0 and _max_bscroll(pats.size(), globs.size()) > 0.0:  # a thin bar on the right
		var track := size.y - 34.0
		var frac := _bsc / _max_bscroll(pats.size(), globs.size())
		draw_rect(Rect2(size.x - 5.0, 26.0 + frac * track * 0.75, 3.0, track * 0.25), Color(Palette.PRINT_PAPER, 0.3))


## One shelf of the list: its name and how many, then a card each
func _bp_group(title: String, items: Array, y: float, wide: float, kind: String) -> float:
	UI.text(self, title, Vector2(_x0(), y + 9.0), 8, Color(Palette.PRINT_GREY, 0.8), UI.CAPS)
	UI.text(self, "%d" % items.size(), Vector2(_x0() + wide, y + 9.0), 8, Color(Palette.PRINT_GREY, 0.7), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	if items.is_empty():
		UI.text(self, "NONE", Vector2(_x0() + 2.0, y + 22.0), 8, Color(Palette.PRINT_GREY, 0.55), UI.CAPS)
		return y + 30.0
	y += 14.0
	for i in items.size():
		y = _bp_card(items[i], y, wide, kind, i)
	return y + 4.0


## a blueprint's card: its tint down the left, its name, its size and its notes as a picture
func _bp_card(it: Dictionary, y: float, wide: float, kind: String, i: int) -> float:
	var x := _x0()
	var tint: Color = it.get("tint", Palette.PRINT_GREY)
	var r := Rect2(x, y, wide, 64.0)
	var id := "bp" if kind == "song" else "bp_global"
	var picked: bool = str(info.get("pick_kind", "")) == kind and int(info.get("pick_i", -1)) == i
	var lit := hover == id and hover_arg == i
	if picked:
		draw_rect(r, Color(tint, 0.16))
		draw_rect(r, Color(Palette.PRINT_PAPER, 0.95), false, 2.0)
	else:
		draw_rect(r, Color(Palette.PRINT_PAPER, 0.08 if lit else 0.03))
		draw_rect(r, Color(tint, 0.55 if lit else 0.3), false, 1.0)
	draw_rect(Rect2(r.position.x, r.position.y, 4.0, r.size.y), Color(tint, 1.0 if picked else 0.7))
	_hits.append([r, id, i])
	var n: int = int(it.get("uses", 0))
	var extra := "×%d" % n if n > 0 else "UNUSED"
	var ew := UI.tw(extra, 9, UI.CAPS) + 6.0
	UI.cut_text(self, str(it.name), x + 10.0, y + 16.0, wide - 18.0 - ew, 11, Palette.PRINT_PAPER, UI.BOLD)
	UI.text(self, extra, Vector2(x + wide - 6.0, y + 16.0), 9, Palette.PRINT_GREY, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	var nb := int(it.get("bars", 1))
	var nn: int = (it.get("notes", []) as Array).size()
	UI.text(self, "%d BAR%s · %d NOTE%s" % [nb, "" if nb == 1 else "S", nn, "" if nn == 1 else "S"],
		Vector2(x + 10.0, y + 29.0), 8, Color(Palette.PRINT_GREY, 0.9), UI.CAPS)
	MakerShelf.paint_mini(self, Rect2(x + 10.0, y + 34.0, wide - 18.0, 24.0), it.get("notes", []))
	return y + 68.0


## how far the list scrolls: 0 when it all fits
func _max_bscroll(n_song: int, n_glob: int) -> float:
	var h := 38.0 + float(n_song) * 68.0 + 30.0 + float(n_glob) * 68.0
	return maxf(h - (size.y - 10.0), 0.0)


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
	elif event is InputEventMouseButton and event.pressed \
			and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] \
			and str(info.get("mode", "")) == "blueprint":  # the list scrolls under the pointer
		_bsc = clampf(_bsc + (-40.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 40.0), 0.0,
			_max_bscroll((info.get("patterns", []) as Array).size(), (info.get("globals", []) as Array).size()))
		queue_redraw()
		accept_event()
	elif event is InputEventMouseButton and event.pressed:
		var h := _hit_at(event.position)
		if h.is_empty():
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			act.emit(h[1], h[2])
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			act.emit(h[1], -1)
		accept_event()


func _hit_at(p: Vector2) -> Array:
	for i in range(_hits.size() - 1, -1, -1):
		var h: Array = _hits[i]
		if (h[0] as Rect2).has_point(p):
			return h
	return []


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and hover != "":
		hover = ""
		queue_redraw()
