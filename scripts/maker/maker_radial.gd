class_name MakerRadial
extends Control
## The brush picker. Hold Q: a ring of 8 slices opens round the cursor; flick toward one and let go
## of Q to take it (let go without a flick and nothing changes; Esc cancels). The wheel, while it is
## open, switches the rings (MakerBrush.RINGS: 1 or 2 notes, 3 notes, 4 or more and the saved
## ones). P pins the brush in hand to the pin slice under the cursor.
## It covers the screen while it is open (so it gets the mouse, and the canvas under it gets none),
## is drawn in one go when it opens, and again only when the slice or the ring changes. The screen
## owns the keys; this knows the picture and the angle.

const R_IN := 38.0
const R_OUT := 120.0
const R_MID := 79.0
const DEAD := 20.0  ## px of flick before a slice counts
const SLICES := 8

var ring := 0
var hover := -1  ## the slice toward which the mouse has moved from where it was (-1: none)
var origin := Vector2.ZERO  ## where the mouse was when it opened: a flick counts from here
var centre := Vector2.ZERO  ## where it is drawn (kept inside the screen)
var hero := Color.WHITE
var current := ""  ## the brush in hand, marked on its slice
var slices: Array = []  ## the 8 cells of the ring shown ("" an empty pin)
var pins: Array = []


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP


## Open at a screen place (the mouse), showing ring 1.
func open(at: Vector2, cells: String, hero_c: Color) -> void:
	origin = at
	var m := R_OUT + 14.0
	centre = Vector2(clampf(at.x, m, maxf(m, size.x - m)), clampf(at.y, m, maxf(m, size.y - m - 30.0)))
	hero = hero_c
	current = cells
	pins = MakerBrush.pins()
	hover = -1
	ring = 0
	_load()
	visible = true
	queue_redraw()


func close() -> void:
	visible = false
	hover = -1


func _load() -> void:
	slices = MakerBrush.ring_cells(ring, pins)


func set_ring(n: int) -> void:
	ring = posmod(n, MakerBrush.RINGS.size())
	_load()
	queue_redraw()


## The slice a point is toward, counted from where the mouse started: 0 is up, clockwise. -1 for
## less than DEAD from the start.
func slice_toward(p: Vector2) -> int:
	var v := p - origin
	if v.length() < DEAD:
		return -1
	var ang := atan2(v.x, -v.y)
	return posmod(int(round(ang / (TAU / float(SLICES)))), SLICES)


func hover_toward(p: Vector2) -> void:
	var h := slice_toward(p)
	if h != hover:
		hover = h
		queue_redraw()


## the cells of the slice picked ("" when none: nothing is chosen, or it is an empty pin)
func pick() -> String:
	return slices[hover] if hover >= 0 and hover < slices.size() else ""


## Pins `cells` on the pin slice picked: "" when done, else why not.
func pin_here(cells: String) -> String:
	if hover < 0:
		return "move toward a slice first, then P pins the brush there"
	var n := MakerBrush.pin_index(ring, hover)
	if n < 0:
		return "that slice is fixed: pins are the ones marked with a pin"
	var why := MakerBrush.set_pin(n, cells)
	if why == "":
		pins = MakerBrush.pins()
		_load()
		queue_redraw()
	return why


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		hover_toward(event.position)
		accept_event()
	elif event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			set_ring(ring - 1)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			set_ring(ring + 1)
		accept_event()


# ---------- the picture ----------

func _draw() -> void:
	if not visible:
		return
	var ink := Palette.PRINT_INK
	var paper := Palette.PRINT_PAPER
	var c := centre
	draw_circle(c + Vector2(5.0, 6.0), R_OUT + 6.0, Color(0, 0, 0, 0.4), true, -1.0, true)  # its shadow on the wall
	for i in SLICES:
		var mid := -PI / 2.0 + float(i) * TAU / float(SLICES)
		var half := TAU / float(SLICES) * 0.5 - 0.02
		var on := i == hover
		var cells: String = slices[i]
		var fill := paper if on else Color(ink, 0.97)
		UI.sector(self, c, R_IN + 4.0, R_OUT, mid - half, mid + half, fill)
		var edge := hero if on else Color(paper, 0.4)
		draw_arc(c, R_OUT, mid - half, mid + half, 16, edge, 3.0 if on else 1.5, true)
		draw_arc(c, R_IN + 4.0, mid - half, mid + half, 10, edge, 1.5, true)
		var m := c + Vector2(cos(mid), sin(mid)) * R_MID
		if cells == "":
			UI.text(self, "PIN", m + Vector2(0.0, 4.0), UI.LABEL - 1, Color(paper, 0.4) if not on else Color(ink, 0.5), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		else:
			_dots(m, cells, on)
		if cells == current and cells != "":  # the brush in hand
			var rim := c + Vector2(cos(mid), sin(mid)) * (R_OUT - 6.0)
			draw_circle(rim, 3.0, hero, true, -1.0, true)
		if MakerBrush.pin_index(ring, i) >= 0:  # a pin: a small mark at the inner edge
			var tick := c + Vector2(cos(mid), sin(mid)) * (R_IN + 12.0)
			draw_rect(Rect2(tick - Vector2(2.0, 2.0), Vector2(4.0, 4.0)), Color(hero, 0.9) if not on else Color(ink, 0.8))
	# the hub: the ring's number, and a line toward where the flick points
	draw_circle(c, R_IN, Color(ink, 0.98), true, -1.0, true)
	draw_arc(c, R_IN, 0.0, TAU, 40, Color(paper, 0.55), 2.0, true)
	UI.text(self, str(ring + 1), c + Vector2(0.0, 9.0), 26, paper, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
	for i in MakerBrush.RINGS.size():  # which ring of how many
		var dx := (float(i) - float(MakerBrush.RINGS.size() - 1) * 0.5) * 9.0
		var dot := c + Vector2(dx, 24.0)
		if i == ring:
			draw_circle(dot, 2.6, hero, true, -1.0, true)
		else:
			draw_arc(dot, 2.4, 0.0, TAU, 10, Color(paper, 0.6), 1.0, true)
	if hover >= 0:
		var mid2 := -PI / 2.0 + float(hover) * TAU / float(SLICES)
		draw_line(c + Vector2(cos(mid2), sin(mid2)) * (R_IN - 10.0), c + Vector2(cos(mid2), sin(mid2)) * (R_IN + 4.0), hero, 4.0)
	# what it says underneath
	var cap := "RING %d  ·  %s" % [ring + 1, MakerBrush.RING_NAMES[ring]]
	var hint := "WHEEL RINGS  ·  P PIN HERE  ·  ESC CANCEL"
	var w := maxf(UI.tw(cap, UI.SMALL - 1, UI.BOLD), UI.tw(hint, UI.LABEL - 1, UI.CAPS)) + 28.0
	var r := Rect2(c.x - w * 0.5, c.y + R_OUT + 12.0, w, 36.0)
	draw_rect(r, Color(ink, 0.97))
	draw_rect(r, Color(paper, 0.3), false, 1.0)
	UI.text(self, cap, Vector2(c.x, r.position.y + 15.0), UI.SMALL - 1, paper, UI.BOLD, HORIZONTAL_ALIGNMENT_CENTER)
	UI.text(self, hint, Vector2(c.x, r.position.y + 29.0), UI.LABEL - 1, Palette.PRINT_GREY, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)


## a pattern as a row of dots (rests small and hollow) centred on a place
func _dots(m: Vector2, cells: String, on: bool) -> void:
	var n := cells.length()
	var sp := minf(17.0, 62.0 / float(n))
	var rad := clampf(sp * 0.42, 2.8, 7.5)
	var paper := Palette.PRINT_PAPER
	var ink := Palette.PRINT_INK
	for k in n:
		var p := m + Vector2((float(k) - float(n - 1) * 0.5) * sp, 0.0)
		var ch := cells[k]
		if ch == ".":
			draw_arc(p, 2.0, 0.0, TAU, 10, Color(ink, 0.6) if on else Color(paper, 0.5), 1.0, true)
			continue
		var big := ch == "D" or ch == "K"
		var col := MakerLook.DON if (ch == "d" or ch == "D") else MakerLook.KA
		var rr := minf(rad * (1.3 if big else 1.0), 9.0)
		draw_circle(p, rr, col, true, -1.0, true)
		draw_arc(p, rr, 0.0, TAU, 20, Color(ink, 0.9) if on else paper, 1.4, true)
