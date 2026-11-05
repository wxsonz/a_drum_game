class_name MakerRow
extends Control
## One row of the canvas: 8 bars of paper on the wall. It is retained: drawn when its data changes
## (the chart, the snap, the row it shows), not when the canvas scrolls, which only moves it.
## What it draws: the section label and bar range on its left, the bar numbers and the timing
## marks (tempo, meter, scroll) in the ruler band, go-go time, the bar / beat / snap lines, and the
## notes (a roll or balloon is a bar that runs on into the next row if it does).
## Metrics and data come from the MakerCanvas that owns it.

var cv: MakerCanvas
var idx := -1  ## the row it shows (a row number from 0), -1 for none


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_row(i: int) -> void:
	if i != idx:
		idx = i
		queue_redraw()


func _draw() -> void:
	if cv == null or cv.grid == null or idx < 0 or idx >= cv.grid.nrows:
		return
	var g := cv.grid
	var doc := g.doc
	var r := idx
	var top := cv.row_gap * 0.5
	var bot := top + cv.rh
	var lane_top := top + cv.ruler_h
	var x0 := cv.gutter
	var w := cv.grid_w
	var q0 := g.row_q0(r)
	var px := w / g.row_span(r)  # px per quarter note
	var first := MakerGrid.row_first_bar(r)
	var last := mini(first + MakerGrid.ROW_BARS - 1, TkcPos.BAR_CAP - 1)
	var lean := UI.SLANT * cv.rh
	var paper := Palette.PRINT_PAPER
	var ink := Palette.PRINT_INK
	var hero := cv.hero
	# 1. the paper strip on the wall, its right end cut on the shared slant, and the gutter in ink
	var strip := PackedVector2Array([Vector2(0, top), Vector2(x0 + w + cv.pad_r + lean, top),
			Vector2(x0 + w + cv.pad_r, bot), Vector2(0, bot)])
	UI.fill(self, strip, Palette.PRINT_PLATE)
	UI.fill(self, PackedVector2Array([Vector2(0, top), Vector2(x0 - 10.0 + lean, top),
			Vector2(x0 - 10.0, bot), Vector2(0, bot)]), Color(ink, 0.55))
	draw_rect(Rect2(x0, lane_top, w, bot - lane_top), Color(0, 0, 0, 0.22))
	if r == cv.hot_row:
		draw_rect(Rect2(0, top, 5.0, cv.rh), hero)
	# 2. go-go time
	for gg in doc.gogos:
		var a: float = g.q_of_pos(gg.from)
		var b: float = g.q_of_pos(gg.to)
		var xa := x0 + clampf((a - q0) * px, 0.0, w)
		var xb := x0 + clampf((b - q0) * px, 0.0, w)
		if xb > xa:
			draw_rect(Rect2(xa, top, xb - xa, cv.rh), Color(MakerLook.GOGO, 0.16))
	# 3. the lines: bars, beats, snap
	var bars := PackedVector2Array()
	var beat_l := PackedVector2Array()
	var snap_l := PackedVector2Array()
	var snap: int = cv.snap
	for bar in range(first, last + 1):
		var bq: float = g.bar_q[bar]
		var bl := 4.0 / float(g.bar_den[bar])
		for i in g.beats(bar):
			var qb := bq + float(i) * bl
			var x := x0 + (qb - q0) * px
			if i == 0:
				bars.append(Vector2(x, top))
				bars.append(Vector2(x, bot))
			else:
				beat_l.append(Vector2(x, top + cv.ruler_h * 0.55))
				beat_l.append(Vector2(x, bot))
			if snap > 1:
				for j in range(1, snap):
					var xs := x + float(j) / float(snap) * bl * px
					snap_l.append(Vector2(xs, lane_top))
					snap_l.append(Vector2(xs, bot))
	var end_x := x0 + (g.bar_q[mini(first + MakerGrid.ROW_BARS, TkcPos.BAR_CAP)] - q0) * px
	bars.append(Vector2(end_x, top))
	bars.append(Vector2(end_x, bot))
	draw_line(Vector2(x0, (lane_top + bot) * 0.5), Vector2(x0 + w, (lane_top + bot) * 0.5), Color(paper, 0.07), 1.0)
	if not snap_l.is_empty():
		draw_multiline(snap_l, Color(paper, 0.13), 1.0)
	draw_multiline(beat_l, Color(paper, 0.42), 1.0)
	draw_multiline(bars, Color(paper, 0.95), 2.0)
	# 4. past the end of the audio
	var qe := g.q_of_t(g.audio_len)
	var xe := x0 + (qe - q0) * px
	if xe < x0 + w:
		var from_x := maxf(xe, x0)
		draw_rect(Rect2(from_x, top, x0 + w - from_x, cv.rh), Color(ink, 0.6))
		if xe > x0 and xe < end_x + 1.0:
			draw_line(Vector2(xe, top), Vector2(xe, bot), Color(paper, 0.5), 1.0)
	# 5. the ruler: bar numbers, the sections, the timing marks
	var tint := Color(paper, 0.78)
	for bar in range(first, last + 1):
		var bx := x0 + (g.bar_q[bar] - q0) * px
		UI.text(self, str(bar), Vector2(bx + 5.0, top + cv.ruler_h - 6.0), UI.LABEL, tint, UI.CAPS)
		for s in doc.sections:
			if s.from == bar and bar > first:
				UI.text(self, s.label, Vector2(bx + 9.0 + UI.tw(str(bar), UI.LABEL, UI.CAPS), top + cv.ruler_h - 6.0), UI.LABEL, hero, UI.CAPS)
	var marks := {}  ## x (rounded) -> [x, text pieces]: timing changes that fall at one place read as one mark
	for t in doc.tempos:
		_mark(marks, g.q_of_pos(t.pos), q0, px, x0, w, "%s bpm" % TkcDoc.fmt_decimal(t.bpm))
	for m in doc.meters:
		_mark(marks, g.bar_q[clampi(m.bar, 1, TkcPos.BAR_CAP)], q0, px, x0, w, "%d/%d" % [m.num, m.den])
	for s in doc.scrolls:
		_mark(marks, g.q_of_pos(s.pos), q0, px, x0, w, "x%s" % TkcDoc.fmt_decimal(s.x))
	for key in marks:
		var m: Array = marks[key]
		UI.text(self, " · ".join(m[1]), Vector2(m[0] + 5.0, bot - 6.0), UI.LABEL, Color(paper, 0.7), UI.CAPS)
		draw_line(Vector2(m[0], bot - 18.0), Vector2(m[0], bot), hero, 2.0)
	# 6. the gutter: the row's first bar and the section that holds it
	UI.text(self, str(first), Vector2(14.0, lane_top + 26.0), 24, paper, UI.NUM)
	UI.text(self, "BARS %d–%d" % [first, last], Vector2(14.0, lane_top + 46.0), UI.LABEL, Palette.PRINT_GREY, UI.CAPS)
	for s in doc.sections:
		if s.from <= first and s.to >= first:
			UI.cut_text(self, s.label, 14.0, top + cv.ruler_h - 6.0, x0 - 26.0, UI.LABEL, hero, UI.CAPS)
			break
	# 7. the notes
	var rr: float = cv.note_r
	var in_row: Array = cv.row_notes[r] if r < cv.row_notes.size() else []
	for n in in_row:
		var xs := x0 + (g.q_of_pos(n.pos) - q0) * px
		var cy := (lane_top + bot) * 0.5
		if n.kind >= TkcCheck.KIND_ROLL:
			var xt := x0 + (g.q_of_pos(n.end) - q0) * px
			var body := MakerLook.BALLOON if n.kind == TkcCheck.KIND_BALLOON else MakerLook.ROLL
			var half := rr * (1.25 if n.kind == TkcCheck.KIND_ROLL_BIG else 0.85)
			var xa := clampf(xs, x0, x0 + w)
			var xb := clampf(xt, x0, x0 + w)
			if xb > xa:
				draw_rect(Rect2(xa, cy - half, xb - xa, half * 2.0), Color(body, 0.85))
				draw_rect(Rect2(xa, cy - half, xb - xa, half * 2.0), Color(ink, 0.9), false, 1.5)
			if xs >= x0 and xs <= x0 + w:
				draw_circle(Vector2(xs, cy), half + 2.0, body, true, -1.0, true)
				draw_arc(Vector2(xs, cy), half + 2.0, 0.0, TAU, 28, paper, 2.0, true)
				if n.kind == TkcCheck.KIND_BALLOON:
					UI.text(self, str(n.hits), Vector2(xs, cy + 5.0), 13, ink, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
			continue
		if xs < x0 - 1.0 or xs > x0 + w + 1.0:
			continue
		var big: bool = n.kind == TkcCheck.KIND_DON_BIG or n.kind == TkcCheck.KIND_KA_BIG
		var rad := rr * (1.45 if big else 1.0)
		var col := MakerLook.DON if (n.kind == TkcCheck.KIND_DON or n.kind == TkcCheck.KIND_DON_BIG) else MakerLook.KA
		draw_circle(Vector2(xs, cy), rad, col, true, -1.0, true)
		draw_arc(Vector2(xs, cy), rad, 0.0, TAU, 28, paper, 1.6, true)
		if n.has("src"):  # a pattern's note: marked underneath
			draw_line(Vector2(xs - rr * 0.6, cy + rad + 4.0), Vector2(xs + rr * 0.6, cy + rad + 4.0), Palette.PRINT_GREY, 2.0)


## timing changes at one x are gathered under one key
func _mark(marks: Dictionary, q: float, q0: float, px: float, x0: float, w: float, text: String) -> void:
	var off := (q - q0) * px
	if off < -0.5 or off > w - 0.5:  # a row's right end is the next row's start
		return
	var key := int(round(off))
	if not marks.has(key):
		marks[key] = [x0 + off, []]
	marks[key][1].append(text)
