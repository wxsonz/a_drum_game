class_name Argon
extends RefCounted
## osu!lazer's "argon" taiko look (Argon Pro draws the same), redrawn from its source (ppy/osu,
## osu.Game.Rulesets.Taiko/Skinning/Argon/*.cs, MIT); port of taiko_sim/src/argon.js. Sizes
## follow the game's Taiko layout; colours, proportions and timings follow the C#. Gradients
## are per-vertex colours; glows (no blur on the canvas) are a few soft rings. Notes are built
## once per kind/size as a mesh and drawn in one call (drawing them shape by shape every
## frame tripled the frame time).
## Hit sounds: res://sounds/argon/ (osu-resources, CC BY-NC 4.0, see CREDITS.md there).

const ACCENT := {  # vertical gradients, top -> bottom
	"d": [Color8(241, 0, 0), Color8(167, 0, 0)],
	"k": [Color8(0, 161, 241), Color8(0, 111, 167)],
	"roll": [Color8(241, 161, 0), Color8(167, 111, 0)],
	"balloon": [Color8(241, 0, 120), Color8(167, 0, 84)],
}
# input drum / hit explosion: horizontal gradients and glow colours
const RIM := [Color8(227, 248, 255), Color8(198, 245, 255)]
const RIM_GLOW := Color8(126, 215, 253)
const CENTRE := [Color8(255, 227, 236), Color8(255, 198, 211)]
const CENTRE_GLOW := Color8(255, 147, 199)
const RESULT := {"good": ["GREAT", Color("#66ccff")], "ok": ["OK", Color("#b3d944")], "bad": ["MISS", Color("#ed1121")]}
const SOUNDS := ["taiko-normal-hitnormal", "taiko-normal-hitclap", "taiko-drum-hitnormal", "taiko-drum-hitclap",
	"taiko-soft-hitnormal", "taiko-soft-hitclap", "taiko-strong-hitnormal", "taiko-strong-hitclap", "taiko-strong-hitflourish"]
const SEG := 48

const LANE_H := Player.LANE_H
const PANEL := Player.PANEL_W
const SMALL := Player.NOTE_R * 2.0
const BIG := Player.BIG_R * 2.0
const DRUM_X := Player.PANEL_W - 82.0
const DRUM_R := Player.LANE_H * 0.9 / 2.0

static var _meshes := {}  ## "kind|size" -> ArrayMesh, centred on 0
static var _mesh_of := {}  ## note kind -> its mesh in _meshes (ACCENT is constant, so this never goes stale)
static var _styles := {}  ## roll capsule styles by size


static func out_quint(p: float) -> float:
	return 1.0 - pow(1.0 - clampf(p, 0.0, 1.0), 5.0)


static func in_quint(p: float) -> float:
	return pow(clampf(p, 0.0, 1.0), 5.0)


static func accent_of(kind: String) -> Array:
	return ACCENT.get(kind, ACCENT.get(kind.to_lower(), ACCENT.roll))


static func load_sounds() -> Dictionary:
	var out := {}
	for f in SOUNDS:
		var s := AudioStreamWAV.load_from_file("res://sounds/argon/%s.wav" % f)
		if s:
			out[f] = s
	return out


# ---------- primitives ----------

## Ring between radii r0 < r1, coloured top->bottom by `grad` at alpha a.
static func _ring(ci: CanvasItem, c: Vector2, r0: float, r1: float, grad: Array, a: float) -> void:
	var col := func(y: float) -> Color:
		var k: Color = grad[0].lerp(grad[1], clampf((y - (c.y - r1)) / (2.0 * r1), 0.0, 1.0))
		k.a = a
		return k
	for i in SEG:
		var a0 := TAU * i / SEG
		var a1 := TAU * (i + 1) / SEG
		var p := [c + Vector2(cos(a0), sin(a0)) * r1, c + Vector2(cos(a1), sin(a1)) * r1,
			c + Vector2(cos(a1), sin(a1)) * r0, c + Vector2(cos(a0), sin(a0)) * r0]
		ci.draw_primitive(PackedVector2Array(p), PackedColorArray(p.map(func(q): return col.call(q.y))), PackedVector2Array())


## Disc coloured left->right by `grad`, only the [x0, x1] slice of it.
static func _hdisc(ci: CanvasItem, c: Vector2, r: float, grad: Array, a: float, x0: float, x1: float) -> void:
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	for i in SEG + 1:
		var ang := TAU * i / SEG
		var p := c + Vector2(cos(ang), sin(ang)) * r
		p.x = clampf(p.x, x0, x1)
		pts.append(p)
		var k: Color = grad[0].lerp(grad[1], clampf((p.x - (c.x - r)) / (2.0 * r), 0.0, 1.0))
		k.a = a
		cols.append(k)
	ci.draw_polygon(pts, cols)


static func _half(ci: CanvasItem, c: Vector2, r: float, col: Color, left: bool) -> void:
	var pts := PackedVector2Array([c])
	for i in SEG / 2 + 1:
		var ang := PI / 2.0 + PI * i / (SEG / 2) if left else -PI / 2.0 + PI * i / (SEG / 2)
		pts.append(c + Vector2(cos(ang), sin(ang)) * r)
	ci.draw_colored_polygon(pts, col)


## soft glow: rings fading out past radius r
static func _glow(ci: CanvasItem, c: Vector2, r: float, col: Color, spread: float, a: float) -> void:
	for i in 6:
		var k := col
		k.a = a * (1.0 - i / 6.0) * 0.35
		ci.draw_arc(c, r + spread * (i + 0.5) / 6.0, 0, TAU, SEG, k, spread / 6.0 + 0.5, true)


# ---------- playfield ----------

static func lane(ci: CanvasItem, W: float, Y: float) -> bool:
	ci.draw_rect(Rect2(0, Y - LANE_H / 2.0, W, LANE_H), Color(0, 0, 0, 0.7))
	return true


static func bar_left(ci: CanvasItem, Y: float) -> bool:
	ci.draw_rect(Rect2(0, Y - LANE_H / 2.0, PANEL, LANE_H), Color.BLACK)
	return true


## two faint circles (small-note size and 85% of it), bars from the lane edges to the note band
static func target(ci: CanvasItem, x: float, Y: float) -> bool:
	ci.draw_circle(Vector2(x, Y), SMALL / 2.0, Color(1, 1, 1, 0.1), true, -1, true)
	ci.draw_circle(Vector2(x, Y), SMALL / 2.0 * 0.85, Color(1, 1, 1, 0.1), true, -1, true)
	var top := Y - LANE_H / 2.0 - 4.0
	var len := (LANE_H - SMALL) / 2.0 + 4.0
	ci.draw_rect(Rect2(x - 2, top, 4, len), Color.WHITE)
	ci.draw_rect(Rect2(x - 2, Y + LANE_H / 2.0 + 4.0 - len, 4, len), Color.WHITE)
	return true


## measure line, with short fading extensions past the lane
static func barline(ci: CanvasItem, x: float, top: float, h: float) -> bool:
	ci.draw_rect(Rect2(x - 1, top, 2, h), Color.WHITE)
	var on := Color(1, 1, 1, 0.3)
	var off := Color(1, 1, 1, 0)
	ci.draw_primitive(PackedVector2Array([Vector2(x - 1, top - 10), Vector2(x + 1, top - 10), Vector2(x + 1, top), Vector2(x - 1, top)]),
		PackedColorArray([off, off, on, on]), PackedVector2Array())
	var b := top + h
	ci.draw_primitive(PackedVector2Array([Vector2(x - 1, b), Vector2(x + 1, b), Vector2(x + 1, b + 10), Vector2(x - 1, b + 10)]),
		PackedColorArray([on, on, off, off]), PackedVector2Array())
	return true


# ---------- notes ----------

## dark body; ring 20/70 of the size at half alpha, ring 5/70 full; white chevron 20/70
static func note(ci: CanvasItem, pos: Vector2, kind: String, scale := 1.0) -> bool:
	var mesh = _mesh_of.get(kind)
	if mesh == null:  # once per kind: the key was formatted for every note of every frame
		var base := BIG if kind == "D" or kind == "K" else SMALL
		var key := "%s|%d" % [accent_of(kind)[0].to_html(), base] + ("|plain" if kind == "roll" or kind == "balloon" else "")
		if not _meshes.has(key):
			_meshes[key] = _note_mesh(base, accent_of(kind), not key.ends_with("|plain"))
		mesh = _meshes[key]
		_mesh_of[kind] = mesh
	ci.draw_mesh(mesh, null, Transform2D(0.0, Vector2(scale, scale), 0.0, pos))
	return true


static func _note_mesh(size: float, grad: Array, icon: bool) -> ArrayMesh:
	var v := PackedVector2Array()
	var c := PackedColorArray()
	var r := size / 2.0
	var tri := func(a: Vector2, b: Vector2, d: Vector2, ca: Color, cb: Color, cd: Color) -> void:
		v.append_array([a, b, d])
		c.append_array([ca, cb, cd])
	var at := func(ang: float, rad: float) -> Vector2: return Vector2(cos(ang), sin(ang)) * rad
	var shade := func(p: Vector2, a: float) -> Color:
		var k: Color = grad[0].lerp(grad[1], clampf((p.y + r) / (2.0 * r), 0.0, 1.0))
		k.a = a
		return k
	var body := Color(0, 0, 0, 0.745)
	for i in SEG:  # body
		var a0 := TAU * i / SEG
		var a1 := TAU * (i + 1) / SEG
		tri.call(Vector2.ZERO, at.call(a0, r), at.call(a1, r), body, body, body)
	for ring in [[size * 20.0 / 70.0, 0.5], [size * 5.0 / 70.0, 1.0]]:  # rings, drawn inward
		for i in SEG:
			var a0 := TAU * i / SEG
			var a1 := TAU * (i + 1) / SEG
			var o0: Vector2 = at.call(a0, r)
			var o1: Vector2 = at.call(a1, r)
			var i0: Vector2 = at.call(a0, r - ring[0])
			var i1: Vector2 = at.call(a1, r - ring[0])
			tri.call(o0, o1, i1, shade.call(o0, ring[1]), shade.call(o1, ring[1]), shade.call(i1, ring[1]))
			tri.call(o0, i1, i0, shade.call(o0, ring[1]), shade.call(i1, ring[1]), shade.call(i0, ring[1]))
	if icon:  # chevron: two thick strokes
		var s := size * 20.0 / 70.0
		var w := s * 0.8 * 0.32
		var h := s * 0.42
		var pts := [Vector2(w, -h), Vector2(-w, 0), Vector2(w, h)]
		for k in 2:
			var p0: Vector2 = pts[k]
			var p1: Vector2 = pts[k + 1]
			var n := (p1 - p0).normalized().orthogonal() * s * 0.1
			var e := (p1 - p0).normalized() * s * 0.05  # overlap at the joint
			tri.call(p0 - e + n, p1 + e + n, p1 + e - n, Color.WHITE, Color.WHITE, Color.WHITE)
			tri.call(p0 - e + n, p1 + e - n, p0 - e - n, Color.WHITE, Color.WHITE, Color.WHITE)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_COLOR] = c
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


## drumroll: one long capsule from head to end; balloon: a single ringed circle
static func roll(ci: CanvasItem, x1: float, x2: float, Y: float, kind: String) -> bool:
	if kind == "balloon":
		return note(ci, Vector2(x1, Y), "balloon")
	var size := BIG if kind == "bigroll" else SMALL
	var r := size / 2.0
	var grad: Array = ACCENT.roll
	var rect := Rect2(x1 - r, Y - r, maxf(0.0, x2 - x1) + size, size)
	if not _styles.has(size):
		var list := []
		for spec in [[0.0, Color(0, 0, 0, 0.745)], [size * 20.0 / 70.0, Color(grad[1], 0.5)], [size * 5.0 / 70.0, Color(grad[0].lerp(grad[1], 0.5), 1.0)]]:
			var sb := StyleBoxFlat.new()
			sb.set_corner_radius_all(int(r))
			sb.anti_aliasing = true
			if spec[0] == 0.0:
				sb.bg_color = spec[1]
			else:
				sb.draw_center = false
				sb.set_border_width_all(int(spec[0]))
				sb.border_color = spec[1]
			list.append(sb)
		_styles[size] = list
	for sb in _styles[size]:
		ci.draw_style_box(sb, rect)
	return true


# ---------- input drum ----------

## a hit adds 0.5 alpha in 40 ms, then fades out over 750 ms
static func _hit_alpha(age: float) -> float:
	if age < 0.0 or age > 790.0:
		return 0.0
	return 0.5 * out_quint(age / 40.0) if age < 40.0 else 0.5 * (1.0 - out_quint((age - 40.0) / 750.0))


## grey halves, rim 30% of the radius; face glows pink (don), rim light blue (ka)
static func drum(ci: CanvasItem, Y: float, pads: Dictionary, t: float) -> bool:
	var c := Vector2(DRUM_X, Y)
	var ri := DRUM_R * 0.7
	for left in [true, false]:
		var hand := "L" if left else "R"
		var x0 := c.x - DRUM_R if left else c.x
		var x1 := c.x if left else c.x + DRUM_R
		_half(ci, c, DRUM_R, Color8(51, 51, 51), left)
		var rim := _hit_alpha(t - pads.get(hand + "k", -1e9))
		if rim > 0.0:
			_hdisc(ci, c, DRUM_R, RIM, rim, x0, x1)
		_half(ci, c, ri, Color8(64, 64, 64), left)
		var ctr := _hit_alpha(t - pads.get(hand + "d", -1e9))
		if ctr > 0.0:
			_hdisc(ci, c, ri, CENTRE, ctr, x0, x1)
			_glow(ci, c, ri, CENTRE_GLOW, 10.0, ctr)
		if rim > 0.0:
			_glow(ci, c, DRUM_R, RIM_GLOW, 6.0, rim)
	ci.draw_rect(Rect2(c.x - 3, Y - DRUM_R, 6, DRUM_R * 2.0), Color8(38, 38, 38))
	ci.draw_rect(Rect2(c.x - 3, Y - ri, 6, ri * 2.0), Color8(48, 48, 48))
	return true


# ---------- hits ----------

## explosion at the judge mark: gradient disc + white inner with glow. GREAT: in 30 ms, out
## 450 ms; OK: to 0.2, out 200 ms
static func explosion(ci: CanvasItem, x: float, Y: float, j: Dictionary, now: float) -> void:
	if j.grade == "bad":
		return
	var age: float = now - j.at
	var peak := 1.0 if j.grade == "good" else 0.2
	var out_t := 450.0 if j.grade == "good" else 200.0
	var a: float = peak * age / 30.0 if age < 30.0 else peak * (1.0 - out_quint((age - 30.0) / out_t))
	if a <= 0.0:
		return
	var r: float = (BIG if j.big else SMALL) / 2.0
	var rim: bool = j.get("kind", "d").to_lower() == "k"
	_hdisc(ci, Vector2(x, Y), r, RIM if rim else CENTRE, a, x - r, x + r)
	_glow(ci, Vector2(x, Y), r * 0.85, RIM_GLOW if rim else CENTRE_GLOW, 22.0, a)
	ci.draw_circle(Vector2(x, Y), r * 0.85, Color(1, 1, 1, a), true, -1, true)


## judgement: text rising and growing (MISS tips over and drops), plus ring particles; the
## settings can hide the text and the rings (fx_judge, fx_rings)
static func judge(ci: CanvasItem, font: Font, x: float, Y: float, j: Dictionary, now: float) -> bool:
	var age: float = now - j.at
	if age > 1000.0:
		return true
	var res: Array = RESULT[j.grade]
	var D := 800.0
	var p := age / D
	if age < D and Settings.get_v("fx_judge"):
		var col: Color = res[1]
		col.a = 1.0 - out_quint(p)
		var text: String = res[0]
		var pos: Vector2
		var sc := 1.0
		var rot := 0.0
		if j.grade == "bad":
			sc = 1.6 - 0.6 * (age / 100.0) if age < 100.0 else 1.0
			rot = deg_to_rad(in_quint(p) * 40.0)
			pos = Vector2(x, Y + in_quint(p) * 100.0)
		else:
			sc = 1.0 + 0.4 * out_quint(p)
			pos = Vector2(x, Y - LANE_H / 2.0 * (0.6 + 0.4 * out_quint(p)))
		# grow by whole font sizes, not by scaling the drawing: every distinct scaled size is
		# rasterized anew, which stalled frames for up to ~20 ms
		var fs := roundi(20.0 * sc)
		var spacing := 10.0 * sc
		var width := -spacing
		for ch in text:
			width += font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + spacing
		ci.draw_set_transform(pos, rot, Vector2.ONE)
		var cx := -width / 2.0
		for ch in text:
			ci.draw_string(font, Vector2(cx, fs * 0.35), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
			cx += font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + spacing
		ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	# rings: GREAT 4 small + 4 large, travel 58; OK 4 small, travel 58*0.6. Seeded per hit.
	if j.grade != "bad" and Settings.get_v("fx_rings"):
		var rng := RandomNumberGenerator.new()
		rng.seed = int(j.at)
		var travel := 58.0 if j.grade == "good" else 58.0 * 0.6
		var sizes := [9, 9, 9, 9, 14, 14, 14, 14] if j.grade == "good" else [9, 9, 9, 9]
		var col: Color = res[1]
		col.a = 1.0 - out_quint(age / 1000.0)
		for s in sizes:
			var dir := rng.randf() * TAU
			var dist := travel / 2.0 + rng.randf() * travel / 2.0
			var d := dist * (0.6 + 0.4 * out_quint(age / 600.0))
			var lw := minf(4.0, s / 2.0)
			ci.draw_arc(Vector2(x, Y) + Vector2(cos(dir), sin(dir)) * d, s / 2.0 - lw / 2.0, 0, TAU, 20, col, lw, true)
	return true
