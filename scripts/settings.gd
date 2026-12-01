extends Node
## Player settings (user://settings.cfg, ~/.local/share/a_drum_game/) and the audio buses. Song and Drum each have a
## volume; both feed Master. Slider % -> gain on a squared curve, as in the web player.

const FILE := "user://settings.cfg"
const DEFAULTS := {
	"audio_delay_ms": 32,  # how much later than the output buffer sound is heard (SongClock.latency); measured on the laptop output
	"offset_ms": 0, "scroll": 1.0, "hands": true, "swipe_ms": 300,
	"layout": "kddk", "keys": [KEY_D, KEY_F, KEY_J, KEY_K],  # the colour of each drum key, left to right, and the four keys
	"vol_master": 80, "vol_song": 80, "vol_drum": 80,
	"course": "Oni", "last_song": -1, "skin": "builtin", "skin_paths": [],
	"skin_parts": {},  # hybrid skin: part -> skin value taken from a skin other than the base (TaikoSkin.PARTS)
	"parts_off": [],  # skin parts switched off on the skin page: lane, notes, drum, sounds (TaikoSkin.is_off)
	"fullscreen": true,
	"keep_pitch": false,  # a practice speed changes the tempo only (the pitch stays), not tempo and pitch together
	"fps_cap": 0, "loop_hz": -1, "stats": false,  # render rate (0 = screen refresh, -1 = unlimited, else Hz); input loop rate (-1 = auto, 0 = unlimited); F3 stats
	"fx_explosion": true, "fx_judge": true, "fx_rings": false, "fx_fly": true,  # hit effects, for any skin: which are drawn
	"theme": "Night purple", "theme_bg": "120e26", "theme_accent": "ffcf3d",
	"maker_pins": ["D", "K", "d.k.", "d.dd", "", ""],  # the chart maker's pinned brushes, on its radial (MakerBrush.PIN_AT): ring 1's last two slices, ring 3's last four
	"song_folders": [],  # where the songs are (G-011), first one first; empty = default_library()
}

signal song_folders_changed

var values := {}
## taiko/ (the folder holding taiko_library, taiko_sim, taiko_coach): optional neighbours now
## (practice marks, extra skins); the game runs without them.
var root := ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
## The first song folder (G-011): where the chart maker puts a new song, and where a song whose
## folder isn't known yet is looked for. The others are in song_folders().
var library := default_library()
var _where := {}  ## song folder name -> the song folder holding it (Catalog.listing; the first folder wins)
var _where_lock := Mutex.new()  ## workers resolve paths while the main thread swaps the map
## Rendering is paced separately from the loop: the loop runs up to 1000 times a second so
## key presses are timed within ~1 ms, but a frame is drawn and handed to the compositor only
## once per screen refresh. Drawing every pass (400+ frames/s on a 240 Hz screen) filled the
## compositor's buffers, and the driver then blocked the game 10-25 ms until one was free:
## the stutters in the debug reports. Screens skip drawing unless `render_due`.
var render_due := true
var render_hz := 240.0
var unlimited := false  ## draw on every loop (the "max out" mode)
var _keys: TaikoKeys  ## reads the keyboard on its own thread (Wayland); null elsewhere
var _last_render := 0.0  ## usec, fractional: a whole-usec period (4166 for 4166.7) drifted 0.16 ms a second against the screen
## command line after `--`: --song ID --course NAME --timing-log --clock-log --fps N --mute --autoplay --calibrate --theme NAME --windowed --render-hz N --no-key-thread --no-drum-out
var args := {}


## The song folder used when none is set: `library/` in the repo when the repo has one (a symlink
## to ../taiko_library, which is how a task's worktree gets the same songs), else ../taiko_library.
static func default_library() -> String:
	var own := ProjectSettings.globalize_path("res://").path_join("library").simplify_path()
	if DirAccess.dir_exists_absolute(own):
		return own
	return ProjectSettings.globalize_path("res://").path_join("..").simplify_path().path_join("taiko_library")


func _ready() -> void:
	_move_old_data()
	var cfg := ConfigFile.new()
	cfg.load(FILE)
	for k in DEFAULTS:
		values[k] = cfg.get_value("player", k, DEFAULTS[k])
	var sp: Dictionary = values.skin_parts
	if sp.has("effects"):  # the effects part became two: the explosion and the judgement text
		var v = sp.effects
		sp.erase("effects")
		for p in ["explosion", "judgement"]:
			if not sp.has(p):
				sp[p] = v
	for bus in ["Song", "Drum"]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus)
			AudioServer.set_bus_send(i, "Master")
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		if a[i].begins_with("--"):
			args[a[i].substr(2)] = a[i + 1] if i + 1 < a.size() and not a[i + 1].begins_with("--") else true
	library = song_folders()[0]
	if DisplayServer.get_name() == "Wayland" and not args.has("no-key-thread"):
		_keys = TaikoKeys.new()
		if not _keys.start(DisplayServer.window_get_native_handle(DisplayServer.DISPLAY_HANDLE)):
			_keys = null
	HitSounds.open()
	apply_volume()
	apply_pacing()
	process_priority = -1000  # pace before any screen decides whether to redraw


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var period := 1e6 / render_hz
	render_due = unlimited or now - _last_render >= period - 300  # a little early: the loop wakes in steps
	if render_due:
		# on a fixed schedule: `= now` carried each frame's lateness into the next, so frames
		# came ~4.3 ms apart on a 4.17 ms screen and ~6% of refreshes showed no new frame
		_last_render = now if now - _last_render > 2 * period else _last_render + period
	RenderingServer.render_loop_enabled = render_due


## Render rate and loop rate from the settings (--render-hz and --fps override them). The loop
## runs fast so keys are read within a millisecond; drawing runs at its own rate.
func apply_pacing() -> void:
	var hz := DisplayServer.screen_get_refresh_rate()
	var refresh := hz if hz > 0.0 else 240.0
	var cap := int(get_v("fps_cap"))
	render_hz = float(args.get("render-hz", refresh if cap <= 0 else cap))
	unlimited = cap < 0 and not args.has("render-hz")
	var loop := int(get_v("loop_hz"))
	if loop < 0:
		# Auto: a whole number of loops per drawn frame. 1000 Hz against a 240 Hz screen draws every
		# 4th or 5th loop, so frames arrive 4 and 5 ms apart; and a loop rate close to the render rate
		# (250 vs 240) beats against it, one frame in ~25 landing too close to its neighbour.
		var per_frame := maxi(2, roundi(1000.0 / render_hz))
		loop = 1000 if unlimited else roundi(render_hz) * per_frame
	Engine.max_fps = int(args.get("fps", loop))


## When a key event that just arrived was really pressed, in Time.get_ticks_usec() terms: Godot
## hands keys over once a loop, after the frame being drawn, so "now" is up to a frame late. Ask
## once per press, with the physical key; without the key thread it is simply now.
func pressed_usec(code: int) -> int:
	var now := Time.get_ticks_usec()
	return now - _keys.age(code) if _keys else now


## Whether the press pressed_usec() just told about had its sound started by the key thread already.
func key_sounded() -> bool:
	return _keys != null and _keys.sounded()


## The sounds the key thread starts by itself while armed: physical key -> HitSounds slot.
func key_sounds(slot_of_key: Dictionary) -> void:
	if _keys:
		_keys.sounds(slot_of_key)


func arm_keys(on: bool) -> void:
	if _keys:
		_keys.arm(on)


func _exit_tree() -> void:
	if _keys:
		_keys.stop()  # before Godot closes the Wayland connection it listens on
	HitSounds.close()


## what each drum key plays, left to right: "kddk" (--layout NAME: this run only)
func layout() -> String:
	var l := str(args.get("layout", get_v("layout")))
	return l if l in History.LAYOUTS else History.DEFAULT_LAYOUT


## physical key -> [colour, hand, slot]. The first two keys are the left hand, the last two the right.
func keymap() -> Dictionary:
	var out := {}
	var l := layout()
	var keys: Array = get_v("keys")
	for i in mini(4, keys.size()):
		out[int(keys[i])] = [l[i], "L" if i < 2 else "R", i]
	return out


## the four keys as text: "D F J K"
func keys_text() -> String:
	var parts := PackedStringArray()
	for k in get_v("keys"):
		parts.append(OS.get_keycode_string(int(k)))
	return " ".join(parts)


## The game was "Taiko Practice", its data in godot/app_userdata/Taiko Practice. The first start
## under the new name copies it over (settings, runs, notes, known songs); the old folder stays
## as it was. Engine output (logs, shader caches) isn't copied.
const OLD_DATA := "godot/app_userdata/Taiko Practice"
const NOT_COPIED := ["logs", "shader_cache", "vulkan", "objectdb_snapshots"]


func _move_old_data() -> void:
	var old := OS.get_data_dir().path_join(OLD_DATA)
	var here := ProjectSettings.globalize_path("user://")
	if FileAccess.file_exists(FILE) or not FileAccess.file_exists(old.path_join("settings.cfg")) or old.simplify_path() == here.simplify_path():
		return
	var n := _copy_tree(old, here)
	print("settings: copied %d files from %s" % [n, old])


static func _copy_tree(from: String, to: String) -> int:
	DirAccess.make_dir_recursive_absolute(to)
	var n := 0
	for f in DirAccess.get_files_at(from):
		if DirAccess.copy_absolute(from.path_join(f), to.path_join(f)) == OK:
			n += 1
	for d in DirAccess.get_directories_at(from):
		if d not in NOT_COPIED:
			n += _copy_tree(from.path_join(d), to.path_join(d))
	return n


# ---------- song folders (G-011) ----------

## The folders the songs are in, first one first: --library PATH (this run only), else the ones
## set in Settings > Songs, else default_library(). Each holds one folder per song.
func song_folders() -> PackedStringArray:
	if args.has("library") and args.library is String:
		return PackedStringArray([_absolute(args.library)])
	var out := PackedStringArray()
	for f in get_v("song_folders"):
		out.append(str(f))
	if out.is_empty():
		out.append(default_library())
	return out


## Adds a folder to the list (kept as given, made absolute). The default folder stays first when
## the list was still the default. false when it is already there or isn't a folder.
func add_song_folder(path: String) -> bool:
	path = _absolute(path)
	if not DirAccess.dir_exists_absolute(path):
		return false
	var list := _set_list()
	if path in list:
		return false
	list.append(path)
	_store_folders(list)
	return true


## Forgets a folder (nothing on disk is touched).
func remove_song_folder(path: String) -> void:
	var list := _set_list()
	list.erase(path)
	_store_folders(list)


## The stored list, or the default folder when nothing was stored yet and it exists.
func _set_list() -> Array:
	var list: Array = (get_v("song_folders") as Array).duplicate()
	if list.is_empty() and DirAccess.dir_exists_absolute(default_library()):
		list.append(default_library())
	return list


func _store_folders(list: Array) -> void:
	set_v("song_folders", list)
	library = song_folders()[0]
	song_folders_changed.emit()


static func _absolute(path: String) -> String:
	if path.begins_with("~"):
		path = OS.get_environment("HOME") + path.substr(1)
	if path.is_relative_path():
		path = OS.get_environment("PWD").path_join(path)
	return path.simplify_path()


## Where song folders are: name -> the song folder holding it (Catalog.listing).
func set_song_roots(where: Dictionary) -> void:
	_where_lock.lock()
	_where = where
	_where_lock.unlock()


## A song file's full path from its library-relative path (`<song folder>/<file>`), whichever
## song folder holds it. Safe from workers. An absolute path is returned as it is.
func song_path(rel: String) -> String:
	if rel.is_absolute_path():
		return rel
	var dir := rel.get_slice("/", 0)
	_where_lock.lock()
	var at: String = _where.get(dir, library)
	_where_lock.unlock()
	return at.path_join(rel)


## The game's own folder: the project when run from source, the executable's folder when
## exported. Generated files the game keeps for itself (the song catalog) go here.
func game_dir() -> String:
	if OS.has_feature("template"):
		return OS.get_executable_path().get_base_dir()
	return ProjectSettings.globalize_path("res://").simplify_path()


func get_v(k: String):
	return values.get(k, DEFAULTS.get(k))


func set_v(k: String, v) -> void:
	values[k] = v
	if k.begins_with("vol_"):
		apply_volume()
	elif k == "keep_pitch":
		apply_pitch()
	elif k == "fps_cap" or k == "loop_hz":
		apply_pacing()
	var cfg := ConfigFile.new()
	for key in values:
		cfg.set_value("player", key, values[key])
	cfg.save(FILE)


## The Song bus plays a practice speed as tempo and pitch together (the player's pitch_scale), or, with
## keep_pitch, as tempo only: a pitch shift on the bus takes the pitch back by 1 / rate. The shift holds
## the sound back by fft_size - fft_size / oversampling samples (Godot's smbPitchShift fifo); that delay
## is `pitch_delay`, and SongClock.latency() counts it, so the notes stay on the music.
var pitch_delay := 0.0
var _pitch_rate := 1.0


func apply_pitch(rate := -1.0) -> void:
	if rate > 0.0:
		_pitch_rate = rate
	var bus := AudioServer.get_bus_index("Song")
	if bus < 0:
		return
	var fx: AudioEffectPitchShift = null
	for i in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, i) is AudioEffectPitchShift:
			fx = AudioServer.get_bus_effect(bus, i)
	var on: bool = get_v("keep_pitch") and not is_equal_approx(_pitch_rate, 1.0)
	if fx == null:
		if not on:
			return
		fx = AudioEffectPitchShift.new()
		fx.fft_size = AudioEffectPitchShift.FFT_SIZE_2048
		fx.oversampling = 4
		AudioServer.add_bus_effect(bus, fx, 0)
	fx.pitch_scale = 1.0 / _pitch_rate
	for i in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, i) == fx:
			AudioServer.set_bus_effect_enabled(bus, i, on)
	var n := 2048.0
	pitch_delay = (n - n / fx.oversampling) / AudioServer.get_mix_rate() if on else 0.0


func apply_volume() -> void:
	for pair in [["Master", "vol_master"], ["Song", "vol_song"], ["Drum", "vol_drum"]]:
		var g := pow(float(get_v(pair[1])) / 100.0, 2.0)
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(pair[0]), linear_to_db(maxf(g, 0.00001)))
	HitSounds.gain(0.0 if args.has("mute") else pow(float(get_v("vol_master")) / 100.0, 2.0) * pow(float(get_v("vol_drum")) / 100.0, 2.0))
	AudioServer.set_bus_mute(0, args.has("mute"))  # tests: real audio driver, silent output
