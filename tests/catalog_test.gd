extends Node
## The game's own catalog (G-011): song folders listed in order (a name in two folders is the first
## one's), a song file found in whichever folder holds it, entries built and cached, and a cached
## entry dropped when its folder changes. Uses its own folders and cache file under user://.
##   godot --headless --path . --audio-driver Dummy res://tests/catalog_test.tscn

var _fails := 0
var _base := ProjectSettings.globalize_path("user://catalog_test")


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_fails += 1


## A song folder: the test chart, and an (empty) audio file next to it.
func _song(root: String, name: String) -> void:
	DirAccess.make_dir_recursive_absolute(root.path_join(name))
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://tests/charts/basic.tja"), root.path_join(name).path_join(name + ".tja"))
	FileAccess.open(root.path_join(name).path_join(name + ".ogg"), FileAccess.WRITE).close()


func _ready() -> void:
	if DirAccess.dir_exists_absolute(_base):
		OS.move_to_trash(_base)
	var a := _base.path_join("a")
	var b := _base.path_join("b")
	_song(a, "One")
	_song(a, "Both")
	_song(b, "Both")
	_song(b, "Two")
	DirAccess.make_dir_recursive_absolute(b.path_join("Not a song"))
	var folders := PackedStringArray([a, b, _base.path_join("missing")])

	var l := Catalog.listing(folders)
	var names := Array(l.dirs)
	names.sort()
	_check(names == ["Both", "Not a song", "One", "Two"], "listing: every song folder once (%s)" % [names])
	_check(l.where.get("Both") == a, "listing: a name in two folders is the first folder's")
	_check(l.where.get("Two") == b, "listing: a name only in the second folder is that folder's")

	var cat := Catalog.new()
	cat.path = _base.path_join("cache/catalog.json")
	var first := cat.open(folders)
	_check(first.songs.is_empty() and first.empty.is_empty(), "no cache: nothing comes from it")
	_check(Settings.song_path("Two/Two.tja") == b.path_join("Two/Two.tja"), "song_path: a file in the second folder")
	_check(Settings.song_path("Both/Both.tja") == a.path_join("Both/Both.tja"), "song_path: a clash goes to the first folder")
	_check(Settings.song_path("/abs/x.tja") == "/abs/x.tja", "song_path: an absolute path stays")

	var songs: Array = []
	var empty := {}
	for d in cat.dirs:
		var r := Catalog.build(d)
		cat.stamps[d] = r[2]
		if r[1].is_empty():
			empty[d] = true
		else:
			songs.append(r[1])
	_check(songs.size() == 3 and empty.has("Not a song"), "build: three songs, and a folder without one (%d, %s)" % [songs.size(), empty.keys()])
	var two: Dictionary = songs.filter(func(s): return s.dir == "Two")[0]
	_check(two.courses.has("Oni") and int(two.courses.Oni.n) > 0, "build: the chart's numbers are there")
	cat.save(songs, empty)

	var again := Catalog.new()
	again.path = cat.path
	var back := again.open(folders)
	_check(back.songs.size() == 3 and Array(back.empty) == ["Not a song"], "cache: every song and the empty folder come back")
	var two_back: Array = back.songs.filter(func(s): return s.dir == "Two")
	_check(two_back.size() == 1 and two_back[0].courses == JSON.parse_string(JSON.stringify(two.courses)), "cache: an entry comes back as it was built (numbers as JSON gives them, as catalog.json did)")
	_check(not two_back[0].has("new") and not two_back[0].has("tkc"), "cache: runtime fields aren't kept")

	await get_tree().create_timer(1.1).timeout  # file times are in seconds
	FileAccess.open(b.path_join("Two/extra.txt"), FileAccess.WRITE).close()
	var changed := Catalog.new()
	changed.path = cat.path
	var after := changed.open(folders)
	_check(after.songs.size() == 2 and after.songs.all(func(s): return s.dir != "Two"), "cache: a changed folder is left to be built again")

	var moved := Catalog.new()
	moved.path = cat.path
	var swapped := moved.open(PackedStringArray([b, a]))
	_check(swapped.songs.all(func(s): return s.dir != "Both"), "cache: a song now in another folder is built again")
	_check(Settings.song_path("Both/Both.tja") == b.path_join("Both/Both.tja"), "song_path: follows the folder order")

	var none := Catalog.new()
	none.path = cat.path
	var nothing := none.open(PackedStringArray([_base.path_join("missing")]))
	_check(nothing.songs.is_empty() and none.dirs.is_empty(), "a missing folder: no songs, no error")

	var fresh := Catalog.new()  # the cache as built above, before "Two" changed
	fresh.path = cat.path
	fresh.open(folders)
	var only_b := Catalog.new()  # one run with --library b
	only_b.path = cat.path
	only_b.open(PackedStringArray([b]))
	only_b.save([], {})
	var back_to_both := Catalog.new()
	back_to_both.path = cat.path
	var kept := back_to_both.open(folders)
	_check(kept.songs.any(func(s): return s.dir == "One"), "cache: a run on other folders keeps this folder's songs")
	_check(not back_to_both.cached("One").is_empty() and back_to_both.cached("Two").is_empty(), "cached(): a song as it was, not a changed one")

	Settings.set_song_roots({})
	OS.move_to_trash(_base)
	print("%s (%d failed)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(1 if _fails else 0)
