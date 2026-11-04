extends Node
## Scores the first charts of the features dump (FEATURES) and prints dir, course, overall, so
## the numbers can be compared with tools/rating_calibrate.py's.
func _ready() -> void:
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("FEATURES")))
	var out := []
	for r in rows:
		if r.n >= 8000 or r.lv < 1 or r.lv > 10:
			continue
		var s := Rating.score(r, r.course)
		out.append("%s|%s|%.2f|%s" % [r.dir, r.course, s.overall, ",".join(s.factors.map(func(x): return "%.1f" % x))])
	var f := FileAccess.open(OS.get_environment("RATE_TEST_OUT"), FileAccess.WRITE)
	f.store_string("\n".join(out))
	f.close()
	get_tree().quit()
