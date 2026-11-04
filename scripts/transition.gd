class_name Transition
extends CanvasLayer
## A striped swipe from one page to the next, A to B and nothing in between. swipe() takes a picture of
## the screen, makes the switch (the callable hides A and shows B, which carries on live underneath), and
## the picture is wiped away by diagonal stripes sweeping right to left, each band leaving a coloured
## edge. It eases out (quick at first, then slowing) and takes DURATION, 0.3 s at most. Keys and the
## mouse go straight through to the new page; a run started under it gets LEAD extra lead-in.

const DURATION := 0.3  ## s, start to finish, the last stripe included
const LEAD := DURATION  ## s a run started under a swipe gets added to its lead-in
const SLANT := 0.42  ## how far the stripes lean: px across per px down
const EDGE := 54.0  ## px, the coloured edge each stripe leaves
## the stripes, top to bottom: [share of the height, how late it sets off (share of DURATION), which colour]
const STRIPES := [[3.0, 0.00, 0], [0.7, 0.10, 2], [1.6, 0.05, 1], [0.5, 0.20, 3], [3.4, 0.08, 0], [0.7, 0.00, 2], [1.8, 0.16, 1], [0.5, 0.06, 3], [2.8, 0.13, 0]]
const MAX_LATE := 0.2

var view := Control.new()
var _shot: ImageTexture
var _t := 1.0  ## 0..1
var _len := DURATION
var _tint := Color.WHITE


func _ready() -> void:
	layer = 40
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.draw.connect(_paint)
	view.visible = false
	add_child(view)
	set_process(false)
	_len = float(Settings.args.get("transition-time", DURATION))  # --transition-time S: tests slow it down to look at it


func running() -> bool:
	return view.visible


## `swap` switches the pages; tint is the colour of the stripe edge's accent (a cover's colour)
func swipe(swap: Callable, tint := Color.WHITE) -> void:
	var img := get_viewport().get_texture().get_image()
	swap.call()
	if img == null or img.is_empty() or Settings.args.has("no-swipe"):
		return
	_shot = ImageTexture.create_from_image(img)
	_tint = tint if tint != Color.WHITE else Palette.accent
	_t = 0.0
	view.size = view.get_viewport_rect().size
	view.visible = true
	view.queue_redraw()
	set_process(true)


func _process(delta: float) -> void:
	_t += minf(delta, 1.0 / 30.0) / _len
	if _t >= 1.0:
		set_process(false)
		view.visible = false
		_shot = null
		return
	view.queue_redraw()


func _paint() -> void:
	var W := view.size.x
	var H := view.size.y
	var cols := [Palette.bg.darkened(0.45), Palette.plate_on, Palette.accent, _tint]
	var total := 0.0
	for s in STRIPES:
		total += s[0]
	var lean := H * SLANT
	var y := 0.0
	for s in STRIPES:
		var y1: float = y + s[0] / total * H
		var p := clampf((_t - s[1]) / (1.0 - MAX_LATE), 0.0, 1.0)
		p = 1.0 - pow(1.0 - p, 3.0)  # quick off the mark, then it slows
		# where the edge is at the bottom of the screen: from past the right side to past the left, edge included
		var e: float = lerpf(W + 4.0, -lean - EDGE - 4.0, p)
		var top: float = e + (H - y) * SLANT
		var bot: float = e + (H - y1) * SLANT
		# the old page, still there to the left of the edge
		var a := PackedVector2Array([Vector2(0, y), Vector2(clampf(top, 0.0, W), y), Vector2(clampf(bot, 0.0, W), y1), Vector2(0, y1)])
		if UI.area(a) > 1.0:
			var uv := PackedVector2Array()
			for q in a:
				uv.append(Vector2(q.x / W, q.y / H))
			view.draw_polygon(a, PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE]), uv, _shot)
		# the coloured edge, over the new page
		var l0: float = clampf(top, 0.0, W)
		var l1: float = clampf(bot, 0.0, W)
		var r0: float = clampf(top + EDGE, 0.0, W)
		var r1: float = clampf(bot + EDGE, 0.0, W)
		var b := PackedVector2Array([Vector2(l0, y), Vector2(r0, y), Vector2(r1, y1), Vector2(l1, y1)])
		if UI.area(b) > 1.0 and p < 1.0:
			view.draw_colored_polygon(b, cols[s[2]])
			if top >= 0.0 and top <= W:
				view.draw_line(Vector2(top, y), Vector2(bot, y1), Color(Palette.paper, 0.8), 2.0, true)
		y = y1
