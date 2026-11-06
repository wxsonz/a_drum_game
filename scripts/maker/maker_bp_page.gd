class_name MakerBpPage
extends Control
## BLUEPRINT mode's page (the mockup reports/mockups/maker_mode_4_blueprint.png): one pattern
## alone, at the song's tempo, with where its uses are.
##
##   left    the blueprints (MakerSide's card: SONG then GLOBAL), picked with a click
##   centre  the picked one: its name and size, a ruler of its bars, its own lane from offset 0
##           (its own snap lines, its notes at their offsets in beats), the playhead, the brush's
##           ghost. Editing is NOTES' editing on the pattern's own beats: the brush, a roll or a
##           balloon dragged out, right click to take a note away, Shift+drag to select, Delete,
##           Ctrl+C / Ctrl+V. Every change is one TkcEdit command (set_pattern_notes, so every use
##           follows, and the maker's one history undoes it) and a refusal is shown with its
##           reason: nothing changes then.
##   right   WHERE USED: every use of it, its position, its bar and its row; a click jumps to
##           NOTES there with that use selected.
##
## Space plays the pattern alone (the song's tempo at its first use, else the tempo at 1:0) with a
## drum on every note and, while METRO is on, a click on every beat; the lane's playhead follows.
## A GLOBAL blueprint is a file: the first edit brings it into the chart as a pattern (one step with
## the edit) and its .tkb is written when the chart is saved (see flush_globals).
##
## The page holds no chart of its own: the screen hands it the session, the blueprint commands and
## the shelves' lists, and it says what was done (the signals).

signal say(text: String)  ## a toast
signal ask_rename(text: String, at: Vector2)  ## the name field for the picked blueprint
signal ask_menu(kind: String, i: int, gpos: Vector2)  ## a right click: the shelf menu, as NOTES'
signal ask_hits(off: Vector2i, hits: int, at: Vector2)  ## a balloon's hits, typed
signal ask_delete(name: String, at: Vector2)  ## DELETE: gone at once when unused, asked when used
signal jump(name: String, at: Vector4i)  ## a use clicked: NOTES, there, selected
signal shelves_changed  ## a .tkb was written or a pattern taken in: the shelves read again

const PAD := 16.0
const RIGHT_W := 238.0
const TITLE_H := 34.0
const RULER_H := 18.0
const CTRL_H := 32.0
const ACT_H := 30.0
const GAP := 8.0
const NOTE_R := 12.0
const HITS_PER_BEAT := 2.0  ## a new balloon's hits: two a beat, at least 1

var doc: TkcDoc
var edit: TkcEdit
var grid: MakerGrid
var bp: MakerBp
var brush: MakerBrush
var hero := Color.WHITE
var snap := 4
var metro := false
var song: Array = []  ## the chart's blueprints: [{name, notes, uses, bars, tint}]
var glob: Array = []  ## the editor folder's: [{name, notes, path, doc, tint}]
var pick := {}  ## {kind: "song" | "global", i, name}: the one in the lane, {} for none
var link := {}  ## a GLOBAL pick brought into the chart: {path, base, name} (its .tkb is written on save)

var lane := Rect2()  ## the lane's rect, this control's coordinates
const PAD_X := 14.0  ## px inside the lane's ends, so a note on its first beat is whole
var cur_on := false  ## the pointer is over the lane
var cur_off := Vector2i(-1, 1)  ## the offset under it, snapped
var cur_x := 0.0
var drag: Dictionary = {}  ## a drag in hand: {kind: "span" | "select", a, b, px}
var sel_a := Vector2i(-1, 1)  ## the selection, in offsets (beats)
var sel_b := Vector2i(-1, 1)
var clip: Array = []  ## what Ctrl+C took: notes, offsets relative to the first
var playing := false
var _t := 0.0  ## s since PLAY was pressed
var _pos := 0.0  ## beats from offset 0
var _ei := 0  ## the next note to sound
var _ev: Array = []  ## the notes to sound, in order: [{b, kind}] (beats, the kind)
var _ev_rev := -1
var _bi := 0  ## the next beat to click
var _bpm := 120.0
var _beat_s := 0.5  ## s of a beat
var _hits: Array = []  ## [Rect2, id, arg] as last drawn
var _hover := ""  ## the id under the pointer
var _hover_arg := 0
var _players: Array = []  ## [don, ka]
var _clicks: Array = []  ## [hi, lo]


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true


func _ready() -> void:
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = "Drum"
		p.max_polyphony = 8
		p.stream = Sounds.drum("d" if i == 0 else "k")
		add_child(p)
		_players.append(p)
	for pair in [[1700.0], [1050.0]]:
		var p := AudioStreamPlayer.new()
		p.bus = "Drum"
		p.max_polyphony = 4
		p.stream = MakerAudio._click(float(pair[0]))
		add_child(p)
		_clicks.append(p)


# ---------- what the screen hands in ----------

func setup(s: MakerSession, g: MakerGrid, b: MakerBp, br: MakerBrush) -> void:
	doc = s.doc
	edit = s.edit
	grid = g
	bp = b
	brush = br
	pick = {}
	link = {}
	clip = []
	_stop()
	clear_selection()


func set_lists(s: Array, gl: Array) -> void:
	song = s
	glob = gl
	_keep_pick()
	queue_redraw()


func set_look(c: Color, n: int, m: bool) -> void:
	hero = c
	if n != snap:
		snap = n
	metro = m
	queue_redraw()


# ---------- the pick ----------

## the blueprint in the lane, by the chart pattern's name ("" for none)
func pick_song(pname: String, quiet := true) -> void:
	_stop()
	pick = {}
	link = {}
	clip = []
	clear_selection()
	if doc.pattern_named(pname) == null:
		if not quiet:
			say.emit("there is no blueprint named '%s'" % pname)
		queue_redraw()
		return
	var at := -1
	for i in song.size():
		if str(song[i].name) == pname:
			at = i
			break
	pick = {"kind": "song", "i": at, "name": pname}
	_ready_tempo()
	queue_redraw()
	if not quiet:
		say.emit("BLUEPRINT · %s" % pname)


## a GLOBAL entry picked: shown as it is; its first edit copies it into the chart
func pick_global(i: int, quiet := true) -> void:
	_stop()
	pick = {}
	link = {}
	clip = []
	clear_selection()
	if i < 0 or i >= glob.size():
		queue_redraw()
		return
	pick = {"kind": "global", "i": i, "name": str(glob[i].name)}
	_ready_tempo()
	queue_redraw()
	if not quiet:
		say.emit("%s: a GLOBAL blueprint; the first edit copies it into the chart and its file follows the chart's save" % pick.name)


func picked_name() -> String:
	return str(pick.get("name", ""))


func has_pick() -> bool:
	return not pick.is_empty()


## the chart pattern the lane shows ("" when a GLOBAL one has not been brought in yet)
func picked_pattern() -> String:
	if pick.is_empty() or str(pick.kind) != "song":
		return ""
	return str(pick.name)


func _keep_pick() -> void:
	if pick.is_empty():
		return
	if str(pick.kind) == "song":
		if doc != null and doc.pattern_named(str(pick.name)) == null:  # an undo of the import, a delete
			pick = {}
			link = {}
			_stop()
			return
		pick.i = -1
		for i in song.size():
			if str(song[i].name) == str(pick.name):
				pick.i = i
				return
		return
	if int(pick.get("i", -1)) >= glob.size():
		pick = {}


## the notes of the picked blueprint (the pattern's, the cut, nothing is copied)
func notes() -> Array:
	if pick.is_empty():
		return []
	var pname := picked_pattern()
	if pname != "":
		var p = doc.pattern_named(pname)
		return [] if p == null else p.notes
	var i: int = pick.i
	if i < 0 or i >= glob.size():
		return []
	return glob[i].notes


## its uses in the chart: [{at, name}] in time order (none for a GLOBAL one not brought in)
func uses() -> Array:
	var pname := picked_pattern()
	if pname == "":
		return []
	var p = doc.pattern_named(pname)
	if p == null:
		return []
	var out: Array = []
	for at in p.uses:
		out.append({"at": at, "name": pname})
	TkcPos.sort_by(out, "at")
	return out


# ---------- the maths of the lane ----------

## where offset 0 is in the chart: the first use, or 1:0 when it has none
func ref_pos() -> Vector4i:
	var us := uses()
	return TkcPos.START if us.is_empty() else us[0].at


## the bars of the lane, from offset 0: [[first beat, beats], ...]
func bars() -> Array:
	var out: Array = []
	var span := span_beats()
	var got := 0.0
	var bar := ref_pos().x
	while got < span - 1e-9 and bar < TkcPos.BAR_CAP:
		var b := float(grid.beats(bar))
		out.append([got, b])
		got += b
		bar += 1
	if out.is_empty():
		out.append([0.0, float(grid.beats(ref_pos().x))])
	return out


## how long the pattern is, in beats
func span_beats() -> float:
	return _to_f(TkcBlock.span(notes()))


func beats_per_bar() -> int:
	return grid.beats(ref_pos().x)


## the beats and notes text of the head: "2 BARS · 4 BEATS · 18 NOTES"
func size_text(notes_n: int, nbar: int) -> String:
	return "%d BAR%s · %d BEAT%s · %d NOTE%s" % [nbar, "" if nbar == 1 else "S", beats_per_bar(),
		"" if beats_per_bar() == 1 else "S", notes_n, "" if notes_n == 1 else "S"]


func _to_f(o: Vector2i) -> float:
	return 0.0 if o.y == 0 else float(o.x) / float(o.y)


## offset in beats as a Vector2i (its own name: beats of a note, not a chart position)
static func boff(n: int, d: int) -> Vector2i:
	return TkcBlock.norm(n, d)


static func badd(a: Vector2i, b: Vector2i) -> Vector2i:
	return TkcBlock.norm(a.x * b.y + b.x * a.y, a.y * b.y)


## offset `b` from `a` (b not before a)
static func bsub(b: Vector2i, a: Vector2i) -> Vector2i:
	return TkcBlock.norm(b.x * a.y - a.x * b.y, a.y * b.y)


func _x(b: float) -> float:
	return lane.position.x + PAD_X + b * _pxb()


func _beat_at(x: float) -> float:
	return (x - lane.position.x - PAD_X) / _pxb()


func _pxb() -> float:
	var b := bars()
	var last: Array = b[b.size() - 1]
	var total := float(last[0]) + float(last[1])
	return maxf(lane.size.x - PAD_X * 2.0, 20.0) / maxf(total, 0.5)


func _lane_rect() -> Rect2:
	var c := _centre()
	var top := c.position.y + TITLE_H + RULER_H + GAP
	var h := c.size.y - (top - c.position.y) - CTRL_H - ACT_H - GAP * 2.5
	return Rect2(c.position.x + PAD, top, maxf(c.size.x - PAD * 2.0, 80.0), clampf(h, 96.0, 300.0))


func _centre() -> Rect2:
	return Rect2(0.0, 0.0, maxf(size.x - RIGHT_W - GAP, 120.0), size.y)


func _right() -> Rect2:
	return Rect2(size.x - RIGHT_W, 0.0, RIGHT_W, size.y)


func _ctrl_rect() -> Rect2:
	var c := _centre()
	return Rect2(lane.position.x, lane.end.y + GAP, lane.size.x, CTRL_H)


func _act_rect() -> Rect2:
	return Rect2(lane.position.x, _ctrl_rect().end.y + GAP, lane.size.x, ACT_H)


# ---------- drawing ----------

func _draw() -> void:
	_hits.clear()
	if doc == null:
		return
	var c := _centre()
	var r := _right()
	if pick.is_empty():
		draw_rect(c, Color(Palette.PRINT_PLATE, 0.5))
		draw_rect(c, Color(Palette.PRINT_PAPER, 0.1), false, 1.0)
		_empty(c)
	else:
		lane = _lane_rect()
		var plate := Rect2(c.position, Vector2(c.size.x, lane.end.y + GAP - c.position.y))
		draw_rect(plate, Color(Palette.PRINT_PLATE, 0.5))
		draw_rect(plate, Color(Palette.PRINT_PAPER, 0.1), false, 1.0)
		_head(c)
		_ruler()
		_lane()
		_controls()
		_actions()
	draw_rect(r, Color(Palette.PRINT_PLATE, 0.6))
	draw_rect(r, Color(Palette.PRINT_PAPER, 0.14), false, 1.0)
	_where_used(r)
	if _hover != "":
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	else:
		mouse_default_cursor_shape = Control.CURSOR_ARROW


func _empty(c: Rect2) -> void:
	var cx := c.get_center().x
	UI.text(self, "BLUEPRINT", Vector2(cx, c.position.y + 70.0), 22, Palette.PRINT_PAPER, UI.BOLD, HORIZONTAL_ALIGNMENT_CENTER)
	UI.text(self, "PICK ONE ON THE LEFT", Vector2(cx, c.position.y + 96.0), 11, hero, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	var lines := [
		"SONG: THIS CHART'S BLUEPRINTS · GLOBAL: THE EDITOR FOLDER'S FILES",
		"ITS USES SHOW ON THE RIGHT: A CLICK JUMPS TO NOTES THERE",
	]
	var y := c.position.y + 130.0
	for line in lines:
		UI.text(self, UI.fit(line, c.size.x - 40.0, 10, UI.CAPS), Vector2(cx, y), 10, Color(Palette.PRINT_GREY, 0.9), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		y += 17.0


## the picked blueprint's name and size, and the buttons its menu holds
func _head(c: Rect2) -> void:
	var bn := notes()
	UI.cut_text(self, picked_name(), c.position.x + PAD, c.position.y + TITLE_H - 10.0, c.size.x - PAD * 2.0 - 250.0, 19, Palette.PRINT_PAPER, UI.BOLD)
	var tint := _tint()
	draw_rect(Rect2(c.position.x + PAD, c.position.y + TITLE_H - 6.0, minf(UI.tw(picked_name(), 19, UI.BOLD), 160.0), 3.0), tint)
	var sz := size_text(bn.size(), bars().size())
	UI.text(self, sz, Vector2(c.end.x - PAD, c.position.y + TITLE_H - 11.0), 10, Palette.PRINT_GREY, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	UI.text(self, "GLOBAL" if str(pick.kind) == "global" else "SONG", Vector2(c.end.x - PAD, c.position.y + TITLE_H + 4.0), 8,
		Color(tint, 0.9), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)


func _tint() -> Color:
	var i: int = int(pick.get("i", -1))
	if str(pick.get("kind", "")) == "global":
		return Color(glob[i].tint) if i >= 0 and i < glob.size() else Palette.PRINT_GREY
	if i >= 0 and i < song.size():
		return Color(song[i].tint)
	return MakerLook.tint(doc._pattern_index(str(pick.get("name", "")))) if doc != null else Palette.PRINT_GREY


## the bar numbers over the lane
func _ruler() -> void:
	var bar := ref_pos().x
	for pair in bars():
		var x := _x(float(pair[0]))
		UI.text(self, str(bar), Vector2(x - 10.0, lane.position.y - 5.0), 10, Color(Palette.PRINT_PAPER, 0.75), UI.CAPS)
		bar += 1


func _lane() -> void:
	var r := lane
	var paper := Palette.PRINT_PAPER
	var ink := Palette.PRINT_INK
	draw_rect(r, Color(0.0, 0.0, 0.0, 0.3))
	draw_rect(r, Color(paper, 0.1), false, 1.0)
	var cy := r.get_center().y
	var bx := _pxb()
	# 1. the snap lines, then the beats, then the bars
	var snap_l := PackedVector2Array()
	var beat_l := PackedVector2Array()
	var bar_l := PackedVector2Array()
	for pair in bars():
		var b0 := float(pair[0])
		var nb := int(round(float(pair[1])))
		for i in nb:
			var x := _x(b0 + float(i))
			if i == 0:
				bar_l.append(Vector2(x, r.position.y))
				bar_l.append(Vector2(x, r.end.y))
			else:
				beat_l.append(Vector2(x, r.position.y + 10.0))
				beat_l.append(Vector2(x, r.end.y))
			if snap > 1:
				for j in range(1, snap):
					var xs := _x(b0 + float(i) + float(j) / float(snap))
					snap_l.append(Vector2(xs, r.position.y + 12.0))
					snap_l.append(Vector2(xs, r.end.y - 4.0))
	bar_l.append(Vector2(r.end.x, r.position.y))
	bar_l.append(Vector2(r.end.x, r.end.y))
	draw_line(Vector2(r.position.x, cy), Vector2(r.end.x, cy), Color(paper, 0.07), 1.0)
	if not snap_l.is_empty():
		draw_multiline(snap_l, Color(paper, 0.12), 1.0)
	draw_multiline(beat_l, Color(paper, 0.4), 1.0)
	draw_multiline(bar_l, Color(paper, 0.9), 2.0)
	# 2. the selection's band, under the notes
	if _has_sel():
		var a := minf(_to_f(sel_a), _to_f(sel_b))
		var b := maxf(_to_f(sel_a), _to_f(sel_b))
		draw_rect(Rect2(_x(a), r.position.y + 4.0, maxf(_x(b) - _x(a), 2.0), r.size.y - 8.0), Color(hero, 0.16))
	# 3. the notes
	_notes()
	# 4. the time labels at the lane's edges: 1:0 at its start, the end's bar:beat at its right
	draw_rect(Rect2(r.position.x, r.position.y, 34.0, 14.0), Color(ink, 0.8))
	UI.text(self, "%d:0" % ref_pos().x, Vector2(r.position.x + 4.0, r.position.y + 11.0), 9, Color(paper, 0.8), UI.NUM)
	var bars_l := bars()
	var lastb: Array = bars_l[bars_l.size() - 1]
	var end_beat := float(lastb[0]) + float(lastb[1])
	var end_txt := "%.0f:0" % (float(ref_pos().x) + float(bars_l.size()))
	UI.text(self, end_txt, Vector2(r.end.x - 4.0, r.position.y + 11.0), 9, Color(paper, 0.7), UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
	# 5. the playhead, over everything
	var px := _x(clampf(_pos, 0.0, end_beat))
	draw_rect(Rect2(px - 1.5, r.position.y, 3.0, r.size.y), hero)
	draw_colored_polygon(PackedVector2Array([Vector2(px - 7.0, r.position.y), Vector2(px + 7.0, r.position.y), Vector2(px, r.position.y + 10.0)]), hero)
	# 6. the brush's ghost, under the pointer
	if cur_on and not playing:
		_ghost(cy)


## the notes at their offsets, and the rings of the ones selected
func _notes() -> void:
	var cy := lane.get_center().y
	var heads: Array = []  ## [note, x]
	var sel := _sel_set()
	for n in notes():
		var x := _x(_to_f(n.off))
		if n.kind >= TkcCheck.KIND_ROLL:
			var xe := _x(_to_f(n.end_off))
			var body := MakerLook.BALLOON if n.kind == TkcCheck.KIND_BALLOON else MakerLook.ROLL
			var half := NOTE_R * (1.25 if n.kind == TkcCheck.KIND_ROLL_BIG else 0.85)
			draw_rect(Rect2(x, cy - half, maxf(xe - x, half * 1.6), half * 2.0), Color(body, 0.85))
			draw_rect(Rect2(x, cy - half, maxf(xe - x, half * 1.6), half * 2.0), Color(Palette.PRINT_INK, 0.9), false, 1.5)
			draw_circle(Vector2(x, cy), half + 2.0, body, true, -1.0, true)
			draw_arc(Vector2(x, cy), half + 2.0, 0.0, TAU, 28, Palette.PRINT_PAPER, 2.0, true)
			if n.kind == TkcCheck.KIND_BALLOON:
				UI.text(self, str(n.hits), Vector2(x, cy + 5.0), 13, Palette.PRINT_INK, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
			continue
		heads.append([n, x])
	# the hits, each as big as the room to its neighbours allows
	for k in heads.size():
		var n: Dictionary = heads[k][0]
		var x: float = heads[k][1]
		var gap := INF
		if k > 0:
			gap = x - float(heads[k - 1][1])
		if k + 1 < heads.size():
			gap = minf(gap, float(heads[k + 1][1]) - x)
		var big: bool = n.kind == TkcCheck.KIND_DON_BIG or n.kind == TkcCheck.KIND_KA_BIG
		var rad := minf(NOTE_R * (1.45 if big else 1.0), maxf(gap * 0.5 - 0.6, 1.8))
		var col := MakerLook.DON if (n.kind == TkcCheck.KIND_DON or n.kind == TkcCheck.KIND_DON_BIG) else MakerLook.KA
		draw_circle(Vector2(x, cy), rad, col, true, -1.0, true)
		draw_arc(Vector2(x, cy), rad, 0.0, TAU, 28, Palette.PRINT_PAPER, 1.6 if rad >= 6.0 else 1.0, true)
		if sel.has(n.off):
			draw_arc(Vector2(x, cy), rad + 5.0, 0.0, TAU, 32, Color(Palette.PRINT_INK, 0.9), 5.0, true)
			draw_arc(Vector2(x, cy), rad + 5.0, 0.0, TAU, 32, hero, 2.5, true)


## the brush's cells where a click would put them; a cell that is taken is crossed
func _ghost(cy: float) -> void:
	if str(drag.get("kind", "")) == "span":
		var a: float = _to_f(drag.a)
		var b: float = _to_f(drag.b)
		var xa := _x(minf(a, b))
		var xb := _x(maxf(a, b))
		var body := MakerLook.BALLOON if _tool() == "balloon" else MakerLook.ROLL
		var half := NOTE_R * (1.0 if _tool() == "balloon" else (1.25 if _shift_big() else 0.85))
		draw_rect(Rect2(xa, cy - half, maxf(xb - xa, 3.0), half * 2.0), Color(body, 0.6))
		draw_rect(Rect2(xa, cy - half, maxf(xb - xa, 3.0), half * 2.0), Color(Palette.PRINT_PAPER, 0.8), false, 1.5)
		return
	if str(drag.get("kind", "")) == "select":
		return
	if _tool() != "brush":
		return
	var cells := brush.cells
	var kinds := MakerBrush.kinds(cells)
	var take := _sel_set()
	var start := cur_off
	for i in kinds.size():
		if kinds[i] == MakerBrush.REST:
			continue
		var off := badd(start, boff(i, snap))
		var x := _x(_to_f(off))
		var big: bool = kinds[i] == TkcCheck.KIND_DON_BIG or kinds[i] == TkcCheck.KIND_KA_BIG
		var rad := NOTE_R * (1.45 if big else 1.0)
		var col := MakerLook.DON if kinds[i] == TkcCheck.KIND_DON or kinds[i] == TkcCheck.KIND_DON_BIG else MakerLook.KA
		var bad := _note_index(off) >= 0
		draw_circle(Vector2(x, cy), rad, Color(Palette.PRINT_GREY, 0.55) if bad else Color(col, 0.55), true, -1.0, true)
		draw_arc(Vector2(x, cy), rad, 0.0, TAU, 26, Color(Palette.PRINT_PAPER, 0.85), 1.6, true)
		if bad:
			for sgn in [-1.0, 1.0]:
				draw_line(Vector2(x - rad * 0.7, cy - rad * 0.7 * sgn), Vector2(x + rad * 0.7, cy + rad * 0.7 * sgn), MakerGhost.WRONG, 2.5)


## PLAY and the strip's facts, as the mockup's line under the lane
func _controls() -> void:
	var r := _ctrl_rect()
	var cy := r.position.y + r.size.y * 0.5
	var bw := 92.0
	var br := Rect2(r.position.x, cy - 12.0, bw, 24.0)
	draw_rect(br, hero)
	_hits.append([br, "play", 0])
	UI.text(self, "PAUSE" if playing else "PLAY", Vector2(br.get_center().x, cy + 4.0), 11, Palette.PRINT_INK, UI.BOLD, HORIZONTAL_ALIGNMENT_CENTER)
	var x := br.end.x + 14.0
	var facts := [
		["SPACE", "PLAY IT ALONE"],
		["FROM  %d:0" % ref_pos().x, ""],
		["AT THE SONG'S TEMPO", ""],
		["%s BPM" % TkcDoc.fmt_decimal(_bpm), ""],
		["SNAP 1/%d" % snap, ""],
	]
	for f in facts:
		var w := UI.tw(f[0], 9, UI.CAPS)
		if w + 12.0 > r.end.x - x:
			break
		if f[1] != "":
			UI.text(self, f[0], Vector2(x, cy + 3.0), 9, Palette.PRINT_PAPER, UI.CAPS)
			UI.text(self, f[1], Vector2(x, cy + 14.0), 8, Color(Palette.PRINT_GREY, 0.8), UI.CAPS)
			x += maxf(w, UI.tw(f[1], 8, UI.CAPS)) + 16.0
		else:
			UI.text(self, f[0], Vector2(x, cy + 3.0), 9, Color(Palette.PRINT_GREY, 0.95), UI.CAPS)
			x += w + 14.0
	# the snap is a control too: a click steps it
	var sr := Rect2(r.end.x - UI.tw("SNAP 1/%d" % snap, 9, UI.CAPS) - 4.0, cy - 10.0, UI.tw("SNAP 1/%d" % snap, 9, UI.CAPS) + 4.0, 20.0)
	_hits.append([sr, "snap", 0])


## edits follow every use, and what can be done with the blueprint itself
func _actions() -> void:
	var r := _act_rect()
	var cy := r.position.y + r.size.y * 0.5
	var n := uses().size()
	var label := "EDITS FOLLOW EVERY USE · ×%d" % n
	if str(pick.kind) == "global" and link.is_empty():
		label = "A GLOBAL BLUEPRINT: THE FIRST EDIT COPIES IT INTO THE CHART"
	UI.text(self, UI.fit(label, r.size.x - 210.0, 9, UI.CAPS), Vector2(r.position.x + 2.0, cy + 3.0), 9,
		Color(Palette.PRINT_GREY, 0.95) if n > 0 else Color(Palette.PRINT_GREY, 0.6), UI.CAPS)
	var bw := 62.0
	for pair in [["rename", "RENAME"], ["delete", "DELETE"]]:
		var br := Rect2(r.end.x - (bw + 6.0) * (2.0 - float(["rename", "delete"].find(pair[0]))), cy - 11.0, bw, 22.0)
		var lit: bool = _hover == str(pair[0])
		draw_rect(br, Color(Palette.PRINT_PAPER, 0.14 if lit else 0.05))
		draw_rect(br, Color(Palette.PRINT_PAPER, 0.5 if lit else 0.25), false, 1.0)
		_hits.append([br, pair[0], 0])
		UI.text(self, pair[1], Vector2(br.get_center().x, cy + 4.0), 9, Palette.PRINT_PAPER, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)


## WHERE USED: every use of the picked blueprint
func _where_used(r: Rect2) -> void:
	UI.text(self, "WHERE USED", r.position + Vector2(14.0, 22.0), 10, Palette.PRINT_PAPER, UI.CAPS)
	var us := uses()
	UI.text(self, "%d" % us.size(), Vector2(r.end.x - 14.0, r.position.y + 22.0), 10, Palette.PRINT_GREY, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	UI.text(self, "CLICK = JUMP THERE IN NOTES", r.position + Vector2(14.0, 36.0), 8, Color(Palette.PRINT_GREY, 0.8), UI.CAPS)
	draw_line(r.position + Vector2(14.0, 46.0), Vector2(r.end.x - 14.0, r.position.y + 46.0), Color(Palette.PRINT_PAPER, 0.14), 1.0)
	if us.is_empty():
		var hint := "NO USE YET" if str(pick.get("kind", "")) == "song" else "NOT IN THE CHART YET"
		UI.text(self, hint, r.position + Vector2(14.0, 70.0), 9, Color(Palette.PRINT_GREY, 0.7), UI.CAPS)
		UI.text(self, "DRAG IT IN FROM NOTES'", r.position + Vector2(14.0, 86.0), 9, Color(Palette.PRINT_GREY, 0.7), UI.CAPS)
		UI.text(self, "SHELF (F2) TO USE IT", r.position + Vector2(14.0, 100.0), 9, Color(Palette.PRINT_GREY, 0.7), UI.CAPS)
		return
	var y := r.position.y + 54.0
	for i in us.size():
		var u: Dictionary = us[i]
		var row := Rect2(r.position.x + 10.0, y, r.size.x - 20.0, 54.0)
		if row.end.y > r.end.y - 8.0:
			break
		var lit: bool = _hover == "use" and _hover_arg == i
		draw_rect(row, Color(Palette.PRINT_PAPER, 0.1 if lit else 0.05))
		draw_rect(row, Color(hero, 0.9 if lit else 0.35), false, 1.0)
		UI.text(self, TkcPos.text(u.at), row.position + Vector2(10.0, 20.0), 14, hero, UI.NUM)
		var bar_i: int = u.at.x
		UI.text(self, "BAR %d · ROW %d" % [bar_i, grid.row_of_bar(bar_i) + 1], row.position + Vector2(10.0, 38.0), 9,
			Palette.PRINT_GREY, UI.CAPS)
		UI.text(self, "▸", Vector2(row.end.x - 12.0, row.position.y + 28.0), 12, hero, UI.REG, HORIZONTAL_ALIGNMENT_RIGHT)
		_hits.append([row, "use", i])
		y += 60.0


# ---------- the mouse ----------

func _gui_input(event: InputEvent) -> void:
	if doc == null:
		return
	if event is InputEventMouseMotion:
		_motion(event)
	elif event is InputEventMouseButton:
		_button(event)


func _motion(event: InputEventMouseMotion) -> void:
	if not drag.is_empty():
		if drag.kind == "span" or drag.kind == "select":
			_track(event.position)
			drag.b = cur_off
		queue_redraw()
		return
	var h := _hit_at(event.position)
	var id: String = h[1] if not h.is_empty() else ""
	var arg: int = h[2] if not h.is_empty() else 0
	var was_lane := cur_on
	_track(event.position)
	if id != _hover or arg != _hover_arg or was_lane != cur_on:
		_hover = id
		_hover_arg = arg
		queue_redraw()
	elif cur_on:
		queue_redraw()


## where the snapped offset under a point is (and whether it is over the lane)
func _track(p: Vector2) -> void:
	cur_on = lane.has_point(p)
	if not cur_on:
		return
	var b := clampf(_beat_at(p.x), 0.0, _end_beat())
	cur_x = p.x
	cur_off = boff(int(round(b * float(snap))), snap)


func _end_beat() -> float:
	var bl := bars()
	var last: Array = bl[bl.size() - 1]
	return float(last[0]) + float(last[1])


func _button(event: InputEventMouseButton) -> void:
	if event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if lane.has_point(event.position):
					var i := TkcPos.SNAPS.find(snap)
					i = clampi(i + (-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1), 0, TkcPos.SNAPS.size() - 1)
					snap = TkcPos.SNAPS[i]
					queue_redraw()
					accept_event()
			MOUSE_BUTTON_LEFT:
				_press_left(event)
				accept_event()
			MOUSE_BUTTON_RIGHT:
				_press_right(event)
				accept_event()
		return
	if event.button_index == MOUSE_BUTTON_LEFT:
		_release_left(event)


func _press_left(event: InputEventMouseButton) -> void:
	if pick.is_empty():
		return
	_track(event.position)
	var h := _hit_at(event.position)
	if not h.is_empty():
		_press_control(h, event)
		return
	if not cur_on:
		return
	# the lane
	if event.double_click:
		var i := _note_index(cur_off)
		if i >= 0 and int(notes()[i].kind) == TkcCheck.KIND_BALLOON:
			ask_hits.emit(notes()[i].off, int(notes()[i].hits), event.global_position)
			return
	if _tool() != "brush":
		drag = {"kind": "span", "a": cur_off, "b": cur_off, "px": event.position}
	elif event.shift_pressed:
		drag = {"kind": "select", "a": cur_off, "b": cur_off, "px": event.position}
	else:
		_place()


func _release_left(event: InputEventMouseButton) -> void:
	if drag.is_empty():
		return
	var d := drag
	drag = {}
	match str(d.kind):
		"span":
			_span(d.a, d.b)
		"select":
			_select(d.a, d.b)
	queue_redraw()


func _press_right(event: InputEventMouseButton) -> void:
	if pick.is_empty():
		return
	if not drag.is_empty():
		drag = {}
		queue_redraw()
		return
	_track(event.position)
	# a note under the pointer goes; the lane's head asks for the menu
	if cur_on:
		var i := _note_index(cur_off)
		if i >= 0:
			_erase(i)
			return
	if not _hit_at(event.position).is_empty():
		return
	if lane.has_point(event.position) or _head_rect().has_point(event.position):
		if str(pick.kind) == "song":
			ask_menu.emit("song", int(pick.i), event.global_position)
		else:
			ask_menu.emit("global", int(pick.i), event.global_position)


func _head_rect() -> Rect2:
	var c := _centre()
	return Rect2(c.position.x, c.position.y, c.size.x, TITLE_H)


## a click on PLAY, RENAME, DELETE, a use, or the snap
func _press_control(h: Array, event: InputEventMouseButton) -> void:
	var id := str(h[1])
	var arg := int(h[2])
	match id:
		"play":
			toggle_play()
		"rename":
			if str(pick.kind) == "song":
				ask_rename.emit(picked_name(), event.global_position)
			else:
				ask_menu.emit("global", int(pick.i), event.global_position)
		"delete":
			ask_delete.emit(picked_name(), event.global_position)
		"snap":
			snap = TkcPos.SNAPS[posmod(TkcPos.SNAPS.find(snap) + 1, TkcPos.SNAPS.size())]
			queue_redraw()
		"use":
			var us := uses()
			if arg < 0 or arg >= us.size():
				return
			jump.emit(picked_name(), us[arg].at)


func _hit_at(p: Vector2) -> Array:
	for i in range(_hits.size() - 1, -1, -1):
		if (_hits[i][0] as Rect2).has_point(p):
			return _hits[i]
	return []


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		cur_on = false
		_hover = ""
		queue_redraw()


# ---------- the editing ----------

func _tool() -> String:
	return str(get_meta("tool", "brush"))


func _shift_big() -> bool:
	return bool(get_meta("shift", false))


## a click with the brush: its cells, 1/snap of a beat apart from the snapped offset
func _place() -> void:
	var cells := brush.cells_for(_shift_big())
	var kinds := MakerBrush.kinds(cells)
	var add: Array = []
	for i in kinds.size():
		if kinds[i] == MakerBrush.REST:
			continue
		var off := badd(cur_off, boff(i, snap))
		if _note_index(off) >= 0:
			say.emit("nothing placed: there is already a note at %s" % TkcBlock.off_text(off))
			return
		add.append(TkcBlock.note(off, kinds[i]))
	if add.is_empty():
		say.emit("nothing placed: the brush has no notes")
		return
	_apply(notes() + add, "place notes")


## a roll or a balloon dragged out from a to b
func _span(a: Vector2i, b: Vector2i) -> void:
	if TkcBlock.cmp(b, a) <= 0:
		say.emit("drag to the right to make it longer than nothing")
		return
	if _note_index(a) >= 0:
		say.emit("there is already a note at %s" % TkcBlock.off_text(a))
		return
	var d := bsub(b, a)
	var tool := _tool()
	var kind := TkcCheck.KIND_BALLOON if tool == "balloon" else (TkcCheck.KIND_ROLL_BIG if _shift_big() else TkcCheck.KIND_ROLL)
	var hits := 0
	if tool == "balloon":
		hits = maxi(1, int(round(_to_f(d) * HITS_PER_BEAT)))
	var n := TkcBlock.note(a, kind, b, hits)
	if not _apply(notes() + [n], "add " + tool):
		return
	if tool == "balloon":
		ask_hits.emit(a, hits, lane.get_center())


## every note within a..b selected
func _select(a: Vector2i, b: Vector2i) -> void:
	if TkcBlock.cmp(a, b) > 0:
		var t := a
		a = b
		b = t
	sel_a = a
	sel_b = b
	var n := _picked().size()
	if n == 0:
		clear_selection()
		say.emit("no notes in that range")
		return
	say.emit("%d note%s selected: Delete removes, Ctrl+C copies" % [n, "" if n == 1 else "s"])


func clear_selection() -> void:
	sel_a = Vector2i(-1, 1)
	sel_b = Vector2i(-1, 1)


func _has_sel() -> bool:
	return sel_a.x >= 0


## the notes starting in the selected range: their offsets
func _picked() -> Array:
	var out: Array = []
	if not _has_sel():
		return out
	for n in notes():
		if TkcBlock.cmp(n.off, sel_a) >= 0 and TkcBlock.cmp(n.off, sel_b) <= 0:
			out.append(n.off)
	return out


func _sel_set() -> Dictionary:
	var out := {}
	for o in _picked():
		out[o] = true
	return out


func _note_index(off: Vector2i) -> int:
	var ns := notes()
	for i in ns.size():
		if TkcBlock.cmp(ns[i].off, off) == 0:
			return i
	return -1


func _erase(i: int) -> void:
	var ns := notes().duplicate(true)
	var off: Vector2i = ns[i].off
	ns.remove_at(i)
	if _apply(ns, "remove a note"):
		say.emit("took the note at %s out of %s: every use loses it" % [TkcBlock.off_text(off), picked_name()])


## A balloon's hits typed
func set_hits(off: Vector2i, hits: int) -> void:
	var i := _note_index(off)
	if i < 0 or int(notes()[i].kind) != TkcCheck.KIND_BALLOON:
		say.emit("there is no balloon at %s" % TkcBlock.off_text(off))
		return
	var ns := notes().duplicate(true)
	ns[i].hits = maxi(hits, 1)
	if _apply(ns, "balloon hits"):
		say.emit("%d hits" % maxi(hits, 1))


func copy() -> void:
	var picked := _picked()
	if picked.is_empty():
		say.emit("nothing selected: Shift+drag over some notes")
		return
	var first: Vector2i = picked[0]
	for o in picked:
		if TkcBlock.cmp(o, first) < 0:
			first = o
	clip = []
	for n in notes():
		if not n.off in picked:
			continue
		var c := {"off": bsub(n.off, first), "kind": n.kind, "end_off": TkcBlock.ZERO, "hits": n.hits}
		if n.kind >= TkcCheck.KIND_ROLL:
			c.end_off = bsub(n.end_off, first)
		clip.append(c)
	say.emit("copied %d note%s: Ctrl+V pastes at the cursor" % [clip.size(), "" if clip.size() == 1 else "s"])


func paste() -> void:
	if clip.is_empty():
		say.emit("nothing to paste: select notes (Shift+drag) and Ctrl+C first")
		return
	if not cur_on:
		say.emit("point at where the first note should go, then Ctrl+V")
		return
	var add: Array = []
	for c in clip:
		var off := badd(cur_off, c.off)
		if _note_index(off) >= 0:
			say.emit("nothing pasted: there is already a note at %s" % TkcBlock.off_text(off))
			return
		var n := TkcBlock.note(off, c.kind, TkcBlock.ZERO, c.hits)
		if c.kind >= TkcCheck.KIND_ROLL:
			n.end_off = badd(cur_off, c.end_off)
		add.append(n)
	if not _apply(notes() + add, "paste notes"):
		return
	sel_a = add[0].off
	sel_b = add[add.size() - 1].off
	say.emit("pasted %d note%s" % [add.size(), "" if add.size() == 1 else "s"])


func delete_selection() -> void:
	var picked := _picked()
	if picked.is_empty():
		say.emit("nothing selected: Shift+drag over some notes")
		return
	var ns: Array = []
	for n in notes():
		if not n.off in picked:
			ns.append(n)
	if _apply(ns, "remove notes"):
		clear_selection()
		say.emit("removed %d note%s from %s: every use follows" % [picked.size(), "" if picked.size() == 1 else "s", picked_name()])


## The one door for every change: the model's set_pattern_notes, so all uses follow and one undo
## step is the whole change. A GLOBAL blueprint is brought into the chart first (same step).
## True when it was done; a refusal is said and nothing changes.
func _apply(ns: Array, what: String) -> bool:
	if pick.is_empty():
		return false
	ns = TkcBlock.sorted(ns)
	var why := TkcBlock.notes_why(ns)
	if why != "":
		say.emit("not %s: %s" % [what, why])
		return false
	var opening := str(pick.kind) == "global"
	var was_pick := pick.duplicate()
	var was_link := link.duplicate()
	if opening:
		edit.begin_group("edit a global blueprint")
		var r := bp.import_global(glob[int(pick.i)].doc)
		if r.why != "":
			edit.end_group()
			say.emit("not %s: %s" % [what, r.why])
			return false
		link = {"path": glob[int(pick.i)].path, "base": glob[int(pick.i)].doc, "name": r.name}
		pick = {"kind": "song", "i": -1, "name": r.name}
		say.emit("brought %s into the chart as %s (its .tkb is written when the chart is saved)" % [link.name, r.name])
	why = edit.set_pattern_notes(picked_name(), ns)
	if why != "":
		if opening:  # the import goes back with the edit it came for
			edit.end_group()
			pick = was_pick
			link = was_link
			queue_redraw()
		say.emit("not %s: %s" % [what, why])
		return false
	if opening:
		edit.end_group()
		shelves_changed.emit()
	queue_redraw()
	return true


# ---------- the file it came from ----------

## A GLOBAL blueprint edited here is written back to its .tkb when the chart is saved (not on every
## edit): the chart file and the blueprint file then change at one moment, and one undo puts the
## chart back with them still in step. "" when there is nothing to write, else why it failed.
func flush_globals() -> String:
	if link.is_empty():
		return ""
	var pname := str(link.get("name", ""))
	var p = doc.pattern_named(pname)
	if p == null:
		link = {}
		return ""
	var base: TkbDoc = (link.base as TkbDoc).clone()
	base.notes = (p.notes as Array).duplicate(true)
	var why := base.validate()
	if why != "":
		return "the blueprint %s was not written: %s" % [pname, why]
	var path := str(link.get("path", ""))
	why = TkbFile.save(base, path) if path != "" else TkbFile.store(base).why
	return "" if why == "" else "the blueprint %s was not written: %s" % [pname, why]


# ---------- playing it alone ----------

## Space: the pattern from its own 0 at the song's tempo at its first use (1:0's for an unused one)
func toggle_play() -> void:
	if playing:
		_stop()
		queue_redraw()
		return
	if pick.is_empty():
		return
	_ready_tempo()
	_t = 0.0
	_pos = 0.0
	_ei = 0
	_bi = 0
	_build_events()
	playing = true
	say.emit("playing %s alone: %s BPM, FROM %d:0" % [picked_name(), TkcDoc.fmt_decimal(_bpm), ref_pos().x])
	queue_redraw()


func _ready_tempo() -> void:
	var ref := ref_pos()
	_bpm = doc.bpm_at(ref)
	if _bpm <= 0.0:
		_bpm = doc.tempos[0].bpm
	_beat_s = 60.0 / _bpm


## the pattern alone is not heard in another mode
func stop_play() -> void:
	_stop()


func _stop() -> void:
	playing = false


## the hits of the pattern, in time order (a roll or balloon is not a hit)
func _build_events() -> void:
	_ev = []
	var ns: Array = []
	for n in notes():
		if n.kind < TkcCheck.KIND_ROLL:
			ns.append(n)
	for n in TkcBlock.sorted(ns):
		_ev.append({"b": _to_f(n.off), "kind": n.kind})
	_ev_rev = doc.revision


func playing_state() -> bool:
	return playing


func _process(delta: float) -> void:
	if not playing or pick.is_empty():
		return
	_t += delta
	_pos = _t / _beat_s
	if doc.revision != _ev_rev:  # an edit while it plays: the drums follow it
		_build_events()
		_ei = 0
	# a drum as each note is reached
	while _ei < _ev.size() and float(_ev[_ei].b) <= _pos + 1e-6:
		var kind: int = _ev[_ei].kind
		(_players[0] if kind == TkcCheck.KIND_DON or kind == TkcCheck.KIND_DON_BIG else _players[1]).play()
		_ei += 1
	while metro and float(_bi) <= _pos + 1e-6:
		(_clicks[0] if _bi % maxi(beats_per_bar(), 1) == 0 else _clicks[1]).play()
		_bi += 1
	if _pos > _end_beat() + 1.0:
		_stop()
		_pos = 0.0
		say.emit("%s: done" % picked_name())
	queue_redraw()


# ---------- the keys ----------

## The keys BLUEPRINT mode has of its own: true when it took the event. Undo, redo, save, the
## modes, METRO and the preview stay the screen's (one history, one frame).
func key(event: InputEventKey) -> bool:
	if not event.pressed or doc == null:
		return false
	var ctrl: bool = event.ctrl_pressed or event.meta_pressed
	set_meta("shift", event.shift_pressed)
	return _key_in(event, ctrl)


func _key_in(event: InputEventKey, ctrl: bool) -> bool:
	match event.keycode:
		KEY_SPACE:
			if not ctrl and not event.echo:
				toggle_play()
				return true
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8:
			if not ctrl:
				snap = TkcPos.SNAPS[event.keycode - KEY_1]
				queue_redraw()
				return true
		KEY_KP_1, KEY_KP_2, KEY_KP_3, KEY_KP_4, KEY_KP_5, KEY_KP_6, KEY_KP_7, KEY_KP_8:
			snap = TkcPos.SNAPS[event.keycode - KEY_KP_1]
			queue_redraw()
			return true
		KEY_R:
			if not ctrl and not event.echo:
				set_meta("tool", "brush" if _tool() == "roll" else "roll")
				say.emit("roll: drag from where it starts to where it ends (Shift: a big roll)" if _tool() == "roll" else "brush")
				queue_redraw()
				return true
		KEY_B:
			if not ctrl and not event.echo:
				set_meta("tool", "brush" if _tool() == "balloon" else "balloon")
				say.emit("balloon: drag from where it starts to where it ends" if _tool() == "balloon" else "brush")
				queue_redraw()
				return true
		KEY_DELETE, KEY_BACKSPACE:
			if not event.echo:
				delete_selection()
				return true
		KEY_C:
			if ctrl:
				copy()
				return true
		KEY_V:
			if ctrl:
				paste()
				return true
		KEY_ENTER, KEY_KP_ENTER:
			if not ctrl and not event.echo and cur_on:
				_place()
				return true
		KEY_ESCAPE:
			if not drag.is_empty():
				drag = {}
				queue_redraw()
				return true
			if _has_sel():
				clear_selection()
				say.emit("no notes selected")
				queue_redraw()
				return true
			if _tool() != "brush":
				set_meta("tool", "brush")
				queue_redraw()
				return true
	return false
