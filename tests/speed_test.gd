extends Node
func _ready() -> void:
	var b := Browser.new()
	add_child(b)
	b.setup([])
	var press := func(code: Key, ctrl: bool):
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = true
		e.ctrl_pressed = ctrl
		b._input(e)
	press.call(KEY_UP, true); press.call(KEY_UP, true)
	print("after 2x ctrl+up: ", b.speed, " pitch ", b.preview.pitch_scale)
	for i in 40: press.call(KEY_UP, true)
	print("clamped high: ", b.speed)
	for i in 80: press.call(KEY_DOWN, true)
	print("clamped low: ", b.speed)
	press.call(KEY_UP, false)
	print("plain up leaves speed: ", b.speed)
	get_tree().quit()
