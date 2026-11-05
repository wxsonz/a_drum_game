class_name MakerLayer
extends Control
## A control that paints with a callable and takes no mouse: the maker's moving parts (the
## playhead and the cursor over the rows, the clock's text) sit on layers like this, so the rows
## and the bars under them stay retained and only the layer is redrawn. It counts what its draws
## cost (the time to record them) for the frame-cost probe.

var painter := Callable()  ## (layer: MakerLayer), called from _draw
var cost_us := 0  ## total time spent in painter
var draws := 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	if not painter.is_valid():
		return
	var t := Time.get_ticks_usec()
	painter.call(self)
	cost_us += Time.get_ticks_usec() - t
	draws += 1
