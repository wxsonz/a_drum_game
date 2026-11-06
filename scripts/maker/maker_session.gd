class_name MakerSession
extends RefCounted
## The chart being made, and the files around it: opening a chart, making a new one for a song or
## for an audio file, saving, and cleaning up what a never-saved new chart left behind. No
## screen in here, so a probe can run it.
##
##   var r := MakerSession.open_chart("Some Song", "my Oni.tkc")      # {ok, session, why}
##   var r := MakerSession.new_for_song(song_entry)                   # a chart next to the song
##   var r := MakerSession.new_from_audio("/home/me/music/track.ogg") # a song folder of its own
##   session.edit.set_header("level", 7)  ...  session.save()
##
## Charts go into `Settings.library` (a probe points that at a temp copy).

const AUDIO_EXTS := ["ogg", "mp3"]  ## what the game can play

## The modes charts were left in, by chart file: the memory has to outlive the session.
static var _modes := {}

var doc: TkcDoc
var edit: TkcEdit
var stream: AudioStream
var dir := ""  ## the song folder, library-relative
var path := ""  ## the chart file (absolute)
var audio_path := ""  ## the audio file (absolute)
var warning := ""  ## e.g. "audio changed since this chart was made"
var saved_once := false  ## the file is on disk
var maker_mode := "timing"  ## the maker mode (MakerModes.ORDER) this chart was left in: reopening it comes back in it
var test_path := ""  ## the .tkc a test play opens (<song>/.testplay/<file>.tkc): never the chart
var _made_dir := ""  ## a song folder this session made (absolute), emptied again if nothing is saved
var _made_audio := ""  ## the audio copied into it
var _clean: TkcDoc  ## the doc as last read or saved
var _clean_rev := -1
var _dirty := false


static func _no(why: String) -> Dictionary:
	return {"ok": false, "session": null, "why": why}


static func song_folder(rel_dir: String) -> String:
	return Settings.library.path_join(rel_dir)


## An existing chart file of a song folder.
static func open_chart(rel_dir: String, file: String) -> Dictionary:
	var folder := song_folder(rel_dir)
	var chart_path := folder.path_join(file)
	var r := TkcRead.read_file(chart_path)
	if not r.ok:
		return _no(r.why)
	var s := MakerSession.new()
	s.doc = r.doc
	s.dir = rel_dir
	s.path = chart_path
	s.saved_once = true
	s.audio_path = folder.path_join(s.doc.audio).simplify_path()
	var why := s._load_audio()
	if why != "":
		return _no(why)
	if FileAccess.get_sha256(s.audio_path) != s.doc.audio_sha256:
		s.warning = "audio changed since this chart was made: its offset may not hold"
	s._begin()
	return {"ok": true, "session": s, "why": ""}


## A new chart for a song entry of the browser ({dir, audio, tja, ...}): next to the song, its
## audio and (for the title and BPM) its TJA. Nothing is written until save().
static func new_for_song(song: Dictionary) -> Dictionary:
	var rel_dir := str(song.get("dir", ""))
	var rel_audio := str(song.get("audio", ""))
	if rel_dir == "" or rel_audio == "":
		return _no("this song has no audio file to make a chart for")
	var tja := str(song.get("tja", ""))
	var r := TkcNew.for_song(Settings.library.path_join(rel_audio),
			Settings.library.path_join(tja) if tja != "" else "",
			rel_audio.trim_prefix(rel_dir + "/"))
	if not r.ok:
		return _no(r.why)
	var s := MakerSession.new()
	s.doc = r.doc
	s.dir = rel_dir
	var folder := song_folder(rel_dir)
	s.audio_path = folder.path_join(s.doc.audio).simplify_path()
	s.path = unique_file(folder, s.doc.name, "tkc")
	var why := s._load_audio()
	if why != "":
		return _no(why)
	s._begin()
	return {"ok": true, "session": s, "why": ""}


## A new song folder in the library named after the audio file, the audio copied into it, and a
## chart for it. The folder is made now; if the session ends without a save it is taken away again
## (discard).
static func new_from_audio(src: String) -> Dictionary:
	if not FileAccess.file_exists(src):
		return _no("%s is not there" % src)
	if src.get_extension().to_lower() not in AUDIO_EXTS:
		return _no("the game plays ogg and mp3 files, not %s" % src.get_extension())
	var name := clean_name(src.get_file().get_basename())
	var folder := unique_dir(Settings.library, name)
	if DirAccess.make_dir_absolute(folder) != OK:
		return _no("cannot make the folder %s" % folder)
	var copy := folder.path_join(src.get_file())
	if DirAccess.copy_absolute(src, copy) != OK:
		DirAccess.remove_absolute(folder)
		return _no("cannot copy the audio into %s" % folder)
	var r := TkcNew.for_song(copy)
	var s := MakerSession.new()
	s._made_dir = folder
	s._made_audio = copy
	if not r.ok:
		s.discard()
		return _no(r.why)
	s.doc = r.doc
	s.dir = folder.get_file()
	s.audio_path = copy
	s.path = unique_file(folder, s.doc.name, "tkc")
	var why := s._load_audio()
	if why != "":
		s.discard()
		return _no(why)
	s._begin()
	return {"ok": true, "session": s, "why": ""}


func _load_audio() -> String:
	if not FileAccess.file_exists(audio_path):
		return "the audio %s is not there" % audio_path.get_file()
	stream = Browser.load_audio(audio_path)
	if stream == null:
		return "the maker plays ogg and mp3 files, not %s" % audio_path.get_extension()
	return ""


func _begin() -> void:
	edit = TkcEdit.new(doc)
	_clean = doc.clone()
	_clean_rev = doc.revision
	_dirty = false
	maker_mode = _modes.get(path, "timing")


## The mode the maker was left in is kept for the chart, not for the session: a session is dropped
## when the maker closes, and reopening the chart must come back in the same mode. Only the mode
## changes here; the chart and its history are untouched.
func set_maker_mode(m: String) -> void:
	maker_mode = m
	if path != "":
		_modes[path] = m


# ---------- state ----------

## The doc differs from what was last read or saved. (Checked again only when the doc has moved.)
func dirty() -> bool:
	if doc.revision != _clean_rev:
		_clean_rev = doc.revision
		_dirty = not doc.equals(_clean)
	return _dirty


## "" when written. The chart is written to a temporary file and moved over the old one, so a
## crash never leaves half a chart.
func save() -> String:
	var tmp := path + ".part"
	var why := TkcWrite.save(doc, tmp)
	if why != "":
		DirAccess.remove_absolute(tmp)
		return why
	if DirAccess.rename_absolute(tmp, path) != OK:
		DirAccess.remove_absolute(tmp)
		return "cannot write %s" % path
	_clean = doc.clone()
	_clean_rev = doc.revision
	_dirty = false
	saved_once = true
	return ""


## Leaving without saving: what this session made on disk and never saved is removed (a song
## folder holding only the audio copied into it). Charts and folders that were there are not touched.
func discard() -> void:
	drop_test()
	if saved_once or _made_dir == "":
		return
	if _made_audio != "" and FileAccess.file_exists(_made_audio):
		DirAccess.remove_absolute(_made_audio)
	if DirAccess.get_files_at(_made_dir).is_empty() and DirAccess.get_directories_at(_made_dir).is_empty():
		DirAccess.remove_absolute(_made_dir)
	_made_dir = ""


# ---------- a test play's copy of the chart ----------

## The chart as it is now (unsaved edits too) in a file a test play opens:
## <song>/.testplay/<chart file>.tkc. Never the chart itself, and in a folder of its own, so the
## song list never shows it. "" or why it could not be written (a chart with an error in it).
func write_test() -> String:
	if doc == null:
		return "no chart to play"
	var folder := song_folder(dir) if dir != "" else audio_path.get_base_dir()
	if folder == "":
		return "this chart is in no song folder"
	var sub := folder.path_join(".testplay")
	if DirAccess.make_dir_recursive_absolute(sub) != OK:
		return "cannot make %s" % sub
	var base := path.get_file().get_basename() if path != "" else doc.name
	test_path = sub.path_join(clean_name(base) + ".tkc")
	var why := TkcWrite.save(doc, test_path)
	if why != "":
		drop_test()
		return why
	return ""


## The test play is over: its copy goes, and the folder with it when it is the only thing in there.
func drop_test() -> void:
	if test_path == "":
		return
	if FileAccess.file_exists(test_path):
		DirAccess.remove_absolute(test_path)
	var sub := test_path.get_base_dir()
	if DirAccess.dir_exists_absolute(sub) and DirAccess.get_files_at(sub).is_empty():
		DirAccess.remove_absolute(sub)
	test_path = ""


# ---------- an autosave ----------

## Whether `editor/autosave/<id>.tkc` is newer than this session's chart file: its edits may be
## ones the chart never got (the maker saves it every minute: see MakerScreen.AUTOSAVE_S).
func autosave_newer() -> Dictionary:
	var a := MakerIo.autosave_of(doc.id)
	if a.is_empty() or not saved_once:
		return {}
	if int(a.mtime) > FileAccess.get_modified_time(path):
		return a
	return {}


## Takes an autosave's chart in place of the file's: the edits are back, and the session is dirty
## (the file on disk still holds the last save), so Ctrl+S writes it.
func restore_autosave(saved: TkcDoc) -> void:
	var before := doc  # the chart as it was read: what dirty() compares against
	doc = saved
	doc.revision += 1
	edit = TkcEdit.new(doc)
	_clean = before
	_clean_rev = -1  # so dirty() works it out again
	_dirty = true


# ---------- names ----------

## a file or folder name from free text: no path or reserved characters, no edge blanks
static func clean_name(s: String) -> String:
	var out := ""
	for i in s.length():
		var c := s.unicode_at(i)
		out += "_" if (c < 32 or c == 127 or s[i] in "/\\:*?\"<>|") else s[i]
	out = out.strip_edges().trim_prefix(".")
	return out if out != "" else "Untitled"


## folder/name.ext, or folder/name 2.ext ... when that is taken
static func unique_file(folder: String, name: String, ext: String) -> String:
	var base := clean_name(name)
	var p := folder.path_join("%s.%s" % [base, ext])
	var n := 2
	while FileAccess.file_exists(p) or FileAccess.file_exists(p + ".part"):
		p = folder.path_join("%s %d.%s" % [base, n, ext])
		n += 1
	return p


static func unique_dir(parent: String, name: String) -> String:
	var p := parent.path_join(name)
	var n := 2
	while DirAccess.dir_exists_absolute(p) or FileAccess.file_exists(p):
		p = parent.path_join("%s %d" % [name, n])
		n += 1
	return p
