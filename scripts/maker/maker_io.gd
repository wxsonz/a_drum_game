class_name MakerIo
extends RefCounted
## The maker's files other than the chart in hand: what the menu exports and imports, and the
## autosave's copy of a chart. No screen and no session here, so a probe (and the menu) can run
## every one of them: each takes the folder it works in.
##
##   MakerIo.export_tja([doc], "/tmp/out", "song")          # {ok, path, warnings, why}
##   MakerIo.tja_pick_list("/lib/Song/song.tja")            # {ok, courses: [...], why}
##   MakerIo.import_tja(path, "Oni", "M", "/lib/Song")      # {ok, doc, path, warnings, why}
##   MakerIo.osu_pick_list("/lib/Song/song.osz")            # {ok, items: [...], why}
##   MakerIo.import_osu(path, 1, "/lib/Song")               # the second difficulty
##   MakerIo.autosave_of(doc.id)                            # {path, mtime, doc} or {}
##
## Where the files go: an export into the folder the human picked (the menu offers
## editor/exports/), an import into the folder given (the menu offers the song's). A warning from
## a converter is never dropped: it comes back in `warnings`, for the screen to show.

const AUTOSAVE_SUB := "autosave"
const EXPORT_SUB := "exports"
const AUDIO_EXT := ["ogg", "mp3", "wav", "flac"]


# ---------- editor/: the maker's own shelf ----------

static func editor_dir() -> String:
	return ProjectSettings.globalize_path("res://editor")


## editor/exports/: where an export goes unless the human picks another folder.
static func exports_dir() -> String:
	var d := editor_dir().path_join(EXPORT_SUB)
	DirAccess.make_dir_recursive_absolute(d)
	return d


## editor/autosave/<chart id>.tkc: one file per chart, named by the id the chart keeps for ever.
static func autosave_path(id: String) -> String:
	var d := editor_dir().path_join(AUTOSAVE_SUB)
	DirAccess.make_dir_recursive_absolute(d)
	return d.path_join(id + ".tkc")


## The autosave of a chart: {path, mtime, doc}, or {} when there is none (or it cannot be read).
static func autosave_of(id: String) -> Dictionary:
	if id == "":
		return {}
	var p := autosave_path(id)
	if not FileAccess.file_exists(p):
		return {}
	var r := TkcRead.read_file(p)
	if not r.ok:
		return {}
	return {"path": p, "mtime": FileAccess.get_modified_time(p), "doc": r.doc}


## Writes the chart as it is now to its autosave: "" or why not.
static func write_autosave(doc: TkcDoc) -> String:
	return TkcWrite.save(doc, autosave_path(doc.id))


static func drop_autosave(id: String) -> void:
	var p := autosave_path(id)
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(p)


# ---------- exporting ----------

## `docs` as one `.tja` in `folder`, named after `base` (a free name is made when it is taken).
static func export_tja(docs: Array, folder: String, base: String) -> Dictionary:
	var r: Dictionary = TkcToTja.song(docs)
	if not r.ok:
		return _no(str(r.why))
	var path := MakerSession.unique_file(_ensure(folder), base, "tja")
	var why := _write(path, str(r.text))
	if why != "":
		return _no(why)
	return _done(path, r.warnings)


## One chart as a `.osu` (times to whole ms: the only place the maker rounds).
static func export_osu(doc: TkcDoc, folder: String, base: String) -> Dictionary:
	var r: Dictionary = TkcToOsu.text(doc)
	if not r.ok:
		return _no(str(r.why))
	var path := MakerSession.unique_file(_ensure(folder), base, "osu")
	var why := _write(path, str(r.text))
	if why != "":
		return _no(why)
	return _done(path, r.warnings)


## A song's charts and its audio as one `.osz` (a zip: the `.osu` files and the audio).
static func export_osz(docs: Array, audio: String, folder: String, base: String) -> Dictionary:
	if docs.is_empty():
		return _no("no chart to write")
	var warnings: Array = []
	for d in docs:  # each chart's own warnings, before the zip is written
		var t: Dictionary = TkcToOsu.text(d)
		if not t.ok:
			return _no(str(t.why))
		warnings.append_array(t.warnings)
	var path := MakerSession.unique_file(_ensure(folder), base, "osz")
	var why := TkcToOsu.osz(docs, audio, path)
	if why != "":
		return _no(why)
	return _done(path, warnings)


# ---------- a song's charts ----------

## Every `.tkc` of a song folder, in file-name order, with the chart in hand (its unsaved edits
## too) in the place of the file it came from. {ok, docs, warnings, why}
static func song_docs(dir: String, here: TkcDoc, here_path: String) -> Dictionary:
	var folder := Settings.library.path_join(dir)
	var names: Array = []
	for f in DirAccess.get_files_at(folder):
		if str(f).get_extension().to_lower() == "tkc":
			names.append(str(f))
	names.sort()
	var docs: Array = []
	var warnings: Array = []
	for f in names:
		var p := folder.path_join(f)
		if here != null and p == here_path:
			docs.append(here)
			continue
		var r: Dictionary = TkcRead.read_file(p)
		if r.ok:
			docs.append(r.doc)
		else:
			warnings.append("%s is not a chart the maker reads: %s" % [f, str(r.why)])
	if docs.is_empty() and here != null:
		docs.append(here)
	return {"ok": not docs.is_empty(), "docs": docs, "warnings": warnings,
		"why": "" if not docs.is_empty() else "this song has no chart to write"}


# ---------- importing ----------

## The courses of a `.tja`, for the picker: [{name, kind, level, branches}].
static func tja_pick_list(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return _no("cannot read " + path)
	var courses := TjaToTkc.courses(Tja.read_file(path))
	if courses.is_empty():
		return _no("the TJA has no course with notes (a #START and an #END)")
	return {"ok": true, "courses": courses, "warnings": [], "why": ""}


## One course of a `.tja` as a `.tkc` in `folder`. `branch` picks a branched course's route
## ("M" Master, "E" Expert, "N" Normal; unused by a course without branches).
static func import_tja(path: String, course: String, branch: String, folder: String) -> Dictionary:
	var r: Dictionary = TjaToTkc.from_file(path, {"course": course, "branch": branch})
	if not r.ok:
		return _no(str(r.why))
	return _land(r.doc, r.warnings, folder, path.get_base_dir())


## The difficulties of a `.osu` (one) or an `.osz` (each `.osu` inside it), in the order
## `OsuToTkc.from_osz` hands them back: [{name, song, by, file}].
static func osu_pick_list(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return _no("cannot read " + path)
	if path.get_extension().to_lower() == "osz":
		var z: Dictionary = Osz.read(path)
		if not z.ok:
			return _no(str(z.why))
		var names: Array = []
		for n in z.files:
			if str(n).to_lower().ends_with(".osu"):
				names.append(str(n))
		names.sort()  # the order OsuToTkc.from_osz imports them in
		var items: Array = []
		for n in names:
			items.append(_osu_item((z.files[n] as PackedByteArray).get_string_from_utf8(), n))
		if items.is_empty():
			return _no("the .osz has no .osu file")
		return {"ok": true, "items": items, "warnings": [], "why": ""}
	var text := FileAccess.get_file_as_string(path)
	if not text.contains("[HitObjects]"):
		return _no("%s is not an osu! beatmap" % path.get_file())
	return {"ok": true, "items": [_osu_item(text, path.get_file())], "warnings": [], "why": ""}


## One difficulty of a `.osu` (`pick` unused) or a `.osz` (`pick`: an index of `osu_pick_list`)
## as a `.tkc` in `folder`. An `.osz`'s audio is written into `folder` too: a chart needs it
## beside it.
static func import_osu(path: String, pick: int, folder: String) -> Dictionary:
	if path.get_extension().to_lower() == "osz":
		var r: Dictionary = OsuToTkc.from_osz(path, {"out_dir": _ensure(folder)})
		if not r.ok:
			return _no(str(r.why))
		var docs: Array = r.docs
		if pick < 0 or pick >= docs.size():
			return _no("the .osz has no difficulty %d" % (pick + 1))
		var doc: TkcDoc = docs[pick]
		var dest := MakerSession.unique_file(folder, doc.name, "tkc")
		var why := TkcWrite.save(doc, dest)
		if why != "":
			return _no(why)
		var warnings: Array = r.warnings.duplicate()
		warnings.append_array(_audio_beside(doc, folder, folder))
		return {"ok": true, "doc": doc, "path": dest, "warnings": warnings, "why": ""}
	var r2: Dictionary = OsuToTkc.from_file(path)
	if not r2.ok:
		return _no(str(r2.why))
	return _land(r2.doc, r2.warnings, folder, path.get_base_dir())


## A built chart into `folder` as a `.tkc`, its audio made readable beside it.
static func _land(doc: TkcDoc, warnings: Array, folder: String, source: String) -> Dictionary:
	folder = _ensure(folder)
	var dest := MakerSession.unique_file(folder, doc.name, "tkc")
	var why := TkcWrite.save(doc, dest)
	if why != "":
		return _no(why)
	var out: Array = warnings.duplicate()
	out.append_array(_audio_beside(doc, folder, source))
	return {"ok": true, "doc": doc, "path": dest, "warnings": out, "why": ""}


## A chart's audio must sit beside it (section 2). When it is not in `folder`, the one in
## `source` (the file's own folder) is copied in; when there is none, the warning says where a
## copy would have to come from, so the import is not silently unplayable.
static func _audio_beside(doc: TkcDoc, folder: String, source: String) -> Array:
	var name := doc.audio.get_file()
	if name == "":
		return []
	touch(folder)
	if FileAccess.file_exists(folder.path_join(name)):
		return []
	if source != "" and source != folder and FileAccess.file_exists(source.path_join(name)):
		if DirAccess.copy_absolute(source.path_join(name), folder.path_join(name)) == OK:
			return ["the audio %s was copied beside the chart" % name]
	var found := _audio_in(source)
	if found != "":
		if DirAccess.copy_absolute(found, folder.path_join(found.get_file())) == OK:
			return ["the audio %s was copied beside the chart as %s" % [name, found.get_file()]]
	return ["its audio %s is not beside the chart: copy it there, or the game will not play it" % name]


static func _audio_in(folder: String) -> String:
	if folder == "" or not DirAccess.dir_exists_absolute(folder):
		return ""
	var found := PackedStringArray()
	for f in DirAccess.get_files_at(folder):
		if str(f).get_extension().to_lower() in AUDIO_EXT:
			found.append(folder.path_join(f))
	return found[0] if found.size() == 1 else ""


# ---------- small helpers ----------

## The difficulty's name (the .osu's Version), its song and its creator, for the picker.
static func _osu_item(text: String, file: String) -> Dictionary:
	var meta := {}
	for line in text.split("\n"):
		var s := line.strip_edges()
		var at := s.find(":")
		if at <= 0:
			continue
		var k := s.substr(0, at)
		if k in ["Version", "Creator", "Title", "Artist"]:
			meta[k] = s.substr(at + 1).strip_edges()
	var song := str(meta.get("Artist", ""))
	var title := str(meta.get("Title", ""))
	if title != "":
		song = title if song == "" else song + " — " + title
	return {"name": str(meta.get("Version", file.get_basename())), "song": song,
		"by": str(meta.get("Creator", "")), "file": file}


static func _ensure(folder: String) -> String:
	if folder != "":
		touch(folder)
	return folder


static func touch(folder: String) -> void:
	if folder != "" and not DirAccess.dir_exists_absolute(folder):
		DirAccess.make_dir_recursive_absolute(folder)


static func _write(path: String, text: String) -> String:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return "cannot write %s (error %d)" % [path, FileAccess.get_open_error()]
	f.store_string(text)
	f.close()
	return ""


static func _done(path: String, warnings: Array) -> Dictionary:
	return {"ok": true, "path": path, "warnings": warnings, "why": ""}


static func _no(why: String) -> Dictionary:
	return {"ok": false, "doc": null, "path": "", "warnings": [], "why": why}
