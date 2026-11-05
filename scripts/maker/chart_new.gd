class_name TkcNew
extends RefCounted
## A new chart for a song: a TkcDoc with a fresh id, the song's title and artist (from its TJA,
## else from its folder), the audio's file name, SHA-256 and sample rate, offset 0 and a tempo
## at 1:0 (the TJA's BPM, else 120).
##
##   var r := TkcNew.for_song("/lib/Song/song.ogg", "/lib/Song/song.tja")   # {ok, doc, why}
##   TkcWrite.save(r.doc, "/lib/Song/my Oni.tkc")

## `audio_path` is the song's audio file; `tja_path` its TJA, or "" for none (the title is then
## the folder's name). `audio_rel` is the audio as the chart file will name it, relative to
## the chart's folder (default: the file's name, for a chart beside its audio).
static func for_song(audio_path: String, tja_path := "", audio_rel := "") -> Dictionary:
	if not FileAccess.file_exists(audio_path):
		return _no("the audio %s is not there" % audio_path)
	var rate := audio_rate(audio_path)
	if rate < 1:
		return _no("cannot read the sample rate of %s (ogg, wav, mp3 and flac are known)" % audio_path)
	var d := TkcDoc.blank()
	d.id = new_id()
	d.title = audio_path.get_base_dir().get_file()
	d.audio = audio_rel if audio_rel != "" else audio_path.get_file()
	d.audio_sha256 = FileAccess.get_sha256(audio_path)
	d.rate = rate
	d.name = "Oni"
	d.level = 1
	if tja_path != "" and FileAccess.file_exists(tja_path):
		var head := tja_head(Tja.read_file(tja_path))
		if head.title != "":
			d.title = head.title
		if head.artist != "":
			d.artist = head.artist
		var bpm: float = TkcDoc.norm_decimal(head.bpm)
		if bpm >= 1e-6 and bpm <= 1e6:
			d.tempos[0].bpm = bpm
	if d.title == "" or TkcDoc.text_form(d.title) == null:
		d.title = "Untitled"
	if d.artist != null and TkcDoc.text_form(d.artist) == null:
		d.artist = null
	var why := d.validate()
	if why != "":
		return _no(why)
	return {"ok": true, "doc": d, "why": ""}


static func _no(why: String) -> Dictionary:
	return {"ok": false, "doc": null, "why": why}


## 128 random bits as 32 lowercase hex digits.
static func new_id() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()


## What a TJA's header says: {title, artist (SUBTITLE without its `--`), bpm}, "" and 120 for
## what it does not say. Only the lines before the first COURSE: / #START count.
static func tja_head(text: String) -> Dictionary:
	var out := {"title": "", "artist": "", "bpm": 120.0}
	for raw in text.split("\n"):
		var line: String = raw.strip_edges()
		if line.begins_with("COURSE:") or line.begins_with("#START"):
			break
		if line.begins_with("TITLE:"):
			out.title = line.substr(6).strip_edges()
		elif line.begins_with("SUBTITLE:"):
			out.artist = line.substr(9).strip_edges().trim_prefix("--").strip_edges()
		elif line.begins_with("BPM:"):
			var s := line.substr(4).strip_edges()
			if s.is_valid_float() and s.to_float() > 0.0:
				out.bpm = s.to_float()
	return out


## The sample rate in an audio file's header: Ogg Vorbis, WAV, MP3 and FLAC. 0 when unknown.
static func audio_rate(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 0
	var b := f.get_buffer(65536)
	f.close()
	if b.size() < 32:
		return 0
	if _is(b, 0, "OggS"):
		# the first page holds the identification packet: 0x01 "vorbis" version(4) channels(1) rate(4)
		var at := 27 + b[26]
		if _is(b, at + 1, "vorbis"):
			return _le(b, at + 12, 4)
		return 0
	if _is(b, 0, "RIFF") and _is(b, 8, "WAVE"):
		var p := 12
		while p + 8 <= b.size():
			var size := _le(b, p + 4, 4)
			if _is(b, p, "fmt "):
				return _le(b, p + 12, 4)
			p += 8 + size + (size & 1)
		return 0
	if _is(b, 0, "fLaC"):
		return (b[18] << 12) | (b[19] << 4) | (b[20] >> 4)
	var p2 := 0
	if _is(b, 0, "ID3"):
		p2 = 10 + ((b[6] & 0x7F) << 21 | (b[7] & 0x7F) << 14 | (b[8] & 0x7F) << 7 | (b[9] & 0x7F))
	while p2 + 4 <= b.size():
		if b[p2] == 0xFF and (b[p2 + 1] & 0xE0) == 0xE0:
			var version := (b[p2 + 1] >> 3) & 3  # 3 MPEG-1, 2 MPEG-2, 0 MPEG-2.5
			var idx := (b[p2 + 2] >> 2) & 3
			if version != 1 and idx != 3:
				var base: int = [44100, 48000, 32000][idx]
				return base if version == 3 else base / 2 if version == 2 else base / 4
		p2 += 1
	return 0


static func _is(b: PackedByteArray, at: int, text: String) -> bool:
	var t := text.to_ascii_buffer()
	return at >= 0 and at + t.size() <= b.size() and b.slice(at, at + t.size()) == t


static func _le(b: PackedByteArray, at: int, n: int) -> int:
	var v := 0
	for i in n:
		if at + i < b.size():
			v |= b[at + i] << (8 * i)
	return v
