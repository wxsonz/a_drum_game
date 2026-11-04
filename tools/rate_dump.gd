extends SceneTree
## Dumps Rating.features() for every chart of every song in the catalog, as JSON, to the file
## named by RATE_OUT: the data the rating's scales are calibrated on.
##   RATE_OUT=features.json godot --headless --path . --script res://tools/rate_dump.gd

var results := []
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
	var f := FileAccess.open(OS.get_environment("RATE_OUT"), FileAccess.WRITE)
	f.store_string(JSON.stringify(results))
	f.close()
	print("charts rated: ", results.size())
	quit()


func _do(part: Array, lib: String) -> void:
	var out := []
	for s in part:
		var chart := Tja.parse(Tja.read_file(lib.path_join(s.tja)))
		var seen := {}
		for c in chart.courses:
			var base: String = "Ura" if c.base == "Edit" else c.base
			if seen.has(base) or not s.courses.has(base):
				continue
			seen[base] = true
			var f := Rating.features(c)
			if f.is_empty():
				continue
			f.dir = s.dir
			f.course = base
			f.lv = s.courses[base].lv
			out.append(f)
	mutex.lock()
	results.append_array(out)
	mutex.unlock()
