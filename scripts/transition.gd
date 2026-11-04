class_name Transition
extends CanvasLayer
## A striped wipe from one page to the next, A to B and nothing in between. swipe() / pull() take a picture of
## the screen, make the switch (the callable hides A and shows B, which carries on live underneath), and
## the picture is wiped away by a diagonal stripe, which leaves a coloured edge of printed halftone dots
## (solid at the front, dots shrinking behind it). It eases out (quick at first, then slowing) and takes DURATION, 0.3 s at most. Keys and the
## mouse go straight through to the new page; a run started under it gets LEAD extra lead-in.
## The edge moves the way you are going: sideways for the play flow (swipe: right to left going on, left to
## right coming back), vertically for the tool pages (pull: down from the top, up from the bottom). The
## picture is always drawn as the right-to-left wipe in a box, and that box is turned onto the screen.

const DURATION := 0.3  ## s, start to finish, the last stripe included (the default of the "Page swipe" setting)
const SLANT := 0.42  ## how far the stripes lean: px across per px down
const EDGE := 380.0  ## px, the edge each stripe leaves: a black band, a white band, then comic-panel dots
const BLACK := 46.0  ## px, the black band at the front
const WHITE := 30.0  ## px, the white band behind it
const CORE := BLACK + WHITE
const DOT := 30.0  ## px between dots; they shrink away from the bands, like a printed comic screen
## the stripes, top to bottom: [share of the height, how late it sets off (share of DURATION), which colour]
const STRIPES := [[1.0, 0.0, 3]]  ## one big stripe, the whole height: [share of the height, how late it sets off, colour index]
const MAX_LATE := 0.0

var view := Control.new()
var _shot: ImageTexture
var _t := 1.0  ## 0..1
var _len := DURATION
var _dot_tex: ImageTexture  ## a white disc, drawn tinted: cheaper than tessellating a circle per dot
var _palette: Array = [[Color.WHITE, 1.0]]  ## [[colour, share]]: the dots' colours, each as common as its share
var _turn := Transform2D.IDENTITY  ## the wipe's own box (right to left) -> the screen
var _box := Vector2.ZERO  ## the size of that box: the screen, or the screen on its side


func _ready() -> void:
	layer = 40
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.draw.connect(_paint)
	view.visible = false
	add_child(view)
	set_process(false)
	var im := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for yy in 32:
		for xx in 32:
			var d := Vector2(xx + 0.5 - 16.0, yy + 0.5 - 16.0).length()
			im.set_pixel(xx, yy, Color(1, 1, 1, clampf(16.0 - d, 0.0, 1.0)))
	_dot_tex = ImageTexture.create_from_image(im)


## s the swipe takes (the setting; --transition-time S overrides it, for looking at it slowly)
func length() -> float:
	return float(Settings.args.get("transition-time", float(Settings.get_v("swipe_ms")) / 1000.0))


func running() -> bool:
	return view.visible


## The play flow: `swap` switches the pages; colors is what the dots are made of, [[colour, share], ...] (a
## cover's palette). Going on, the edge moves right to left; `back` (leaving a page the same way) turns it round.
func swipe(swap: Callable, colors: Array = [], back := false) -> void:
	_go(swap, colors, Vector2.RIGHT if back else Vector2.LEFT)


## The tool pages: dir is the way the edge moves. Vector2.DOWN pulls the new page down from the top (and
## closing it pushes it back up: Vector2.UP); from the bottom a page rises (UP) and sinks back (DOWN).
func pull(swap: Callable, colors: Array, dir: Vector2) -> void:
	_go(swap, colors, dir)


func _go(swap: Callable, colors: Array, dir: Vector2) -> void:
	if view.visible:  # a swipe is still running (a song cut short while the last one plays): just switch
		swap.call()  # the pages under it; the swipe on screen carries on and uncovers the new one. A fresh
		return  # picture now would hold that swipe's own stripe, or come out black.
	if length() <= 0.0 or Settings.args.has("no-swipe"):
		swap.call()
		return
	var img := get_viewport().get_texture().get_image()
	swap.call()
	if img == null or img.is_empty():
		return
	_len = length()
	_shot = ImageTexture.create_from_image(img)
	_palette = colors if not colors.is_empty() else [[Palette.accent, 1.0]]
	_t = 0.0
	view.size = view.get_viewport_rect().size
	_aim(dir)
	view.visible = true
	view.queue_redraw()
	set_process(true)


## the wipe is worked out as moving right to left in a box; this turns that box (a rotation, never a mirror)
## so the edge moves along dir on the screen
func _aim(dir: Vector2) -> void:
	var sw := view.size.x
	var sh := view.size.y
	_box = Vector2(sw, sh)
	_turn = Transform2D.IDENTITY
	if dir == Vector2.RIGHT:
		_turn = Transform2D(Vector2(-1, 0), Vector2(0, -1), Vector2(sw, sh))
	elif dir == Vector2.DOWN:
		_box = Vector2(sh, sw)
		_turn = Transform2D(Vector2(0, -1), Vector2(1, 0), Vector2(0, sh))
	elif dir == Vector2.UP:
		_box = Vector2(sh, sw)
		_turn = Transform2D(Vector2(0, 1), Vector2(-1, 0), Vector2(sw, 0))


func _finish() -> void:
	set_process(false)
	view.visible = false
	_shot = null


func _process(delta: float) -> void:
	_t += minf(delta, 1.0 / 30.0) / _len
	if _t >= 1.0:
		_finish()
		return
	view.queue_redraw()


func _paint() -> void:
	var W := _box.x
	var H := _box.y
	view.draw_set_transform_matrix(_turn)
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
			for q in a:  # where on the picture (the screen) this corner is
				uv.append(_turn * q / view.size)
			view.draw_polygon(a, PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE]), uv, _shot)
		# the coloured edge, over the new page
		if p < 1.0:
			_dots(top, y, y1, W)
		y = y1


## the halftone edge of one stripe: a solid core at its leading side, then rows of dots (every other row
## shifted half a step, as in a printed screen) that shrink to nothing across the rest of EDGE
func _dots(top: float, y: float, y1: float, W: float) -> void:
	var bot: float = top - (y1 - y) * SLANT
	for band in [[0.0, BLACK, Color(0.02, 0.02, 0.03)], [BLACK, CORE, Color.WHITE]]:
		var q := PackedVector2Array([Vector2(clampf(top + band[0], 0.0, W), y), Vector2(clampf(top + band[1], 0.0, W), y),
			Vector2(clampf(bot + band[1], 0.0, W), y1), Vector2(clampf(bot + band[0], 0.0, W), y1)])
		if UI.area(q) > 1.0:
			view.draw_colored_polygon(q, band[2])
	var row := 0
	var yy := y - DOT  # start and end past the screen, so the dots run right to the top and bottom edges
	while yy < y1 + DOT:
		var xl: float = top - (yy - y) * SLANT + CORE
		var shift := DOT * 0.5 if row % 2 == 1 else 0.0
		var k := 0.0
		while k * DOT + shift < EDGE - CORE:
			var u: float = (k * DOT + shift) / (EDGE - CORE)
			var r := DOT * 0.68 * pow(1.0 - u, 0.8)
			var x := xl + k * DOT + shift
			if r > 1.2 and x + r > 0.0 and x - r < W:
				view.draw_texture_rect(_dot_tex, Rect2(x - r, yy - r, r * 2.0, r * 2.0), false, _pick(row, int(k)))
			k += 1.0
		yy += DOT * 0.5
		row += 1


## a dot's colour: fixed for that dot (it rides along with the stripe), and each colour of the palette
## turns up as often as it does in the cover
func _pick(row: int, k: int) -> Color:
	var f := float(((row + 1000) * 73856093 ^ (k + 1) * 19349663) & 0xFFFF) / 65536.0
	for c in _palette:
		f -= c[1]
		if f < 0.0:
			return c[0]
	return _palette[_palette.size() - 1][0]
