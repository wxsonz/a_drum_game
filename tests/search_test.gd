extends SceneTree
## SongSearch: groups by where a query matched, ordering by how well, several words, accents, typos.
##   godot --headless --path . --audio-driver Dummy --script res://tests/search_test.gd

var _fails := 0


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_fails += 1


func _song(id: int, title: String, sub: String, cat := "Pop") -> Dictionary:
	return {"id": id, "dir": title, "title": title, "sub": sub, "cat": cat}


## the groups of a result as ["kind:value:ids", ...]
func _groups(res: Dictionary) -> Array:
	var out: Array = []
	var starts: Array = res.heads.keys()
	starts.sort()
	for i in starts.size():
		var h: Dictionary = res.heads[starts[i]]
		var ids := []
		for k in range(starts[i], starts[i] + h.count):
			ids.append(res.songs[k].id)
		out.append("%s:%s:%s" % [h.kind, h.value, ",".join(ids.map(func(x): return str(x)))])
	return out


func _init() -> void:
	var pool := [
		_song(1, "Azure", "Someone Else"),
		_song(2, "Dragon of Spring ～Haryu～", "Azu♪", "NAMCO Original"),
		_song(3, "Dragon of Divinity ～Shinryu～", "Azu♪ & Masahiro “Godspeed” Aoki", "NAMCO Original"),
		_song(4, "Opening Theme", "Some Band/Azumanga Daioh", "Anime"),
		_song(5, "Mazurka", "Chopin", "Classical"),
		_song(6, "Pokémon Theme", "Rica Matsumoto/Pokémon the Series", "Anime"),
		_song(7, "Crazy Azu", "Azu Fan Club feat. Someone"),
	]
	var order := func(a, b): return a.title.naturalnocasecmp_to(b.title) < 0
	var azu := SongSearch.search(pool, SongSearch.tokens("azu"), order)
	var g := _groups(azu)
	print(g)
	_check(g.size() >= 3, "azu: several groups (%d)" % g.size())
	_check(g[0].begins_with("artist:Azu♪:"), "...the artist who IS 'azu' comes first")
	var first_ids: Array = g[0].split(":")[2].split(",")
	_check(first_ids.size() == 2 and first_ids.has("2") and first_ids.has("3"), "...with both songs credited to Azu♪, 'Azu♪ & ...' too")
	_check(g.any(func(x): return x.begins_with("title::") and x.contains("1")), "...a title group holds Azure")
	_check(g.any(func(x): return x.begins_with("series:Azumanga Daioh:4")), "...the series Azumanga Daioh is its own group")
	var seen := {}
	var dup := false
	for s in azu.songs:
		dup = dup or seen.has(s.id)
		seen[s.id] = true
	_check(not dup, "a song is listed once")
	var title_group: String = g.filter(func(x): return x.begins_with("title::"))[0]
	var ids: Array = title_group.split(":")[2].split(",")
	_check(ids.find("1") < ids.find("5"), "in the title group, Azure (starts with it) before Mazurka (inside a word)")
	var two := SongSearch.search(pool, SongSearch.tokens("azu dragon"), order)
	_check(_groups(two).size() == 1 and _groups(two)[0].begins_with("across::"), "two words spread over artist and title: one combined group")
	_check(two.songs.size() == 2, "...holding both Dragon songs")
	var acc := SongSearch.search(pool, SongSearch.tokens("pokemon"), order)
	_check(acc.songs.size() >= 1 and acc.songs.any(func(s): return s.id == 6), "pokemon finds Pokémon (accents ignored)")
	var up := SongSearch.search(pool, SongSearch.tokens("  AZU♪ "), order)
	_check(up.songs.size() > 0, "case and stray spaces don't matter")
	var typo := SongSearch.search(pool, SongSearch.tokens("azre"), order)
	_check(_groups(typo).size() == 1 and _groups(typo)[0].begins_with("fuzzy::") and typo.songs[0].id == 1, "a typo: close matches, Azure first")
	var none := SongSearch.search(pool, SongSearch.tokens("qqqqq"), order)
	_check(none.songs.is_empty(), "nothing close: nothing")
	var cat := SongSearch.search(pool, SongSearch.tokens("classical"), order)
	_check(_groups(cat)[0].begins_with("cat:Classical:5"), "a category name finds that category")
	# many artists: the first MAX_NAMED get a group each, the rest share one
	var many := []
	for i in 9:
		many.append(_song(100 + i, "Song %d" % i, "Artist%d Kai" % i))
	var res := SongSearch.search(many, SongSearch.tokens("kai"), order)
	var gs := _groups(res)
	_check(gs.size() == SongSearch.MAX_NAMED + 1 and gs[-1].begins_with("artist::"), "many artists: %d named + one shared group (%d groups)" % [SongSearch.MAX_NAMED, gs.size()])
	_check(res.songs.size() == 9, "...and every song is still listed")
	print("FAILED %d" % _fails if _fails else "all passed")
	quit(1 if _fails else 0)
