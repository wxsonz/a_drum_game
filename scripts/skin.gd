class_name TaikoSkin
extends RefCounted
## The lane's look and drum sounds: built-in, osu!lazer argon, or an osu!taiko image skin
## (.osk / .zip / folder). Port of taiko_sim/src/skin.js. A skin only changes the look: the
## Taiko layout stays, and each image is fitted by its visible size (small note 70, big 106,
## lane art to the 130 band, left bar ending at the panel edge). Anything an image skin lacks
## falls back to the built-in drawing / sound, element by element (each call returns false).

const TINT := {"d": Color("#eb452c"), "k": Color("#438ead"), "roll": Color("#fcb806"), "balloon": Color("#e05ab0")}
## hit sounds, first file found wins (osu! sample sets: normal, drum, soft)
const SOUND_NAMES := {
	"d": ["taiko-normal-hitnormal", "taiko-drum-hitnormal", "taiko-soft-hitnormal", "normal-hitnormal"],
	"k": ["taiko-normal-hitclap", "taiko-drum-hitclap", "taiko-soft-hitclap", "normal-hitclap", "taiko-normal-hitwhistle"],
	"bigd": ["taiko-strong-hitnormal"], "bigk": ["taiko-strong-hitclap"],  # argon's own big-note sounds
	"finish": ["taiko-normal-hitfinish", "taiko-drum-hitfinish", "taiko-soft-hitfinish", "normal-hitfinish"],
	"combobreak": ["combobreak"],
}
## The pieces of a skin that can each come from a different skin (a hybrid).
const PARTS := [
	["lane", "Lane, left bar, judge mark"],
	["notes", "Notes, rolls, bar lines"],
	["drum", "Drum"],
	["explosion", "Hit explosion"],
	["judgement", "Judgement text"],
	["sounds", "Sounds"],
]
const U := 1.6  # osu! STABLE_MAGIC_SCALE_FACTOR, for the legacy drum offsets

const LANE_H := Player.LANE_H
const PANEL := Player.PANEL_W
const SMALL := Player.NOTE_R * 2.0
const BIG := Player.BIG_R * 2.0

var kind := "builtin"  ## builtin | argon | image
var name := "Built-in"
var imgs := {}  ## base name -> {tex, w, h (1x units), hd, box: Rect2 (1x units)}
var sounds := {}  ## base name -> AudioStream
var bursts: Array = []  ## skin.ini CustomComboBurstSounds
var version := 1.0
var _players := {}
## Mix and match: the skin for a part when it isn't this one (see PARTS and open_mixed).
var parts := {}  ## part -> TaikoSkin
var _note_cache := {}  ## note kind -> _note_info(), filled on first draw
## The skin page's tiles show a part even when it is switched off (dimmed, marked OFF)
static var show_all := false


## a part switched off on the skin page (Settings parts_off: lane, notes, drum, sounds): nothing is
## drawn or played for it, not even the built-in look (the draw calls say they drew it)
static func is_off(part: String) -> bool:
	return not show_all and part in Settings.get_v("parts_off")


# ---------- finding and loading ----------

## Skins to offer: [[label, value]]. Values: "builtin", "argon", or a path.
static func available() -> Array:
	var out := [["Built-in", "builtin"], ["osu! argon (lazer)", "argon"]]
	for dir in [ProjectSettings.globalize_path("res://skins"), Settings.root.path_join("taiko_sim/skins")]:
		var d := DirAccess.open(dir)
		if d == null:
			continue
		for f in d.get_files():
			if f.get_extension().to_lower() in ["osk", "zip"]:
				out.append([f.get_basename(), dir.path_join(f)])
		for f in d.get_directories():
			out.append([f, dir.path_join(f)])
	for p in Settings.get_v("skin_paths"):
		if not out.any(func(e): return e[1] == p):
			out.append([str(p).get_file().get_basename(), p])
	return out


static func open(value: String) -> TaikoSkin:
	var s := TaikoSkin.new()
	if value == "argon":
		s.kind = "argon"
		s.name = "osu! argon"
		s.sounds = Argon.load_sounds()
	elif value != "builtin" and value != "":
		var files := _read_zip(value) if FileAccess.file_exists(value) else _read_dir(value)
		s._build(value.get_file().get_basename(), files)
		if s.imgs.is_empty():
			push_warning("no osu!taiko images in %s" % value)
			return TaikoSkin.new()
	return s


## `base` with some parts taken from other skins: `picks` is {part: skin value}, "" or a
## missing part = the base's own. A skin used for several parts is opened once.
static func open_mixed(base: String, picks: Dictionary) -> TaikoSkin:
	var s := open(base)
	var opened := {}
	var used: Array = []
	for pt in PARTS:
		var v: String = str(picks.get(pt[0], ""))
		if v == "" or v == base:
			continue
		if not opened.has(v):
			opened[v] = open(v)
		s.parts[pt[0]] = opened[v]
		used.append("%s: %s" % [pt[0], opened[v].name])
	if used.size():
		s.name += " + " + ", ".join(used)
	return s


## A copy that shares this skin's images and sounds but has its own parts (so a skin opened
## once can be the base of several mixes, as in the skin page's previews).
func shell() -> TaikoSkin:
	var c := TaikoSkin.new()
	c.kind = kind
	c.name = name
	c.imgs = imgs
	c.sounds = sounds
	c.bursts = bursts
	c.version = version
	return c


## what kind the skin supplying `part` is (builtin | argon | image)
func kind_of(part: String) -> String:
	return parts[part].kind if parts.has(part) else kind


static func _keep(f: String) -> bool:
	if f == "skin.ini":
		return true
	if f.get_extension() in ["wav", "ogg", "mp3"]:
		var b := f.get_basename()
		return b.begins_with("taiko-") or b.contains("-hit") or b.begins_with("combobreak") or b.begins_with("comboburst")
	# not the judgement sprites: the built-in text is used
	return f.get_extension() == "png" and ((f.begins_with("taiko") and not f.begins_with("taiko-hit")) or f.begins_with("approachcircle"))


## osu! reads only the skin's own folder (the one with skin.ini); subfolders in skin zips are
## often optional variants that reuse the same names.
static func _read_zip(path: String) -> Dictionary:
	var z := ZIPReader.new()
	if z.open(path) != OK:
		return {}
	var names := z.get_files()
	var root := ""
	var best := 1 << 30
	for n in names:
		if n.get_file().to_lower() == "skin.ini" and n.length() < best:
			best = n.length()
			root = n.get_base_dir()
	if best == 1 << 30:  # no skin.ini: the folder with the most skin images
		var count := {}
		for n in names:
			if _keep(n.get_file().to_lower()):
				count[n.get_base_dir()] = count.get(n.get_base_dir(), 0) + 1
		var most := -1
		for d in count:
			if count[d] > most:
				most = count[d]
				root = d
	var files := {}
	for n in names:
		var base := n.get_file().to_lower()
		if n.get_base_dir() == root and _keep(base):
			files[base] = z.read_file(n)
	z.close()
	return files


static func _read_dir(path: String) -> Dictionary:
	var files := {}
	for f in DirAccess.get_files_at(path):
		if _keep(f.to_lower()):
			files[f.to_lower()] = FileAccess.get_file_as_bytes(path.path_join(f))
	return files


func _build(skin_name: String, files: Dictionary) -> void:
	kind = "image"
	name = skin_name
	for f in files:
		var bytes: PackedByteArray = files[f]
		if f.ends_with(".png"):
			var base: String = f.trim_suffix(".png")
			var hd := base.ends_with("@2x")
			base = base.trim_suffix("@2x")
			if imgs.has(base) and imgs[base].hd and not hd:
				continue  # prefer @2x
			var img := Image.new()
			if img.load_png_from_buffer(bytes) != OK:
				continue
			var k := 0.5 if hd else 1.0
			var used := img.get_used_rect()
			imgs[base] = {
				"tex": ImageTexture.create_from_image(img), "w": img.get_width() * k, "h": img.get_height() * k, "hd": hd,
				"box": Rect2(used.position * k, used.size * k) if used.size.x > 0 else Rect2(0, 0, img.get_width() * k, img.get_height() * k),
			}
		elif f.get_extension() in ["wav", "ogg", "mp3"] and bytes.size() > 100:  # skins ship empty files to mute a sound
			var st: AudioStream = null
			match f.get_extension():
				"wav": st = AudioStreamWAV.load_from_buffer(bytes)
				"ogg": st = AudioStreamOggVorbis.load_from_buffer(bytes)
				"mp3":
					st = AudioStreamMP3.new()
					st.data = bytes
			if st:
				sounds[f.get_basename()] = st
	var ini := {}
	if files.has("skin.ini"):
		for line in files["skin.ini"].get_string_from_utf8().split("\n"):
			var kv: PackedStringArray = str(line).split(":", true, 1)
			if kv.size() == 2 and not ini.has(kv[0].strip_edges()):
				ini[kv[0].strip_edges()] = kv[1].strip_edges()
	bursts = Array(str(ini.get("CustomComboBurstSounds", "")).split(",", false)).map(func(x): return int(x)).filter(func(x): return x > 0)
	var v := str(ini.get("Version", ""))
	version = 9.0 if v.to_lower() == "latest" else v.to_float() if v.is_valid_float() else 1.0


# ---------- sprite helpers ----------

func _sprite(base: String):
	return imgs.get(base, imgs.get(base + "-0"))


func _frames(base: String) -> Array:
	var out := []
	var i := 0
	while imgs.has("%s-%d" % [base, i]):
		out.append(imgs["%s-%d" % [base, i]])
		i += 1
	if out.is_empty() and imgs.has(base):
		out.append(imgs[base])
	return out


## scale that makes the visible part `size` wide
func _scale_to(sp: Dictionary, size: float) -> float:
	return size / maxf(1.0, sp.box.size.x)


func _put(ci: CanvasItem, sp: Dictionary, c: Vector2, sc: float, col := Color.WHITE) -> void:
	var size := Vector2(sp.w, sp.h) * sc
	if sp.has("atlas"):  # a note sprite: from the shared atlas, so a lane of notes batches
		ci.draw_texture_rect_region(sp.atlas, Rect2(c - size / 2.0, size), sp.region, col)
	else:
		ci.draw_texture_rect(sp.tex, Rect2(c - size / 2.0, size), false, col)


## The note sprites (circles and their overlay frames) copied into one texture. Drawn from
## their own textures, each note was two draw calls (body, overlay: the texture changes every
## rect, so nothing batched); from one atlas a whole lane of notes is a few. Same pixels, same
## order. Sprites get `atlas` and `region`; skipped (each its own texture, as before) if they
## won't fit one 8192 px texture.
func _pack_notes() -> void:
	var list := []
	for base in ["taikohitcircle", "taikobigcircle"]:
		var b = _sprite(base)
		if b != null and not list.has(b):
			list.append(b)
		for f in _frames(base + "overlay"):
			if not list.has(f):
				list.append(f)
	if list.is_empty() or list[0].has("atlas"):
		return
	const PAD := 2  # transparent gap: filtering never reads a neighbour
	var pics := []
	var w := 0
	var h := 0
	for sp in list:
		var im: Image = sp.tex.get_image()
		if im == null:
			return
		im.convert(Image.FORMAT_RGBA8)
		pics.append(im)
		w += im.get_width() + PAD * 2
		h = maxi(h, im.get_height() + PAD * 2)
	if w > 8192 or h > 8192:
		return
	var at := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var x := 0
	var regions := []
	for im in pics:
		at.blit_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), Vector2i(x + PAD, PAD))
		regions.append(Rect2(x + PAD, PAD, im.get_width(), im.get_height()))
		x += im.get_width() + PAD * 2
	var tex := ImageTexture.create_from_image(at)
	for i in list.size():
		list[i].atlas = tex
		list[i].region = regions[i]


## a bar sprite fitted to the lane band: scale and the image's top y
func _band(sp: Dictionary, Y: float) -> Vector2:
	var k: float = LANE_H / maxf(1.0, sp.box.size.y)
	return Vector2(k, Y - LANE_H / 2.0 - sp.box.position.y * k)


# ---------- drawing (each returns false when the skin has nothing for it) ----------

func lane(ci: CanvasItem, W: float, Y: float, gogo: bool) -> bool:
	if is_off("lane"):
		return true
	if parts.has("lane"):
		return parts.lane.lane(ci, W, Y, gogo)
	if kind == "argon":
		return Argon.lane(ci, W, Y)
	var right = _sprite("taiko-bar-right")
	if right == null:
		return false
	var b := _band(right, Y)
	ci.draw_texture_rect(right.tex, Rect2(0, b.y, W, right.h * b.x), false)
	var glow = _sprite("taiko-bar-right-glow") if gogo else null
	if glow:
		ci.draw_texture_rect(glow.tex, Rect2(0, b.y, W, right.h * b.x), false, Color(1, 1, 1, 0.8))
	return true


## the left bar sits right before the judge area, its band on the lane's
func _left_bar(Y: float):
	var left = _sprite("taiko-bar-left")
	if left == null:
		return null
	var b := _band(left, Y)
	return {"sp": left, "k": b.x, "top": b.y, "x": PANEL - left.w * b.x}


func bar_left(ci: CanvasItem, Y: float) -> bool:
	if is_off("lane"):
		return true
	if parts.has("lane"):
		return parts.lane.bar_left(ci, Y)
	if kind == "argon":
		return Argon.bar_left(ci, Y)
	var b = _left_bar(Y)
	if b == null:
		return false
	ci.draw_rect(Rect2(0, Y - LANE_H / 2.0, b.x + 1, LANE_H), Palette.panel)
	ci.draw_texture_rect(b.sp.tex, Rect2(b.x, b.top, b.sp.w * b.k, b.sp.h * b.k), false)
	return true


func target(ci: CanvasItem, x: float, Y: float, gogo: bool) -> bool:
	if is_off("lane"):
		return true
	if parts.has("lane"):
		return parts.lane.target(ci, x, Y, gogo)
	if kind == "argon":
		return Argon.target(ci, x, Y)
	var big = _sprite("taikobigcircle")
	var ring = _sprite("approachcircle")
	if big == null and ring == null:
		return false
	var glow = _sprite("taiko-glow") if gogo else null
	if glow:
		_put(ci, glow, Vector2(x, Y), _scale_to(glow, BIG * 1.6), Color(1, 1, 1, 0.7))
	if big:
		_put(ci, big, Vector2(x, Y), _scale_to(big, BIG), Color(0.5, 0.5, 0.5, 0.35))
	if ring:
		_put(ci, ring, Vector2(x, Y), _scale_to(ring, SMALL))
	return true


func note(ci: CanvasItem, pos: Vector2, kind_: String, beat: int, scale := 1.0) -> bool:
	if is_off("notes"):
		return true
	if parts.has("notes"):
		return parts.notes.note(ci, pos, kind_, beat, scale)
	if kind == "argon":
		return Argon.note(ci, pos, kind_, scale)
	var c: Array = _note_cache.get(kind_, [])
	if c.is_empty():
		c = _note_info(kind_)
		_note_cache[kind_] = c
	if c[0] == null:
		return false
	var sc: float = c[2] * scale
	_put(ci, c[0], pos, sc, c[3])
	var ov: Array = c[1]
	if ov.size():
		_put(ci, ov[posmod(beat, ov.size())], pos, sc)
	return true


## a note kind's [body, overlay frames, scale at size 1, tint], looked up once (a frame draws
## hundreds of notes; the lookups were most of their cost)
func _note_info(kind_: String) -> Array:
	var big := kind_ == "D" or kind_ == "K"
	var base := "taikobigcircle" if big else "taikohitcircle"
	var body = _sprite(base)
	if body == null:
		return [null]
	_pack_notes()
	var ov := _frames(base + "overlay")
	var sc := _scale_to(ov[0] if ov.size() else body, BIG if big else SMALL)  # the ring is the note's outer edge
	return [body, ov, sc, TINT.get(kind_.to_lower(), TINT.roll)]


## roll / balloon: tinted head, stretched middle, end cap
func roll(ci: CanvasItem, x1: float, x2: float, Y: float, kind_: String, beat: int) -> bool:
	if is_off("notes"):
		return true
	if parts.has("notes"):
		return parts.notes.roll(ci, x1, x2, Y, kind_, beat)
	if kind == "argon":
		return Argon.roll(ci, x1, x2, Y, kind_)
	var base := "taikobigcircle" if kind_ == "bigroll" else "taikohitcircle"
	var head = _sprite(base)
	if head == null:
		return false
	var col: Color = TINT.balloon if kind_ == "balloon" else TINT.roll
	var ov := _frames(base + "overlay")
	var sc := _scale_to(ov[0] if ov.size() else head, BIG if kind_ == "bigroll" else SMALL)  # as the note: by its ring
	if kind_ != "balloon" and x2 > x1:
		var mid = _sprite("taiko-roll-middle")
		var end = _sprite("taiko-roll-end")  # the same scale as the head, so the roll is as thick as its note
		if mid:
			ci.draw_texture_rect(mid.tex, Rect2(x1, Y - mid.h * sc / 2.0, x2 - x1, mid.h * sc), false, col)
		if end:
			ci.draw_texture_rect(end.tex, Rect2(x2, Y - end.h * sc / 2.0, end.w * sc, end.h * sc), false, col)
	_put(ci, head, Vector2(x1, Y), sc, col)
	if ov.size():
		_put(ci, ov[posmod(beat, ov.size())], Vector2(x1, Y), sc)
	return true


func barline(ci: CanvasItem, x: float, top: float, h: float) -> bool:
	if is_off("notes"):
		return true
	if parts.has("notes"):
		return parts.notes.barline(ci, x, top, h)
	if kind == "argon":
		return Argon.barline(ci, x, top, h)
	var sp = _sprite("taiko-barline")
	if sp == null:
		return false
	var w := maxf(1.0, sp.w * h / sp.h)
	ci.draw_texture_rect(sp.tex, Rect2(x - w / 2.0, top, w, h), false)
	return true


## Drum halves, placed exactly as osu! does for legacy skins (LegacyInputDrum.cs): fixed
## offsets in the left bar's own 1x pixels times 1.6. The left rim and the right centre are
## mirrored. Skins with Version >= 2.1 use 0 / 56 instead. Hit: in 80 ms, hold 100, out 50.
func _drum_parts() -> Dictionary:
	var old := version < 2.1
	return {
		"cy": (31.0 if old else 0.0) * U, "ry": (23.0 if old else 0.0) * U,
		"cL": (18.0 if old else 0.0) * U, "cR": (54.0 if old else 56.0) * U,
		"rL": (8.0 if old else 0.0) * U, "rR": (53.0 if old else 56.0) * U,
	}


func drum(ci: CanvasItem, Y: float, pads: Dictionary, t: float) -> bool:
	if is_off("drum"):
		return true
	if parts.has("drum"):
		return parts.drum.drum(ci, Y, pads, t)
	if kind == "argon":
		return Argon.drum(ci, Y, pads, t)
	var inner = _sprite("taiko-drum-inner")
	var outer = _sprite("taiko-drum-outer")
	var b = _left_bar(Y)
	if b == null or (inner == null and outer == null):
		return false
	var P := _drum_parts()
	for hc in [["L", "d"], ["R", "d"], ["L", "k"], ["R", "k"]]:
		var sp = inner if hc[1] == "d" else outer
		var age: float = t - pads.get(hc[0] + hc[1], -1e9)
		if sp == null or age > 230.0:
			continue
		var a := age / 80.0 if age < 80.0 else 1.0 if age < 180.0 else 1.0 - (age - 180.0) / 50.0
		var x: float = (P.cL if hc[0] == "L" else P.cR) if hc[1] == "d" else (P.rL if hc[0] == "L" else P.rR)
		var y: float = P.cy if hc[1] == "d" else P.ry
		var mirror: bool = (hc[0] == "R") if hc[1] == "d" else (hc[0] == "L")
		var w: float = sp.w * b.k
		var h: float = sp.h * b.k
		var at := Vector2(b.x + x * b.k, b.top + y * b.k)
		if mirror:
			ci.draw_set_transform(at + Vector2(w, 0), 0, Vector2(-1, 1))
			ci.draw_texture_rect(sp.tex, Rect2(0, 0, w, h), false, Color(1, 1, 1, a))
			ci.draw_set_transform_matrix(Transform2D.IDENTITY)
		else:
			ci.draw_texture_rect(sp.tex, Rect2(at, Vector2(w, h)), false, Color(1, 1, 1, a))
	return true


## middle of the drum (for the combo number), or -1 for the built-in position
func drum_x() -> float:
	if parts.has("drum"):
		return parts.drum.drum_x()
	if kind == "argon":
		return Argon.DRUM_X
	var inner = _sprite("taiko-drum-inner")
	var b = _left_bar(0)
	if inner == null or b == null:
		return -1.0
	var P := _drum_parts()
	return b.x + (P.cL + inner.w + P.cR) / 2.0 * b.k


## argon only: hit explosion under the notes, and its own judgement
func explosion(ci: CanvasItem, x: float, Y: float, j: Dictionary, now: float) -> void:
	if parts.has("explosion"):
		parts.explosion.explosion(ci, x, Y, j, now)
		return
	if kind == "argon":
		Argon.explosion(ci, x, Y, j, now)


func judge(ci: CanvasItem, font: Font, x: float, Y: float, j: Dictionary, now: float) -> bool:
	if parts.has("judgement"):
		return parts.judgement.judge(ci, font, x, Y, j, now)
	return kind == "argon" and Argon.judge(ci, font, x, Y, j, now)


# ---------- sounds ----------

## Players for this skin's sounds, under `host` (one per sound so hits never swap streams).
func attach(host: Node) -> void:
	if parts.has("sounds"):
		parts.sounds.attach(host)
		return
	for n in sounds:
		var p := AudioStreamPlayer.new()
		p.stream = sounds[n]
		p.bus = "Drum"
		p.max_polyphony = 8
		host.add_child(p)
		_players[n] = p
		HitSounds.slot(sounds[n])  # decoded now, not at the first hit


func detach() -> void:
	if parts.has("sounds"):
		parts.sounds.detach()
		return
	for p in _players.values():
		p.queue_free()
	_players.clear()


func play(what: String) -> bool:
	if is_off("sounds"):
		return true  # silent, and no built-in sound either
	if parts.has("sounds"):
		return parts.sounds.play(what)
	for n in SOUND_NAMES.get(what, [what]):
		if _players.has(n):
			if not HitSounds.play(sounds[n]):
				_players[n].play()
			return true
	return false


## the stream play(what) would play; null: none here (or sounds are off)
func stream_of(what: String) -> AudioStream:
	if is_off("sounds"):
		return null
	if parts.has("sounds"):
		return parts.sounds.stream_of(what)
	for n in SOUND_NAMES.get(what, [what]):
		if sounds.has(n):
			return sounds[n]
	return null


## combo milestones: skin.ini CustomComboBurstSounds (comboburst-i at the i-th value), else
## every 100 a random one
func combo(n: int) -> void:
	if is_off("sounds"):
		return
	if parts.has("sounds"):
		parts.sounds.combo(n)
		return
	var i := bursts.find(n)
	if i >= 0:
		if not play("comboburst-%d" % i):
			play("comboburst")
	elif bursts.is_empty() and n % 100 == 0:
		var all := _players.keys().filter(func(k): return k.begins_with("comboburst"))
		if all.size():
			play(all.pick_random())
