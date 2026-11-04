extends Node
func _ready() -> void:
	var avail := TaikoSkin.available()
	print("skins: ", avail.map(func(e): return e[0]))
	var img = avail.filter(func(e): return e[1] != "builtin" and e[1] != "argon")
	if img.is_empty():
		print("no image skin to mix with")
		var host := Node.new()
	add_child(host)
	s.attach(host)
	print("hybrid plays don: ", s.play("d"), " (argon's players: ", s.parts.sounds._players.size(), ", the base's own: ", s._players.size(), ")")
	s.detach()
	get_tree().quit()
		return
	var v: String = img[0][1]
	var s := TaikoSkin.open_mixed(v, {"sounds": "argon", "effects": "argon"})
	print("name: ", s.name)
	print("kind ", s.kind, " | sounds ", s.kind_of("sounds"), " | effects ", s.kind_of("effects"), " | drum ", s.kind_of("drum"))
	print("own sounds ", s.sounds.size(), " argon sounds in parts ", s.parts.sounds.sounds.size())
	var s2 := TaikoSkin.open_mixed("argon", {"notes": v, "drum": "builtin"})
	print("argon base: ", s2.name, " | notes ", s2.kind_of("notes"), " drum ", s2.kind_of("drum"), " lane ", s2.kind_of("lane"))
	var host := Node.new()
	add_child(host)
	s.attach(host)
	print("hybrid plays don: ", s.play("d"), " (argon's players: ", s.parts.sounds._players.size(), ", the base's own: ", s._players.size(), ")")
	s.detach()
	get_tree().quit()
