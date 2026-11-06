class_name MakerSections
extends Control
## The maker's SECTIONS mode: macro arrangement of the chart.
## Each bar is a plain block sized by its length (meter) within an 8-bar row.
## Dragging a bar onto another swaps them (lengths travel, bars between shift when lengths differ).
## Alt-drag copies everything in the bar (notes, meter, barline, go-go, scrolls).
## The grid terminates at the audio's end: the last bar is partial and cut where audio stops.

signal say(text: String)
signal doc_changed

const PANEL_X := 16.0
const PANEL_W := 284.0
const GUT_X := 306.0
const GUT_W := 40.0
const LANE_X := 352.0
const LANE_W := 912.0  ## fits exactly inside x 352..1264 (1264 - 352 = 912)

const ROW_N := 5
const ROW_Y0 := 6.0  ## local y inside this control (screen y 126.0)
const ROW_H := 96.0
const ROW_GAP := 10.0

# Colours from street-print palette and maker look
const PRINT_INK := Color("#121212")
const PRINT_PAPER := Color(0.98, 0.98, 0.98)
const PRINT_GREY := Color(0.8, 0.8, 0.8)
const PRINT_PLATE := Color(0.19058824, 0.19058824, 0.19058824)

const NOTE_DON := Color("#eb452c")
const NOTE_KA := Color("#438ead")
const NOTE_ROLL := Color("#fcb806")
const NOTE_BALLOON := Color("#e05ab0")
const COLOR_GOGO := Color("#ff3a8a")

const METER_CHIPS := [
	[2, 4], [3, 4], [4, 4], [5, 4], [6, 4], [6, 8], [7, 8]
]

var session: MakerSession
var edit: TkcEdit
var doc: TkcDoc
var grid: MakerGrid
var hero := Color.WHITE

var ink := PRINT_INK
var paper := PRINT_PAPER
var grey := PRINT_GREY
var plate := PRINT_PLATE

# Scroll and layout
var scroll_row := 0  ## the first visible 8-bar row (0: bars 1..40, 2: bars 17..50)

# Caches
var by_bar := {}
var bar_meters := {}
var barline_on := {}

# Selection
var sel_from := 1
var sel_to := 1
var sel_anchor := 1

# Drag state
var drag_active := false
var drag_start_mouse := Vector2.ZERO
var drag_cur_mouse := Vector2.ZERO
var drag_source := Vector2i(1, 1)  ## [from, to]
var drag_alt := false  ## Alt held = copy instead of swap
var target_bar := -1  ## bar hovered while dragging
var target_slot_x := 0.0
var target_slot_y := 0.0
var target_slot_w := 0.0

# Middle-drag panning
var _mid_pan := false
var _pan_start_y := 0.0
var _pan_start_row := 0

# Interactive UI hit rects
var _hits: Array = []  ## [{rect, id, arg, extra}]
var _hover_id := ""
var _hover_arg := 0

# Inline text editor for custom meter / rename section
var field: LineEdit
var _field_action := ""
var _field_arg := 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	field = LineEdit.new()
	field.visible = false
	field.add_theme_color_override("font_color", Palette.PRINT_INK)
	field.text_submitted.connect(_on_field_submitted)
	add_child(field)


func setup(s: MakerSession, g: MakerGrid) -> void:
	session = s
	edit = s.edit
	doc = s.doc
	grid = g
	hero = MakerLook.hero(int(doc.level))
	_refresh_data()
	sel_from = 1
	sel_to = 1
	sel_anchor = 1
	# If chart has more than 16 bars, default scroll can view bars starting at 1
	scroll_row = 0
	queue_redraw()


func refresh() -> void:
	if doc == null and session != null:
		doc = session.doc
		edit = session.edit
	_refresh_data()
	queue_redraw()


func _refresh_data() -> void:
	if doc == null:
		return
	by_bar.clear()
	for n in doc.expanded():
		var bx: int = n.pos.x
		if not by_bar.has(bx):
			by_bar[bx] = []
		by_bar[bx].append(n)

	bar_meters.clear()
	for b in range(1, TkcPos.BAR_CAP):
		bar_meters[b] = doc.meter_at(b)

	barline_on.clear()
	for b in range(1, TkcPos.BAR_CAP):
		barline_on[b] = true
	for bl in doc.barlines:
		barline_on[bl.pos.x] = bl.on


func bar_beats(b: int) -> float:
	var m: Vector2i = bar_meters.get(b, Vector2i(4, 4))
	return float(m.x) * (4.0 / float(m.y))


func is_gogo(b: int) -> bool:
	if doc == null:
		return false
	for g in doc.gogos:
		if b >= g.from.x and b < g.to.x:
			return true
	return false


func section_of_bar(b: int) -> Dictionary:
	if doc == null:
		return {}
	for s in doc.sections:
		if b >= s.from and b <= s.to:
			return s
	return {}


func max_scroll_row() -> int:
	var end_b: int = doc.end_bar if doc != null and doc.end_bar != null else (doc.last_bar() if doc != null else 1)
	var total_rows := int(ceil(float(end_b) / 8.0))
	return maxi(total_rows - ROW_N, 0)


# ---------- drawing helpers ----------

func tx(s: String, x: float, y: float, sz: int, col: Color, f := UI.REG, al := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	UI.text(self, s, Vector2(x, y), sz, col, f, al)


func tw(s: String, sz: int, f := UI.REG) -> float:
	return UI.tw(s, sz, f)


func box(r: Rect2, fill: Color, line := Color(0, 0, 0, 0), w := 1.0) -> void:
	if fill.a > 0.0:
		draw_rect(r, fill)
	if line.a > 0.0:
		draw_rect(r, line, false, w)


func _draw_dashed_line(from: Vector2, to: Vector2, col: Color, width := 1.0, step := 6.0) -> void:
	var dist := from.distance_to(to)
	var dir := (to - from).normalized()
	var cur := 0.0
	while cur < dist:
		var p0 := from + dir * cur
		var p1 := from + dir * minf(cur + step * 0.5, dist)
		draw_line(p0, p1, col, width)
		cur += step


func _draw_dashed_rect(r: Rect2, col: Color, step := 6.0) -> void:
	_draw_dashed_line(r.position, Vector2(r.end.x, r.position.y), col, 1.0, step)
	_draw_dashed_line(Vector2(r.end.x, r.position.y), r.end, col, 1.0, step)
	_draw_dashed_line(r.end, Vector2(r.position.x, r.end.y), col, 1.0, step)
	_draw_dashed_line(Vector2(r.position.x, r.end.y), r.position, col, 1.0, step)


func _draw_diagonal_hatch(r: Rect2, col: Color, spacing := 10.0) -> void:
	var x0 := r.position.x
	var y0 := r.position.y
	var x1 := r.end.x
	var y1 := r.end.y
	var h := r.size.y

	var sx := x0 - h
	while sx < x1:
		var p0 := Vector2(clampf(sx, x0, x1), y0 + clampf(x0 - sx, 0.0, h))
		var p1 := Vector2(clampf(sx + h, x0, x1), y0 + clampf(x1 - sx, 0.0, h))
		if p0.x < x1 and p1.x > x0:
			draw_line(p0, p1, col, 1.0)
		sx += spacing


# ---------- Top Level Draw ----------

func _draw() -> void:
	if doc == null:
		return
	_hits.clear()
	_panel()
	_rows()
	if drag_active:
		_mid_drag_overlay()


# ---------- Left Panel (Macro Tools & Inspector) ----------

func _panel() -> void:
	var r := Rect2(PANEL_X, ROW_Y0 - 2.0, PANEL_W, 532.0)
	box(r, Color(plate, 0.60), Color(paper, 0.14))
	var x := PANEL_X + 14.0

	var end_b: int = doc.end_bar if doc.end_bar != null else doc.last_bar()
	var rate: int = doc.rate if doc.rate > 0 else 44100
	var samples: int = doc.audio_samples if doc.audio_samples != null else (int(round(session.stream.get_length() * float(rate))) if session != null and session.stream != null else 0)
	var audio_s: float = float(samples) / float(rate) if rate > 0 else 0.0

	# 1. Macro Arrangement Header
	tx("MACRO ARRANGEMENT", x, ROW_Y0 + 16.0, 10, grey, UI.CAPS)
	tx("%d BARS" % end_b, x, ROW_Y0 + 44.0, 24, paper, UI.NUM)
	tx("%.2f s AUDIO" % audio_s, PANEL_X + PANEL_W - 14.0, ROW_Y0 + 44.0, 11, Color(grey, 0.8), UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
	draw_line(Vector2(x, ROW_Y0 + 52.0), Vector2(PANEL_X + PANEL_W - 14.0, ROW_Y0 + 52.0), Color(paper, 0.15), 1.0)

	# 2. Selected Bars Inspector / Swap In Progress
	if drag_active and target_bar > 0:
		var is_copy := drag_alt
		var title := "COPY IN PROGRESS" if is_copy else "SWAP IN PROGRESS"
		tx(title, x, ROW_Y0 + 72.0, 10, hero, UI.CAPS)
		var sel_r := Rect2(x, ROW_Y0 + 80.0, PANEL_W - 28.0, 142.0)
		box(sel_r, Color(paper, 0.04), Color(hero, 0.8), 1.5)

		var m_src: Vector2i = bar_meters.get(drag_source.x, Vector2i(4, 4))
		var m_dst: Vector2i = bar_meters.get(target_bar, Vector2i(4, 4))
		var arrow := "➔" if is_copy else "⇄"
		tx("BAR %d %s BAR %d" % [drag_source.x, arrow, target_bar], x + 10.0, ROW_Y0 + 100.0, 14, hero, UI.NUM)

		if is_copy:
			tx("COPYING %d/%d TO BAR %d" % [m_src.x, m_src.y, target_bar], x + 10.0, ROW_Y0 + 114.0, 8, Color(grey, 0.9), UI.CAPS)
			tx("ALT-DRAG COPY", PANEL_X + PANEL_W - 24.0, ROW_Y0 + 100.0, 8, Color("#ffcf3d"), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
		else:
			tx("SWAPPING %d/%d WITH %d/%d" % [m_src.x, m_src.y, m_dst.x, m_dst.y], x + 10.0, ROW_Y0 + 114.0, 8, Color(grey, 0.9), UI.CAPS)
			var b_a := bar_beats(drag_source.x)
			var b_b := bar_beats(target_bar)
			var diff_beats := b_b - b_a
			if absf(diff_beats) > 0.001:
				tx("LENGTH MISMATCH", PANEL_X + PANEL_W - 24.0, ROW_Y0 + 100.0, 8, Color("#ffcf3d"), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
				tx("INTERVENING BARS", x + 10.0, ROW_Y0 + 134.0, 9, grey, UI.CAPS)
				var shift_box := Rect2(x + 10.0, ROW_Y0 + 142.0, PANEL_W - 48.0, 24.0)
				box(shift_box, Color(hero, 0.16), hero, 1.0)
				var c1 := mini(drag_source.x, target_bar) + 1
				var c2 := maxi(drag_source.x, target_bar) - 1
				var c_str := "BAR %d" % c1 if c1 == c2 else "BARS %d-%d" % [c1, c2]
				var sign_str := "+" if diff_beats > 0 else ""
				tx("%s SHIFT %s%d BEATS" % [c_str, sign_str, int(round(diff_beats))], shift_box.get_center().x, ROW_Y0 + 158.0, 9, hero, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
				tx("WHEN LENGTHS DIFFER, BARS BETWEEN SHIFT", x + 10.0, ROW_Y0 + 178.0, 7, Color(grey, 0.75), UI.CAPS)
			else:
				tx("EQUAL LENGTH", PANEL_X + PANEL_W - 24.0, ROW_Y0 + 100.0, 8, hero, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)

		var btn_esc := Rect2(x + 10.0, ROW_Y0 + 188.0, PANEL_W - 48.0, 22.0)
		box(btn_esc, Color(paper, 0.08), Color(paper, 0.35))
		tx("ESC · CANCEL %s" % ("COPY" if is_copy else "SWAP"), btn_esc.get_center().x, ROW_Y0 + 203.0, 8, paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		_hits.append({"rect": btn_esc, "id": "cancel_drag", "arg": 0})
	else:
		tx("SELECTION INSPECTOR", x, ROW_Y0 + 72.0, 10, grey, UI.CAPS)
		var sel_r := Rect2(x, ROW_Y0 + 80.0, PANEL_W - 28.0, 148.0)
		box(sel_r, Color(paper, 0.04), Color(hero, 0.8), 1.5)

		var sel_cnt := sel_to - sel_from + 1
		var sel_title := "BAR %d" % sel_from if sel_cnt == 1 else "BARS %d–%d" % [sel_from, sel_to]
		var sel_sub := "1 BAR SELECTED" if sel_cnt == 1 else "%d BARS SELECTED" % sel_cnt
		tx(sel_title, x + 10.0, ROW_Y0 + 100.0, 14, hero, UI.NUM)
		tx(sel_sub, x + 10.0, ROW_Y0 + 114.0, 8, Color(grey, 0.9), UI.CAPS)

		# Count notes and duration
		var note_cnt := 0
		for b in range(sel_from, sel_to + 1):
			note_cnt += (by_bar.get(b, []) as Array).size()
		var t_f := doc.time_of(Vector4i(sel_from, 0, 0, 1))
		var t_t := doc.time_of(Vector4i(sel_to + 1, 0, 0, 1))
		var dur := maxf(t_t - t_f, 0.0)
		tx("%d NOTES · %.2f s" % [note_cnt, dur], PANEL_X + PANEL_W - 24.0, ROW_Y0 + 100.0, 9, paper, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)

		# Meter changer: the chips wrap to a second row when they would leave the inspector,
		# so the last chip and the custom one stay inside it and clickable (F7)
		tx("METER", x + 10.0, ROW_Y0 + 134.0, 9, grey, UI.CAPS)
		var chip_w := 30.0
		var chip_step := 33.0
		var chips_r := x + PANEL_W - 36.0  # the chips' right edge, inside the inspector box
		var cx := x + 10.0
		var cy := ROW_Y0 + 142.0
		var cur_m: Vector2i = bar_meters.get(sel_from, Vector2i(4, 4))
		for m in METER_CHIPS:
			if cx + chip_w > chips_r:
				cx = x + 10.0
				cy += 24.0
			var on: bool = cur_m.x == m[0] and cur_m.y == m[1]
			var mr := Rect2(cx, cy, chip_w, 20.0)
			box(mr, hero if on else Color(paper, 0.05), Color(hero if on else paper, 0.3))
			tx("%d/%d" % [m[0], m[1]], mr.get_center().x, cy + 14.0, 8, ink if on else paper, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
			_hits.append({"rect": mr, "id": "set_meter", "arg": 0, "extra": m})
			cx += chip_step
		# Custom meter chip (+)
		if cx + 18.0 > chips_r:
			cx = x + 10.0
			cy += 24.0
		var plus_r := Rect2(cx, cy, 18.0, 20.0)
		box(plus_r, Color(paper, 0.05), Color(paper, 0.3))
		tx("+", plus_r.get_center().x, cy + 14.0, 10, paper, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
		_hits.append({"rect": plus_r, "id": "meter_custom", "arg": 0})

		tx("CHANGING METER SHIFTS LATER BARS OVER AUDIO", x + 10.0, cy + 32.0, 7, Color(grey, 0.65), UI.CAPS)

		# Toggles: Barline & Go-Go
		var tog_w := (PANEL_W - 48.0) * 0.5
		var bl_active: bool = barline_on.get(sel_from, true)
		var b_barline := Rect2(x + 10.0, cy + 42.0, tog_w, 20.0)
		box(b_barline, Color(paper, 0.08) if bl_active else Color(ink, 0.8), Color(paper, 0.35))
		tx("✓ BARLINE ON" if bl_active else "✕ NO BL", b_barline.get_center().x, cy + 56.0, 8, paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		_hits.append({"rect": b_barline, "id": "toggle_barline", "arg": 0})

		var gogo_active: bool = is_gogo(sel_from)
		var b_gogo := Rect2(x + 10.0 + tog_w + 8.0, cy + 42.0, tog_w, 20.0)
		box(b_gogo, Color(COLOR_GOGO, 0.25 if gogo_active else 0.05), Color(COLOR_GOGO, 0.9 if gogo_active else 0.3))
		tx("★ GO-GO TIME", b_gogo.get_center().x, cy + 56.0, 8, COLOR_GOGO, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		_hits.append({"rect": b_gogo, "id": "toggle_gogo", "arg": 0})

	# 3. Quick Action Buttons
	var ax := x
	var btn_w := (PANEL_W - 36.0) * 0.5
	var btn_swap := Rect2(ax, ROW_Y0 + 232.0, btn_w, 24.0)
	box(btn_swap, Color(paper, 0.06), Color(paper, 0.3))
	tx("⇄ SWAP BARS", btn_swap.get_center().x, ROW_Y0 + 247.0, 9, paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	_hits.append({"rect": btn_swap, "id": "btn_swap", "arg": 0})

	var btn_copy := Rect2(ax + btn_w + 8.0, ROW_Y0 + 232.0, btn_w, 24.0)
	box(btn_copy, Color(paper, 0.06), Color(paper, 0.3))
	tx("⎘ COPY (ALT+DRAG)", btn_copy.get_center().x, ROW_Y0 + 247.0, 8, paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	_hits.append({"rect": btn_copy, "id": "btn_copy", "arg": 0})

	# 4. Sections Overview List
	tx("SECTIONS IN SONG", x, ROW_Y0 + 278.0, 10, grey, UI.CAPS)
	tx("%d SECTIONS" % doc.sections.size(), PANEL_X + PANEL_W - 14.0, ROW_Y0 + 278.0, 8, Color(grey, 0.7), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	var sy := ROW_Y0 + 288.0
	for idx in doc.sections.size():
		var s: Dictionary = doc.sections[idx]
		var is_cur: bool = (sel_from >= s.from and sel_to <= s.to)
		var sr := Rect2(x, sy, PANEL_W - 28.0, 16.0)
		box(sr, Color(hero if is_cur else paper, 0.08 if is_cur else 0.02))
		var col: Color = hero if is_cur else Color(paper, 0.85)
		tx(s.label, x + 6.0, sy + 12.0, 8, col, UI.CAPS)
		if is_gogo(s.from):
			tx("★", x + 115.0, sy + 12.0, 8, COLOR_GOGO, UI.CAPS)
		tx("BARS %d–%d" % [s.from, s.to], PANEL_X + PANEL_W - 36.0, sy + 12.0, 8, Color(grey, 0.7), UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
		_hits.append({"rect": sr, "id": "select_section", "arg": idx})

		# Small remove button ✕
		var rx := Rect2(PANEL_X + PANEL_W - 32.0, sy + 1.0, 14.0, 14.0)
		box(rx, Color(paper, 0.04), Color(paper, 0.2))
		tx("✕", rx.get_center().x, sy + 11.0, 7, Color(grey, 0.7), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		_hits.append({"rect": rx, "id": "remove_section", "arg": idx})

		sy += 18.0

	# Add section button
	var add_sec_r := Rect2(x, sy + 2.0, PANEL_W - 28.0, 18.0)
	box(add_sec_r, Color(paper, 0.05), Color(paper, 0.25))
	tx("+ ADD SECTION FROM SELECTION", add_sec_r.get_center().x, sy + 15.0, 7, paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	_hits.append({"rect": add_sec_r, "id": "add_section_sel", "arg": 0})

	# 5. Fixed Audio Grid Notice & Partial Last Bar Legend: every line wraps to the box's inner
	#    width, so no text loses its end at the border (F8); the box grows with the wrapped lines
	var rule_rows: Array = []  # [text, size, face, colour]
	for piece in UI.wrap("BARS NEVER INSERT OR DELETE OVER FIXED AUDIO", PANEL_W - 44.0, 7, UI.CAPS):
		rule_rows.append([piece, 7, UI.CAPS, paper])

	var last_b: int = doc.end_bar if doc.end_bar != null else doc.last_bar()
	var t_lb_start := doc.time_of(Vector4i(last_b, 0, 0, 1))
	var t_lb_end := doc.time_of(Vector4i(last_b + 1, 0, 0, 1))
	var frac_audio := clampf((audio_s - t_lb_start) / maxf(t_lb_end - t_lb_start, 0.0001), 0.0, 1.0)
	if frac_audio < 1.0:
		for piece in UI.wrap("LAST BAR (%d) IS PARTIAL · CUTS AT %.1f%%" % [last_b, frac_audio * 100.0], PANEL_W - 44.0, 8, UI.CAPS):
			rule_rows.append([piece, 8, UI.CAPS, hero])
		var m_lb: Vector2i = bar_meters.get(last_b, Vector2i(4, 4))
		var total_beats := float(m_lb.x) * (4.0 / float(m_lb.y))
		var end_beat := frac_audio * total_beats
		# the audio's length is on the panel header, so the beat line carries no seconds
		for piece in UI.wrap("AUDIO ENDS AT BEAT %.1f / %.1f" % [end_beat, total_beats], PANEL_W - 44.0, 7, UI.NUM):
			rule_rows.append([piece, 7, UI.NUM, grey])
	else:
		for piece in UI.wrap("LAST BAR (%d) · %.2f s AUDIO" % [last_b, audio_s], PANEL_W - 44.0, 8, UI.CAPS):
			rule_rows.append([piece, 8, UI.CAPS, hero])
	var grid_box := Rect2(x, ROW_Y0 + 460.0, PANEL_W - 28.0, 30.0 + rule_rows.size() * 11.0)
	box(grid_box, Color(ink, 0.4), Color(Color("#ffcf3d"), 0.7), 1.2)
	tx("FIXED AUDIO GRID RULE", x + 8.0, ROW_Y0 + 474.0, 8, Color("#ffcf3d"), UI.CAPS)
	var ry := ROW_Y0 + 486.0
	for rr2 in rule_rows:
		tx(rr2[0], x + 8.0, ry, rr2[1], rr2[3], rr2[2])
		ry += 11.0


# ---------- Rows Area ----------

func _rows() -> void:
	for r in ROW_N:
		_row(r)


func _row(r: int) -> void:
	var y := ROW_Y0 + float(r) * (ROW_H + ROW_GAP)
	var end_b: int = doc.end_bar if doc.end_bar != null else doc.last_bar()
	var row_idx: int = scroll_row + r
	var first: int = row_idx * 8 + 1
	var last: int = mini(first + 7, end_b)

	if first > end_b:
		return

	var bars := range(first, last + 1)
	var is_last_row: bool = (last >= end_b)

	# Gutter: Row label and bar range
	box(Rect2(GUT_X, y, GUT_W, ROW_H), Color(plate, 0.55), Color(paper, 0.12))
	tx("R%d" % (row_idx + 1), GUT_X + 6.0, y + 26.0, 16, paper, UI.NUM)
	tx("%d–%d" % [first, last], GUT_X + 6.0, y + 42.0, 8, Color(grey, 0.85), UI.CAPS)
	tx("8 BARS" if bars.size() >= 8 else "%d BARS" % bars.size(), GUT_X + 6.0, y + 56.0, 7, Color(grey, 0.6), UI.CAPS)

	# Lane background: exact bounds x 352..1264
	box(Rect2(LANE_X, y, LANE_W, ROW_H), Color(ink, 0.45), Color(paper, 0.12))

	# Compute bar widths and positions:
	var bar_x := {}
	var bar_w := {}
	var cur_x := LANE_X

	if not is_last_row:
		var total_beats := 0.0
		for b in bars:
			total_beats += bar_beats(b)
		var px_per_beat := LANE_W / maxf(total_beats, 1.0)
		for b in bars:
			var beats := bar_beats(b)
			var bw := beats * px_per_beat
			bar_x[b] = cur_x
			bar_w[b] = bw
			cur_x += bw
	else:
		var px_per_beat := LANE_W / 32.0
		for b in bars:
			var beats := bar_beats(b)
			var bw := beats * px_per_beat
			bar_x[b] = cur_x
			bar_w[b] = bw
			cur_x += bw

	# First pass: Draw Section and Go-Go bands above the bars
	_draw_bands_for_row(y, bars, bar_x, bar_w)

	# Second pass: Draw each bar block
	for b in bars:
		var bx: float = float(bar_x[b])
		var bw: float = float(bar_w[b])
		var is_sel: bool = (b >= sel_from and b <= sel_to)

		if b == end_b:
			_draw_partial_last_bar(bx, y, bw)
		elif drag_active and (drag_source.x in bars or target_bar in bars):
			var src := drag_source.x
			var dst := target_bar
			if b == src:
				_draw_drag_origin(bx, y, bw)
			elif b == dst:
				_draw_drag_target_slot(bx, y, bw)
			elif (b > mini(src, dst) and b < maxi(src, dst)):
				# Intervening bar shifting
				var b_a := bar_beats(src)
				var b_b := bar_beats(dst)
				var diff_beats := b_b - b_a
				var total_beats_row := 0.0
				for rb in bars:
					total_beats_row += bar_beats(rb)
				var px_per_beat := LANE_W / maxf(total_beats_row, 1.0)
				_draw_drag_shifting_bar(b, bx, y, bw, diff_beats, px_per_beat)
			else:
				_draw_bar_block(b, bx, y, bw, is_sel, false, false, false)
		else:
			_draw_bar_block(b, bx, y, bw, is_sel, false, false, false)

		# Register bar hit rect for mouse interactions
		var blk_r := Rect2(bx, y + 26.0, bw, ROW_H - 28.0)
		_hits.append({"rect": blk_r, "id": "bar", "arg": b})

	# If last row: draw empty audio termination area beyond last bar
	if is_last_row and bar_x.has(end_b):
		var cut_x: float = float(bar_x[end_b]) + float(bar_w[end_b])
		var rem_w: float = (LANE_X + LANE_W) - cut_x
		if rem_w > 0.0:
			var rem_r := Rect2(cut_x, y + 26.0, rem_w, ROW_H - 28.0)
			box(rem_r, Color(ink, 0.7), Color(paper, 0.08))
			_draw_diagonal_hatch(rem_r, Color(paper, 0.05), 16.0)
			var rate: int = doc.rate if doc.rate > 0 else 44100
			var samples: int = doc.audio_samples if doc.audio_samples != null else (int(round(session.stream.get_length() * float(rate))) if session != null and session.stream != null else 0)
			var audio_s: float = float(samples) / float(rate) if rate > 0 else 0.0
			tx("SONG AUDIO ENDED AT %.2f s" % audio_s, cut_x + 16.0, y + ROW_H * 0.5 + 8.0, 8, Color(grey, 0.5), UI.CAPS)
			tx("FIXED AUDIO GRID TERMINATION", cut_x + 16.0, y + ROW_H * 0.5 + 22.0, 7, Color(grey, 0.35), UI.CAPS)


func _draw_bands_for_row(y: float, bars: Array, bar_x: Dictionary, bar_w: Dictionary) -> void:
	# 1. Section Ribbons
	var i := 0
	while i < bars.size():
		var b: int = bars[i]
		var sec := section_of_bar(b)
		var j := i
		var sec_x0: float = float(bar_x[b])
		var sec_w := 0.0
		while j < bars.size() and section_of_bar(bars[j]).get("label") == sec.get("label"):
			sec_w += float(bar_w[bars[j]])
			j += 1

		if not sec.is_empty():
			var s_rect := Rect2(sec_x0 + 1.0, y + 2.0, sec_w - 2.0, 11.0)
			var sec_col := hero.lerp(paper, 0.2)
			box(s_rect, Color(sec_col, 0.18), Color(sec_col, 0.6))
			var s_lbl: String = sec.label
			if sec.from < bars[0]:
				s_lbl = "← " + s_lbl
			if sec.to > bars[-1]:
				s_lbl = s_lbl + " →"
			var tx_x := s_rect.position.x + 6.0
			tx(s_lbl, tx_x, s_rect.position.y + 9.0, 8, sec_col, UI.CAPS)
			_hits.append({"rect": s_rect, "id": "section_band", "arg": sec.from, "extra": sec})

		i = j

	# 2. Go-Go Ribbons
	i = 0
	while i < bars.size():
		var b: int = bars[i]
		var gogo := is_gogo(b)
		var j := i
		var gogo_x0: float = float(bar_x[b])
		var gogo_w := 0.0
		while j < bars.size() and is_gogo(bars[j]) == gogo:
			gogo_w += float(bar_w[bars[j]])
			j += 1

		if gogo:
			var g_rect := Rect2(gogo_x0 + 1.0, y + 14.0, gogo_w - 2.0, 10.0)
			box(g_rect, Color(COLOR_GOGO, 0.35), Color(COLOR_GOGO, 0.9))
			tx("★ GO-GO TIME ★", g_rect.position.x + 6.0, g_rect.position.y + 8.0, 7, paper, UI.CAPS)

		i = j


# ---------- Bar Blocks & Drag Sub-Blocks ----------

func _draw_bar_block(b: int, bx: float, y: float, bw: float, is_sel: bool, is_origin: bool, is_target: bool, is_shifting: bool) -> void:
	var gap := 2.5
	var block_r := Rect2(bx + gap * 0.5, y + 26.0, bw - gap, ROW_H - 28.0)

	var fill_col := Color(plate, 0.70)
	var line_col := Color(paper, 0.25)
	var line_w := 1.0

	if is_sel:
		fill_col = Color(hero, 0.16)
		line_col = hero
		line_w = 2.0
	elif is_shifting:
		fill_col = Color(plate, 0.85)
		line_col = hero
		line_w = 1.5
	elif is_target:
		fill_col = Color(hero, 0.18)
		line_col = hero
		line_w = 2.0

	box(block_r, fill_col, line_col, line_w)

	# Barline: Left vertical edge
	var bl_on: bool = barline_on.get(b, true)
	if bl_on:
		draw_line(Vector2(block_r.position.x, block_r.position.y),
			Vector2(block_r.position.x, block_r.end.y),
			Color(paper, 0.85) if not (is_sel or is_shifting or is_target) else hero, 2.0)
	else:
		_draw_dashed_line(Vector2(block_r.position.x, block_r.position.y),
			Vector2(block_r.position.x, block_r.end.y), Color(paper, 0.3), 1.5, 4.0)
		var nbl_r := Rect2(block_r.position.x + 4.0, block_r.end.y - 15.0, 42.0, 11.0)
		box(nbl_r, Color(ink, 0.85), Color(paper, 0.35))
		tx("✕ NO BL", nbl_r.get_center().x, nbl_r.position.y + 8.0, 6, Color(paper, 0.65), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)

	# Top row: Bar number
	var ty := block_r.position.y + 14.0
	var num_col := hero if (is_sel or is_target or is_shifting) else paper
	tx(str(b), block_r.position.x + 6.0, ty, 13, num_col, UI.NUM)

	# Grab dots
	if block_r.size.x > 75.0:
		var gx := block_r.get_center().x - 7.0
		var gy := block_r.position.y + 6.0
		for row_i in 2:
			for col_i in 3:
				draw_circle(Vector2(gx + col_i * 6.0, gy + row_i * 4.0), 1.0, Color(paper, 0.35))
	elif block_r.size.x > 45.0:
		var gx := block_r.position.x + 23.0
		for row_i in 3:
			draw_circle(Vector2(gx, block_r.position.y + 6.0 + row_i * 4.0), 1.0, Color(paper, 0.35))

	# Meter badge
	var m: Vector2i = bar_meters.get(b, Vector2i(4, 4))
	var m_str := "%d/%d" % [m.x, m.y]
	var is_odd_meter: bool = (m.x != 4 or m.y != 4)
	var mw := tw(m_str, 8, UI.NUM) + 8.0
	var mr := Rect2(block_r.end.x - mw - 4.0, block_r.position.y + 3.0, mw, 14.0)
	if is_odd_meter:
		box(mr, Color(hero, 0.25), Color(hero, 0.9), 1.0)
		tx(m_str, mr.get_center().x, mr.position.y + 11.0, 8, hero, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		box(mr, Color(paper, 0.05), Color(paper, 0.20), 1.0)
		tx(m_str, mr.get_center().x, mr.position.y + 11.0, 8, Color(paper, 0.7), UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)

	# Mini rhythm notes
	_draw_mini_notes(b, block_r, m)

	# Bottom row: Note count
	var notes: Array = by_bar.get(b, [])
	if notes.size() > 0:
		tx("%d NOTES" % notes.size(), block_r.end.x - 4.0, block_r.end.y - 4.0, 7, Color(grey, 0.65), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw_mini_notes(b: int, r: Rect2, m: Vector2i) -> void:
	var notes: Array = by_bar.get(b, [])
	var cy := r.position.y + r.size.y * 0.62
	var beats_total := float(m.x) * (4.0 / float(m.y))
	var track_x0 := r.position.x + 6.0
	var track_w := r.size.x - 12.0

	draw_line(Vector2(track_x0, cy), Vector2(track_x0 + track_w, cy), Color(paper, 0.12), 1.0)

	for beat_i in range(1, int(beats_total)):
		var bx := track_x0 + (float(beat_i) / beats_total) * track_w
		draw_line(Vector2(bx, cy - 4.0), Vector2(bx, cy + 4.0), Color(paper, 0.16), 1.0)

	for n in notes:
		var beat_pos: float = float(n.pos.y) + (float(n.pos.z) / float(n.pos.w))
		var frac := clampf(beat_pos / beats_total, 0.0, 1.0)
		var nx := track_x0 + frac * track_w
		var kind: int = n.kind

		if kind == TkcCheck.KIND_DON or kind == TkcCheck.KIND_DON_BIG:
			var rad: float = 4.2 if kind == TkcCheck.KIND_DON_BIG else 3.2
			draw_circle(Vector2(nx, cy), rad, NOTE_DON)
			draw_arc(Vector2(nx, cy), rad, 0.0, TAU, 12, paper, 1.0)
		elif kind == TkcCheck.KIND_KA or kind == TkcCheck.KIND_KA_BIG:
			var rad: float = 4.2 if kind == TkcCheck.KIND_KA_BIG else 3.2
			draw_circle(Vector2(nx, cy), rad, NOTE_KA)
			draw_arc(Vector2(nx, cy), rad, 0.0, TAU, 12, paper, 1.0)
		elif kind >= TkcCheck.KIND_ROLL:
			var pill_w := 14.0
			var col := NOTE_BALLOON if kind == TkcCheck.KIND_BALLOON else NOTE_ROLL
			draw_rect(Rect2(nx, cy - 3.0, pill_w, 6.0), col)
			draw_rect(Rect2(nx, cy - 3.0, pill_w, 6.0), ink, false, 1.0)


func _draw_drag_origin(bx: float, y: float, bw: float) -> void:
	var gap := 2.5
	var r := Rect2(bx + gap * 0.5, y + 26.0, bw - gap, ROW_H - 28.0)
	box(r, Color(ink, 0.65), Color(hero, 0.6), 1.0)
	_draw_dashed_rect(r, Color(hero, 0.75), 4.0)
	var m: Vector2i = bar_meters.get(drag_source.x, Vector2i(4, 4))
	tx("[ BAR %d ]" % drag_source.x, r.get_center().x, r.get_center().y - 2.0, 10, Color(hero, 0.8), UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
	tx("ORIGIN · %d/%d" % [m.x, m.y], r.get_center().x, r.get_center().y + 12.0, 7, Color(grey, 0.6), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_drag_target_slot(bx: float, y: float, bw: float) -> void:
	var gap := 2.5
	var r := Rect2(bx + gap * 0.5, y + 26.0, bw - gap, ROW_H - 28.0)
	target_slot_x = r.position.x
	target_slot_y = r.position.y
	target_slot_w = r.size.x
	box(r, Color(hero, 0.12), hero, 2.0)
	_draw_dashed_rect(r, Color(hero, 0.5), 4.0)

	var badge := Rect2(r.position.x + 1.0, r.end.y - 14.0, r.size.x - 2.0, 12.0)
	box(badge, hero)
	tx("▼ COPY TARGET" if drag_alt else "▼ DROP TARGET", badge.get_center().x, badge.position.y + 8.0, 6, ink, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_drag_shifting_bar(b: int, bx: float, y: float, bw: float, diff_beats: float, px_per_beat: float) -> void:
	var shift_dx := diff_beats * px_per_beat
	var gap := 2.5

	# Ghost gap
	if shift_dx > 0.0:
		var gr := Rect2(bx + gap * 0.5, y + 26.0, shift_dx - gap, ROW_H - 28.0)
		box(gr, Color(ink, 0.35), Color(hero, 0.3), 1.0)
		_draw_dashed_rect(gr, Color(hero, 0.4), 4.0)
		tx("▶ +%d BEATS" % int(round(diff_beats)), gr.get_center().x, gr.get_center().y + 4.0, 7, Color(hero, 0.75), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	elif shift_dx < 0.0:
		var gr := Rect2(bx + bw + shift_dx + gap * 0.5, y + 26.0, absf(shift_dx) - gap, ROW_H - 28.0)
		box(gr, Color(ink, 0.35), Color(hero, 0.3), 1.0)
		_draw_dashed_rect(gr, Color(hero, 0.4), 4.0)
		tx("◀ %d BEATS" % int(round(diff_beats)), gr.get_center().x, gr.get_center().y + 4.0, 7, Color(hero, 0.75), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)

	# Shifted bar block
	var r := Rect2(bx + shift_dx + gap * 0.5, y + 26.0, bw - gap, ROW_H - 28.0)
	box(r, Color(plate, 0.85), hero, 1.5)
	draw_line(Vector2(r.position.x, r.position.y), Vector2(r.position.x, r.end.y), hero, 2.0)

	# Top banner: clear label
	var badge := Rect2(r.position.x + 3.0, r.position.y + 3.0, r.size.x - 6.0, 13.0)
	box(badge, Color(hero, 0.22), hero, 1.0)
	var sign_str := "+" if diff_beats > 0 else ""
	tx("bars %d shift %s%d beats" % [b, sign_str, int(round(diff_beats))], badge.get_center().x, badge.position.y + 9.5, 7, hero, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)

	# Bar number & grab dots & meter
	tx(str(b), r.position.x + 6.0, r.position.y + 30.0, 13, hero, UI.NUM)
	var gx := r.get_center().x - 7.0
	var gy := r.position.y + 22.0
	for row_i in 2:
		for col_i in 3:
			draw_circle(Vector2(gx + col_i * 6.0, gy + row_i * 4.0), 1.0, Color(paper, 0.35))
	var m: Vector2i = bar_meters.get(b, Vector2i(4, 4))
	var mr := Rect2(r.end.x - 32.0, r.position.y + 19.0, 26.0, 14.0)
	box(mr, Color(paper, 0.05), Color(paper, 0.25), 1.0)
	tx("%d/%d" % [m.x, m.y], mr.get_center().x, mr.position.y + 11.0, 8, Color(paper, 0.85), UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)

	_draw_mini_notes(b, r, m)
	var notes: Array = by_bar.get(b, [])
	if notes.size() > 0:
		tx("%d NOTES" % notes.size(), r.end.x - 4.0, r.end.y - 4.0, 7, Color(grey, 0.65), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)


# ---------- Partial Last Bar ----------

func _draw_partial_last_bar(bx: float, y: float, bw: float) -> void:
	var end_b: int = doc.end_bar if doc.end_bar != null else doc.last_bar()
	var gap := 2.5
	var full_r := Rect2(bx + gap * 0.5, y + 26.0, bw - gap, ROW_H - 28.0)

	var rate: int = doc.rate if doc.rate > 0 else 44100
	var samples: int = doc.audio_samples if doc.audio_samples != null else (int(round(session.stream.get_length() * float(rate))) if session != null and session.stream != null else 0)
	var audio_dur: float = float(samples) / float(rate) if rate > 0 else 0.0
	var t_start := doc.time_of(Vector4i(end_b, 0, 0, 1))
	var t_end := doc.time_of(Vector4i(end_b + 1, 0, 0, 1))
	var frac_audio := clampf((audio_dur - t_start) / maxf(t_end - t_start, 0.0001), 0.0, 1.0)

	if frac_audio >= 0.999:
		_draw_bar_block(end_b, bx, y, bw, (end_b >= sel_from and end_b <= sel_to), false, false, false)
		return

	var audio_w := (bw - gap) * frac_audio
	var dead_w := (bw - gap) * (1.0 - frac_audio)
	var is_narrow: bool = audio_w < 55.0
	var m: Vector2i = bar_meters.get(end_b, Vector2i(4, 4))

	# 1. Active audio portion
	var active_r := Rect2(full_r.position.x, full_r.position.y, audio_w, full_r.size.y)
	box(active_r, Color(plate, 0.75), Color(paper, 0.35))
	draw_line(Vector2(active_r.position.x, active_r.position.y),
		Vector2(active_r.position.x, active_r.end.y), Color(paper, 0.85), 2.0)

	if not is_narrow:
		tx(str(end_b), active_r.position.x + 6.0, active_r.position.y + 14.0, 13, Color("#ffcf3d"), UI.NUM)
		var mr := Rect2(active_r.end.x - 30.0, active_r.position.y + 3.0, 26.0, 14.0)
		box(mr, Color(paper, 0.05), Color(paper, 0.2))
		tx("%d/%d" % [m.x, m.y], mr.get_center().x, mr.position.y + 11.0, 8, Color(paper, 0.7), UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)

		var gx := active_r.position.x + active_r.size.x * 0.45
		for row_i in 2:
			for col_i in 3:
				draw_circle(Vector2(gx + col_i * 6.0, active_r.position.y + 6.0 + row_i * 4.0), 1.0, Color(paper, 0.35))

		_draw_mini_notes(end_b, active_r, m)

		var badge_r := Rect2(active_r.position.x + 6.0, active_r.end.y - 16.0, maxf(active_r.size.x - 12.0, 20.0), 13.0)
		box(badge_r, Color(Color("#ffcf3d"), 0.20), Color("#ffcf3d", 0.8), 1.0)
		tx("PARTIAL · %d%%" % int(round(frac_audio * 100.0)), badge_r.get_center().x, badge_r.position.y + 10.0, 7, Color("#ffcf3d"), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		_draw_mini_notes(end_b, active_r, m)

	# 2. Audio End Boundary Barrier Line
	var cut_x := active_r.end.x
	draw_line(Vector2(cut_x, active_r.position.y - 6.0), Vector2(cut_x, active_r.end.y + 4.0), Color("#ffcf3d"), 2.5)

	var flag_pts := PackedVector2Array([
		Vector2(cut_x, active_r.position.y - 10.0),
		Vector2(cut_x + 8.0, active_r.position.y - 5.0),
		Vector2(cut_x, active_r.position.y)
	])
	draw_colored_polygon(flag_pts, Color("#ffcf3d"))
	tx("▲ AUDIO END (%.2f s)" % audio_dur, cut_x + 10.0, active_r.position.y - 2.0, 7, Color("#ffcf3d"), UI.CAPS)

	# 3. Missing Audio portion (Hatched / Cut off)
	var dead_r := Rect2(cut_x, full_r.position.y, dead_w, full_r.size.y)
	box(dead_r, Color(ink, 0.85), Color(Color("#ffcf3d"), 0.5), 1.0)
	_draw_diagonal_hatch(dead_r, Color(Color("#ffcf3d"), 0.35), 8.0)

	if is_narrow:
		# Draw the bar number, meter badge, and PARTIAL badge in the hatched area to its right
		tx(str(end_b), dead_r.position.x + 8.0, dead_r.position.y + 15.0, 13, Color("#ffcf3d"), UI.NUM)
		var num_w := UI.tw(str(end_b), 13, UI.NUM)
		var mr := Rect2(dead_r.position.x + num_w + 14.0, dead_r.position.y + 4.0, 26.0, 14.0)
		box(mr, Color(paper, 0.08), Color(paper, 0.3))
		tx("%d/%d" % [m.x, m.y], mr.get_center().x, mr.position.y + 11.0, 8, Color(paper, 0.8), UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)

		var badge_w := 78.0
		var badge_r := Rect2(dead_r.position.x + 8.0, dead_r.end.y - 18.0, badge_w, 13.0)
		box(badge_r, Color(Color("#ffcf3d"), 0.25), Color("#ffcf3d", 0.8), 1.0)
		tx("PARTIAL · %d%%" % int(round(frac_audio * 100.0)), badge_r.get_center().x, badge_r.position.y + 10.0, 7, Color("#ffcf3d"), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)

		var cut_lbl := Rect2(badge_r.end.x + 6.0, dead_r.end.y - 18.0, 32.0, 13.0)
		box(cut_lbl, Color(ink, 0.9), Color("#ffcf3d", 0.7))
		tx("CUT", cut_lbl.get_center().x, cut_lbl.position.y + 10.0, 6, Color("#ffcf3d"), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		var cut_lbl := Rect2(dead_r.position.x + 2.0, dead_r.position.y + 6.0, maxf(dead_r.size.x - 4.0, 10.0), 14.0)
		box(cut_lbl, Color(ink, 0.9), Color("#ffcf3d", 0.7))
		tx("CUT", cut_lbl.get_center().x, cut_lbl.position.y + 11.0, 6, Color("#ffcf3d"), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)


# ---------- Mid-Drag Overlay ----------

func _mid_drag_overlay() -> void:
	var float_w := 60.8 - 2.5
	var float_h := ROW_H - 28.0
	var cur_pos := Vector2(drag_cur_mouse.x - float_w * 0.5, drag_cur_mouse.y - float_h * 0.5)

	# If hovering over target slot, hover directly over it lifted to show drop target banner
	if target_bar > 0 and target_slot_w > 0.0:
		cur_pos = Vector2(target_slot_x + 1.0, target_slot_y - 2.0)
		float_w = target_slot_w - 2.0

	# Motion guide curve from Slot 17 curving to floating bar
	var p0 := Vector2(LANE_X + 43.0, ROW_Y0 + 24.0)
	var p1 := Vector2((p0.x + cur_pos.x) * 0.5, ROW_Y0 + 6.0)
	var p2 := Vector2(cur_pos.x + 10.0, cur_pos.y + 8.0)
	var prev := p0
	for step_i in range(1, 13):
		var t := float(step_i) / 12.0
		var pt := p0.lerp(p1, t).lerp(p1.lerp(p2, t), t)
		if step_i % 2 == 1:
			draw_line(prev, pt, Color(hero, 0.65), 1.5)
		prev = pt

	# Drop shadow
	box(Rect2(cur_pos.x + 4.0, cur_pos.y + 6.0, float_w, float_h), Color(0, 0, 0, 0.75))

	# The floating block
	var float_r := Rect2(cur_pos.x, cur_pos.y, float_w, float_h)
	box(float_r, Color(plate, 0.96), hero, 2.0)
	draw_line(Vector2(float_r.position.x, float_r.position.y),
		Vector2(float_r.position.x, float_r.end.y), hero, 2.0)

	var m: Vector2i = bar_meters.get(drag_source.x, Vector2i(4, 4))
	tx(str(drag_source.x), float_r.position.x + 5.0, float_r.position.y + 14.0, 12, hero, UI.NUM)
	var mr := Rect2(float_r.end.x - 28.0, float_r.position.y + 3.0, 24.0, 14.0)
	box(mr, Color(hero, 0.25), hero, 1.0)
	tx("%d/%d" % [m.x, m.y], mr.get_center().x, mr.position.y + 11.0, 8, hero, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)

	_draw_mini_notes(drag_source.x, float_r, m)

	# Drag cursor arrow at top-left
	var ptr_pts := PackedVector2Array([
		Vector2(cur_pos.x - 2.0, cur_pos.y - 2.0),
		Vector2(cur_pos.x + 14.0, cur_pos.y + 10.0),
		Vector2(cur_pos.x + 7.0, cur_pos.y + 10.0),
		Vector2(cur_pos.x + 10.0, cur_pos.y + 18.0),
		Vector2(cur_pos.x + 6.0, cur_pos.y + 19.0),
		Vector2(cur_pos.x + 3.0, cur_pos.y + 12.0),
		Vector2(cur_pos.x - 2.0, cur_pos.y + 16.0)
	])
	draw_colored_polygon(ptr_pts, paper)
	draw_polyline(ptr_pts, ink, 1.2, true)


# ---------- Mouse & Keyboard Input ----------

func get_drag_hint() -> String:
	if not drag_active or target_bar <= 0:
		return "DRAG BARS TO REORDER · RESIZE CHANGES METER · SHIFT+CLICK SELECTS · BARS REST ON FIXED AUDIO GRID"
	var m_src: Vector2i = bar_meters.get(drag_source.x, Vector2i(4, 4))
	var m_dst: Vector2i = bar_meters.get(target_bar, Vector2i(4, 4))
	var b_a := bar_beats(drag_source.x)
	var b_b := bar_beats(target_bar)
	var diff_beats := b_b - b_a
	if drag_alt:
		return "COPYING BAR %d (%d/%d) TO BAR %d · ESC CANCELS" % [drag_source.x, m_src.x, m_src.y, target_bar]
	if absf(diff_beats) > 0.001:
		var c1 := mini(drag_source.x, target_bar) + 1
		var c2 := maxi(drag_source.x, target_bar) - 1
		var c_str := "BAR %d" % c1 if c1 == c2 else "BARS %d-%d" % [c1, c2]
		var sign_str := "+" if diff_beats > 0 else ""
		return "DRAGGING BAR %d (%d/%d) ONTO BAR %d (%d/%d) · %s SHIFT %s%d BEATS · ESC CANCELS" % [
			drag_source.x, m_src.x, m_src.y, target_bar, m_dst.x, m_dst.y, c_str, sign_str, int(round(diff_beats))]
	return "DRAGGING BAR %d (%d/%d) ONTO BAR %d (%d/%d) · ESC CANCELS" % [
		drag_source.x, m_src.x, m_src.y, target_bar, m_dst.x, m_dst.y]


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if _mid_pan:
			var dy: float = event.position.y - _pan_start_y
			var r_delta := int(round(-dy / (ROW_H + ROW_GAP)))
			scroll_row = clampi(_pan_start_row + r_delta, 0, max_scroll_row())
			queue_redraw()
			return

		if drag_active:
			drag_cur_mouse = event.position
			drag_alt = event.alt_pressed
			# Determine target bar under mouse
			target_bar = -1
			for h in _hits:
				if h.id == "bar" and h.rect.has_point(event.position):
					target_bar = h.arg
					break
			queue_redraw()
		elif drag_start_mouse != Vector2.ZERO:
			if (event.position - drag_start_mouse).length() > 4.0:
				drag_active = true
				drag_alt = event.alt_pressed
				drag_cur_mouse = event.position
				queue_redraw()

	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			if event.pressed:
				_mid_pan = true
				_pan_start_y = event.position.y
				_pan_start_row = scroll_row
			else:
				_mid_pan = false
			return

		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			scroll_row = clampi(scroll_row + 1, 0, max_scroll_row())
			queue_redraw()
			return
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			scroll_row = clampi(scroll_row - 1, 0, max_scroll_row())
			queue_redraw()
			return

		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			if drag_active:
				drag_active = false
				drag_start_mouse = Vector2.ZERO
				say.emit("Drag cancelled")
				queue_redraw()
			return

		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_on_left_down(event.position, event.shift_pressed, event.alt_pressed)
			else:
				_on_left_up(event.position, event.alt_pressed)


func _on_left_down(pos: Vector2, shift_held: bool, alt_held: bool) -> void:
	for h in _hits:
		if h.rect.has_point(pos):
			match h.id:
				"bar":
					var b: int = h.arg
					if shift_held:
						sel_from = mini(sel_anchor, b)
						sel_to = maxi(sel_anchor, b)
					else:
						if not (b >= sel_from and b <= sel_to):
							sel_from = b
							sel_to = b
							sel_anchor = b
					drag_start_mouse = pos
					drag_cur_mouse = pos
					drag_source = Vector2i(sel_from, sel_to)
					drag_alt = alt_held
					queue_redraw()
					return

				"section_band":
					var sec: Dictionary = h.extra
					sel_from = sec.from
					sel_to = sec.to
					sel_anchor = sec.from
					queue_redraw()
					return

				"select_section":
					var idx: int = h.arg
					if idx >= 0 and idx < doc.sections.size():
						var s: Dictionary = doc.sections[idx]
						sel_from = s.from
						sel_to = s.to
						sel_anchor = s.from
						queue_redraw()
					return

				"remove_section":
					var idx: int = h.arg
					if idx >= 0 and idx < doc.sections.size():
						var s: Dictionary = doc.sections[idx]
						var why := edit.remove_section(s.from)
						if why != "":
							say.emit(why)
						else:
							say.emit("Removed section %s" % s.label)
							doc_changed.emit()
							_refresh_data()
							queue_redraw()
					return

				"add_section_sel":
					_prompt_add_section()
					return

				"set_meter":
					var m: Array = h.extra
					var why := edit.set_meter(sel_from, m[0], m[1])
					if why != "":
						say.emit(why)
					else:
						say.emit("Set meter %d/%d at bar %d" % [m[0], m[1], sel_from])
						doc_changed.emit()
						_refresh_data()
						queue_redraw()
					return

				"meter_custom":
					_prompt_custom_meter()
					return

				"toggle_barline":
					var cur_bl: bool = barline_on.get(sel_from, true)
					var why := edit.set_barline(sel_from, not cur_bl)
					if why != "":
						say.emit(why)
					else:
						say.emit("Set barline %s at bar %d" % ["on" if not cur_bl else "off", sel_from])
						doc_changed.emit()
						_refresh_data()
						queue_redraw()
					return

				"toggle_gogo":
					_toggle_gogo_selection()
					return

				"btn_swap":
					say.emit("Drag a bar or selection onto another bar to swap them")
					return

				"btn_copy":
					say.emit("Alt-drag a bar or selection onto another bar to copy everything")
					return

				"cancel_drag":
					drag_active = false
					drag_start_mouse = Vector2.ZERO
					say.emit("Drag cancelled")
					queue_redraw()
					return


func _on_left_up(pos: Vector2, alt_held: bool) -> void:
	if drag_active:
		drag_active = false
		drag_start_mouse = Vector2.ZERO
		if target_bar > 0 and target_bar != drag_source.x:
			if alt_held or drag_alt:
				var why := edit.copy_bars_all(drag_source.x, drag_source.y, target_bar)
				if why != "":
					say.emit(why)
				else:
					say.emit("Copied bars %d-%d to bar %d" % [drag_source.x, drag_source.y, target_bar])
					doc_changed.emit()
			else:
				var span := drag_source.y - drag_source.x
				var dst_to := target_bar + span
				var why := edit.swap_runs(drag_source.x, drag_source.y, target_bar, dst_to)
				if why != "":
					say.emit(why)
				else:
					say.emit("Swapped bars %d-%d with bars %d-%d" % [drag_source.x, drag_source.y, target_bar, dst_to])
					doc_changed.emit()
		_refresh_data()
		queue_redraw()
	else:
		drag_start_mouse = Vector2.ZERO


func _toggle_gogo_selection() -> void:
	var any_gogo := false
	for b in range(sel_from, sel_to + 1):
		if is_gogo(b):
			any_gogo = true
			break
	if any_gogo:
		var why := edit.remove_gogo(Vector4i(sel_from, 0, 0, 1))
		if why != "":
			say.emit(why)
		else:
			say.emit("Removed go-go time across bars %d–%d" % [sel_from, sel_to])
			doc_changed.emit()
	else:
		var why := edit.set_gogo(Vector4i(sel_from, 0, 0, 1), Vector4i(sel_to + 1, 0, 0, 1))
		if why != "":
			say.emit(why)
		else:
			say.emit("Added go-go time across bars %d–%d" % [sel_from, sel_to])
			doc_changed.emit()
	_refresh_data()
	queue_redraw()


func _prompt_custom_meter() -> void:
	_field_action = "meter"
	field.text = "4/4"
	field.position = Vector2(PANEL_X + 24.0, ROW_Y0 + 140.0)
	field.size = Vector2(120.0, 24.0)
	field.placeholder_text = "e.g. 5/4 or 7/8"
	field.visible = true
	field.grab_focus()


func _prompt_add_section() -> void:
	_field_action = "add_section"
	field.text = "VERSE"
	field.position = Vector2(PANEL_X + 24.0, ROW_Y0 + 380.0)
	field.size = Vector2(160.0, 24.0)
	field.placeholder_text = "SECTION NAME"
	field.visible = true
	field.grab_focus()


func _on_field_submitted(txt: String) -> void:
	field.visible = false
	var val := txt.strip_edges()
	if val == "":
		return
	if _field_action == "meter":
		var parts := val.split("/")
		if parts.size() == 2:
			var num := int(parts[0])
			var den := int(parts[1])
			if num > 0 and den > 0:
				var why := edit.set_meter(sel_from, num, den)
				if why != "":
					say.emit(why)
				else:
					say.emit("Set meter %d/%d at bar %d" % [num, den, sel_from])
					doc_changed.emit()
					_refresh_data()
					queue_redraw()
	elif _field_action == "add_section":
		var why := edit.add_section(val, sel_from, sel_to)
		if why != "":
			say.emit(why)
		else:
			say.emit("Added section '%s' (bars %d-%d)" % [val, sel_from, sel_to])
			doc_changed.emit()
			_refresh_data()
			queue_redraw()


func cancel_drag() -> void:
	if drag_active:
		drag_active = false
		drag_start_mouse = Vector2.ZERO
		say.emit("Drag cancelled")
		queue_redraw()


func handle_key(event: InputEventKey) -> bool:
	if not event.pressed:
		return false
	if event.keycode == KEY_ESCAPE:
		if field.visible:
			field.visible = false
			return true
		if drag_active:
			drag_active = false
			drag_start_mouse = Vector2.ZERO
			say.emit("Drag cancelled")
			queue_redraw()
			return true
	return false
