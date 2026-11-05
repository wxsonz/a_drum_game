class_name Osz
extends RefCounted
## osu!'s `.osz`: a zip holding a song folder (the `.osu` files and the audio).
##
##   Osz.write("/tmp/song.osz", {"a.osu": bytes, "song.ogg": bytes})   # "" or why not
##   var r := Osz.read("/tmp/song.osz")                               # {ok, files: {name: bytes}, why}
##
## Names inside the zip are flat file names: the .osu files and the audio of one song. A name
## that is already there is kept once (the first), and counted in `dups`.


## Writes `files` (name -> PackedByteArray) as a zip at `path`. "" when written, else why not.
static func write(path: String, files: Dictionary) -> String:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	var z := ZIPPacker.new()
	var err := z.open(path)
	if err != OK:
		return "cannot write %s (error %d)" % [path, err]
	for name in files:
		if z.start_file(str(name)) != OK:
			z.close()
			return "cannot put %s in %s" % [name, path]
		z.write_file(files[name])
		z.close_file()
	z.close()
	return ""


## The zip's files by file name (a folder inside the zip is dropped from the name).
static func read(path: String) -> Dictionary:
	var z := ZIPReader.new()
	var err := z.open(path)
	if err != OK:
		return {"ok": false, "files": {}, "dups": [], "why": "cannot read %s (error %d)" % [path, err]}
	var files := {}
	var dups: Array = []
	for entry in z.get_files():
		if entry.ends_with("/"):
			continue
		var name := entry.get_file()
		if name == "":
			continue
		if files.has(name):
			dups.append(name)
			continue
		files[name] = z.read_file(entry)
	z.close()
	return {"ok": true, "files": files, "dups": dups, "why": ""}
