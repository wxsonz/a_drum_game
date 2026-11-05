class_name MakerSide
extends Control
## The side panel's card: the brush in hand (its cells, at the current snap), the tool, the zoom,
## the selection, and the keys. The screen fills `info` and calls refresh(); this only draws.
## The panel's plate is the screen's (it leans on the shared slant, so lower lines get less width).

const KEYS := [
	["MID-DRAG", "PAN"], ["STRIP", "TIMING"], ["SHELVES", "BLUEPRINTS"],
	["Q", "RADIAL"], ["F", "SWAP D/K"], ["/", "TYPE"], ["R", "ROLL"], ["B", "BALLOON"],
	["SHIFT", "BIG"], ["S-DRAG", "SELECT"], ["R-CLICK", "DELETE"],
	["CTRL C V", "COPY"], ["DEL", "REMOVE"], ["ALT WHEEL", "ZOOM"],
	["P", "TEST PLAY"], ["A", "AUTOPLAY"], ["G", "FILES"],
]

var info := {}  ## {cells, big, snap, tool, zoom_i, zoom_text, picked, clip, hero}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func refresh() -> void:
	queue_redraw()


func _draw() -> void:
	if info.is_empty():
		return
	var paper := Palette.PRINT_PAPER
	var grey := Palette.PRINT_GREY
	var ink := Palette.PRINT_INK
	var hero: Color = info.hero
	var lean := minf(UI.SLANT * size.y, size.x * 0.3)
	var wide := size.x - 24.0  # the top of the panel
	var x := 14.0
	var y := 26.0
	# 1. the brush: its cells as they would lie, at the snap
	UI.text(self, "BRUSH", Vector2(x, y), 11, grey, UI.CAPS)
	var tag := "1/%d BEAT" % info.snap
	UI.text(self, tag, Vector2(x + wide, y), 10, grey, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	y += 30.0
	var cells: String = info.big if info.get("shift", false) else info.cells
	var n := cells.length()
	var sp := minf(22.0, (wide - 12.0) / float(maxi(n, 1)))
	var rad := clampf(sp * 0.42, 3.0, 9.0)
	for k in n:
		var p := Vector2(x + 8.0 + float(k) * sp, y)
		var ch := cells[k]
		if ch == ".":
			draw_arc(p, 2.5, 0.0, TAU, 10, Color(paper, 0.55), 1.0, true)
			continue
		var big := ch == "D" or ch == "K"
		var col := MakerLook.DON if (ch == "d" or ch == "D") else MakerLook.KA
		var rr := minf(rad * (1.3 if big else 1.0), sp * 0.5)
		draw_circle(p, rr, col, true, -1.0, true)
		draw_arc(p, rr, 0.0, TAU, 20, paper, 1.4, true)
	y += 28.0
	UI.cut_text(self, cells, x, y, wide, 18, paper, UI.NUM)
	y += 30.0
	# 2. the tool
	UI.text(self, "TOOL", Vector2(x, y), 11, grey, UI.CAPS)
	y += 22.0
	var tool: String = info.tool
	var tool_name: String = {"brush": "BRUSH", "roll": "ROLL", "balloon": "BALLOON"}[tool]
	var hint: String = {"brush": "CLICK PLACES", "roll": "DRAG IT OUT", "balloon": "DRAG, THEN TYPE HITS"}[tool]
	UI.text(self, tool_name, Vector2(x, y), 16, paper, UI.NUM)
	draw_rect(Rect2(x, y + 5.0, UI.tw(tool_name, 16, UI.NUM), 3.0), hero)
	UI.text(self, hint, Vector2(x, y + 21.0), 10, grey, UI.CAPS)
	y += 50.0
	# 3. the zoom: every row stretched, panned together
	var zi: int = info.zoom_i
	UI.text(self, "ZOOM", Vector2(x, y), 11, grey, UI.CAPS)
	UI.text(self, info.zoom_text, Vector2(x + 48.0, y), 16, paper, UI.NUM)
	y += 12.0
	var steps := MakerCanvas.ZOOMS.size()
	var tw := (wide - 4.0) / float(steps)
	for i in steps:
		var r := Rect2(x + float(i) * tw, y, tw - 3.0, 5.0)
		draw_rect(r, hero if i <= zi else Color(paper, 0.18))
	UI.text(self, "SHIFT+WHEEL PANS", Vector2(x, y + 19.0), 9, grey, UI.CAPS)
	y += 44.0
	# 4. the selection
	var picked: int = info.picked
	var clip: int = info.clip
	var sel := "NOTHING SELECTED" if picked == 0 else "%d NOTE%s SELECTED" % [picked, "" if picked == 1 else "S"]
	UI.text(self, sel, Vector2(x, y), 11, hero if picked > 0 else grey, UI.CAPS)
	if clip > 0:
		y += 16.0
		UI.text(self, "%d COPIED" % clip, Vector2(x, y), 11, grey, UI.CAPS)
	y += 30.0
	# 5. the keys, as far down as the panel goes (its edge leans in)
	for k in KEYS:
		if y > size.y - 14.0:
			break
		var usable := size.x - lean * (y / maxf(size.y, 1.0)) - 20.0
		var kw := UI.tw(k[0], 10, UI.CAPS) + 12.0
		if kw > 36.0:  # a long key: no cap, its name then the label
			UI.text(self, k[0], Vector2(x, y), 10, paper, UI.CAPS)
			UI.text(self, k[1], Vector2(x + kw - 4.0, y), 10, grey, UI.CAPS)
		else:
			var cap := Rect2(x, y - 12.0, kw, 17.0)
			draw_rect(cap, Color(paper, 0.08))
			draw_rect(cap, Color(paper, 0.28), false, 1.0)
			UI.text(self, k[0], Vector2(x + kw * 0.5, y), 10, paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
			UI.text(self, k[1], Vector2(x + kw + 7.0, y), 10, grey, UI.CAPS)
		y += 23.0
