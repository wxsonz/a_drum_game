class_name MakerShelf
extends Control
## The two shelves beside the canvas: SONG (this chart's blueprints) above, GLOBAL (the editor
## folder's .tkb files) below. An entry is a slanted tile: its tint down the left edge (the tint of
## its band on the lanes), its name, and a tiny picture of its notes. Drag an entry out (press,
## move, the screen takes over: `pickup`), or drop on a shelf what the screen carries (`hot`
## lights the shelf under the pointer). A right click on an entry asks the screen for its menu.
## The shelf holds no chart: the screen fills `song` and `glob` and the shelf only draws and says
## what was done.
##
##   song  [{name, notes, uses, tint}]      glob  [{name, notes, path, tint}]

signal pickup(kind: String, index: int)  ## an entry was pulled out: "song" or "global"
signal carry_move(gpos: Vector2, alt: bool)  ## the pointer moved while an entry is carried
signal carry_drop(gpos: Vector2, alt: bool)
signal carry_cancel
signal entry_menu(kind: String, index: int, gpos: Vector2)  ## a right click on an entry

const HEAD_H := 26.0
const ENTRY_H := 52.0
const GAP := 8.0
const DRAG_PX := 5.0

var song: Array = []
var glob: Array = []
var hero := Color.WHITE
var hot := ""  ## "song" or "global": the shelf a carried thing would drop on
var carrying := ""  ## the kind of what is carried from here ("" none), its entry is dimmed
var carry_i := -1
var unreadable := 0  ## .tkb files on the global shelf that did not read

var _scroll := {"song": 0.0, "global": 0.0}
var _hover := Vector2i(-1, -1)  ## [shelf (0 song, 1 global), index]
var _press := {}  ## {kind, i, px}: a press on an entry, not yet a drag
var _state := "idle"  ## "idle", "pending", "carry", "dead" (a carry cancelled: ignore until release)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true


func refresh() -> void:
	queue_redraw()


# ---------- where things are ----------

## the two shelves' areas: song on top, global below
func _areas() -> Dictionary:
	var h := (size.y - GAP) * 0.5
	return {"song": Rect2(0.0, 0.0, size.x, h), "global": Rect2(0.0, h + GAP, size.x, size.y - h - GAP)}


## the shelf at a point of this control ("song", "global" or "")
func zone_at(p: Vector2) -> String:
	var a := _areas()
	for k in ["song", "global"]:
		if (a[k] as Rect2).has_point(p):
			return k
	return ""


func _items(kind: String) -> Array:
	return song if kind == "song" else glob


## an entry's tile, in this control's coordinates
func tile(kind: String, i: int) -> Rect2:
	var r: Rect2 = _areas()[kind]
	return Rect2(r.position.x + 6.0, r.position.y + HEAD_H + float(i) * ENTRY_H - float(_scroll[kind]),
		r.size.x - 14.0, ENTRY_H - 6.0)


## the entry under a point: [kind, index], or ["", -1]
func entry_at(p: Vector2) -> Array:
	var k := zone_at(p)
	if k == "":
		return ["", -1]
	var r: Rect2 = _areas()[k]
	if p.y < r.position.y + HEAD_H:
		return ["", -1]
	for i in _items(k).size():
		if tile(k, i).has_point(p):
			return [k, i]
	return ["", -1]


func _max_scroll(kind: String) -> float:
	var r: Rect2 = _areas()[kind]
	return maxf(0.0, float(_items(kind).size()) * ENTRY_H - (r.size.y - HEAD_H - 4.0))


# ---------- the mouse ----------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_on_motion(event)
	elif event is InputEventMouseButton:
		_on_button(event)


func _on_motion(event: InputEventMouseMotion) -> void:
	if _state == "pending":
		if event.position.distance_to(_press.px) > DRAG_PX:
			_state = "carry"
			carrying = _press.kind
			carry_i = _press.i
			pickup.emit(_press.kind, _press.i)
			queue_redraw()
	if _state == "carry":
		carry_move.emit(event.global_position, event.alt_pressed)
		return
	var e := entry_at(event.position)
	var h := Vector2i(-1, -1) if e[1] < 0 else Vector2i(0 if e[0] == "song" else 1, e[1])
	if h != _hover:
		_hover = h
		queue_redraw()


func _on_button(event: InputEventMouseButton) -> void:
	if event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				var e := entry_at(event.position)
				if e[1] >= 0:
					_state = "pending"
					_press = {"kind": e[0], "i": e[1], "px": event.position}
				accept_event()
			MOUSE_BUTTON_RIGHT:
				if _state == "carry":
					_state = "dead"
					_end_carry()
					carry_cancel.emit()
				elif _state == "idle":
					var e := entry_at(event.position)
					if e[1] >= 0:
						entry_menu.emit(e[0], e[1], event.global_position)
				accept_event()
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				var k := zone_at(event.position)
				if k != "":
					_scroll[k] = clampf(float(_scroll[k]) + (-ENTRY_H if event.button_index == MOUSE_BUTTON_WHEEL_UP else ENTRY_H),
						0.0, _max_scroll(k))
					queue_redraw()
				accept_event()
	elif event.button_index == MOUSE_BUTTON_LEFT:
		var was := _state
		_state = "idle"
		_press = {}
		if was == "carry":
			_end_carry()
			carry_drop.emit(event.global_position, event.alt_pressed)
		elif was == "dead":
			_end_carry()


func _end_carry() -> void:
	carrying = ""
	carry_i = -1
	queue_redraw()


## the screen puts a carry down (Esc): the press that began it is over
func cancel_carry() -> void:
	if _state == "carry":
		_state = "dead"
	_end_carry()


# ---------- drawing ----------

func _draw() -> void:
	var ink := Palette.PRINT_INK
	var paper := Palette.PRINT_PAPER
	var grey := Palette.PRINT_GREY
	var areas := _areas()
	for k in ["song", "global"]:
		var a: Rect2 = areas[k]
		var body := UI.cut_panel_pts(a)
		UI.fill(self, body, Color(Palette.PRINT_PLATE, 0.6))
		UI.outline(self, body, Color(hero, 0.9) if hot == k else Color(paper, 0.12), 2.0 if hot == k else 1.0)
		var items := _items(k)
		var title := "SONG" if k == "song" else "GLOBAL"
		UI.text(self, title, a.position + Vector2(12.0, 18.0), 11, paper, UI.CAPS)
		var count := "%d" % items.size()
		if k == "global" and unreadable > 0:
			count += "  ·  %d UNREAD" % unreadable
		UI.text(self, count, Vector2(a.end.x - 28.0, a.position.y + 18.0), 10, grey, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
		if hot == k:
			UI.text(self, "DROP HERE", Vector2(a.position.x + 70.0, a.position.y + 18.0), 10, hero, UI.CAPS)
		if items.is_empty():
			var hint := "SELECT NOTES, DRAG\nHERE TO MAKE ONE" if k == "song" else "DRAG ONE HERE TO\nKEEP IT FOR EVERY\nCHART"
			var y := a.position.y + HEAD_H + 26.0
			for line in hint.split("\n"):
				UI.text(self, line, Vector2(a.position.x + 14.0, y), 10, Color(grey, 0.7), UI.CAPS)
				y += 15.0
			continue
		for i in items.size():
			var t := tile(k, i)
			if t.end.y < a.position.y + HEAD_H or t.position.y > a.end.y:
				continue
			_entry(t, items[i], k, i)
		if _max_scroll(k) > 0.0:  # a thin bar on the right, where the shelf scrolls
			var frac := float(_scroll[k]) / _max_scroll(k)
			var track := a.size.y - HEAD_H - 8.0
			draw_rect(Rect2(a.end.x - 6.0, a.position.y + HEAD_H + 2.0 + frac * track * 0.7, 3.0, track * 0.3), Color(paper, 0.35))


func _entry(t: Rect2, it: Dictionary, kind: String, i: int) -> void:
	var ink := Palette.PRINT_INK
	var paper := Palette.PRINT_PAPER
	var grey := Palette.PRINT_GREY
	var tint: Color = it.tint
	var lit := _hover == Vector2i(0 if kind == "song" else 1, i)
	var dim := carrying == kind and carry_i == i
	var pts := UI.cut_panel_pts(t)
	UI.fill(self, pts, Color(ink, 0.9))
	if lit and not dim:
		UI.fill(self, pts, Color(paper, 0.1))
	UI.outline(self, pts, Color(tint, 0.9 if lit else 0.5), 1.0)
	draw_rect(Rect2(t.position.x, t.position.y, 6.0, t.size.y), Color(tint, 0.35 if dim else 1.0))
	var tx := t.position.x + 14.0
	var extra := ""
	if kind == "song":
		var n: int = it.uses
		extra = "×%d" % n if n > 0 else "NOT USED"
	if extra != "":
		UI.text(self, extra, Vector2(t.end.x - 16.0, t.position.y + 17.0), 10, grey if it.get("uses", 1) > 0 else Color(grey, 0.6), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	var nw := t.size.x - 30.0 - (UI.tw(extra, 10, UI.CAPS) + 6.0 if extra != "" else 0.0)
	UI.cut_text(self, str(it.name), tx, t.position.y + 17.0, maxf(nw, 30.0), 12, Color(paper, 0.4 if dim else 1.0), UI.BOLD)
	paint_mini(self, Rect2(tx, t.position.y + 24.0, t.size.x - 34.0, t.size.y - 30.0), it.notes, Color(1, 1, 1, 0.4 if dim else 1.0))


## A tiny picture of a blueprint's notes: the lane from its start to its last note, hits as dots,
## rolls and balloons as bars (the maker's own colours). `mod` fades it.
static func paint_mini(ci: CanvasItem, r: Rect2, notes: Array, mod := Color.WHITE) -> void:
	var span := TkcBlock.span(notes)
	var beats := maxf(float(span.x) / float(span.y), 1.0)
	var inner := maxf(r.size.x - 8.0, 8.0)
	var sx := inner / beats
	var rad := clampf(sx * 0.3, 1.6, r.size.y * 0.42)
	var cy := r.position.y + r.size.y * 0.5
	ci.draw_line(Vector2(r.position.x, cy), Vector2(r.position.x + inner + 8.0, cy), Color(Palette.PRINT_PAPER, 0.16 * mod.a), 1.0)
	for n in notes:
		var x := r.position.x + 4.0 + float(n.off.x) / float(n.off.y) * sx
		if n.kind >= TkcCheck.KIND_ROLL:
			var xe := r.position.x + 4.0 + float(n.end_off.x) / float(n.end_off.y) * sx
			var col := MakerLook.BALLOON if n.kind == TkcCheck.KIND_BALLOON else MakerLook.ROLL
			ci.draw_rect(Rect2(x, cy - rad * 0.8, maxf(xe - x, 2.0), rad * 1.6), Color(col, 0.9 * mod.a))
			continue
		var big: bool = n.kind == TkcCheck.KIND_DON_BIG or n.kind == TkcCheck.KIND_KA_BIG
		var c := MakerLook.DON if (n.kind == TkcCheck.KIND_DON or n.kind == TkcCheck.KIND_DON_BIG) else MakerLook.KA
		ci.draw_circle(Vector2(x, cy), rad * (1.35 if big else 1.0), Color(c, mod.a), true, -1.0, true)
