class_name MakerPreview
extends Control
## The chart in hand in the real lane: a strip across the maker that draws the game's own lane at one
## moment of the chart. Not a look-alike — it is scripts/player.gd, the same core run and the same
## drawing a play uses (skins, scroll, speeds, the go-go look), fed the chart the maker holds.
##
## The moment: the music's time while the song plays (in sync with the playhead), and while it is
## stopped the place under the cursor — the snapped position in the rows, so the strip says what the
## note you are placing will look like where you are placing it. (It follows the mouse rather than a
## click: the mouse is already the maker's cursor, and a click belongs to the brush, the selection and
## the seek.)
##
## What a moment costs: a run. The doc's bytes go straight into the core (no copy of the chart on
## disk: Player.preview_chart), a run starts at the moment's bar, and the preview ticks it up to the
## moment the way the game ticks (250 a second). Edits and moves are debounced (DEBOUNCE), and the
## catch-up is spread over frames (PUMP_US a frame), so dragging a note never waits for a run.
## One run is alive at a time: Player.start stops the old one first, and the core frees the earlier
## block (B1).
##
## Autoplay is on: the preview is the chart being played, so a note is judged (and taken off the lane)
## as it reaches the judge mark, exactly as a run looks — the judgement pops and the combo too.
##
## The strip is a slice of a 1280x720 game screen (TOP .. TOP + BAND: the lane and 15 px around it),
## so the geometry, the lane's width and the notes are the game's own, only cropped and scaled to the
## strip's width. The viewport is only as tall as that slice (the player is moved up under it), so the
## lane costs a strip of pixels a frame, not a screen.

const VIEW := Vector2(1280.0, 720.0)  ## the screen the game draws its lane on
const TOP := 175.0  ## the slice the strip shows: LANE_Y 260 +- 85
const BAND := 170.0  ## (the lane +-65, its shadows +-91, the drum +-56 and its ring +-72, a burst +-81)
const DEBOUNCE := 0.18  ## s of quiet after an edit or a move before a run is built again
const TICK := 0.008  ## s of chart time a catching-up tick covers: the game ticks 250 a second
const PUMP_US := 2500  ## us of ticking a single frame may spend; the rest catches up next frame
const SEEK_S := 1.5  ## s the song's time may jump before the run is built again (a seek)

var session: MakerSession
var grid: MakerGrid
var player: Player
var vp: SubViewport
var shown := true  ## the screen's V: the strip is in the frame
var why := ""  ## nothing to show, and why (a chart the core would not take, yet)
var cost_us := 0  ## the last build: us (the frame-cost measurement)
var pump_us := 0  ## the last frame's catching-up ticks: us
var builds := 0  ## runs built since open() (the debounce's evidence)
var ticks := 0  ## ticks the last build had to catch up with

var _t := 0.0  ## the moment asked for (audio seconds, as the playhead counts)
var _want := -1.0  ## the moment the run in hand was built for
var _playing := false
var _rev := -1  ## the doc revision the run was built from
var _at := 0.0  ## the second the core is at
var _built := false
var _dirty := true
var _quiet := 0.0


## The strip's height on a screen `w` wide: the band, scaled as the drawing is (up to 1.6x).
func height_at(w: float) -> float:
	return BAND * scale_at(w)


func scale_at(w: float) -> float:
	return clampf(w / VIEW.x, 0.5, 1.6)


# ---------- the chart in hand ----------

## A session began: the player node, its skin and its viewport are built once and reused; the first
## run is built on the next frame (see _process), with the moment the screen asks for.
func open(s: MakerSession, g: MakerGrid) -> void:
	close()
	session = s
	grid = g
	vp = SubViewport.new()
	vp.size = Vector2i(int(VIEW.x), int(BAND))
	vp.disable_3d = true
	vp.gui_disable_input = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	player = Player.new()
	player.preview = true
	player.autoplay = true
	player.position = Vector2(0.0, -TOP)  # the lane's place on the game's screen, in a strip of it
	vp.add_child(player)
	player.set_skin(TaikoSkin.open_mixed(Settings.get_v("skin"), Settings.get_v("skin_parts")))
	_rev = -1
	_built = false
	_dirty = true
	_quiet = DEBOUNCE
	why = ""
	queue_redraw()


## The session is over (another chart, or the maker left): its run and the lane node go.
func close() -> void:
	if player != null:
		player.stop()
		player.run = null
		player.results = null
	if vp != null:
		vp.queue_free()
	vp = null
	player = null
	session = null
	grid = null
	_built = false
	_dirty = true
	why = ""
	queue_redraw()


## The maker's moment: the chart time to show (audio seconds) and whether the song is playing.
## Called once a frame by the screen; the run is built and ticked off the frame (see _process).
func moment(t: float, playing: bool) -> void:
	_t = maxf(0.0, t)
	_playing = playing


# ---------- the run ----------

func _process(delta: float) -> void:
	if player == null or session == null or not visible:
		return
	var rev: int = session.doc.revision
	if rev != _rev:  # an edit: the run in hand is of an older chart
		_rev = rev
		_dirty = true
		_quiet = 0.0
	if _dirty:
		_quiet += delta
		if _quiet >= DEBOUNCE:
			_dirty = false
			_build()
	elif not _playing:
		if absf(_t - _want) > 1e-4:  # the cursor (or the playhead) moved: another moment, another run
			_dirty = true
			_quiet = 0.0
	elif _at < _t - SEEK_S or _at > _t + 0.05:  # the song jumped (a seek, a long stall)
		_dirty = true
		_quiet = 0.0
	if _built:
		_follow()
	queue_redraw()


## Build the run for the moment: the chart's bytes into the core, a run from the moment's bar, then
## its first tick — which says where the core starts it (the lead before the bar is the core's).
func _build() -> void:
	_built = false
	why = ""
	if session == null or session.doc == null or player == null:
		return
	var bad := session.doc.validate()
	if bad != "":  # half an edit: say so, keep the lane as it was
		why = "the chart cannot be played as it is: " + bad
		queue_redraw()
		return
	var t0 := Time.get_ticks_usec()
	var d := session.doc
	player.preview_chart = TkcWrite.bytes(d)
	player.autoplay = true
	var bar := clampi(_bar_of(_t), 1, TkcPos.BAR_CAP - 1)
	player.setup({"dir": session.dir, "title": d.title}, {}, "tkc:" + str(d.id), session.stream,
		{"ok": true, "id": d.id, "name": d.name, "level": d.level, "kind": d.kind,
			"offset": d.offset, "rate": d.rate})
	player.start({"from": bar, "to": 0, "speed": 1.0, "lead": 0.0})
	if player.run == null or player.core == null:
		why = "the core would not open the chart"
		queue_redraw()
		return
	player.preview_step(_t)
	_at = player.preview_start_s()
	player.preview_step(_at)
	_built = true
	_want = _t
	builds += 1
	ticks = 0
	cost_us = Time.get_ticks_usec() - t0
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	queue_redraw()


## Tick the run up to the moment, a few microseconds' worth a frame: the lane slides the last bars
## before the moment instead of the frame waiting for them. The song's own ticks are one a frame.
func _follow() -> void:
	if _at >= _t - 1e-4:
		pump_us = 0
		if _playing:
			vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		return
	var t0 := Time.get_ticks_usec()
	while _at < _t - 1e-4 and Time.get_ticks_usec() - t0 < PUMP_US:
		_at = minf(_t, _at + TICK)
		player.preview_step(_at)
		ticks += 1
	pump_us = Time.get_ticks_usec() - t0
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if _playing or _at < _t - 1e-4 else SubViewport.UPDATE_ONCE


func _bar_of(t: float) -> int:
	if grid == null:
		return 1
	return maxi(1, grid.bar_beat_of_t(t).x)


# ---------- the strip ----------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Palette.PRINT_INK)
	if vp == null:
		queue_redraw()  # its texture is there on the next frame
		return
	var tex := vp.get_texture()
	if tex != null:
		draw_texture_rect(tex, Rect2(Vector2.ZERO, size), false)
	draw_rect(Rect2(Vector2.ZERO, size), Color(Palette.PRINT_PAPER, 0.16), false, 1.0)
	if why != "":
		draw_rect(Rect2(Vector2.ZERO, size), Color(Palette.PRINT_INK, 0.72))
		var f := ThemeDB.fallback_font
		draw_string(f, Vector2(18.0, size.y * 0.5 + 6.0), why, HORIZONTAL_ALIGNMENT_LEFT,
			size.x - 36.0, 17, Palette.PRINT_GREY)
