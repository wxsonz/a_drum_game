extends Node
func _ready() -> void:
	for cap in [0, 60, 144, 240, -1]:
		Settings.set_v("fps_cap", cap)
		Settings.set_v("loop_hz", -1)
		print("render cap %d -> render_hz %.0f, auto loop cap %d (%.1f loops per frame)" % [cap, Settings.render_hz, Engine.max_fps, Engine.max_fps / Settings.render_hz])
	for hz in [250, 2000, 0]:
		Settings.set_v("loop_hz", hz)
		print("loop %d -> Engine.max_fps %d" % [hz, Engine.max_fps])
	get_tree().quit()
