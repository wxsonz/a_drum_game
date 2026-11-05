class_name MakerScreen
extends Control
## The chart maker: open a chart, set its timing by ear, see it on the canvas of 8-bar rows, place
## notes with the pattern brush, play the song with a moving playhead, save.
##
##   open(song or null)      the chooser: the song's charts and "new chart", or "from an audio file"
##   begin(session)          straight into a chart (what a pick does; the probes use it)
##
## Frame: the top bar (MakerBar), the canvas (MakerCanvas, rows of 8 bars), the whole-song strip at
## the foot (MakerStrip), the side panel (MakerSide: the brush, the tool, the keys). Every change to
## the chart is a TkcEdit command (so Ctrl+Z / Ctrl+Y); the screen only reads the doc and tells the
## model what to do (MakerHand does the notes).
##
## Keys: Space play from the bar under the mouse / pause (Shift+Space: carry on from the pause)
## 1-8 snap (1/1 1/2 1/3 1/4 1/6 1/8 1/12 1/16) · wheel scrolls rows, Ctrl+wheel the snap
## T tap tempo, Enter applies it at 1:0 · M metronome · Left/Right nudge the offset 1 ms (Shift 10 ms)
## Shift+B set bar 1 at the playhead · Ctrl+Z / Ctrl+Y undo / redo · Ctrl+S save · Esc leave
## Up/Down/PageUp/PageDown/Home/End scroll the rows.
## The brush: click places it (Shift: every note big) · hold Q the radial (wheel: rings, P pins, Esc
## cancels) · / type a brush · F swaps don and ka · R then drag a roll (Shift: big) · B then drag a
## balloon (then type its hits) · right click deletes · Shift+drag selects, Delete removes, Ctrl+C
## and Ctrl+V copy and paste at the cursor · Alt+wheel (or - and =) the zoom of every row at once
## (1x .. 8x), Shift+wheel or a drag on a ruler pans all rows together; it follows the playhead.

signal done  ## leave the maker (main.gd shows the song list again)
signal saved(dir: String)  ## a chart was written into this song folder (the browser can look again)

const SIDE_W := 196.0
const NUDGE_REST := 0.5  ## s without a nudge, and the burst of nudges is one undo step
const CARD_LIFE := 4.5  ## s the tap card stays after the last tap
const TOAST_LIFE := 3.2
const SPEEDS := {25: 0.25, 50: 0.5, 75: 0.75, 100: 1.0}

var session: MakerSession
var mode := "none"  ## "choose", "edit" or "none"
var snap := 4
var hero := Color.WHITE
var audio: MakerAudio
var grid: MakerGrid
var tap := MakerTap.new()
var brush := MakerBrush.new()
var hand: MakerHand  ## the notes' commands, for the chart in hand
var radial: MakerRadial
var side: MakerSide
var chooser: MakerChooser
var bar: MakerBar
var canvas: MakerCanvas
var strip: MakerStrip
var dialog: MakerDialog
var field: LineEdit
var toasts: MakerLayer
var cost_us := 0  ## time in _process (all of it), for the frame-cost probe
var frames := 0

var _song = null  ## the song entry the chooser was opened for, or null
var _file_dialog: FileDialog
var _field_id := ""  ## the value being typed in `field`: "bpm", "offset" or "name"
var _seen_rev := -1
var _nudging := false
var _nudge_t := 0.0
var _toast := ""
var _toast_t := 0.0
var _saved_at := ""
var _save_err := false
var _follow_row := -1
var _shown_t := -1e9
var _clock_ms := 0
var _card_on := false
var _hits_at := TkcPos.NONE  ## the balloon whose hits are being typed


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	audio = MakerAudio.new()
	add_child(audio)
	audio.ended.connect(_on_ended)
	bar = MakerBar.new()
	bar.act.connect(_on_act)
	add_child(bar)
	canvas = MakerCanvas.new()
	canvas.seek.connect(_seek)
	canvas.snap_step.connect(func(d): _set_snap_index(TkcPos.SNAPS.find(snap) + d))
	canvas.zoom_step.connect(func(d, x): _set_zoom(canvas.zoom_i + d, x))
	canvas.place.connect(_on_place)
	canvas.span_done.connect(_on_span)
	canvas.erase.connect(_on_erase)
	canvas.selected.connect(_on_selected)
	canvas.brush = brush
	add_child(canvas)
	side = MakerSide.new()
	add_child(side)
	strip = MakerStrip.new()
	strip.seek.connect(_seek)
	add_child(strip)
	toasts = MakerLayer.new()
	toasts.painter = _paint_toast
	add_child(toasts)
	radial = MakerRadial.new()
	add_child(radial)
	field = LineEdit.new()
	field.visible = false
	field.add_theme_font_size_override("font_size", 18)
	field.add_theme_color_override("font_color", Palette.PRINT_INK)
	field.add_theme_color_override("caret_color", Palette.PRINT_INK)
	field.add_theme_color_override("selection_color", Color(Palette.PRINT_INK, 0.25))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Palette.PRINT_PAPER
	sb.set_content_margin_all(5)
	field.add_theme_stylebox_override("normal", sb)
	field.add_theme_stylebox_override("focus", sb)
	field.text_submitted.connect(_apply_field)
	field.focus_exited.connect(_close_field)
	add_child(field)
	chooser = MakerChooser.new()
	chooser.visible = false
	chooser.picked.connect(_on_pick)
	chooser.cancel.connect(func(): done.emit())
	add_child(chooser)
	dialog = MakerDialog.new()
	dialog.chosen.connect(_on_dialog)
	add_child(dialog)
	_file_dialog = FileDialog.new()
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.use_native_dialog = true
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.filters = PackedStringArray(["*.ogg, *.mp3 ; audio the game can play"])
	_file_dialog.file_selected.connect(_on_audio_file)
	add_child(_file_dialog)
	var vp := get_viewport()
	size = vp.get_visible_rect().size
	vp.size_changed.connect(func(): size = vp.get_visible_rect().size)
	resized.connect(_layout)
	visibility_changed.connect(_on_visibility)
	get_window().focus_exited.connect(func(): _close_radial(false))  # Q was let go in another window
	_layout()
	_show_parts()


func _on_visibility() -> void:
	if not visible and audio != null:
		audio.stop()
	set_process(visible)


# ---------- opening ----------

## The maker for a song entry of the browser (a chooser of its charts), or for none (a new chart
## from an audio file).
func open(song) -> void:
	_song = song if song is Dictionary else null
	visible = true
	if mode == "edit":
		_drop_session()
	mode = "choose"
	chooser.open(_song)
	_show_parts()


func _on_pick(id: String, file: String) -> void:
	match id:
		"audio":
			_file_dialog.popup_centered_ratio(0.7)
		"new":
			_start(MakerSession.new_for_song(_song))
		"chart":
			_start(MakerSession.open_chart(str(_song.dir), file))


func _on_audio_file(path: String) -> void:
	_start(MakerSession.new_from_audio(path))


func _start(r: Dictionary) -> void:
	if not r.ok:
		chooser.say(r.why)
		return
	begin(r.session)


## Work on a chart (a MakerSession).
func begin(s: MakerSession) -> void:
	_drop_session()
	session = s
	grid = MakerGrid.new(s.doc, s.stream.get_length())
	audio.setup(s.doc, grid, s.stream)
	snap = 4
	hero = MakerLook.hero(s.doc.level)
	hand = MakerHand.new(s.edit)
	canvas.hand = hand
	canvas.tool = "brush"
	canvas.snap = snap
	canvas.hero = hero
	canvas.setup(grid)
	strip.hero = hero
	strip.setup(grid)
	tap.clear()
	_follow_row = -1
	_shown_t = -1e9
	_saved_at = ""
	_save_err = false
	_seen_rev = -1
	mode = "edit"
	_show_parts()
	_layout()
	_changed()
	canvas.set_playhead(0.0)
	strip.set_playhead(0.0)
	strip.set_view(0.0, canvas.view_rows)
	if s.warning != "":
		_say(s.warning)


## what a chart in hand needs closing: the sound, and a new chart nobody saved leaves no folder
func _drop_session() -> void:
	if session == null:
		return
	audio.stop()
	_close_field()
	_close_radial(false)
	session.discard()
	session = null
	grid = null
	hand = null
	canvas.hand = null


func _leave() -> void:
	_drop_session()
	mode = "none"
	done.emit()


func _show_parts() -> void:
	var edit := mode == "edit"
	bar.visible = edit
	canvas.visible = edit
	strip.visible = edit
	side.visible = edit
	toasts.visible = edit
	chooser.visible = mode == "choose"
	queue_redraw()


func _layout() -> void:
	if bar == null:
		return
	var w := size.x
	var h := size.y
	bar.position = Vector2.ZERO
	bar.size = Vector2(w, MakerBar.H)
	strip.position = Vector2(0.0, h - MakerStrip.H)
	strip.size = Vector2(w, MakerStrip.H)
	canvas.position = Vector2(SIDE_W, MakerBar.H + 4.0)
	canvas.size = Vector2(w - SIDE_W, h - MakerBar.H - MakerStrip.H - 8.0)
	toasts.position = Vector2.ZERO
	toasts.size = size
	radial.position = Vector2.ZERO
	radial.size = size
	var pr := _panel_rect()
	side.position = pr.position
	side.size = pr.size
	chooser.position = Vector2.ZERO
	chooser.size = size
	dialog.position = Vector2.ZERO
	dialog.size = size
	if grid != null:
		strip.set_view(canvas.scroll, canvas.view_rows)
	queue_redraw()


func _panel_rect() -> Rect2:
	return Rect2(14.0, MakerBar.H + 14.0, SIDE_W - 28.0, maxf(size.y - MakerBar.H - MakerStrip.H - 28.0, 0.0))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Palette.PRINT_INK)
	var r := _panel_rect()
	if mode == "edit" and r.size.y > 40.0:  # the side panel: its card is the MakerSide over it
		var lean := minf(UI.SLANT * r.size.y, r.size.x * 0.3)  # the shared slant, but never more than the panel can take
		var pts := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), Vector2(r.end.x - lean, r.end.y), Vector2(r.position.x, r.end.y)])
		UI.fill(self, pts, Color(Palette.PRINT_PLATE, 0.6))
		UI.outline(self, pts, Color(Palette.PRINT_PAPER, 0.12), 1.0)


# ---------- every frame ----------

func _process(delta: float) -> void:
	if mode != "edit" or session == null:
		return
	var t0 := Time.get_ticks_usec()
	grid.sync()
	if session.doc.revision != _seen_rev:
		_changed()
	audio.update(delta)
	var t := audio.now()
	if audio.playing or t != _shown_t:
		_shown_t = t
		canvas.set_playhead(t)
		strip.set_playhead(t)
		if audio.playing:
			_follow(t)
		var ms := Time.get_ticks_msec()
		if ms - _clock_ms >= 33 or not audio.playing:
			_clock_ms = ms
			bar.set_clock(_time_text(t), _bar_text(t))
	if canvas.step(delta):
		strip.set_view(canvas.scroll, canvas.view_rows)
	_tick_timers(delta)
	cost_us += Time.get_ticks_usec() - t0
	frames += 1


func _tick_timers(delta: float) -> void:
	if _nudging:
		_nudge_t -= delta
		if _nudge_t <= 0.0:
			_end_nudge()
	if _toast != "":
		_toast_t -= delta
		if _toast_t <= 0.0:
			_toast = ""
			toasts.queue_redraw()
	if tap.count() > 0:
		var age := tap.since(Time.get_ticks_usec() / 1e6)
		if age > CARD_LIFE:
			tap.clear()
			_update_card()
			_update_info()
		elif age > CARD_LIFE - 1.0 or not _card_on:
			_update_card()


## the chart changed (an edit, an undo, a nudge): everything that is drawn from it
func _changed() -> void:
	_seen_rev = session.doc.revision
	hand.refresh_selection()
	canvas.refresh()
	_update_side()
	strip.refresh()
	strip.set_view(canvas.scroll, canvas.view_rows)
	_update_info()
	canvas.set_playhead(audio.now())
	strip.set_playhead(audio.now())


func _update_info() -> void:
	if session == null:
		return
	var d := session.doc
	var dirty := session.dirty()
	var st := "SAVED" if session.saved_once else "NEW CHART  ·  CTRL+S"
	var state := "clean"
	if _save_err:
		st = "NOT SAVED"
		state = "error"
	elif dirty:
		st = "UNSAVED  ·  CTRL+S"
		state = "dirty"
	elif _saved_at != "":
		st = "SAVED  " + _saved_at
	var extra := d.tempos.size() - 1
	bar.set_info({
		"title": d.title, "name": d.name, "kind": d.kind, "level": d.level, "hero": hero,
		"bpm": TkcDoc.fmt_decimal(d.tempos[0].bpm), "bpm_note": ("+%d" % extra) if extra > 0 else "",
		"offset_ms": "%s ms" % _offset_ms_text(d), "offset_smp": "%d smp" % d.offset,
		"snap": snap, "speed": audio.speed, "playing": audio.playing, "metro": audio.metronome,
		"tap_count": tap.count(), "save_text": st, "save_state": state,
	})


static func _offset_ms_text(d: TkcDoc) -> String:
	var s := "%.3f" % (float(d.offset) * 1000.0 / float(d.rate))
	return s.rstrip("0").rstrip(".") if s.contains(".") else s


static func _time_text(t: float) -> String:
	var a := absf(t)
	return "%s%d:%06.3f" % ["-" if t < 0.0 else "", int(a) / 60, fmod(a, 60.0)]


func _bar_text(t: float) -> String:
	var bb := grid.bar_beat_of_t(t)
	return "—" if bb.x == 0 else "%d:%d" % [bb.x, bb.y]


## the tap tempo card on the canvas
func _update_card() -> void:
	_card_on = tap.count() > 0
	if tap.count() == 0:
		canvas.card = {}
	else:
		var bpm := tap.bpm()
		var lines := ["%s BPM" % (TkcDoc.fmt_decimal(bpm) if bpm > 0.0 else "—"), "%d tap%s" % [tap.count(), "" if tap.count() == 1 else "s"]]
		if bpm > 0.0:
			lines.append("ENTER: set it at 1:0")
		else:
			lines.append("keep tapping on the beat (T)")
		canvas.card = {"lines": lines}
	canvas.layer.queue_redraw()


func _say(text: String) -> void:
	_toast = text
	_toast_t = TOAST_LIFE
	toasts.queue_redraw()


func _paint_toast(ci: MakerLayer) -> void:
	if _toast == "":
		return
	var w := minf(UI.tw(_toast, UI.SMALL + 1, UI.BOLD) + 44.0, size.x - 80.0)
	var r := Rect2((size.x - w) / 2.0 + SIDE_W / 2.0, size.y - MakerStrip.H - 54.0, w, 34.0)
	UI.fill(ci, UI.cut_panel_pts(r), Color(Palette.PRINT_PAPER, 0.97))
	UI.cut_text(ci, _toast, r.position.x + 22.0, r.position.y + 22.0, w - 44.0, UI.SMALL + 1, Palette.PRINT_INK, UI.BOLD)


## the view follows the playhead: when it moves into a row below the ones on screen (or the last
## of them), the rows scroll so it is at the second row from the top
func _follow(t: float) -> void:
	var at := grid.locate(t)
	canvas.reveal_col(at.y)  # zoomed in, the rows pan to keep the playhead on screen
	var r := int(at.x)
	if r == _follow_row:
		return
	_follow_row = r
	_reveal_row(r)


func _reveal_row(r: int) -> void:
	var first := canvas.scroll_target
	if float(r) < first or float(r) > first + float(canvas.view_rows) - 2.0:
		canvas.scroll_to_row(maxf(float(r) - 1.0, 0.0))


# ---------- playing ----------

func _toggle_play(from_rest := false) -> void:
	if audio.playing:
		audio.pause()
		canvas.set_playhead(audio.rest_t)
		strip.set_playhead(audio.rest_t)
		_update_info()
		return
	var t := audio.rest_t
	var bar_n := canvas.hover_bar()
	if bar_n > 0 and not from_rest:
		t = session.doc.time_of(Vector4i(bar_n, 0, 0, 1))
	audio.play_from(t)
	_follow_row = -1
	_follow(t)
	_update_info()


func _on_ended() -> void:
	canvas.set_playhead(audio.rest_t)
	strip.set_playhead(audio.rest_t)
	_update_info()


## a click on a ruler or the strip: the playhead goes there, and carries on playing if it was
func _seek(t: float) -> void:
	if mode != "edit":
		return
	t = clampf(t, 0.0, audio.length)
	if audio.playing:
		audio.play_from(t)
	else:
		audio.rest_t = t
	_follow_row = int(grid.locate(t).x)
	_reveal_row(_follow_row)
	canvas.reveal_col(grid.locate(t).y)
	canvas.set_playhead(t)
	strip.set_playhead(t)
	bar.set_clock(_time_text(t), _bar_text(t))


# ---------- the snap ----------

func _set_snap_index(i: int) -> void:
	i = clampi(i, 0, TkcPos.SNAPS.size() - 1)
	snap = TkcPos.SNAPS[i]
	canvas.set_snap(snap)
	_update_info()
	_update_side()


## the zoom: every row stretched along the time axis (MakerCanvas.ZOOMS), about screen x
func _set_zoom(i: int, anchor_x := -1.0) -> void:
	if anchor_x < 0.0:
		anchor_x = canvas.get_local_mouse_position().x
	if canvas.set_zoom(i, anchor_x):
		_say("zoom %s" % canvas.zoom_text() + ("" if canvas.zoom_i == 0 else ": the rows pan together (Shift+wheel, or drag a ruler)"))
		_update_side()


# ---------- commands on the chart ----------

## runs a TkcEdit command; its refusal is shown. True when it was done.
func _cmd(why: String) -> bool:
	if why != "":
		_say(why)
		return false
	return true


func _end_nudge() -> void:
	if _nudging:
		_nudging = false
		session.edit.end_group()


func _nudge(ms: int) -> void:
	var d := session.doc
	var samples := int(round(float(ms) * float(d.rate) / 1000.0))
	if not _nudging:
		session.edit.begin_group("nudge offset")
		_nudging = true
	_nudge_t = NUDGE_REST
	_cmd(session.edit.set_header("offset", d.offset + samples))


func _set_bar_one() -> void:
	_end_nudge()
	var t := audio.now()
	var v := int(round(t * float(session.doc.rate)))
	if _cmd(session.edit.set_header("offset", v)):
		_say("bar 1 is at %s now" % _time_text(t))


func _apply_tap() -> void:
	var bpm := tap.bpm()
	if bpm <= 0.0:
		_say("tap at least twice (T) to get a tempo")
		return
	_end_nudge()
	if _cmd(session.edit.set_tempo(TkcPos.START, TkcDoc.norm_decimal(bpm))):
		_say("tempo %s BPM from bar 1" % TkcDoc.fmt_decimal(bpm))
		tap.clear()
		_update_card()


func _undo() -> void:
	_end_nudge()
	_close_field()
	var step := session.edit.undo_name()
	if _cmd(session.edit.undo()):
		_say("undo: %s" % step)


func _redo() -> void:
	_end_nudge()
	_close_field()
	var step := session.edit.redo_name()
	if _cmd(session.edit.redo()):
		_say("redo: %s" % step)


func save() -> bool:
	_end_nudge()
	var why := session.save()
	if why != "":
		_save_err = true
		_say("not saved: " + why)
		_update_info()
		return false
	_save_err = false
	_saved_at = Time.get_time_string_from_system().substr(0, 5)
	_say("saved %s" % session.path.get_file())
	saved.emit(session.dir)
	_update_info()
	return true

# ---------- the brush and the tools ----------

func _update_side() -> void:
	if side == null or session == null:
		return
	side.info = {
		"cells": brush.cells, "big": brush.cells_for(true), "snap": snap, "tool": canvas.tool,
		"zoom_i": canvas.zoom_i, "zoom_text": canvas.zoom_text(), "picked": hand.picked.size(), "clip": hand.clip.size(), "hero": hero,
	}
	side.refresh()


## a left click with the brush
func _on_place(pos: Vector4i, big: bool) -> void:
	if session == null:
		return
	_end_nudge()
	var cells := brush.cells_for(big)
	var laid := hand.laid(pos, snap, cells)
	if _cmd(hand.place(pos, snap, cells)) and not laid.is_empty():
		canvas.reveal_pos(laid[laid.size() - 1].pos)  # zoomed in, the end of the pattern may be off screen


## a roll or balloon dragged out
func _on_span(tool: String, a: Vector4i, b: Vector4i, big: bool) -> void:
	if session == null:
		return
	_end_nudge()
	match tool:
		"roll":
			if _cmd(hand.add_roll(a, b, big)):
				_set_tool("brush")
				canvas.reveal_pos(b)
		"balloon":
			session.edit.begin_group("add balloon")
			if hand.span_why(a, b) != "":
				session.edit.end_group()
				_cmd(hand.span_why(a, b))
				return
			var hits := hand.default_hits(a, b)
			if _cmd(hand.add_balloon(a, b, hits)):
				_set_tool("brush")
				_hits_at = a
				_begin_field("hits")
				_say("balloon of %d hits: type its hits and Enter (Esc keeps %d)" % [hits, hits])
			else:
				session.edit.end_group()


## a right click on a note
func _on_erase(note: Dictionary) -> void:
	if session == null:
		return
	_end_nudge()
	_cmd(hand.erase(note))


## a range dragged with Shift
func _on_selected(a: Vector4i, b: Vector4i) -> void:
	if session == null:
		return
	var n := hand.select(a, b)
	if n == 0:
		hand.clear_selection()
		_say("no notes in that range")
	else:
		_say("%d note%s selected: Delete removes, Ctrl+C copies" % [n, "" if n == 1 else "s"])
	_update_side()
	canvas.layer.queue_redraw()


func _set_tool(t: String) -> void:
	canvas.tool = t
	canvas.cancel_drag()
	canvas.layer.queue_redraw()
	_update_side()


## R and B: pick the tool, or put it down again (back to the brush)
func _toggle_tool(t: String) -> void:
	_set_tool("brush" if canvas.tool == t else t)
	if canvas.tool == "roll":
		_say("roll: drag from where it starts to where it ends (Shift: a big roll)")
	elif canvas.tool == "balloon":
		_say("balloon: drag from where it starts to where it ends")


func _swap_brush() -> void:
	brush.swap()
	_update_side()
	canvas.layer.queue_redraw()


func _brush_changed() -> void:
	_update_side()
	canvas.layer.queue_redraw()


func _delete_selection() -> void:
	_end_nudge()
	if _cmd(hand.delete_selection()):
		_update_side()


func _copy() -> void:
	if _cmd(hand.copy()):
		_say("copied %d note%s: Ctrl+V pastes at the cursor" % [hand.clip.size(), "" if hand.clip.size() == 1 else "s"])
		_update_side()


func _paste() -> void:
	if hand.clip.is_empty():
		_say("nothing to paste: select notes (Shift+drag) and Ctrl+C first")
		return
	if canvas.cur_row < 0:
		_say("point at where the first note should go, then Ctrl+V")
		return
	_end_nudge()
	if _cmd(hand.paste(canvas.cur_pos)):
		canvas.reveal_pos(hand.picked[hand.picked.size() - 1])
		_update_side()


# ---------- the radial ----------

func _open_radial() -> void:
	if radial.visible or session == null:
		return
	_end_nudge()
	canvas.cancel_drag()
	radial.size = size
	radial.open(get_local_mouse_position(), brush.cells, hero)
	canvas.ghost_on = false
	canvas.layer.queue_redraw()


## Q let go (`take`: the slice flicked toward is the brush) or the radial cancelled
func _close_radial(take: bool) -> void:
	if radial == null or not radial.visible:
		return
	var cells := radial.pick() if take else ""
	radial.close()
	canvas.ghost_on = true
	if cells != "":
		brush.set_cells(cells)
		_update_side()
	if canvas.grid != null:
		canvas._update_cursor(canvas.get_local_mouse_position())
	canvas.layer.queue_redraw()


## P while the radial is open: the brush in hand goes on the pin slice under the mouse
func _pin_here() -> void:
	var why := radial.pin_here(brush.cells)
	_say("pinned %s" % brush.cells if why == "" else why)


# ---------- typing a value ----------

func _begin_field(id: String) -> void:
	var r := bar.rect_of(id)
	var d := session.doc
	match id:
		"bpm":
			field.text = TkcDoc.fmt_decimal(d.tempos[0].bpm)
		"offset":
			field.text = _offset_ms_text(d)
		"name":
			field.text = d.name
		"brush":  # over the brush's card in the side panel
			field.text = brush.cells
			r = Rect2(_panel_rect().position + Vector2(0.0, 28.0) - bar.position, Vector2(SIDE_W - 40.0, 0.0))
		"hits":  # beside the end of the balloon
			var xy := canvas.xy_of(canvas.hand.edit.note_at(_hits_at).end)
			field.text = str(canvas.hand.edit.note_at(_hits_at).hits)
			if is_nan(xy.x):
				xy = Vector2(canvas.size.x * 0.5, canvas.size.y * 0.5)
			r = Rect2(canvas.position + xy + Vector2(14.0, -14.0) - bar.position, Vector2(60.0, 0.0))
	if r.size == Vector2.ZERO and not id in ["brush", "hits"]:
		return
	_field_id = id
	field.position = bar.position + r.position + Vector2(-6.0, -8.0)
	field.size = Vector2(maxf(r.size.x + 40.0, 110.0), 34.0)
	field.placeholder_text = "d k D K .  (. = rest)" if id == "brush" else ""
	field.visible = true
	field.grab_focus()
	field.select_all()


func _close_field() -> void:
	var id := _field_id
	_field_id = ""  # first: hiding the field loses its focus, which comes back here
	if field != null and field.visible:
		field.visible = false
	if id == "hits" and session != null:
		session.edit.end_group()  # the balloon and its hits are one step


func _apply_field(text: String) -> void:
	var id := _field_id
	if id == "hits" and session != null:  # inside the step the balloon opened
		if text.strip_edges().is_valid_int() and text.strip_edges().to_int() >= 1:
			_cmd(hand.set_hits(_hits_at, text.strip_edges().to_int()))
		else:
			_say("hits are a whole number, 1 or more")
	_close_field()
	if session == null or id == "" or id == "hits":
		return
	_end_nudge()
	var d := session.doc
	match id:
		"brush":
			if brush.set_cells(text) != "":
				_say(MakerBrush.parse(text).why)
			else:
				_brush_changed()
		"bpm":
			if not text.is_valid_float():
				_say("a tempo is a number")
				return
			_cmd(session.edit.set_tempo(TkcPos.START, TkcDoc.norm_decimal(text.to_float())))
		"offset":
			if not text.is_valid_float():
				_say("an offset is a number of milliseconds")
				return
			_cmd(session.edit.set_header("offset", int(round(text.to_float() * float(d.rate) / 1000.0))))
		"name":
			_cmd(session.edit.set_header("name", text.strip_edges()))


# ---------- the bar's controls ----------

func _on_act(id: String, arg: int) -> void:
	if session == null:
		return
	match id:
		"play":
			_toggle_play()
		"speed":
			audio.set_speed(SPEEDS.get(arg, 1.0))
			_update_info()
		"snap":
			_set_snap_index(TkcPos.SNAPS.find(arg))
		"metro":
			audio.set_metronome(not audio.metronome)
			_update_info()
		"tap":
			_tap()
		"bar1":
			_set_bar_one()
		"save":
			save()
		"bpm", "offset", "name":
			_begin_field(id)
		"kind":
			_end_nudge()
			var i := TkcDoc.KINDS.find(session.doc.kind)
			_cmd(session.edit.set_header("kind", TkcDoc.KINDS[posmod(i + arg, TkcDoc.KINDS.size())]))
		"level":
			_end_nudge()
			var lv := clampi(session.doc.level + arg, 1, 20)
			if lv != session.doc.level:
				_cmd(session.edit.set_header("level", lv))
	if id in ["kind", "level"]:
		hero = MakerLook.hero(session.doc.level)
		canvas.set_hero(hero)
		strip.hero = hero
		strip.layer.queue_redraw()
		_update_info()


func _tap() -> void:
	tap.tap(Time.get_ticks_usec() / 1e6)
	_update_card()
	_update_info()


# ---------- the keys ----------

func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey:
		return
	if not event.pressed:  # what happens when a key is let go: Q takes the radial's slice
		if event.keycode == KEY_Q and mode == "edit":
			_close_radial(true)
		elif event.keycode == KEY_SHIFT:
			canvas.set_shift(false)
		return
	if event.keycode == KEY_SHIFT:
		canvas.set_shift(true)  # the ghost goes big while it is held
		return
	if dialog.visible:
		dialog.key(event)
		accept_event()
		return
	if mode == "choose":
		if chooser.key(event):
			accept_event()
		return
	if mode != "edit" or session == null:
		return
	if _field_id != "":
		if event.keycode == KEY_ESCAPE:
			_close_field()
			accept_event()
		return
	var ctrl: bool = event.ctrl_pressed or event.meta_pressed
	var used := true
	if radial.visible:  # while the radial is open it has the keys
		match event.keycode:
			KEY_ESCAPE:
				_close_radial(false)
			KEY_P:
				_pin_here()
		accept_event()
		return
	match event.keycode:
		KEY_ESCAPE:
			_escape()
		KEY_SPACE:
			if not event.echo:
				_toggle_play(event.shift_pressed)
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8:
			if not ctrl:
				_set_snap_index(event.keycode - KEY_1)
			else:
				used = false
		KEY_KP_1, KEY_KP_2, KEY_KP_3, KEY_KP_4, KEY_KP_5, KEY_KP_6, KEY_KP_7, KEY_KP_8:
			_set_snap_index(event.keycode - KEY_KP_1)
		KEY_T:
			if not event.echo and not ctrl:
				_tap()
		KEY_ENTER, KEY_KP_ENTER:
			if not event.echo:
				_apply_tap()
		KEY_M:
			if not event.echo and not ctrl:
				audio.set_metronome(not audio.metronome)
				_update_info()
		KEY_B:
			if not event.echo and not ctrl:
				if event.shift_pressed:
					_set_bar_one()
				else:
					_toggle_tool("balloon")
		KEY_R:
			if not event.echo and not ctrl:
				_toggle_tool("roll")
			else:
				used = false
		KEY_Q:
			if not event.echo and not ctrl:
				_open_radial()
			else:
				used = false
		KEY_F:
			if not event.echo and not ctrl:
				_swap_brush()
			else:
				used = false
		KEY_SLASH:
			if not event.echo and not ctrl:
				_begin_field("brush")
		KEY_DELETE, KEY_BACKSPACE:
			if not event.echo:
				_delete_selection()
		KEY_C:
			if ctrl:
				_copy()
			else:
				used = false
		KEY_V:
			if ctrl:
				_paste()
			else:
				used = false
		KEY_MINUS, KEY_KP_SUBTRACT:
			_set_zoom(canvas.zoom_i - 1)
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
			_set_zoom(canvas.zoom_i + 1)
		KEY_LEFT:
			_nudge(-10 if event.shift_pressed else -1)
		KEY_RIGHT:
			_nudge(10 if event.shift_pressed else 1)
		KEY_UP:
			canvas.scroll_to_row(canvas.scroll_target - 1.0)
		KEY_DOWN:
			canvas.scroll_to_row(canvas.scroll_target + 1.0)
		KEY_PAGEUP:
			canvas.scroll_to_row(canvas.scroll_target - float(canvas.view_rows - 1))
		KEY_PAGEDOWN:
			canvas.scroll_to_row(canvas.scroll_target + float(canvas.view_rows - 1))
		KEY_HOME:
			canvas.scroll_to_row(0.0)
		KEY_END:
			canvas.scroll_to_row(float(grid.nrows - 1))
		KEY_Z:
			if ctrl and event.shift_pressed:
				_redo()
			elif ctrl:
				_undo()
			else:
				used = false
		KEY_Y:
			if ctrl:
				_redo()
			else:
				used = false
		KEY_S:
			if ctrl:
				save()
			else:
				used = false
		_:
			used = false
	if used:
		accept_event()


# ---------- leaving ----------

## Esc puts down what is in hand, one thing at a time: a drag, the tool, the selection; then it leaves
func _escape() -> void:
	if not canvas.drag.is_empty():
		canvas.cancel_drag()
	elif canvas.tool != "brush":
		_set_tool("brush")
	elif hand.has_selection():
		hand.clear_selection()
		_update_side()
		canvas.layer.queue_redraw()
	else:
		_try_leave()


func _try_leave() -> void:
	if session != null and session.dirty():
		dialog.ask("Unsaved changes", ["“%s” has changes that are not saved." % session.doc.name],
				[["save", "SAVE  (S)", KEY_S], ["discard", "DISCARD  (D)", KEY_D], ["keep", "KEEP EDITING  (ESC)", KEY_ESCAPE]], hero)
		return
	_leave()


func _on_dialog(id: String) -> void:
	match id:
		"save":
			if save():
				_leave()
		"discard":
			_leave()
