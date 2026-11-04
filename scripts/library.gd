class_name Library
extends RefCounted
## Builds song-browser entries straight from a song folder in taiko_library, for songs the
## catalog (taiko_sim/catalog.json, made by tools/catalog.js) doesn't have yet: added while
## the game runs, or since the catalog was last built. Same fields and numbers as
## catalog.js's courseStats (a port), so new songs sort and filter like the rest.

const ORDER := ["Easy", "Normal", "Hard", "Oni", "Ura"]
const BUCKETS := 48


## {} when the folder holds no playable chart.
static func entry_for(dir: String) -> Dictionary:
	var path := Settings.library.path_join(dir)
	var tja := ""
	var audio := ""
	for f in DirAccess.get_files_at(path):
		match f.get_extension().to_lower():
			"tja":
				if tja == "":
					tja = f
			"ogg", "mp3":
				if audio == "":
					audio = f
	if tja == "":
		return {}
	var chart := Tja.parse(Tja.read_file(path.path_join(tja)))
	var wave: String = chart.get("wave", "")
	if wave != "" and FileAccess.file_exists(path.path_join(wave)):
		audio = wave
	if audio == "":
		return {}
	var courses := {}
	for c in chart.courses:
		var base: String = "Ura" if c.base == "Edit" else c.base
		if base not in ORDER or courses.has(base):
			continue  # first of P1/P2 only
		var st := course_stats(c)
		if st.is_empty():
			continue
		st.name = c.name
		var rt := Rating.rate(c, base)  # our rating (see rating.gd); [] for a chart too short to judge
		if rt.size():
			st.rt = rt
		if c.name != c.base:
			st.dbl = 1
		if c.branches.size():
			st.br = 1
		courses[base] = st
	if courses.is_empty():
		return {}
	var meta := {}
	if FileAccess.file_exists(path.path_join("meta.json")):
		var m = JSON.parse_string(FileAccess.get_file_as_string(path.path_join("meta.json")))
		if m is Dictionary:
			meta = m
	return {
		"id": meta.get("id", -absi(hash(dir))),  # no library id: a stable one from the folder
		"dir": dir, "title": meta.get("title", chart.title), "sub": str(meta.get("subtitle", chart.subtitle)).trim_prefix("--"),
		"cat": meta.get("cat", "Other"), "tja": dir.path_join(tja), "audio": dir.path_join(audio),
		"pv": meta.get("preview", chart.get("demostart", 0.0)), "courses": courses, "new": true,
	}


static func course_stats(c: Dictionary) -> Dictionary:
	var hs: Array = c.hits
	if hs.is_empty():
		return {}
	var t0: float = hs[0].t
	var dur := maxf(hs[-1].t - t0, 1.0)
	var peak := 0
	var j := 0
	for i in hs.size():
		while hs[i].t - hs[j].t > 1.0:
			j += 1
		peak = maxi(peak, i - j + 1)
	var stream := 1
	var run := 1
	for i in range(1, hs.size()):  # longest run of 1/4-or-faster notes
		run = run + 1 if (hs[i].t - hs[i - 1].t) / (60.0 / hs[i].bpm) < 0.3 - 1e-6 else 1
		stream = maxi(stream, run)
	var counts := []
	counts.resize(BUCKETS)
	counts.fill(0)
	for n in hs:
		counts[mini(BUCKETS - 1, int((n.t - t0) / dur * BUCKETS))] += 1
	var sky := ""
	for k in counts:  # notes/s per slice, as base-36 digits of nps*2
		sky += "0123456789abcdefghijklmnopqrstuvwxyz"[mini(35, roundi(k / (dur / BUCKETS) * 2.0))]
	var bpms: Array = hs.map(func(n): return roundi(n.bpm))
	var kat := hs.filter(func(n): return n.kind == "k" or n.kind == "K").size()
	return {
		"lv": str(c.level).to_float(), "n": hs.size(), "bpm": [bpms.min(), bpms.max()],
		"avg": snappedf(hs.size() / dur, 0.1), "pk": peak, "st": stream,
		"kat": roundi(100.0 * kat / hs.size()), "len": roundi(c.end), "sky": sky,
	}
