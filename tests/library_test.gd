extends Node
## Builds entries with Library.entry_for and compares them with taiko_sim/catalog.json (the web
## player's; skipped without it): the game's own catalog (G-011) must give the same numbers.
## Run: godot --headless --path . res://tests/library_test.tscn


func _ready() -> void:
	var path := Settings.root.path_join("taiko_sim/catalog.json")  # the web player's catalog, when it is beside the game
	if not FileAccess.file_exists(path):
		print("skipped: no %s to compare with" % path)
		get_tree().quit()
		return
	Catalog.new().refresh_listing()  # where each song folder is
	var cat: Array = JSON.parse_string(FileAccess.get_file_as_string(path))
	var diffs := 0
	var checked := 0
	for s in cat.slice(0, 2500, 25):  # every 25th song
		var e := Library.entry_for(s.dir)
		checked += 1
		if e.is_empty():
			print("%s: no entry built" % s.dir)
			diffs += 1
			continue
		for course in s.courses:
			var a: Dictionary = s.courses[course]
			var b: Dictionary = e.courses.get(course, {})
			for k in ["lv", "n", "bpm", "avg", "pk", "st", "kat", "len", "sky", "name"]:
				if not _same(a.get(k), b.get(k)):
					print("%s %s %s: catalog %s, built %s" % [s.dir, course, k, a.get(k), b.get(k)])
					diffs += 1
	print("checked %d songs, %d differences" % [checked, diffs])
	get_tree().quit()


func _same(x, y) -> bool:
	if x is Array and y is Array:
		return x.size() == y.size() and range(x.size()).all(func(i): return _same(x[i], y[i]))
	if (x is float or x is int) and (y is float or y is int):
		return is_equal_approx(float(x), float(y))
	return str(x) == str(y)
