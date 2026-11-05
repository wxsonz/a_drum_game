class_name MakerChooser
extends Control
## The first screen of the maker. With a song: a slab listing the song's own charts (.tkc) and
## "New chart". With none: "New chart from an audio file". Up / Down / Enter or the mouse picks;
## Esc leaves. It says what was picked and does nothing else: the screen opens or makes the chart.

signal picked(id: String, file: String)  ## id "chart" (a file name), "new", or "audio"
signal cancel

const ROW_H := 58.0
const SHOWN := 7

var title := ""  ## the song's title ("" for no song)
var items: Array = []  ## [{id, file, label, sub, bad}]
var sel := 0
var top := 0  ## the first item shown
var message := ""  ## what went wrong with the last pick
var _hover := -1
var _tasks: Array = []  ## workers reading a song's charts (see _read_charts)
var _read := 0  ## the open() the charts are being read for: an older read is dropped
var _reading := false  ## a song's charts are on a worker: the list is not complete yet


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE


func _exit_tree() -> void:
	for t in _tasks:  # leaving mid-read: let it finish so it can be released
		WorkerThreadPool.wait_for_task_completion(t)
	_tasks.clear()


## For a song entry of the browser, or null.
func open(song) -> void:
	_read += 1  # anything still being read for an earlier song is dropped
	_reading = false
	_release()
	items.clear()
	sel = 0
	top = 0
	message = ""
	_hover = -1
	if song is Dictionary and not (song as Dictionary).is_empty():
		var d: Dictionary = song
		title = str(d.get("title", ""))
		items.append({"id": "new", "file": "", "label": "New chart", "sub": "for this song, next to its audio", "bad": ""})
		_read_charts(str(d.get("dir", "")), _read)
	else:
		title = ""
		items.append({"id": "audio", "file": "", "label": "New chart from an audio file",
				"sub": "ogg or mp3: a song folder is made in the library, the audio copied into it", "bad": ""})
	queue_redraw()


## The song's charts, read on a worker: each cold .tkc costs ~8 ms (its notes are read for the
## numbers) and the chooser opens inside a frame, so the rows are added when the read is done.
func _read_charts(dir: String, id: int) -> void:
	if dir == "":
		return
	_reading = true
	_tasks.append(WorkerThreadPool.add_task(func():
		_took_charts.call_deferred(id, Library.charts_in(dir))))


func _took_charts(id: int, charts: Array) -> void:
	if id != _read or is_queued_for_deletion():  # another song since, or the maker left
		return
	_reading = false
	for c in charts:
		var sub := "%s · LV %d" % [str(c.kind).to_upper(), int(c.lv)] if str(c.kind) != "" else "cannot be read"
		items.append({"id": "chart", "file": str(c.file), "label": str(c.name), "sub": sub,
				"bad": "" if c.ok else str(c.why), "kind": str(c.kind), "lv": int(c.lv)})
	sel = clampi(sel, 0, maxi(0, items.size() - 1))
	top = clampi(top, 0, maxi(0, items.size() - SHOWN))
	queue_redraw()


## A finished task holds its call's memory until it is waited on: release the ones that are done.
func _release() -> void:
	_tasks = _tasks.filter(func(t):
		if not WorkerThreadPool.is_task_completed(t):
			return true
		WorkerThreadPool.wait_for_task_completion(t)
		return false)


func say(text: String) -> void:
	message = text
	queue_redraw()


func _pick(i: int) -> void:
	if i >= 0 and i < items.size():
		sel = i
		picked.emit(items[i].id, items[i].file)


## True when the key was used
func key(event: InputEventKey) -> bool:
	match event.keycode:
		KEY_ESCAPE:
			cancel.emit()
		KEY_UP:
			_move(-1)
		KEY_DOWN:
			_move(1)
		KEY_ENTER, KEY_KP_ENTER:
			_pick(sel)
		KEY_N:
			_pick(0)
		_:
			return false
	return true


func _move(d: int) -> void:
	sel = clampi(sel + d, 0, items.size() - 1)
	if sel < top:
		top = sel
	elif sel >= top + SHOWN:
		top = sel - SHOWN + 1
	queue_redraw()


func _slab() -> Rect2:
	var shown := mini(items.size(), SHOWN)
	var w := 680.0
	var h := 150.0 + shown * ROW_H + (34.0 if message != "" or _reading else 0.0)
	return Rect2((size - Vector2(w, h)) / 2.0, Vector2(w, h))


func _draw() -> void:
	var ink := Palette.PRINT_INK
	var paper := Palette.PRINT_PAPER
	draw_rect(Rect2(Vector2.ZERO, size), ink)
	var r := _slab()
	var hero := MakerLook.hero(int(items[sel].get("lv", 4)) if sel < items.size() else 4)
	UI.fill(self, UI.moved(UI.cut_panel_pts(r), UI.POSTER_SHADOW), Color(0, 0, 0, 0.55))
	UI.fill(self, UI.cut_panel_pts(r), Palette.PRINT_STOCK)
	UI.text(self, "CHART MAKER", r.position + Vector2(34, 44), 12, Color(ink, 0.6), UI.CAPS)
	UI.cut_text(self, title if title != "" else "A new song", r.position.x + 34.0, r.position.y + 92.0, r.size.x - 120.0, 34, ink, UI.BOLD)
	var y := r.position.y + 124.0
	for i in range(top, mini(items.size(), top + SHOWN)):
		var it: Dictionary = items[i]
		var rr := Rect2(r.position.x + 34.0, y, r.size.x - 34.0 - 64.0, ROW_H - 8.0)
		var on := i == sel
		var bad: bool = it.bad != ""
		if on:
			draw_rect(rr, ink)
			draw_rect(Rect2(rr.position, Vector2(7.0, rr.size.y)), hero)
		else:
			draw_rect(rr, Color(ink, 0.07 if i != _hover else 0.13))
		var fg := paper if on else ink
		UI.cut_text(self, str(it.label), rr.position.x + 24.0, rr.position.y + 28.0, rr.size.x - 48.0, 20, Color(fg, 0.55 if bad else 1.0), UI.BOLD)
		var sub: String = it.bad if bad else str(it.sub)
		UI.cut_text(self, sub, rr.position.x + 24.0, rr.position.y + 44.0, rr.size.x - 48.0, UI.LABEL + 1, Color(Color("#ff6b5a") if bad and on else fg, 0.7))
		y += ROW_H
	if items.size() > SHOWN:
		UI.text(self, "%d of %d" % [sel + 1, items.size()], Vector2(r.end.x - 64.0, r.position.y + 44.0), UI.LABEL, Color(ink, 0.6), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	if message != "":
		UI.cut_text(self, message, r.position.x + 34.0, r.end.y - 22.0, r.size.x - 100.0, UI.SMALL, Color("#c8321c"), UI.BOLD)
	if _reading:  # the rows of a song's charts are on a worker: the list grows when they are in
		UI.cut_text(self, "reading the charts of this song", r.position.x + 34.0, r.end.y - 22.0, r.size.x - 100.0, UI.SMALL, Color(ink, 0.5), UI.BOLD)
	UI.text(self, "ENTER open   ·   ESC back", Vector2(r.end.x - 64.0, r.position.y + 26.0), UI.LABEL, Color(ink, 0.5), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion or (event is InputEventMouseButton and event.pressed):
		var r := _slab()
		var h := -1
		for i in range(top, mini(items.size(), top + SHOWN)):
			var rr := Rect2(r.position.x + 34.0, r.position.y + 124.0 + (i - top) * ROW_H, r.size.x - 98.0, ROW_H - 8.0)
			if rr.has_point(event.position):
				h = i
		if event is InputEventMouseMotion:
			if h != _hover:
				_hover = h
				if h >= 0:
					sel = h
				queue_redraw()
		elif event.button_index == MOUSE_BUTTON_LEFT and h >= 0:
			_pick(h)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_move(1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_move(-1)
		accept_event()
