class_name TkcWrite
extends RefCounted
## Writes a TkcDoc as .tkc text (game/CHART_FORMAT.md), canonical: one fixed order, positions
## in lowest terms, decimals as short as they can be and still read back exactly, LF line ends.
##   read -> write -> read gives the same doc, and write -> read -> write the same bytes.
##
## A speed curve is `scroll POS X ease X1 Y1 X2 Y2`, and `linear` for `ease 0 0 1 1` (so a file that
## said `ease 0 0 1 1` is written `linear`: the canonical text).
##
## Layout: the header (fixed key order, x- lines last), then the timing lines (tempo, meter,
## scroll, gogo, barline, each in position order), then the structure (sections; each pattern
## with its uses after it), then `notes` and the notes in time order.
##
## A pattern is written in the form it has (TkcDoc, `grid`): a short pattern on one line, a
## block as `pattern NAME`, its note lines (offsets in beats, in order) and `end`. The writer
## never changes a form: a block that a short line could say stays a block.

const KEY_WIDTH := 14  ## "audio-sha256:" and a space
const USES_PER_LINE := 8


## The file's text. The doc must be valid (TkcDoc.validate() is ""): see `check`.
static func text(d: TkcDoc) -> String:
	var out := PackedStringArray()
	out.append(TkcRead.MAGIC)
	out.append(_kv("id", d.id))
	out.append(_kv("title", _form(d.title)))
	if d.artist != null:
		out.append(_kv("artist", _form(d.artist)))
	out.append(_kv("audio", _form(d.audio)))
	out.append(_kv("audio-sha256", d.audio_sha256))
	out.append(_kv("rate", str(d.rate)))
	out.append(_kv("offset", str(d.offset)))
	if d.preview != null:
		out.append(_kv("preview", str(d.preview)))
	out.append(_kv("name", _form(d.name)))
	out.append(_kv("kind", d.kind))
	out.append(_kv("level", str(d.level)))
	if d.creator != null:
		out.append(_kv("creator", _form(d.creator)))
	out.append(_kv("source", _form(d.source)))
	for e in d.extras:
		out.append(_kv(e[0], e[1]))
	out.append("")
	for t in d.tempos:
		out.append("tempo %s %s" % [TkcPos.text(t.pos), TkcDoc.fmt_decimal(t.bpm)])
	for m in d.meters:
		out.append("meter %d %d/%d" % [m.bar, m.num, m.den])
	for s in d.scrolls:
		var line := "scroll %s %s" % [TkcPos.text(s.pos), TkcDoc.fmt_decimal(s.x)]
		if s.has("curve"):
			if TkcDoc.curve_is_linear(s.curve):
				line += " linear"
			else:
				line += " ease"
				for v in s.curve:
					line += " " + TkcDoc.fmt_decimal(v)
		out.append(line)
	for g in d.gogos:
		out.append("gogo %s - %s" % [TkcPos.text(g.from), TkcPos.text(g.to)])
	for b in d.barlines:
		out.append("barline %d %s" % [b.pos.x, "on" if b.on else "off"])
	if d.end_bar != null:
		out.append("end %d" % d.end_bar)
	var structure := PackedStringArray()
	for s in d.sections:
		structure.append("section %s %d-%d" % [_word(s.label), s.from, s.to])
	for p in d.patterns:
		if p.grid > 0:
			structure.append("pattern %s 1/%d %s" % [_word(p.name), p.grid, _cells(p.cells, p.grid)])
		else:
			structure.append("pattern " + _word(p.name))
			structure.append_array(TkcBlock.lines(p.notes))
			structure.append("end")
		var i := 0
		while i < p.uses.size():
			var line := "use " + _word(p.name)
			for k in range(i, mini(i + USES_PER_LINE, p.uses.size())):
				line += " " + TkcPos.text(p.uses[k])
			structure.append(line)
			i += USES_PER_LINE
	if not structure.is_empty():
		out.append("")
		out.append_array(structure)
	out.append("")
	out.append("notes")
	for n in d.notes:
		var line: String = TkcPos.text(n.pos) + " " + TkcDoc.NOTE_WORDS[n.kind]
		if n.kind == TkcCheck.KIND_BALLOON:
			line += " %d" % n.hits
		if n.kind >= TkcCheck.KIND_ROLL:
			line += " to " + TkcPos.text(n.end)
		out.append(line)
	out.append("")
	return "\n".join(out)


static func bytes(d: TkcDoc) -> PackedByteArray:
	return text(d).to_utf8_buffer()


## "" when the doc is written, else why not (the doc is not a valid chart, or the file cannot
## be written).
static func save(d: TkcDoc, path: String) -> String:
	var why := d.validate()
	if why != "":
		return why
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return "cannot write %s (error %d)" % [path, FileAccess.get_open_error()]
	f.store_buffer(bytes(d))
	f.close()
	return ""


static func _kv(key: String, value: String) -> String:
	var k := key + ":"
	if value == "":
		return k
	return k.rpad(KEY_WIDTH) + (" " if k.length() >= KEY_WIDTH else "") + value


static func _form(s: String) -> String:
	var f = TkcDoc.text_form(s)
	return s if f == null else f


static func _word(s: String) -> String:
	var f = TkcDoc.word_form(s)
	return s if f == null else f


## Cells, a `|` after every beat's worth (the example in the format's text). A grid with fewer
## than 3 cells to a beat is cut into groups of 4 cells so that the bars are easy to see.
static func _cells(cells: String, grid: int) -> String:
	var group := grid if grid >= 3 else 4
	var out := PackedStringArray()
	for i in cells.length():
		if i > 0 and i % group == 0:
			out.append("|")
		out.append(cells[i])
	return " ".join(out)
