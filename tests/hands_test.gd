extends SceneTree
## Checks free notes in a real chart and the slip / re-anchoring rules on a small run.


func _init() -> void:
	var lib := ProjectSettings.globalize_path("res://").path_join("../taiko_library").simplify_path()
	var chart: Dictionary = Tja.parse(Tja.read_file(lib.path_join("Ikenai Borderline/Ikenai Borderline.tja")))
	var c: Dictionary = chart.courses.filter(func(x): return x.name == "Oni")[0]
	var free: Array = c.hits.filter(func(n): return n.free)
	var rolls: Array = c.notes.filter(func(n): return n.get("end") != null)
	print("hits %d, rolls %d, free notes %d (stretches)" % [c.hits.size(), rolls.size(), free.size()])
	for n in free.slice(0, 6):
		var prev = null
		for h in c.hits:
			if h.t < n.t:
				prev = h
		var why := "first note" if prev == null else "after a roll" if rolls.any(func(r): return r.t > prev.t and r.t < n.t) else "break of %.2f s" % (n.t - prev.t)
		print("  free at %.2f s (m%d): %s" % [n.t, n.m, why])
	# half speed: breaks last twice as long in real time, so more free notes
	var copy: Array = c.hits.map(func(n): return n.duplicate())
	Tja.assign_hands(copy, rolls, 0.5)
	print("at 0.5x speed: %d free notes" % copy.filter(func(n): return n.free).size())
	quit()
