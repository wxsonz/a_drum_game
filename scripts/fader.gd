class_name Fader
extends RefCounted
## Things on a screen that change and should crossfade rather than pop: touch(id, value) remembers
## what the value was and how far the change has got, so the old one can fade out while the new
## one fades in. Call step(delta) every frame.

var _st := {}


func touch(id: String, value: Variant) -> Dictionary:
	var s: Dictionary = _st.get(id, {})
	if s.is_empty():
		s = {"cur": value, "prev": value, "t": 1.0}
		_st[id] = s
	elif s.cur != value:
		s.prev = s.cur
		s.cur = value
		s.t = 0.0
	return s


func step(delta: float) -> void:
	for id in _st:
		_st[id].t = minf(1.0, _st[id].t + delta / 0.38)


static func ease_out(t: float) -> float:
	return 1.0 - pow(1.0 - clampf(t, 0.0, 1.0), 3.0)


## text that crossfades (with a small slide) when its string changes
func text(ci: CanvasItem, id: String, value: String, pos: Vector2, size: int, col: Color, f := UI.REG, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var s := touch(id, value)
	var k := ease_out(s.t)
	if k >= 1.0:
		UI.text(ci, value, pos, size, col, f, align)
		return
	UI.text(ci, str(s.prev), pos + Vector2(0, -5.0 * k), size, Color(col, col.a * (1.0 - k)), f, align)
	UI.text(ci, value, pos + Vector2(0, 5.0 * (1.0 - k)), size, Color(col, col.a * k), f, align)
