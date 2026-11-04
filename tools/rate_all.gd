extends SceneTree
## Rates every chart of every song in the catalog and writes data/ratings.json:
##   {"_version": N, "<song folder>": {"Oni": [overall, speed, stamina, rhythm, colour, reading, special], ...}}
## Re-run after changing scripts/rating.gd or its table:
##   godot --headless --path . --script res://tools/rate_all.gd

var results := {}
var mutex := Mutex.new()


func _init() -> void:
	var root := ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
	var lib := root.path_join("taiko_library")
	var cat: Array = JSON.parse_string(FileAccess.get_file_as_string(root.path_join("taiko_sim/catalog.json")))
	var chunks := 12
	var tasks := []
	for k in chunks:
		var part := []
		for i in range(k, cat.size(), chunks):
			part.append(cat[i])
		tasks.append(WorkerThreadPool.add_task(func(): _do(part, lib)))
	for t in tasks:
		WorkerThreadPool.wait_for_task_completion(t)
	results["_version"] = Rating.VERSION
	var f := FileAccess.open(ProjectSettings.globalize_path("res://data/ratings.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(results))
	f.close()
	print("songs rated: ", results.size() - 1)
	quit()


func _do(part: Array, lib: String) -> void:
	var out := {}
	for s in part:
		var chart := Tja.parse(Tja.read_file(lib.path_join(s.tja)))
		var rated := {}
		for c in chart.courses:
			var base: String = "Ura" if c.base == "Edit" else c.base
			if rated.has(base) or not s.courses.has(base):
				continue
			var r := Rating.rate(c, base)
			if not r.is_empty():
				rated[base] = r
		if rated.size():
			out[s.dir] = rated
	mutex.lock()
	results.merge(out)
	mutex.unlock()
