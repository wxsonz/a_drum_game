class_name MakerBrush
extends RefCounted
## The pattern brush: a few cells (d k D K, `.` a rest) laid down one cell per 1/snap of a beat
## from the cursor. The cells know nothing of the grid, so "dkd" at 1/4 and at 1/6 is one brush on
## two grids. The radial's rings and the pinned brushes (kept in the settings) live here too.
##
##   var b := MakerBrush.new()
##   b.set_cells("d.k")      # "" or the reason it is refused
##   b.swap()                # k.d
##   b.cells_for(true)       # K.D, what Shift places

const MAX_CELLS := 32
const PINS := 6
const PIN_AT := [[0, 6], [0, 7], [2, 4], [2, 5], [2, 6], [2, 7]]  ## pin n sits at [ring, slice]
## The radial: 8 slices a ring, clockwise from the top; "" is a pin's place.
const RINGS := [
	["d", "k", "dd", "dk", "kd", "kk", "", ""],
	["ddd", "ddk", "dkd", "dkk", "kdd", "kdk", "kkd", "kkk"],
	["dddd", "dkdk", "ddkk", "dddk", "", "", "", ""],
]
const RING_NAMES := ["1 OR 2 NOTES", "3 NOTES", "4 OR MORE · SAVED"]
const REST := 4  ## the kind of a rest in `kinds`

var cells := "d"


# ---------- the cells ----------

## What a typed brush means: {cells, why}. Blanks and | (which only help the eye) are dropped.
static func parse(text: String) -> Dictionary:
	var c := TkcEdit.clean_cells(text)
	if c == "":
		return {"cells": "", "why": "type cells: d k D K and . for a rest"}
	if c.length() > MAX_CELLS:
		return {"cells": "", "why": "a brush has at most %d cells" % MAX_CELLS}
	var notes := 0
	for ch in c:
		if not ch in "dkDK.":
			return {"cells": "", "why": "'%s' is not a cell: use d k D K and . for a rest" % ch}
		if ch != ".":
			notes += 1
	if notes == 0:
		return {"cells": "", "why": "a brush needs at least one note"}
	return {"cells": c, "why": ""}


## "" when set, else why not
func set_cells(text: String) -> String:
	var r := parse(text)
	if r.why == "":
		cells = r.cells
	return r.why


## don and ka traded: ddk -> kkd, D.K -> K.D
static func swapped(c: String) -> String:
	var out := ""
	for ch in c:
		match ch:
			"d":
				out += "k"
			"k":
				out += "d"
			"D":
				out += "K"
			"K":
				out += "D"
			_:
				out += ch
	return out


## every note big: d -> D, k -> K
static func bigger(c: String) -> String:
	return c.replace("d", "D").replace("k", "K")


func swap() -> void:
	cells = swapped(cells)


func cells_for(big: bool) -> String:
	return bigger(cells) if big else cells


## each cell's kind: 0..3 a note (TkcDoc.CELLS), REST for `.`
static func kinds(c: String) -> Array:
	var out: Array = []
	for ch in c:
		out.append(TkcDoc.CELLS.find(ch) if ch != "." else REST)
	return out


static func note_count(c: String) -> int:
	return c.length() - c.count(".")


# ---------- the radial's rings and the pins ----------

## pin n -> its place on the rings is PIN_AT[n]; and back: -1 when the slice is not a pin
static func pin_index(ring: int, slice: int) -> int:
	return PIN_AT.find([ring, slice])


## the pinned brushes ("" for an empty one), from the settings
static func pins() -> Array:
	var saved = Settings.get_v("maker_pins")
	var out: Array = []
	for i in PINS:
		var c := ""
		if saved is Array and i < saved.size():
			c = str(parse(str(saved[i])).cells)
		out.append(c)
	return out


## "" when pinned (and saved), else why not
static func set_pin(n: int, text: String) -> String:
	var r := parse(text)
	if r.why != "":
		return r.why
	var list := pins()
	list[n] = r.cells
	Settings.set_v("maker_pins", list)
	return ""


## the 8 slices of a ring as cells ("" an empty pin)
static func ring_cells(ring: int, pin_list: Array) -> Array:
	var out: Array = []
	for i in 8:
		var n := pin_index(ring, i)
		out.append(pin_list[n] if n >= 0 else RINGS[ring][i])
	return out
