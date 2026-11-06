class_name MakerBody
extends Control
## The rest of one row of the canvas: the paper with its bars, beats and snap lines, the bar numbers
## and timing marks in the ruler band, go-go time, and the notes (a roll or balloon is a bar that
## runs on into the next row if it does). Its left edge is the row's first bar and it is as wide as
## the lane at the canvas's zoom (every row spans the lane, the canvas's row_w), so at zoom it is
## wider than the screen: the canvas moves it under a clip to pan every row together, and redraws
## it only when the chart, the snap, the zoom or the row it shows changes. Notes are as big as the
## room to their neighbours lets them be.
## Metrics and data come from the MakerCanvas that owns it.

const MIN_LINE_PX := 3.0  ## the closest two bar, beat or snap lines may be drawn: any closer is one
##                          line's worth of ink on top of another, and the row's grid says nothing

var cv: MakerCanvas
var idx := -1  ## the row it shows (a row number from 0), -1 for none
var draws := 0  ## how many times it has been drawn (the probe counts them: panning must add none)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_row(i: int) -> void:
	if i != idx:
		idx = i
		queue_redraw()


func _draw() -> void:
	if cv == null or cv.grid == null or idx < 0 or idx >= cv.grid.nrows:
		return
	draws += 1
	var g := cv.grid
	var doc := g.doc
	var r := idx
	var top := cv.row_gap * 0.5
	var bot := top + cv.rh
	var lane_top := top + cv.ruler_h
	var q0 := g.row_q0(r)
	var w := cv.row_w(r)  # the lane's full width at the zoom in hand
	var first := g.row_first_bar(r)
	var last := g.row_last_bar(r)
	var lean := UI.SLANT * cv.rh
	var paper := Palette.PRINT_PAPER
	var ink := Palette.PRINT_INK
	var hero := cv.hero
	# 1. the paper strip on the wall: a plain rectangle (the maker's shapes have no skewed end)
	var mg := MakerCanvas.MARGIN
	draw_rect(Rect2(-mg, top, w + cv.pad_r + mg, bot - top), Palette.PRINT_PLATE)
	draw_rect(Rect2(-mg, lane_top, w + mg, bot - lane_top), Color(0, 0, 0, 0.22))
	# 1b. the lane's background (TIMING's waveform draws here; empty until that card lands)
	_paint_lane_bg(r, w, lane_top, bot)
	# 2. go-go time (a bar thing: SECTIONS and TIMING show it, NOTES does not)
	for gg in (doc.gogos if cv.time != null and cv.time.parts().gogo else []):
		var a: float = g.q_of_pos(gg.from)
		var b: float = g.q_of_pos(gg.to)
		var xa := clampf(cv.bx_of_q(a, r), 0.0, w)
		var xb := clampf(cv.bx_of_q(b, r), 0.0, w)
		if xb > xa:
			draw_rect(Rect2(xa, top, xb - xa, cv.rh), Color(MakerLook.GOGO, 0.16))
	# 3. the lines: bars, beats, snap. Never two closer than MIN_LINE_PX: a bar grid finer than that
	#    is a picket fence no one can read, and painting it costs a frame (a chart at a huge tempo
	#    can hold thousands of bars in one row's width). The fine levels go first: a snap line is
	#    drawn only when it has room of its own, then a beat, then (last resort) a bar.
	var bars := PackedVector2Array()
	var beat_l := PackedVector2Array()
	var snap_l := PackedVector2Array()
	var snap: int = cv.snap
	var last_x := -1e9
	for bar in range(first, last + 1):
		var bq: float = g.bar_q[bar]
		var bl := 4.0 / float(g.bar_den[bar])
		for i in g.beats(bar):
			var qb := bq + float(i) * bl
			var x := cv.bx_of_q(qb, r)
			if x - last_x >= MIN_LINE_PX:
				last_x = x
				if i == 0:
					bars.append(Vector2(x, top))
					bars.append(Vector2(x, bot))
				else:
					beat_l.append(Vector2(x, top + cv.ruler_h * 0.55))
					beat_l.append(Vector2(x, bot))
			if snap > 1:
				for j in range(1, snap):
					var xs := cv.bx_of_q(qb + float(j) / float(snap) * bl, r)
					if xs - last_x >= MIN_LINE_PX:
						last_x = xs
						snap_l.append(Vector2(xs, lane_top))
						snap_l.append(Vector2(xs, bot))
	bars.append(Vector2(w, top))
	bars.append(Vector2(w, bot))
	draw_line(Vector2(-mg, (lane_top + bot) * 0.5), Vector2(w, (lane_top + bot) * 0.5), Color(paper, 0.07), 1.0)
	if not snap_l.is_empty():
		draw_multiline(snap_l, Color(paper, 0.13), 1.0)
	draw_multiline(beat_l, Color(paper, 0.42), 1.0)
	draw_multiline(bars, Color(paper, 0.95), 2.0)
	# 4. past the end of the audio
	var xe := cv.bx_of_q(g.q_of_t(g.audio_len), r)
	if xe < w:
		var from_x := maxf(xe, 0.0)
		draw_rect(Rect2(from_x, top, w - from_x, cv.rh), Color(ink, 0.6))
		if xe > 0.0:
			draw_line(Vector2(xe, top), Vector2(xe, bot), Color(paper, 0.5), 1.0)
	# 4b. blueprints: each use is a tinted band under its notes, its name tape over them
	MakerUses.bands(self, cv, r, q0, w, lane_top, bot)
	# 5. the ruler: bar numbers and the timing marks
	var tint := Color(paper, 0.78)
	for bar in range(first, last + 1):
		UI.text(self, str(bar), Vector2(cv.bx_of_q(g.bar_q[bar], r) + 5.0, top + cv.ruler_h - 6.0), UI.LABEL, tint, UI.CAPS)
	# (tempo, meter and scroll changes are in the timing strip under the paper)
	# 6. the notes
	_notes(r, q0, w, lane_top, bot)
	# 7. the timing strip under the paper
	MakerTimeline.paint(self, cv, r)


## The lane's background, over the row's paper and under its bar grid, in this body's own
## coordinates: TIMING's waveform (MakerWave), from the peaks at the zoom's level. Nothing in the
## other modes (the lane is a plain dark band there).
func _paint_lane_bg(r: int, w: float, lane_top: float, bot: float) -> void:
	if cv.mode != "timing" or cv.wave == null:
		return
	cv.wave.paint_lane(self, cv, r, w, lane_top, bot)


## the notes of the row: rolls and balloons first, then the hits, each hit as big as the room to
## its neighbours allows
func _notes(r: int, q0: float, w: float, lane_top: float, bot: float) -> void:
	var g := cv.grid
	var paper := Palette.PRINT_PAPER
	var ink := Palette.PRINT_INK
	var rr: float = cv.note_r * (0.66 if cv.mode == "timing" else 1.0)  # over the waveform: smaller
	var cy := (lane_top + bot) * 0.5
	var in_row: Array = cv.row_notes[r] if r < cv.row_notes.size() else []
	var heads: Array = []  # [note, x, alpha] for every hit in this row, in order
	var speeds: bool = cv.time != null and cv.time.show_speeds  # a key or handle is dragged: each note says its speed
	var doc := g.doc
	for n in in_row:
		var qs: float = g.q_of_pos(n.pos)
		var a := 1.0
		if n.kind >= TkcCheck.KIND_ROLL:
			var qt: float = g.q_of_pos(n.end)
			var xa := clampf(cv.bx_of_q(qs, r), 0.0, w)
			var xb := clampf(cv.bx_of_q(qt, r), 0.0, w)
			var body := MakerLook.BALLOON if n.kind == TkcCheck.KIND_BALLOON else MakerLook.ROLL
			var half := rr * (1.25 if n.kind == TkcCheck.KIND_ROLL_BIG else 0.85)
			if xb > xa:
				draw_rect(Rect2(xa, cy - half, xb - xa, half * 2.0), Color(body, 0.85 * a))
				draw_rect(Rect2(xa, cy - half, xb - xa, half * 2.0), Color(ink, 0.9 * a), false, 1.5)
			if qs >= q0 and cv.bx_of_q(qs, r) <= w:
				var xs := cv.bx_of_q(qs, r)
				draw_circle(Vector2(xs, cy), half + 2.0, Color(body, a), true, -1.0, true)
				draw_arc(Vector2(xs, cy), half + 2.0, 0.0, TAU, 28, Color(paper, a), 2.0, true)
				if n.kind == TkcCheck.KIND_BALLOON:
					UI.text(self, str(n.hits), Vector2(xs, cy + 5.0), 13, Color(ink, a), UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
				if speeds:
					_speed_tag(xs, cy + half + 17.0, doc.scroll_at(n.pos), INF)
			continue
		if qs < q0 - 1e-9 or cv.bx_of_q(qs, r) > w + 1.0:
			continue
		heads.append([n, cv.bx_of_q(qs, r), a])
	for k in heads.size():
		var n: Dictionary = heads[k][0]
		var xs: float = heads[k][1]
		var gap := INF
		if k > 0:
			gap = xs - float(heads[k - 1][1])
		if k + 1 < heads.size():
			gap = minf(gap, float(heads[k + 1][1]) - xs)
		var na: float = heads[k][2]
		var big: bool = n.kind == TkcCheck.KIND_DON_BIG or n.kind == TkcCheck.KIND_KA_BIG
		var rad := minf(rr * (1.45 if big else 1.0), maxf(gap * 0.5 - 0.6, 1.8))
		var col := MakerLook.DON if (n.kind == TkcCheck.KIND_DON or n.kind == TkcCheck.KIND_DON_BIG) else MakerLook.KA
		draw_circle(Vector2(xs, cy), rad, Color(col, na), true, -1.0, true)
		draw_arc(Vector2(xs, cy), rad, 0.0, TAU, 28, Color(paper, na), 1.6 if rad >= 6.0 else 1.0, true)
		if n.has("src"):  # a pattern's note: marked underneath
			draw_line(Vector2(xs - rr * 0.6, cy + rad + 4.0), Vector2(xs + rr * 0.6, cy + rad + 4.0), Color(Palette.PRINT_GREY, na), 2.0)
		if speeds:
			_speed_tag(xs, cy + maxf(rad, rr) + 13.0, doc.scroll_at(n.pos), gap)


## the speed a note gets, under it: its number when there is room, else a bar as long as the speed
func _speed_tag(x: float, y: float, speed: float, gap: float) -> void:
	var paper := Palette.PRINT_PAPER
	if gap >= 30.0:
		var text := TkcDoc.fmt_decimal(String.num(speed, 2).to_float())
		var tw := UI.tw(text, 10, UI.NUM)
		draw_rect(Rect2(x - tw * 0.5 - 2.0, y - 10.0, tw + 4.0, 13.0), Color(Palette.PRINT_INK, 0.75))
		UI.text(self, text, Vector2(x, y), 10, paper, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		var len := clampf(speed * 5.0, 2.0, 18.0)
		draw_line(Vector2(x, y - 9.0), Vector2(x, y - 9.0 + len), cv.hero, 2.0)
