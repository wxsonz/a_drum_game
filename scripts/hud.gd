class_name Hud
extends RefCounted
## The play screen around the lane (the lane, notes, drum and their skins stay in player.gd),
## in the street-print look (ui.gd's last section, the browser's poster): the dark wall and the
## song's cover behind everything, paper and ink at the edges, and one hero — the score. The
## base is the print base (Palette.PRINT_*); colour comes only from the cover's palette and the
## course colour. Diagonals and cuts, no boxes: the header tag's right edge and the gauge bar
## lean on the shared slant, and an ink band with printed dots runs along the foot.
##   backdrop  the song's cover, blurred and dimmed into the wall
##   header    a paper tag: cover, title, and tags for the course, practice speed and range
##   score     the hero, top right, counting up, with your best on this chart
##   gauge     slats above the lane: paper up to the clear line, the course colour beyond it
##   run panel under the lane: accuracy and the GOOD / OK / BAD counts, and a FAST / SLOW timing
##             bar that shows your last hits
##   song bar  an ink band along the bottom edge: the song's density, a playhead, and every miss
##             and same-hand slip so far ticked under it
## Everything is drawn on the Player (`p`) with the shared kit in ui.gd. Nothing near the lane
## moves, flashes or drifts except what reports a hit (the gauge's hit and clear flashes, the
## timing bar's ticks); the halftones here are baked once per shape and drawn as one textured
## polygon a frame (see ui.gd's _screen).

const BINS := 110  ## samples of density across the song bar
const TICK_MS := 2600.0  ## how long a hit stays on the timing bar
const BAD_COL := Color("#5a7cff")  ## as the judgement colours in player.gd
const SLIP_COL := Color("#ff8a5a")


## Once per run, after the core's first tick: the density and span of the part
## being played come from the view (B4), and your best on this chart from History.
static func prepare(p: Player) -> void:
	var r = p.run
	var st: Dictionary = p.view
	r.span = [float(st.get("span0_s", 0.0)), float(st.get("span1_s", 1.0))]
	var dens := PackedFloat64Array(st.get("density", PackedFloat64Array()))
	if dens.size() > 0:  # the core's density, once it has one: until then the run keeps what it had
		if dens.size() < BINS:
			dens.resize(BINS)
		r.density = dens
	var name: String = "Ura" if p.course.name == "Edit" else p.course.name
	p.best_score = int(History.chart_stats(p.run.layout).get("%s|%s" % [p.song.get("dir", ""), name], {}).get("best", 0))


## the course's catalog name (Edit is shown as Ura everywhere)
static func _course_name(p: Player) -> String:
	return "Ura" if p.course.name == "Edit" else p.course.name


## WCAG relative luminance (Color.get_luminance() here is the raw dot product, not this)
static func _lum(c: Color) -> float:
	var lin := func(v: float) -> float:
		return v / 12.92 if v <= 0.04045 else pow((v + 0.055) / 1.055, 2.4)
	return 0.2126 * lin.call(c.r) + 0.7152 * lin.call(c.g) + 0.0722 * lin.call(c.b)


## the course tag's fill and text: ink text on a light fill, paper on a dark one, 4.5:1 at every
## level; the tinted course colours pass through a band (luminance 0.173-0.202) where neither
## reaches 4.5:1, so there the fill is pulled a little further to ink and prints paper
static func _tag_pair(lc: Color) -> Array:
	var fill: Color = Palette.ink_tinted(lc)
	var txt: Color = Palette.PRINT_INK
	if _lum(fill) < 0.2023:
		txt = Palette.PRINT_PAPER
		while _lum(fill) > 0.1733:
			fill = fill.lerp(Palette.PRINT_INK, 0.1)
	return [fill, txt]


static func backdrop(p: Player, W: float, H: float) -> void:
	var ink: Color = Palette.PRINT_INK
	p.ink.draw_rect(Rect2(0, 0, W, H), ink)
	var cv = p.cover
	if cv:
		p.ink.draw_texture_rect(cv[1], Rect2(0, 0, W, H), false, Color(1, 1, 1, 0.5))
	p.ink.draw_rect(Rect2(0, 0, W, H), Color(ink, 0.55))
	UI.fade_v(p.ink, Rect2(0, 0, W, 220), Color(ink, 0.6), Color(ink, 0.0))
	UI.fade_v(p.ink, Rect2(0, H - 320, W, 320), Color(ink, 0.0), Color(ink, 0.8))
	if not p.course.is_empty():
		var tint: Color = cv[2] if cv else Browser.level_color(float(p.course.level)).darkened(0.1)
		UI.glow(p.ink, Vector2(260, 200), 540.0, Color(tint, 0.10))


## a small ink tag on the paper (the course's tag is filled with its own colour); returns the x after it
static func _tag(p: Player, x: float, y: float, label: String, fill: Color, txt: Color) -> float:
	var w := UI.tw(label, 10, UI.CAPS) + 18.0
	UI.fill(p.ink, UI.plate_pts(Rect2(x, y, w, 18.0), 4.0), fill)
	UI.text(p.ink, label, Vector2(x + w / 2.0, y + 13.0), 10, txt, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	return x + w + 8.0


static func header(p: Player, W: float) -> void:
	var lc := Browser.level_color(float(p.course.level))
	var ink: Color = Palette.PRINT_INK
	var paper: Color = Palette.PRINT_PAPER
	var r := Rect2(20, 18, minf(W - 470.0, 780.0), 86)
	if not p.course.is_empty():  # a course-coloured halftone tucks under the tag's cut edge
		UI.halftone_in(p.ink, UI.cut_panel_pts(Rect2(r.end.x - 40.0, r.position.y, 160.0, r.size.y)), 11.0, 4.0,
			Vector3(1.81, -0.0015, -0.002), Color(lc, 0.4))
	UI.shadow(p.ink, r, 10.0, 0.4)
	var pts := UI.cut_panel_pts(r)
	UI.fill(p.ink, pts, Palette.PRINT_STOCK)
	UI.outline(p.ink, pts, Color(ink, 0.22))
	var cov := Rect2(30, 30, 62, 62)
	var cv = p.cover
	if cv:
		p.ink.draw_texture_rect_region(cv[0], cov, UI.cover_square(cv[0]))
	else:  # no cover: a wash of the course colour on the paper, the title's first letter printed on it in ink
		UI.fade_v(p.ink, cov, Color(lc, 0.5), Color(lc, 0.15))
		UI.text(p.ink, str(p.song.get("title", "?")).left(1).to_upper(), cov.get_center() + Vector2(0, 17), 36, ink, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
	p.ink.draw_rect(cov, Color(0, 0, 0, 0.25), false, 1.0)
	var tx := 106.0
	var tw := r.size.x - tx - 26.0 - UI.SLANT * r.size.y
	var title: String = p.song.get("title", p.chart.get("title", "?"))
	UI.text(p.ink, UI.fit(title, tw, 25, UI.BOLD), Vector2(tx, 54), 25, ink, UI.BOLD)
	UI.text(p.ink, UI.fit(str(p.song.get("sub", "")), tw, 13), Vector2(tx, 74), 13, Color(ink, 0.62))
	var cx := tx
	if not p.course.is_empty():
		var pair := _tag_pair(lc)
		cx = _tag(p, cx, 82.0, "%s  ★%s" % [_course_name(p).to_upper(), p.course.level], pair[0], pair[1])
	if p.run:
		if p.run.get("practice", false):
			cx = _tag(p, cx, 82.0, "PRACTICE · SPACE RESTARTS", Palette.PRINT_INK, Palette.PRINT_PAPER)
		if not is_equal_approx(p.run.speed, 1.0):
			cx = _tag(p, cx, 82.0, "%s×" % ("%.2f" % p.run.speed).trim_suffix("0"), ink, paper)
		if p.run.from > 1 or p.run.to > 0:
			cx = _tag(p, cx, 82.0, "M%d–%s" % [p.run.from, str(p.run.to) if p.run.to > 0 else "END"], ink, paper)
		if p.run.layout != History.DEFAULT_LAYOUT:
			cx = _tag(p, cx, 82.0, str(p.run.layout).to_upper(), ink, paper)
	if p.autoplay:
		_tag(p, cx, 82.0, "AUTOPLAY", Palette.PRINT_GREY, ink)


static func hud(p: Player, W: float, cur, br: String) -> void:
	score(p, W)
	gauge(p, W, br)
	run_panel(p, W)
	UI.text(p.ink, "M%s" % (str(cur.m) if cur else "–"), Vector2(W - 28, 152), 10, Color(Palette.PRINT_GREY, 0.9), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)


## the hero: the score, paper type straight on the wall (no halftone behind it — it counts up)
static func score(p: Player, W: float) -> void:
	var right := W - 28.0
	var paper: Color = Palette.PRINT_PAPER
	var grey: Color = Palette.PRINT_GREY
	UI.text(p.ink, "SCORE", Vector2(right, 34), 10, Color(grey, 0.9), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	var shown := roundi(p._score_shown)
	var target: int = p.summary().score
	if shown != target:
		shown -= shown % 50  # while the count-up runs, the hero re-shapes a few times a second, not once a frame
	UI.text(p.ink, UI.grouped(shown), Vector2(right, 112.0), 82, paper, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
	if p.best_score > 0:
		if shown > p.best_score:  # NEW BEST in the course colour, at the line's end
			UI.text(p.ink, "NEW BEST", Vector2(right, 132), 10, Browser.level_color(float(p.course.level)), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
			UI.text(p.ink, "BEST %s   " % UI.grouped(p.best_score), Vector2(right - UI.tw("NEW BEST", 10, UI.CAPS), 132), 10, Color(grey, 0.9), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
		else:
			UI.text(p.ink, "BEST %s" % UI.grouped(p.best_score), Vector2(right, 132), 10, Color(grey, 0.9), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)


## the gauge: 50 slats, the clear line marked; the slats beyond it are the course colour
static func gauge(p: Player, W: float, br: String) -> void:
	var gr: Rect2 = p._gauge_rect(W)
	var r = p.run
	var t := Time.get_ticks_msec()
	var clear: float = r.clear
	var segs := 50
	var sw := gr.size.x / segs
	var lit: float = p._gauge_shown / 100.0 * segs
	var paper: Color = Palette.PRINT_PAPER
	var grey: Color = Palette.PRINT_GREY
	var lc := Browser.level_color(float(p.course.level))
	UI.text(p.ink, "GAUGE", Vector2(gr.position.x, gr.position.y - 10.0), 10, Color(grey, 0.9), UI.CAPS)
	var pts := UI.slant_pts(gr.position.x, gr.end.x, gr.position.y - 3.0, gr.end.y + 3.0)
	UI.fill(p.ink, pts, Color(Palette.PRINT_PLATE, 0.8))
	UI.outline(p.ink, pts, Color(paper, 0.14))
	for i in segs:
		var x := gr.position.x + i * sw
		var beyond: bool = (i + 0.5) * 100.0 / segs >= clear
		var base: Color = lc if beyond else paper
		var k := clampf(lit - i, 0.0, 1.0)
		var seg := Rect2(x + 1.0, gr.position.y, sw - 2.0, gr.size.y)
		var col: Color
		if k > 0.0:
			col = Color(base, 0.4 + 0.6 * k)
		else:
			col = Color(base, 0.10 if beyond else 0.07)
		if i == segs - 1:  # the plate's right edge leans; a straight slat would poke out of it
			UI.poly(p.ink, _slat_pts(gr, seg.position.x, seg.end.x), col)
		else:
			p.ink.draw_rect(seg, col)
	var fx: bool = Settings.get_v("fx_rings")
	var since_hit: int = t - p._flash_at
	if fx and since_hit < Player.HIT_FLASH_MS:  # the last hit brightens the lit part for a moment
		p.ink.draw_rect(Rect2(gr.position, Vector2(gr.size.x * p._gauge_shown / 100.0, gr.size.y)), Color(1, 1, 1, 0.18 * (1.0 - float(since_hit) / Player.HIT_FLASH_MS)))
	var since_clear: int = t - p._clear_at
	var lift := 1.0
	if fx and since_clear < Player.CLEAR_FLASH_MS:  # crossing the clear line flashes the whole bar
		var k := 1.0 - float(since_clear) / Player.CLEAR_FLASH_MS
		p.ink.draw_rect(gr.grow(3.0), Color(1, 1, 1, 0.35 * k))
		lift += 0.7 * (1.0 - Player._ease_out(float(since_clear) / Player.CLEAR_FLASH_MS))
	var mx := gr.position.x + gr.size.x * clear / 100.0
	p.ink.draw_rect(Rect2(mx - 1, gr.position.y - 5.0 * lift, 2, gr.size.y + 10.0 * lift), paper)
	UI.text(p.ink, "CLEAR %d%%" % int(clear), Vector2(mx, gr.end.y + 20.0), 10, Color(grey, 0.9), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	var pct_x := gr.end.x + 18.0
	UI.text(p.ink, "%d%%" % roundi(p._gauge_shown), Vector2(pct_x, gr.position.y + 16.0), 20, paper if p._gauge_shown >= clear else Color(paper, 0.85), UI.NUM)
	if br != "":
		var name: String = Player.BRANCH_NAME[br]
		var col: Color = {"N": Color("#c9d1e0"), "E": Color("#7cc4ff"), "M": Color("#e09bff")}[br]
		UI.chip(p.ink, name.to_upper(), pct_x + 64.0, gr.position.y - 3.0, col)


## a gauge slat cut by the plate's right edge, which leans left by SLANT per px down from its
## top (drawn 3 px above the slats): a straight slat would poke out of the plate's foot
static func _slat_pts(gr: Rect2, l: float, r: float) -> PackedVector2Array:
	var y0: float = gr.position.y
	var y1: float = gr.end.y
	var edge := func(y: float) -> float:
		return gr.end.x - UI.SLANT * (y - (y0 - 3.0))
	var pts := PackedVector2Array([Vector2(l, y0), Vector2(minf(r, edge.call(y0)), y0)])
	var ym: float = y0 + (r - edge.call(y0)) / UI.SLANT  # where the edge crosses the slat's right side
	if ym > y0 and ym < y1:
		pts.append(Vector2(r, ym))
	pts.append(Vector2(minf(r, edge.call(y1)), y1))
	pts.append(Vector2(l, y1))
	return pts


static func run_panel(p: Player, W: float) -> void:
	var r = p.run
	var s = r.stats
	var judged: int = s.good + s.ok + s.bad
	var paper: Color = Palette.PRINT_PAPER
	var grey: Color = Palette.PRINT_GREY
	# left: accuracy and the counts
	var lx := 24.0
	var lw := 276.0
	UI.text(p.ink, "ACCURACY", Vector2(lx, 400), 10, Color(grey, 0.9), UI.CAPS)
	UI.text(p.ink, "%.1f%%" % (100.0 * s.good / judged) if judged > 0 else "–", Vector2(lx, 436), 30, paper, UI.NUM)
	UI.text(p.ink, "OF NOTES HIT GOOD", Vector2(lx, 454), 9, Color(grey, 0.8), UI.CAPS)
	var rows := [["GOOD", s.good, Player.JUDGE_COL.good], ["OK", s.ok, Player.JUDGE_COL.ok], ["BAD", s.bad, Player.JUDGE_COL.bad]]
	for i in 3:
		var y := 494.0 + i * 30.0
		p.ink.draw_rect(Rect2(lx, y - 12.0, 3.0, 16.0), rows[i][2])
		UI.text(p.ink, rows[i][0], Vector2(lx + 14.0, y), 10, Color(grey, 0.9), UI.CAPS)
		UI.text(p.ink, str(rows[i][1]), Vector2(lx + lw, y + 2.0), 20, paper, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
		if i < 2:
			p.ink.draw_line(Vector2(lx, y + 13.0), Vector2(lx + lw, y + 13.0), Color(paper, 0.08), 1.0)
	var cols := [["COMBO", s.combo], ["MAX", s.max_combo], ["SLIPS", s.slips if r.alt else "–"]]
	for i in 3:
		var cx := lx + i * 96.0
		UI.text(p.ink, cols[i][0], Vector2(cx, 612), 9, Color(grey, 0.9), UI.CAPS)
		UI.text(p.ink, str(cols[i][1]), Vector2(cx, 640), 18, paper, UI.NUM)
	# right: the timing bar; the song bar runs along the bottom edge
	var gr: Rect2 = p._gauge_rect(W)
	_timing_bar(p, gr.position.x, 408.0, gr.size.x)
	_ribbon(p, W, p.get_viewport_rect().size.y)


static func _timing_bar(p: Player, x0: float, y: float, w: float) -> void:
	var r = p.run
	var t := Time.get_ticks_msec()
	var half := w / 2.0
	var win: float = Player.WIN.bad
	var cx := x0 + half
	var paper: Color = Palette.PRINT_PAPER
	var grey: Color = Palette.PRINT_GREY
	UI.text(p.ink, "TIMING", Vector2(x0, y - 12.0), 10, Color(grey, 0.9), UI.CAPS)
	UI.text(p.ink, "◂ FAST", Vector2(x0 + 70.0, y - 12.0), 10, grey, UI.CAPS)
	UI.text(p.ink, "SLOW ▸", Vector2(x0 + w, y - 12.0), 10, grey, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	var bar := Rect2(x0, y, w, 16.0)
	p.ink.draw_rect(bar, Color(Palette.PRINT_INK, 0.5))
	var ok_w: float = Player.WIN.ok / win * half
	var good_w: float = Player.WIN.good / win * half
	p.ink.draw_rect(Rect2(cx - ok_w, y, ok_w * 2.0, 16.0), Color(1, 1, 1, 0.07))
	p.ink.draw_rect(Rect2(cx - good_w, y, good_w * 2.0, 16.0), Color(Player.JUDGE_COL.good, 0.2))
	p.ink.draw_rect(bar, Color(paper, 0.14), false, 1.0)
	p.ink.draw_line(Vector2(cx, y - 3.0), Vector2(cx, y + 19.0), Color(paper, 0.7), 1.0)
	var sum := 0.0
	var n := 0
	for i in range(r.ticks.size() - 1, -1, -1):
		var tk: Array = r.ticks[i]
		var age: float = t - tk[0]
		if age > TICK_MS:
			break
		var a := 1.0 - age / TICK_MS
		var col: Color = Player.JUDGE_COL[tk[2]]
		var x := cx + clampf(tk[1] / win, -1.0, 1.0) * half
		p.ink.draw_rect(Rect2(x - 1.0, y - 4.0, 2.0, 24.0), Color(col, a))
		if tk[2] != "bad" and n < 10:
			sum += tk[1]
			n += 1
	if n >= 3:  # where your recent hits average out
		var avg: float = sum / n
		var ax := cx + clampf(avg / win, -1.0, 1.0) * half
		UI.poly(p.ink, PackedVector2Array([Vector2(ax - 5.0, y + 28.0), Vector2(ax + 5.0, y + 28.0), Vector2(ax, y + 21.0)]), paper)
		UI.text(p.ink, "AVERAGE %+.0f MS" % (avg * 1000.0), Vector2(cx, y + 46.0), 10, Color(grey, 0.9), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)


## The song as an ink band along the bottom edge (out of the way of the lane): printed dots of
## paper rising out of it, then bars as tall as the song's notes a second — the played part in
## the course colour, the rest paper — the playhead, and every miss (blue) and same-hand slip
## (orange) so far ticked under it.
static func _ribbon(p: Player, W: float, H: float) -> void:
	var r = p.run
	var now := p.chart_now()
	var t0: float = r.span[0]
	var t1: float = r.span[1]
	var prog := clampf((now - t0) / (t1 - t0), 0.0, 1.0)
	var x0 := 24.0
	var w := W - 48.0
	var by := H - 32.0
	var bh := 12.0
	var paper: Color = Palette.PRINT_PAPER
	var grey: Color = Palette.PRINT_GREY
	UI.text(p.ink, "SONG", Vector2(x0, by - 24.0), 10, Color(grey, 0.9), UI.CAPS)
	var lg := x0 + 52.0
	p.ink.draw_rect(Rect2(lg, by - 32.0, 8.0, 8.0), BAD_COL)
	UI.text(p.ink, "MISSED", Vector2(lg + 14.0, by - 24.0), 9, Color(grey, 0.8), UI.CAPS)
	if r.alt:
		p.ink.draw_rect(Rect2(lg + 72.0, by - 32.0, 8.0, 8.0), SLIP_COL)
		UI.text(p.ink, "SAME HAND", Vector2(lg + 86.0, by - 24.0), 9, Color(grey, 0.8), UI.CAPS)
	var span_s: float = (t1 - t0) / r.speed
	var el := prog * span_s
	UI.text(p.ink, "%d:%02d / %d:%02d" % [int(el) / 60, int(el) % 60, int(span_s) / 60, int(span_s) % 60], Vector2(x0 + w, by - 24.0), 10, Color(grey, 0.9), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	# the band, as a poster's foot: dots of paper grow up out of the ink (baked once), then solid ink
	var lead := UI.BAND_LEAD
	UI.halftone_in(p.ink, UI.slab_pts(x0, by - lead, x0 + w, by, 0.0), 12.0, 5.0,
		Vector3(-float(by - lead) / lead, 0.0, 1.0 / lead), Color(paper, 0.4))
	UI.fill(p.ink, UI.slab_pts(x0, by, x0 + w, by + bh, 0.0), Color(Palette.PRINT_INK, 0.94))
	var dens: PackedFloat64Array = r.density
	var cells := int(w / 3.0)
	var cw := w / cells
	if dens.size() < BINS:  # no density yet (before the core's first tick): the bar, without the colours
		UI.fill(p.ink, UI.slab_pts(x0, by, x0 + w * prog, by + bh, 0.0), Color(paper, 0.35))
	else:
		var lc := Browser.level_color(float(p.course.level))
		for b in cells:
			var u := (float(b) + 0.5) / cells * (BINS - 1)
			var i0 := int(u)
			var nps: float = lerpf(dens[i0], dens[mini(i0 + 1, BINS - 1)], u - i0)
			var played := (float(b) + 0.5) / cells <= prog
			var h := maxf(2.0, bh * clampf(nps / 14.0, 0.0, 1.0))  # as the browser's bar: height = notes a second (0..14)
			p.ink.draw_rect(Rect2(x0 + b * cw, by + bh - h, cw + 0.6, h), lc if played else Color(paper, 0.4))
	p.ink.draw_rect(Rect2(x0, by, w, bh), Color(paper, 0.16), false, 1.0)
	for m in r.marks:
		var mx := x0 + clampf((m[0] - t0) / (t1 - t0), 0.0, 1.0) * w
		if m[1] == 0:
			p.ink.draw_rect(Rect2(mx - 1.0, by + bh + 2.0, 2.0, 7.0), Color(BAD_COL, 0.95))
		else:
			p.ink.draw_rect(Rect2(mx - 1.0, by + bh + 10.0, 2.0, 6.0), Color(SLIP_COL, 0.9))
	var px := x0 + prog * w
	p.ink.draw_line(Vector2(px, by - 4.0), Vector2(px, by + bh + 4.0), Color(paper, 0.95), 2.0)
