class_name TkbDoc
extends RefCounted
## A blueprint file in memory (game/CHART_FORMAT.md section 6c): one pattern on the chart
## maker's global shelf. TkbFile reads and writes the file; TkcEdit copies a pattern in
## (import_blueprint) and out (pattern_to_blueprint).
##
##   id       32 lowercase hex, made once (as a chart's)
##   name     what the shelf shows, and the name the pattern gets in a chart
##   creator  String, or null
##   extras   [[key, value], ...], the x- lines (kept, as a chart's)
##   notes    the block (TkcBlock: [{off, kind, end_off, hits}], offsets in beats from a use)
##
## A blueprint is always a block: a short pattern copied out becomes its notes.

var id := ""
var name := ""
var creator = null
var extras: Array = []
var notes: Array = []


## A blueprint of a doc's pattern `p` (a Dictionary of TkcDoc.patterns), with a new id.
static func from_pattern(p: Dictionary, bp_name: String, creator_ = null) -> TkbDoc:
	var b := TkbDoc.new()
	b.id = TkcNew.new_id()
	b.name = bp_name
	b.creator = creator_
	b.notes = (p.notes as Array).duplicate(true)
	return b


## "" when the blueprint can be written and read back, else why not.
func validate() -> String:
	if not TkcDoc._hex(id, 32):
		return "id is 32 lowercase hex digits"
	if name == "" or TkcDoc.text_form(name) == null:
		return "a blueprint needs a name that can be written (no control character, no odd quote)"
	if creator != null and (not creator is String or TkcDoc.text_form(creator) == null):
		return "creator cannot be written"
	for e in extras:
		var why := TkcDoc.extra_why(e)
		if why != "":
			return why
	if notes.size() > TkcCheck.CELL_CAP:
		return "a blueprint has at most %d notes" % TkcCheck.CELL_CAP
	if notes.is_empty():
		return "a blueprint needs at least one note"
	var why2 := TkcBlock.notes_why(notes)
	return "" if why2 == "" else "the blueprint's " + why2


func clone() -> TkbDoc:
	var b := TkbDoc.new()
	b.id = id
	b.name = name
	b.creator = creator
	b.extras = extras.duplicate(true)
	b.notes = notes.duplicate(true)
	return b


func equals(o: TkbDoc) -> bool:
	return diff(o) == ""


## The first field that differs, or "".
func diff(o: TkbDoc) -> String:
	for key in ["id", "name", "creator", "extras", "notes"]:
		if not TkcDoc._same(get(key), o.get(key)):
			return key
	return ""
