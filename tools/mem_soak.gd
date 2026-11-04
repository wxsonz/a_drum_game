extends SceneTree
## mem_soak: drives the real game (main.tscn) through a session and logs memory
## after every step. Measure only: it changes nothing in the game.
##
##   timeout 300 systemd-run --user --scope --quiet -p MemoryMax=3G \
##       -p MemorySwapMax=0 env XDG_DATA_HOME=$(mktemp -d) \
##       godot --path . --script res://tools/mem_soak.gd -- --autoplay --mute [--windowed]
##
## Windowed (no --headless) is the run that counts: textures and video memory
## need a window. --headless gives the other half. --autoplay makes the core
## hit the notes itself; --mute keeps the 30 s of song quiet (the decode and
## the mix still run). --windowed keeps a fresh settings.cfg from opening
## exclusive fullscreen over the human's desktop.
##
## The steps are the card's: idle, scroll, play, pages, three rounds.

const OUT_DIR := "res://reports"
const MB := 1048576.0
const ROUNDS := 3
const SCROLL_PER_FRAME := 8  ## rows the held key moves before the next frame
const SCROLL_MARK := 400  ## a row every this many songs, so a mid-scroll jump shows
const PLAY_SECONDS := 30.0

var main  # main.tscn's Node, untyped: the property lookup must stay dynamic
var browser  # Browser, untyped: this script is compiled before the autoloads exist
var player  # Player
var out: FileAccess
var mode := "windowed"


func _initialize() -> void:
	_run()


func _run() -> void:
	mode = "headless" if DisplayServer.get_name() == "headless" else "windowed"
	var date := Time.get_datetime_string_from_system(false, true).substr(0, 10)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var path := ProjectSettings.globalize_path(OUT_DIR.path_join("mem-%s.txt" % date))
	out = FileAccess.open(path, FileAccess.READ_WRITE) if FileAccess.file_exists(path) else FileAccess.open(path, FileAccess.WRITE)
	if out:
		out.seek_end()
	_put("=== mem soak %s   mode=%s   godot %s   autoplay=%s   muted=%s ===\n" % [
		Time.get_datetime_string_from_system(false, true), mode,
		Engine.get_version_info().string, str(OS.get_cmdline_user_args().has("--autoplay")),
		str(OS.get_cmdline_user_args().has("--mute"))])

	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(30)  # main._ready (once it runs) makes the browser; the first layout, covers, the watch tick
	browser = main.browser
	player = main.player
	_put(_header())
	_row("a.idle 3s (browser)")
	await _secs(3.0)
	_row("a.idle 3s (browser)")  # a second row: the rate of growth while nothing is done

	for r in ROUNDS:
		await _round(r + 1)

	if out:
		out.close()
		print("mem soak: wrote ", path)
	quit()


## b-d of the card, one round
func _round(r: int) -> void:
	var tag := "r%d" % r
	_row("%s.start (browser)" % tag)
	await _scroll(tag)
	await _secs(2.0)
	_row("%s.b.scrolled + 2s" % tag)
	await _play(tag)
	await _pages(tag)
	_row("%s.end (browser)" % tag)


## b: the whole list, top to bottom, then 2 s. The scroll is the browser's own
## `_move(1)`, the same call a held D/K (arrow) key makes from `_input`.
func _scroll(tag: String) -> void:
	if browser.shown.is_empty():
		return
	browser.sel = 0
	browser.scroll = 0.0
	browser._selected_changed()
	var n: int = browser.shown.size()
	var moved := 0
	while browser.sel < n - 1:
		browser._move(1)
		moved += 1
		if moved % SCROLL_PER_FRAME == 0:
			await process_frame
			if moved % SCROLL_MARK == 0:
				_row("%s.b.scroll %d/%d" % [tag, moved, n])
	_row("%s.b.scroll %d/%d (end)" % [tag, moved, n])


## c: one song, the browser's F/Enter path (browser._play -> main._play -> the
## core with autoplay), 30 s of it, then Esc: the run forfeits and the game
## swipes to the run page, as a human leaving a run finds it.
func _play(tag: String) -> void:
	browser.hold_preview = false
	browser._play()
	var ok := await _until(func(): return player.visible and player.run != null and not player._clock_pending, 20.0)
	_row("%s.c.play started=%s" % [tag, str(ok)])
	await _secs(PLAY_SECONDS)
	_row("%s.c.%ds played" % [tag, int(PLAY_SECONDS)])
	await _esc()  # CMD_STOP: the core ends the run, the player finishes it
	await _secs(1.2)
	_row("%s.c.run page (faded in)" % tag)
	await _esc()  # the run page's Esc: back to the browser
	await _secs(1.2)


## d: the run page, the diagnose page, the settings page, each back to the
## browser. Opened through the browser's own signals (the nav buttons' path)
## and closed with the key a human would press.
func _pages(tag: String) -> void:
	var s = browser._selected()
	if s == null:
		return
	var c: Dictionary = browser._course_of(s)
	_row("%s.d.run page before" % tag)
	browser.progress.emit(s, c.name)
	await _secs(2.0)
	_row("%s.d.run page open" % tag)
	await _esc()
	await _secs(1.2)

	_row("%s.d.diagnose before" % tag)
	browser.diagnose.emit(s, c.name)
	await _secs(1.2)
	_row("%s.d.diagnose settling" % tag)
	await _secs(2.0)
	_row("%s.d.diagnose open" % tag)
	await _esc()
	await _secs(1.2)

	_row("%s.d.settings before" % tag)
	browser.settings.emit()
	await _secs(1.5)
	_row("%s.d.settings open" % tag)
	await _esc()
	await _secs(0.8)


# ---------- memory ----------

func _row(step: String) -> void:
	var r := {
		"step": step,
		"rss": _rss_mb(),
		"static": float(Performance.get_monitor(Performance.MEMORY_STATIC)) / MB,
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"tex": float(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)) / MB,
		"video": float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / MB,
	}
	var line := "%-28s %8.1f %8.1f %8d %8d %8d %8.1f %8.1f" % [r.step, r.rss, r.static, r.objects, r.resources, r.nodes, r.tex, r.video]
	print(line)
	_put(line + "\n")


func _header() -> String:
	return "%-28s %8s %8s %8s %8s %8s %8s %8s\n" % [
		"step", "rssMB", "staticMB", "objects", "res", "nodes", "texMB", "vidMB"]


## VmRSS from /proc/self/status, in MB (the kernel's own number for this process)
func _rss_mb() -> float:
	var f := FileAccess.open("/proc/self/status", FileAccess.READ)
	if f == null:
		return -1.0
	while not f.eof_reached():
		var line := f.get_line()
		if line.begins_with("VmRSS:"):
			return float(int(line.substr(6).strip_edges().split(" ")[0])) / 1024.0
	return -1.0


func _put(s: String) -> void:
	if out:
		out.store_string(s)
		out.flush()


# ---------- waits and keys ----------

func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _secs(s: float) -> void:
	var until := Time.get_ticks_msec() + int(s * 1000.0)
	while Time.get_ticks_msec() < until:
		await process_frame


func _until(cond: Callable, max_s: float) -> bool:
	var until := Time.get_ticks_msec() + int(max_s * 1000.0)
	while Time.get_ticks_msec() < until:
		if cond.call():
			return true
		await process_frame
	return bool(cond.call())


## one key press, down then up, as the window would deliver it
func _esc() -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.pressed = pressed
		ev.physical_keycode = KEY_ESCAPE
		ev.keycode = KEY_ESCAPE
		root.push_input(ev)
		await _frames(2)
	await _frames(2)
