extends Node
func _ready() -> void:
	var b := Browser.new()
	add_child(b)
	var songs: Array = Catalog.new().open().songs  # the game's cached catalog (G-011): run the game once first
	var n := 0
	for s in songs.slice(0, 40):
		b.course = "Oni" if s.courses.has("Oni") else s.courses.keys()[0]
		var t := Time.get_ticks_usec()
		var g := Browser._build_grid(Settings.song_path(s.tja), b._course_of(s).name)
		n += 1
		if n <= 5 or (Time.get_ticks_usec() - t) > 30000:
			print(s.title, " offset ", g.offset, " measures ", g.starts.size(), " first ", g.starts.slice(0, 2), g.bpms.slice(0, 2), " ", (Time.get_ticks_usec() - t) / 1000.0, " ms")
	get_tree().quit()
