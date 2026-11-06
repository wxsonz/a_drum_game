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
const KEY_ROW_H := 12.0  ## one row of the mode's key list, px (9 px caps)
const KEY_GAP := 8.0  ## px between two key entries on a row
const TEMPO_ROW_H := 13.0  ## one row of the TEMPO CHANGES list (BAR 1 is its first row), px
const TEMPO_ROWS := 4  ## rows of that list the panel shows at once; the rest scroll under the pointer
const BLOCK_LEAD := 10.0  ## px between a block's foot and the next block's heading
const LOW_CONF := 0.30  ## a SUGGEST below this is not trusted: its numbers are greyed and ACCEPT asks
const LOW_WORD := "LOW CONFIDENCE · CHECK BY EAR"  ## what a low-confidence suggestion says instead
##                                                  of its confidence line (the BPM and offset greyed)

var info := {}  ## what the screen fills, see refresh()
var hover := ""
var hover_arg := 0
var keys_cut := 0  ## key-list rows the last draw had no room for (0: the whole list is on the panel)
var keys_end := 0.0  ## the y the last key row was drawn at
var blocks: Array = []  ## the TIMING card's blocks as last drawn, top to bottom (a probe reads them:
## none may overlap, and none may leave the panel's foot)
var _hits: Array = []  ## [Rect2, id, arg]
var _bsc := 0.0  ## px the BLUEPRINT list is scrolled by
var _tsc := 0  ## the TEMPO CHANGES list's scroll: the first of its rows shown
var _t_cursor := -1  ## the cur_bar the tempo list was last scrolled to (a wheel scroll then stays put)
var _tempo_rect := Rect2()  ## the tempo list's window as last drawn (the wheel scrolls it)
var tempo_hi := -1  ## the tempo row the last draw lit as the cursor's (0 is BAR 1), -1 for none
var tempo_shown := 0  ## tempo rows the last draw showed
var tempo_more := 0  ## tempo rows the list could not show (0: the whole list is on the panel)
var tempo_first := 0  ## the row of the list the window starts at (0: BAR 1)
var tempo_head := ""  ## the TEMPO CHANGES head's right label as last drawn (a probe measures it)
var sug_line := ""  ## the SUGGESTED block's confidence line as last drawn (a probe measures it)
var sug_low := false  ## the last draw greyed the suggestion's numbers (it is under LOW_CONF)
var sug_rows: Array = []  ## the warning's lines as last drawn (a probe measures each against the panel)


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


func _head(text: String, y: float, right := "", r_size := 9) -> void:
	UI.text(self, text, Vector2(_x0(), y), 10, Palette.PRINT_GREY, UI.CAPS)
	if right != "":
		UI.text(self, right, Vector2(_x0() + _wide(), y), r_size, Color(Palette.PRINT_GREY, 0.8), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)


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


## The mode's keys as a flow: each one is its key in paper, then what it does in grey, and a row
## takes as many as fit across the panel. The panel is 168 px wide and 542 tall at 720p, so a chip
## per row spent the whole panel on 15 entries: flowing them keeps the list whole above the foot
## (keys_cut counts the entries that did not fit, 0 when the list is complete).
func _keys(y: float) -> void:
	var keys: Array = MakerModes.KEYS.get(str(info.get("mode", "notes")), [])
	keys_cut = 0
	keys_end = y
	var left := _x0()
	var right := _x0() + _wide()
	var row := y
	for k in keys:
		var kw := UI.tw(k[0], 9, UI.CAPS)
		var lw := UI.tw(k[1], 9, UI.CAPS)
		var ew := kw + 5.0 + lw
		if left > _x0() and left + ew > right:  # does not fit beside its neighbour: another row
			row += KEY_ROW_H
			left = _x0()
		if row > size.y - 12.0:
			keys_cut += 1
			continue
		UI.text(self, k[0], Vector2(left, row), 9, Palette.PRINT_PAPER, UI.CAPS)
		UI.text(self, k[1], Vector2(left + kw + 5.0, row), 9, Palette.PRINT_GREY, UI.CAPS)
		left += minf(ew, right - left) + KEY_GAP
		keys_end = row


# ---------- TIMING ----------

## The mockup's panel: the tempo and the offset big and editable, TAP and METRO with the slow clicks,
## the tempo changes (a window of rows, the cursor's one lit, the rest scrolled to), where a new one
## goes, the suggestion (nothing changes until it is accepted), the drift lesson the helpers fill in,
## and the zoom. Every block is placed from the foot of the one above it, so a long tempo list or a
## long reason can never land on a block below: the panel is 542 px tall at 720p and the mode's key
## list flows into what the card leaves (keys_cut says when even that did not fit).
func _timing() -> void:
	var x := _x0()
	var wide := _wide()
	blocks.clear()
	# 1. the tempo, big and clickable
	_head("TEMPO", 22.0)
	var bpm: String = str(info.get("bpm", "—"))
	_value("bpm", Rect2(x - 2.0, 24.0, wide, 26.0), bpm, x, 46.0, 26, UI.NUM)
	UI.text(self, "BPM · CLICK TO TYPE", Vector2(x, 57.0), 8, Palette.PRINT_GREY, UI.CAPS)
	_block(11.0, 59.0)
	# 2. the offset, in seconds, milliseconds and samples
	_head("OFFSET", 70.0)
	var off: String = str(info.get("offset_s", "—"))
	_value("offset", Rect2(x - 2.0, 73.0, wide, 23.0), off, x, 90.0, 20, UI.NUM)
	UI.text(self, "%s ms · %s smp" % [str(info.get("offset_ms", "")), str(info.get("offset_smp", ""))],
		Vector2(x, 101.0), 9, Palette.PRINT_GREY, UI.NUM)
	_block(61.0, 103.0)
	# 3. tap, and the metro with its slow clicks
	var bw := (wide - 6.0) * 0.5
	_btn("tap", 0, Rect2(x, 107.0, bw, 20.0), "TAP", int(info.get("tap_count", 0)) > 0)
	_btn("metro", 0, Rect2(x + bw + 6.0, 107.0, bw, 20.0), "METRO", bool(info.get("metro", false)))
	var sx := x
	for s in [25, 50, 75]:
		var label := "%s×" % TkcDoc.fmt_decimal(float(s) / 100.0)
		var sw := (wide - 12.0) / 3.0
		_btn("speed", s, Rect2(sx, 131.0, sw, 16.0), label, is_equal_approx(float(info.get("speed", 1.0)), float(s) / 100.0), 9)
		sx += sw + 6.0
	_block(105.0, 149.0)
	# 4. the tempo changes: BAR 1 and the changes after it, in a window of TEMPO_ROWS rows. The row
	# for the bar under the cursor is lit and kept in the window; the wheel over the list scrolls it.
	var ch: Array = info.get("tempo_changes", [])
	var cur_bar := maxi(int(info.get("cur_bar", 0)), 1)
	var total := ch.size() + 1
	var rows := mini(total, TEMPO_ROWS)
	var at := _tempo_row(ch, cur_bar)
	if cur_bar != _t_cursor:  # the cursor moved: its row comes into the window
		_t_cursor = cur_bar
		if at < _tsc or at >= _tsc + rows:
			_tsc = clampi(at - rows + 1, 0, maxi(total - rows, 0))
	_tsc = clampi(_tsc, 0, maxi(total - rows, 0))
	var more := total - rows
	# the head's right label is the window's place in the list while it scrolls ("4/18"), else the count
	tempo_head = ("%d/%d" % [_tsc + rows, total]) if more > 0 else "%d" % total
	_head("TEMPO CHANGES", 159.0, tempo_head, 8 if more > 0 else 9)
	var y := 164.0
	tempo_hi = at if int(info.get("cur_bar", 0)) > 0 else -1
	tempo_shown = rows
	tempo_more = more
	tempo_first = _tsc
	var vx := x + wide - (6.0 if more > 0 else 2.0)  # the BPM column, clear of the scroll bar
	for i in rows:
		var r := i + _tsc
		var lit := r == tempo_hi
		var rr := Rect2(x, y, wide, TEMPO_ROW_H)
		if lit:
			draw_rect(rr, Color(_hero(), 0.18))
		elif hover == "tempo" and hover_arg == r:
			draw_rect(rr, Color(Palette.PRINT_PAPER, 0.1))
		if r == 0:
			_hits.append([rr, "tempo", 0])
			UI.text(self, "BAR 1", Vector2(x + 2.0, y + 10.0), 9, Palette.PRINT_PAPER, UI.CAPS)
			UI.text(self, "%s BPM" % bpm, Vector2(vx, y + 10.0), 9, Palette.PRINT_GREY, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
		else:
			var t: Dictionary = ch[r - 1]
			_hits.append([rr, "tempo", r])
			UI.text(self, "BAR %d" % int(t.bar), Vector2(x + 2.0, y + 10.0), 9,
				_hero() if lit else Palette.PRINT_PAPER, UI.CAPS)
			UI.text(self, "%s BPM" % TkcDoc.fmt_decimal(t.bpm), Vector2(vx, y + 10.0), 9,
				Palette.PRINT_GREY, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
		y += TEMPO_ROW_H
	_tempo_rect = Rect2(x, 164.0, wide, y - 164.0)
	if more > 0:  # a thin bar at the window's own edge: where in the list the window sits
		var frac := float(_tsc) / float(more)
		var track := y - 164.0
		draw_rect(Rect2(x + wide - 2.0, 164.0 + (track - track * 0.4) * frac, 2.0, track * 0.4),
			Color(Palette.PRINT_PAPER, 0.35))
	_block(151.0, y)
	# the bar the cursor is on: where a tempo change would go
	var add_label := "+ TEMPO AT BAR %d" % cur_bar
	_btn("tempo_add", cur_bar, Rect2(x, y + 4.0, wide, 16.0),
		UI.fit(add_label, wide - 12.0, 9, UI.CAPS), false, 9)
	y += 20.0
	_block(y - 20.0, y)
	# 5. the suggestion (nothing changes until it is accepted)
	var hd := y + BLOCK_LEAD + 14.0
	_head("SUGGESTED", hd, str(info.get("suggest_span", "")))
	var sug: Dictionary = info.get("suggest", {})
	if sug.is_empty():
		sug_line = ""
		sug_low = false
		sug_rows = []
		var why := str(info.get("suggest_why", ""))
		if why == "":
			why = "MEASURING THE SONG" if str(info.get("wave_state", "")) == "decoding" \
				else "NOTHING MEASURED YET"
		var wy := hd + 14.0
		for line in UI.wrap(why, wide - 4.0, 8, UI.CAPS):
			UI.text(self, line, Vector2(x, wy), 8, Color(Palette.PRINT_GREY, 0.65), UI.CAPS)
			wy += 10.0
		y = wy - 8.0
	else:
		# a suggestion the measurement itself does not trust says so: its numbers are greyed (they
		# are a reading to check by ear, not a value to take) and ACCEPT asks once before it lands
		var conf := float(sug.get("confidence", 0.0))
		var low := conf < LOW_CONF
		var num_col := Color(Palette.PRINT_PAPER, 0.78) if not low else Color(Palette.PRINT_GREY, 0.55)
		var sv := "%.2f BPM" % float(sug.get("bpm", 0.0))
		UI.text(self, sv, Vector2(x, hd + 18.0), 16, num_col, UI.NUM)
		UI.text(self, "%.3f s" % float(sug.get("offset_s", 0.0)),
			Vector2(x + UI.tw(sv, 16, UI.NUM) + 8.0, hd + 18.0), 10, num_col, UI.NUM)
		var words: Array = []
		if low:
			# the whole warning measures 166 px at 7 px caps and the panel's box is 144, so it takes
			# one line per half (broken at the ·, never inside a word), the numbers above still greyed
			var pct := int(round(conf * 100.0))
			sug_line = "%s %d%%" % [LOW_WORD, pct]
			var halves := LOW_WORD.split("·")
			if halves.size() == 2:
				words += UI.wrap(str(halves[0]).strip_edges() + " ·", wide, 7, UI.CAPS)
				words += UI.wrap("%s %d%%" % [str(halves[1]).strip_edges(), pct], wide, 7, UI.CAPS)
			else:
				words = UI.wrap("%s %d%%" % [LOW_WORD, pct], wide, 7, UI.CAPS)
			sug_rows = words
			for k in words.size():
				UI.text(self, str(words[k]), Vector2(x, hd + 28.0 + float(k) * 10.0), 7,
					Color(_hero(), 0.95), UI.CAPS)
		else:
			sug_line = UI.fit("CONF %d%% · %d/%d · %s" % [
				int(round(conf * 100.0)), int(sug.get("matched", 0)),
				int(sug.get("total", 0)), str(info.get("suggest_from", ""))], wide, 7, UI.CAPS)
			UI.text(self, sug_line, Vector2(x, hd + 28.0), 7, Color(Palette.PRINT_GREY, 0.9), UI.CAPS)
		sug_low = low
		if not low:
			sug_rows = [sug_line]
		var last_y := hd + 28.0 + float(maxi(words.size() - 1, 0)) * 10.0
		_btn("accept", 0, Rect2(x, last_y + 5.0, wide, 16.0), "ACCEPT", false, 9)
		UI.text(self, UI.fit("NOTHING CHANGES UNTIL ACCEPTED" if not low else "ACCEPT ASKS FIRST", wide, 6, UI.CAPS),
			Vector2(x, last_y + 29.0), 6, Color(Palette.PRINT_GREY, 0.7), UI.CAPS)
		y = last_y + 31.0
	_block(hd - 10.0, y)
	# 6. the drift lesson (the strip under the rows is what it explains)
	var dh := y + BLOCK_LEAD
	_head("DRIFT", dh, "±250 ms")
	var dy := dh + 5.0
	var lessons := [[[0.0, 0.0, 0.0, 0.0, 0.0], "ON ZERO: RIGHT"],
		[[0.6, 0.6, 0.6, 0.6, 0.6], "FLAT: OFFSET"],
		[[0.7, 0.45, 0.2, -0.05, -0.3], "SLOPE: BPM"]]
	for row in lessons:
		draw_rect(Rect2(x, dy, 44.0, 11.0), Color(Palette.PRINT_PAPER, 0.05))
		draw_rect(Rect2(x, dy, 44.0, 11.0), Color(Palette.PRINT_PAPER, 0.12), false, 1.0)
		draw_line(Vector2(x, dy + 5.5), Vector2(x + 44.0, dy + 5.5), Color(Palette.PRINT_PAPER, 0.22), 1.0)
		var pts := PackedVector2Array()
		for k in 5:
			pts.append(Vector2(x + 4.0 + k * 9.0, dy + 5.5 - float(row[0][k]) * 4.5))
		draw_polyline(pts, _hero(), 1.2, true)
		UI.cut_text(self, row[1], x + 50.0, dy + 9.0, wide - 50.0, 7, Color(Palette.PRINT_GREY, 0.9), UI.CAPS)
		dy += 12.0
	_block(dh - 10.0, dy)
	# 7. the zoom, and how deep it is
	var zh := dy + BLOCK_LEAD
	_head("ZOOM", zh, "NO LIMIT")
	UI.text(self, str(info.get("zoom_text", "1×")), Vector2(x, zh + 13.0), 13, Palette.PRINT_PAPER, UI.NUM)
	var span := float(info.get("smp_span", 0.0))
	var depth := ("%s SMP" % UI.grouped(int(round(span)))) if span < 4000.0 else ""
	UI.text(self, depth, Vector2(x + wide, zh + 13.0), 9, Palette.PRINT_GREY, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	_block(zh - 10.0, zh + 15.0)
	var ky := zh + 22.0
	if str(info.get("wave_why", "")) != "":  # a decode that failed: say it above the keys
		for line in UI.wrap(str(info.get("wave_why", "")), wide, 8, UI.CAPS):
			UI.text(self, line, Vector2(x, ky), 8, Color(Palette.PRINT_GREY, 0.8), UI.CAPS)
			ky += 10.0
	_keys(ky)


## The row of the TEMPO CHANGES list the bar `bar` is in: 0 is BAR 1, then each change at or before it
func _tempo_row(ch: Array, bar: int) -> int:
	var at := 0
	for i in ch.size():
		if int(ch[i].bar) <= bar:
			at = i + 1
	return at


## One block of the TIMING card, from its first ink to its foot: the probe asserts no two overlap
func _block(top: float, bot: float) -> void:
	blocks.append(Rect2(_x0() - 2.0, top, _wide() + 4.0, maxf(bot - top, 1.0)))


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
			and str(info.get("mode", "")) == "timing" and tempo_more > 0 \
			and _tempo_rect.has_point(event.position):  # the tempo list scrolls under the pointer
		_tsc = clampi(_tsc + (-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1), 0, tempo_more)
		queue_redraw()
		accept_event()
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
