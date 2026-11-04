extends SceneTree
## Parses every library chart and prints one line per course, for comparing with the web
## parser (tests/parse_all.js). Run: godot --headless --path . -s res://tests/parse_all.gd


func _init() -> void:
	var lib := ProjectSettings.globalize_path("res://").path_join("../taiko_library").simplify_path()
	var cat: Array = JSON.parse_string(FileAccess.get_file_as_string(lib.path_join("../taiko_sim/catalog.json")))
	var out := FileAccess.open("res://tests/out_gd.txt", FileAccess.WRITE)
	for song in cat:
		var chart: Dictionary = Tja.parse(Tja.read_file(lib.path_join(song.tja)))
		for c in chart.courses:
			var rolls: int = c.all.filter(func(n): return n.get("end") != null).size()
			var hands: String = "".join(c.hits.slice(0, 8).map(func(n): return n.hand))
			out.store_line("%s|%s|%d|%d|%d|%d|%d|%.3f|%.3f|%s" % [song.dir, c.name, c.all.size(), c.hits.size(), rolls, c.measures.size(), c.branches.size(), c.end, chart.offset, hands])
	out.close()
	quit()
