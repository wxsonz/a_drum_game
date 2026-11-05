class_name TkcBlock
extends RefCounted
## The notes of a pattern ("blueprint"), game/CHART_FORMAT.md section 6: a list of
##   {off, kind, end_off, hits}
## `off` is the note's offset in beats from the use's position, `end_off` a roll's or balloon's
## end (Vector2i(0, 1) for a hit), both exact: Vector2i(num, den) of beats, lowest terms, den 1
## for a whole number. `kind` and `hits` are the doc's (see TkcDoc). The list is kept sorted by
## `off` (notes that start together keep their order). This is also the shape of the clips
## TkcEdit.copy_notes makes, so a pattern's notes can be pasted as they are.
##
## Beats are counted forward from the use through the bars it crosses, each in its own meter
## (TkcPos.add does that); a short-form pattern is the same thing with its cell i at i/GRID.
##
## The pattern's *form* (short or block) is not in the notes: see TkcDoc, `grid`.

const BEATS_DIGITS := 9  ## the whole beats of an offset, as written
const ZERO := Vector2i(0, 1)


## n/d beats, lowest terms (n >= 0, d >= 1).
static func norm(n: int, d: int) -> Vector2i:
	if n == 0:
		return ZERO
	var g := TkcPos.gcd(n, d)
	return Vector2i(n / g, d / g)


static func cmp(a: Vector2i, b: Vector2i) -> int:
	var l := a.x * b.y
	var r := b.x * a.y
	return 0 if l == r else (-1 if l < r else 1)


## A hit (kind 0..3) at `off`, or a roll / balloon to `end_off`.
static func note(off: Vector2i, kind: int, end_off := ZERO, hits := 0) -> Dictionary:
	return {"off": off, "kind": kind, "end_off": end_off, "hits": hits}


## 5 -> "5", 3/2 -> "1+1/2": the file's spelling of an offset.
static func off_text(o: Vector2i) -> String:
	var rest := o.x % o.y
	if rest == 0:
		return str(o.x / o.y)
	return "%d+%d/%d" % [o.x / o.y, rest, o.y]


## "" when the file can spell `o`, else why not.
static func off_why(o: Vector2i) -> String:
	if o.x < 0 or o.y < 1 or (o.x == 0 and o.y != 1) or (o.x != 0 and TkcPos.gcd(o.x, o.y) != 1):
		return "an offset is whole beats and a fraction in lowest terms"
	if o.y > TkcPos.DEN_MAX:
		return "an offset's fraction has a denominator up to %d" % TkcPos.DEN_MAX
	if o.x / o.y > 999999999:
		return "an offset is below 1000000000 beats"
	return ""


## {off: Vector2i} for a word `BEATS` or `BEATS+NUM/DEN`, or {why}.
static func parse_off(w: String) -> Dictionary:
	var format := "not an offset in beats (BEATS or BEATS+NUM/DEN): '%s'" % w
	var plus := w.find("+")
	var whole := TkcRead._digits(w if plus < 0 else w.substr(0, plus), BEATS_DIGITS)
	if whole < 0:
		return {"why": format}
	if plus < 0:
		return {"off": Vector2i(whole, 1)}
	var frac := w.substr(plus + 1)
	var slash := frac.find("/")
	if slash < 0:
		return {"why": format}
	var num := TkcRead._digits(frac.substr(0, slash), 4)
	var den := TkcRead._digits(frac.substr(slash + 1), 4)
	if num < 0 or den < 0:
		return {"why": format}
	if num == 0 or num >= den or den > TkcPos.DEN_MAX:
		return {"why": "the fraction must be 0 < NUM < DEN <= 192, in '%s'" % w}
	if TkcPos.gcd(num, den) != 1:
		return {"why": "the fraction is not in lowest terms, in '%s'" % w}
	return {"off": Vector2i(whole * den + num, den)}


## One note line's words (`OFF TYPE [HITS] [to OFF]`), nothing more: {note} or {why}.
static func parse_note(words: PackedStringArray) -> Dictionary:
	var at := 0
	var r := parse_off(words[0])
	if r.has("why"):
		return r
	var off: Vector2i = r.off
	if words.size() < 2:
		return {"why": "missing the note type"}
	var kind := TkcDoc.NOTE_WORDS.find(words[1])
	if kind < 0:
		return {"why": "unknown note type '%s'" % words[1]}
	at = 2
	var hits := 0
	var end := ZERO
	if kind == TkcCheck.KIND_BALLOON:
		if at >= words.size():
			return {"why": "missing the hits of the balloon"}
		hits = TkcRead._digits(words[at], 15)
		if hits < 1 or hits > TkcDoc.HITS_MAX:
			return {"why": "hits is an integer from 1 to 4294967295, not '%s'" % words[at]}
		at += 1
	if kind >= TkcCheck.KIND_ROLL:
		if at >= words.size() or words[at] != "to":
			return {"why": "missing to"}
		at += 1
		if at >= words.size():
			return {"why": "missing offset"}
		var e := parse_off(words[at])
		if e.has("why"):
			return e
		end = e.off
		at += 1
		if cmp(end, off) <= 0:
			return {"why": "a roll or balloon ends at or before it starts"}
	if at < words.size():
		return {"why": "unexpected '%s'" % words[at]}
	return {"note": note(off, kind, end, hits)}


## The lines of a block between `pattern NAME` and `end`.
static func lines(notes: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for n in notes:
		var line: String = off_text(n.off) + " " + TkcDoc.NOTE_WORDS[n.kind]
		if n.kind == TkcCheck.KIND_BALLOON:
			line += " %d" % n.hits
		if n.kind >= TkcCheck.KIND_ROLL:
			line += " to " + off_text(n.end_off)
		out.append(line)
	return out


## The notes `notes` in order of `off`, a copy (notes that start together keep their order).
static func sorted(notes: Array) -> Array:
	var idx := range(notes.size())
	idx.sort_custom(func(a, b):
		var c := cmp(notes[a].off, notes[b].off)
		return c < 0 or (c == 0 and a < b))
	var out: Array = []
	for i in idx:
		out.append(notes[i].duplicate())
	return out


## The notes of the short form `pattern NAME 1/GRID CELLS`: cell i is i/GRID of a beat on.
static func from_cells(grid: int, cells: String) -> Array:
	var out: Array = []
	for i in cells.length():
		if cells[i] != ".":
			out.append(note(norm(i, grid), TkcCheck.cell_kind(cells[i])))
	return out


## "" when every note is well formed (and the list in order), else why not.
static func notes_why(notes: Array) -> String:
	for i in notes.size():
		var n: Dictionary = notes[i]
		if not n.kind is int or n.kind < 0 or n.kind > 6:
			return "a note's kind is 0 to 6"
		var why := off_why(n.off)
		if why != "":
			return why
		if i > 0 and cmp(notes[i - 1].off, n.off) > 0:
			return "the notes are not in order"
		if n.kind < 4:
			if n.end_off != ZERO or n.hits != 0:
				return "a hit has no end or hits"
			continue
		why = off_why(n.end_off)
		if why != "":
			return why
		if cmp(n.end_off, n.off) <= 0:
			return "the roll at offset %s ends at or before it starts" % off_text(n.off)
		if n.kind == 6:
			if n.hits < 1 or n.hits > TkcDoc.HITS_MAX:
				return "a balloon takes 1 to 4294967295 hits"
		elif n.hits != 0:
			return "only a balloon has hits"
	return ""


## How long the block is: the latest offset or end, in beats (Vector2i).
static func span(notes: Array) -> Vector2i:
	var last := ZERO
	for n in notes:
		if cmp(n.off, last) > 0:
			last = n.off
		if n.kind >= 4 and cmp(n.end_off, last) > 0:
			last = n.end_off
	return last
