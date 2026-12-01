class_name Catalog
extends RefCounted
## The song list, built by the game itself from its song folders (G-011); taiko_sim's
## catalog.json is no longer read. Each song is a folder (one TJA and its audio, or .tkc charts)
## inside one of Settings.song_folders(); its entry is Library.entry_for's.
##
## Parsing every chart costs ~55 ms a song (2,477 songs: ~137 s on one core), so entries are kept
## in `<game dir>/cache/catalog.json` with a stamp of their folder (its files' names and times).
## Stamping every folder costs ~130 ms, so each start checks them all and parses only the songs
## that are new or changed (main.gd, on the worker pool, a batch at a time).

const VERSION := 2  ## 2: one part per song folder (root -> name -> {stamp, entry})
## What an entry keeps in the cache: the fields the browser reads. Runtime fields (new, tkc,
## the browser's own) are left out: .tkc charts are read again at every start (main.gd).
const KEEP := ["id", "dir", "title", "sub", "cat", "tja", "audio", "pv", "courses"]

var where := {}  ## song folder name -> the song folder holding it
var dirs := PackedStringArray()  ## every song folder name, in folder order
var stamps := {}  ## name -> the stamp its entry (or its "no song here") was built at
var path := file()  ## the cache file (a test points it elsewhere)
var _cache := {}  ## the file's songs: song folder -> name -> {stamp, entry}


## Every song folder in `folders`: {where, dirs}. A name in two folders is the first one's: the
## browser and the history know a song by its folder name.
static func listing(folders: PackedStringArray) -> Dictionary:
	var at := {}
	var names := PackedStringArray()
	for root in folders:
		if not DirAccess.dir_exists_absolute(root):
			continue
		for d in DirAccess.get_directories_at(root):
			if d.begins_with(".") or at.has(d):
				continue
			at[d] = root
			names.append(d)
	return {"where": at, "dirs": names}


## A folder's stamp: its files' names and modified times. A changed, added or removed file
## changes it.
static func stamp(folder: String) -> int:
	var parts := PackedStringArray()
	for f in DirAccess.get_files_at(folder):
		parts.append("%s:%d" % [f, FileAccess.get_modified_time(folder.path_join(f))])
	return hash(",".join(parts))


## One song, from a worker: [name, entry or {} when the folder holds no song, stamp]. The stamp
## is taken first, so a file changed during the parse makes the entry stale, not wrong.
static func build(dir: String) -> Array:
	var st := stamp(Settings.song_path(dir))
	return [dir, Library.entry_for(dir), st]


static func file() -> String:
	return Settings.game_dir().path_join("cache/catalog.json")


## Lists the song folders and reads the cache: {songs, empty}, the entries still as they are on
## disk and the folders known to hold no song. Everything else in `dirs` needs a build.
func open(folders := Settings.song_folders()) -> Dictionary:
	refresh_listing(folders)
	_cache = {}
	if FileAccess.file_exists(path):
		var data = JSON.parse_string(FileAccess.get_file_as_string(path))
		if data is Dictionary and int(data.get("version", 0)) == VERSION and data.get("folders") is Dictionary:
			_cache = data.folders
	var songs: Array = []
	var empty: Array = []
	for d in dirs:
		var c := cached(d)
		if c.is_empty():
			continue
		if c.entry.is_empty():
			empty.append(d)
		else:
			songs.append(c.entry)
	return {"songs": songs, "empty": empty}


## A song's cached entry when its folder is as it was: {entry ({} = no song there), stamp}, and
## its stamp is taken; {} when it must be built.
func cached(dir: String) -> Dictionary:
	if not where.has(dir):
		return {}
	var c = _cache.get(where[dir], {}).get(dir)
	if not c is Dictionary or not c.get("entry") is Dictionary:
		return {}
	var st := stamp(where[dir].path_join(dir))
	if int(c.get("stamp", 0)) != st:
		return {}
	stamps[dir] = st
	return {"entry": c.entry, "stamp": st}


## Lists the folders again and tells Settings where each song is.
func refresh_listing(folders := Settings.song_folders()) -> void:
	var l := listing(folders)
	where = l.where
	dirs = l.dirs
	Settings.set_song_roots(where)


## Writes the cache: `songs` (entries) and `empty` (names with no song) of the folders in use, with
## their stamps; a song without one (not built here) isn't kept. Folders not in use now (another
## --library, one removed in Settings) keep their part while they exist, so going back to them
## is quick.
func save(songs: Array, empty: Dictionary) -> void:
	var out := {}
	var used := {}
	for d in where:
		used[where[d]] = true
	for root in _cache:
		if not used.has(root) and DirAccess.dir_exists_absolute(root):
			out[root] = _cache[root]
	for s in songs:
		var d := str(s.get("dir", ""))
		if stamps.has(d) and where.has(d):
			var e := {}
			for k in KEEP:
				if s.has(k):
					e[k] = s[k]
			if not out.has(where[d]):
				out[where[d]] = {}
			out[where[d]][d] = {"stamp": stamps[d], "entry": e}
	for d in empty:
		if stamps.has(d) and where.has(d):
			if not out.has(where[d]):
				out[where[d]] = {}
			out[where[d]][d] = {"stamp": stamps[d], "entry": {}}
	_cache = out
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_warning("catalog: can't write %s (%s)" % [path, error_string(FileAccess.get_open_error())])
		return
	f.store_string(JSON.stringify({"version": VERSION, "folders": out}))
	f.close()
