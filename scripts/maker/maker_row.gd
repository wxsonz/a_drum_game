class_name MakerRow
extends Control
## The left end of one row of the canvas: the row's first bar, its range of bars, the section that
## holds it, and the mark on the row the playhead is in. It stays where it is while the bodies of the
## rows pan under it (MakerBody). Retained: drawn when its data changes, not when the canvas scrolls.
## Metrics and data come from the MakerCanvas that owns it.

var cv: MakerCanvas
var idx := -1  ## the row it shows (a row number from 0), -1 for none


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_row(i: int) -> void:
	if i != idx:
		idx = i
		queue_redraw()


func _draw() -> void:
	if cv == null or cv.grid == null or idx < 0 or idx >= cv.grid.nrows:
		return
	var g := cv.grid
	var doc := g.doc
	var top := cv.row_gap * 0.5
	var bot := top + cv.rh
	var lane_top := top + cv.ruler_h
	var x0 := cv.gutter
	var lean := UI.SLANT * cv.rh
	var paper := Palette.PRINT_PAPER
	var ink := Palette.PRINT_INK
	var first := g.row_first_bar(idx)
	var last := g.row_last_bar(idx)
	# the plate and the gutter's ink, the right edge cut on the shared slant
	draw_rect(Rect2(0, top, x0, cv.rh), Palette.PRINT_PLATE)
	UI.fill(self, PackedVector2Array([Vector2(0, top), Vector2(x0 - 10.0 + lean, top),
			Vector2(x0 - 10.0, bot), Vector2(0, bot)]), Color(ink, 0.55))
	if idx == cv.hot_row:
		draw_rect(Rect2(0, top, 5.0, cv.rh), cv.hero)
	UI.text(self, str(first), Vector2(14.0, lane_top + 26.0), 24, paper, UI.NUM)
	UI.text(self, "BARS %d–%d" % [first, last] if last > first else "BAR %d" % first, Vector2(14.0, lane_top + 46.0), UI.LABEL, Palette.PRINT_GREY, UI.CAPS)
	for s in doc.sections:
		if s.from <= first and s.to >= first:
			UI.cut_text(self, s.label, 14.0, top + cv.ruler_h - 6.0, x0 - 26.0, UI.LABEL, cv.hero, UI.CAPS)
			break
	MakerTimeline.paint_gutter(self, cv, x0)
