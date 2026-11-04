class_name SongSearch
extends RefCounted
## The song browser's search. A query is split into words; a song matches when every word is in
## it (case and accents ignored: "pokemon" finds Pokémon). Instead of one flat list the matches
## are grouped by WHERE they matched:
##   title       the song's title (or its folder name)
##   artist      one credit of the artist ("Azu♪ & Masahiro Aoki" is credited to Azu♪ and to
##               Masahiro Aoki), one group per name: "Azu♪", then "Azu♪ feat. ..." under it
##   series      the anime / game after the "/" in the subtitle, one group per series
##   category    Anime, Pop, ...
##   combined    the words are spread over several of those (azu dragon: artist + title)
## Groups come best match first: a name that IS the query, then one that starts with it, then
## one with a word that starts with it, then the query inside a word. If nothing matches at all
## the typo-tolerant "close matches" group shows titles and artists containing the letters in
## order. A song is listed once, in the group where it matches best.

const KIND_ORDER := {"title": 0, "artist": 1, "series": 2, "cat": 3, "across": 4, "fuzzy": 5}
const MAX_NAMED := 5  ## artists (and series) that get a group of their own; the rest share one
const FUZZY_MIN := 3  ## letters needed before close matches are tried
const FUZZY_MAX := 60

static var _index := {}  ## song folder -> its searchable fields
static var _credit_re: RegEx


const FOLD_GROUPS := {"a": "àáâãäåāăą", "c": "çćč", "d": "ďđ", "e": "èéêëēėęě", "i": "ìíîïīį", "l": "ł", "n": "ñńň", "o": "òóôõöøō",
	"r": "řŕ", "s": "śšş", "t": "ťţ", "u": "ùúûüūůű", "y": "ýÿ", "z": "źżž"}
static var _fold := {}


## lower case, accents removed, full-width letters made plain, fancy quotes and colons made plain
static func norm(s: String) -> String:
	if _fold.is_empty():
		for plain in FOLD_GROUPS:
			for c in FOLD_GROUPS[plain]:
				_fold[c.unicode_at(0)] = plain
	var t := s.to_lower()
	var out := ""
	var changed := false
	for c in t:
		var code := c.unicode_at(0)
		if code < 128:
			out += c
		elif _fold.has(code):
			out += _fold[code]
			changed = true
		elif code >= 0xFF41 and code <= 0xFF5A:  # ａ-ｚ
			out += char(code - 0xFEE0)
			changed = true
		elif code == 0xFF1A:  # ：
			out += ":"
			changed = true
		elif code == 0x2019 or code == 0x2018:  # ’ ‘
			out += "'"
			changed = true
		elif code == 0x3000:  # ideographic space
			out += " "
			changed = true
		else:
			out += c
	return out if changed else t


static func tokens(query: String) -> PackedStringArray:
	var out := PackedStringArray()
	for w in norm(query).split(" ", false):
		out.append(w)
	return out


## a letter or digit (any script); punctuation and symbols such as ♪ ☆ ～ ！ are not
static func _is_word_char(code: int) -> bool:
	if code < 128:
		return (code >= 48 and code <= 57) or (code >= 97 and code <= 122)
	if code <= 0xBF or (code >= 0x2000 and code <= 0x2BFF) or (code >= 0x3000 and code <= 0x303F) or code >= 0x1F000:
		return false  # latin-1 punctuation, general punctuation, symbols, arrows, dingbats, CJK punctuation, emoji
	if code >= 0xFF00 and code <= 0xFF65:
		return (code >= 0xFF10 and code <= 0xFF19) or (code >= 0xFF21 and code <= 0xFF3A) or (code >= 0xFF41 and code <= 0xFF5A)  # full-width digits and letters only
	return true


## how well `tok` matches in `hay`: 4 it IS the whole name (trailing symbols such as ♪ ignored),
## 3 the name starts with it, 2 a word in it starts with it, 1 it's inside a word, 0 not there
static func quality(hay: String, tok: String) -> int:
	var i := hay.find(tok)
	var best := 0
	while i >= 0:
		var q := 1
		if i == 0:
			q = 3
			var rest := hay.substr(tok.length())
			var tail := false
			for c in rest:
				if _is_word_char(c.unicode_at(0)):
					tail = true
					break
			if not tail:
				return 4
		elif not _is_word_char(hay.unicode_at(i - 1)):
			q = 2
		best = maxi(best, q)
		if best == 3:
			break
		i = hay.find(tok, i + 1)
	return best


## the weakest word's quality: every word has to be there
static func _all_q(hay: String, toks: PackedStringArray) -> int:
	var q := 4
	for t in toks:
		q = mini(q, quality(hay, t))
		if q == 0:
			return 0
	return q


static func _credits(artist: String) -> Array:
	if _credit_re == null:
		_credit_re = RegEx.new()
		_credit_re.compile("\\s+(?:feat\\.?|ft\\.?|&|＆|×|x|vs\\.?|with)\\s+|\\s*[,、]\\s*")
	var out: Array = []
	for part in _credit_re.sub(artist, "\u0001", true).split("\u0001", false):
		var p := part.strip_edges()
		if p != "":
			out.append(p)
	if out.is_empty() and artist.strip_edges() != "":
		out.append(artist.strip_edges())
	return out


static func _ix(s: Dictionary) -> Dictionary:
	var key: String = s.dir
	if _index.has(key):
		return _index[key]
	var sub := str(s.get("sub", ""))
	var slash := sub.find("/")
	var artist := sub.left(slash) if slash >= 0 else sub
	var series := sub.substr(slash + 1).strip_edges() if slash >= 0 else ""
	var raw := _credits(artist)
	var credits: Array = raw.map(func(c): return norm(c))
	var ix := {
		"title": norm(str(s.title)), "dir": norm(key), "artist": norm(artist), "credits": credits, "credits_raw": raw,
		"series": norm(series), "series_raw": series, "cat": norm(str(s.get("cat", ""))), "cat_raw": str(s.get("cat", "")),
		"all": norm(str(s.title) + " " + sub + " " + key),
	}
	_index[key] = ix
	return ix


## {"q", "kind", "value"} for the best place the words match in song `s`, {} if they don't
static func _match(s: Dictionary, toks: PackedStringArray) -> Dictionary:
	var ix := _ix(s)
	var best := {}
	var bq := 0
	var q := maxi(_all_q(ix.title, toks), _all_q(ix.dir, toks))
	if q > bq:
		bq = q
		best = {"q": q, "kind": "title", "value": ""}
	var aq := 0
	var av := ""
	for k in ix.credits.size():
		var cq := _all_q(ix.credits[k], toks)
		if cq > aq:
			aq = cq
			av = ix.credits_raw[k]
	var whole := mini(_all_q(ix.artist, toks), 2)  # words spread over several credits
	if whole > aq and not ix.credits_raw.is_empty():
		aq = whole
		av = ix.credits_raw[0]
	if aq > bq:
		bq = aq
		best = {"q": aq, "kind": "artist", "value": av}
	var sq := _all_q(ix.series, toks)
	if sq > bq:
		bq = sq
		best = {"q": sq, "kind": "series", "value": ix.series_raw}
	var cq2 := _all_q(ix.cat, toks)
	if cq2 > bq:
		bq = cq2
		best = {"q": cq2, "kind": "cat", "value": ix.cat_raw}
	if bq == 0:
		for t in toks:
			if quality(ix.all, t) == 0:
				return {}
		return {"q": 1, "kind": "across", "value": ""}
	return best


## 0 when `needle`'s letters are in `hay` in order (more is a looser fit), -1 when they aren't
static func _subseq(hay: String, needle: String) -> int:
	var j := 0
	var first := -1
	var last := 0
	for i in hay.length():
		if j < needle.length() and hay[i] == needle[j]:
			if first < 0:
				first = i
			last = i
			j += 1
	if j < needle.length():
		return -1
	return (last - first + 1 - needle.length()) * 4 + hay.length() - needle.length()


## Search `pool` (catalog entries) for the words in `toks`. `order(a, b)` says which of two songs
## comes first (the browser's sort), used among equally good matches.
## -> {"songs": the matches, group by group, "heads": index of a group's first song -> {kind, value,
##     count, more}}
static func search(pool: Array, toks: PackedStringArray, order: Callable) -> Dictionary:
	var groups := {}
	for s in pool:
		var m := _match(s, toks)
		if m.is_empty():
			continue
		var id: String = m.kind + "|" + str(m.value).to_lower()
		var g: Dictionary = groups.get_or_add(id, {"kind": m.kind, "value": m.value, "items": [], "more": false})
		g.items.append([m.q, s])
	if groups.is_empty():
		return _fuzzy(pool, toks, order)
	# artists and series: the biggest few get their own group, the rest share one
	for kind in ["artist", "series"]:
		var named: Array = groups.values().filter(func(g): return g.kind == kind)
		if named.size() > MAX_NAMED:
			named.sort_custom(func(a, b): return _best(a) > _best(b) or (_best(a) == _best(b) and a.items.size() > b.items.size()))
			var more := {"kind": kind, "value": "", "items": [], "more": true}
			for g in named.slice(MAX_NAMED):
				more.items.append_array(g.items)
				groups.erase(kind + "|" + str(g.value).to_lower())
			groups[kind + "|*"] = more
	var list: Array = groups.values()
	list.sort_custom(func(a, b):
		var qa := _best(a)
		var qb := _best(b)
		if qa != qb:
			return qa > qb
		if a.kind != b.kind:
			return KIND_ORDER[a.kind] < KIND_ORDER[b.kind]
		if a.more != b.more:
			return not a.more
		return a.items.size() > b.items.size())
	var songs: Array = []
	var heads := {}
	for g in list:
		g.items.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and order.call(a[1], b[1])))
		heads[songs.size()] = {"kind": g.kind, "value": g.value, "count": g.items.size(), "more": g.more}
		for it in g.items:
			songs.append(it[1])
	return {"songs": songs, "heads": heads}


static func _best(g: Dictionary) -> int:
	var q := 0
	for it in g.items:
		q = maxi(q, it[0])
	return q


## typo tolerance: titles and artists holding the letters of the query in order
static func _fuzzy(pool: Array, toks: PackedStringArray, order: Callable) -> Dictionary:
	var needle := "".join(toks)
	if needle.length() < FUZZY_MIN:
		return {"songs": [], "heads": {}}
	var items: Array = []
	for s in pool:
		var ix := _ix(s)
		var sc := -1
		for hay in [ix.title, ix.artist, ix.title + " " + ix.artist]:
			var v := _subseq(hay, needle)
			if v >= 0 and (sc < 0 or v < sc):
				sc = v
		if sc >= 0:
			items.append([sc, s])
	items.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and order.call(a[1], b[1])))
	var songs: Array = []
	for it in items.slice(0, FUZZY_MAX):
		songs.append(it[1])
	if songs.is_empty():
		return {"songs": [], "heads": {}}
	return {"songs": songs, "heads": {0: {"kind": "fuzzy", "value": "", "count": songs.size(), "more": false}}}
