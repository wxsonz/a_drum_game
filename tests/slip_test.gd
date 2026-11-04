extends Node
## Plays scripted hands into a real Player to check slips and label re-anchoring.
## Run: godot --headless --path . --audio-driver Dummy res://tests/slip_test.tscn

var p: Player


func _ready() -> void:
	p = Player.new()
	add_child(p)
	_run.call_deferred()


func _run() -> void:
	var lib := ProjectSettings.globalize_path("res://").path_join("../taiko_library").simplify_path()
	var chart: Dictionary = Tja.parse(Tja.read_file(lib.path_join("Ikenai Borderline/Ikenai Borderline.tja")))
	p.setup({"title": "test", "dir": "x"}, chart, "Oni", Sounds.clicks(0.1, 0.5, 4))
	p.start({})
	var hits: Array = p.run.hits
	var first_free := 0
	for i in range(1, hits.size()):
		if hits[i].free:
			first_free = i
			break
	# stretch 1: start on L (label says R) and alternate: no slips, labels flip
	_hit(hits[0], "L")
	_hit(hits[1], "R")
	_hit(hits[2], "L")
	print("started on L: slips %d, next label %s (was %s)" % [p.run.stats.slips, p._hand_of(hits[3]), hits[3].hand])
	# a slip in the stretch: counted once, then labels follow the new phase
	_hit(hits[3], "L")
	print("same hand twice: slips %d, next label %s" % [p.run.stats.slips, p._hand_of(hits[4])])
	# jump to the first note after the roll; play it with the same hand as the last note
	for i in range(4, first_free):
		hits[i].judged = "good"
	p.run.last_hand = "L"
	_hit(hits[first_free], "L")
	print("free note after the roll, same hand as before it: slips %d (free: %s)" % [p.run.stats.slips, hits[first_free].free])
	get_tree().quit()


func _hit(n: Dictionary, hand: String) -> void:
	p._judge(n, "good", hand)
