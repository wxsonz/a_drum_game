class_name Hud
extends RefCounted
## The play screen around the lane (the lane, notes, drum and their skins stay in player.gd):
##   backdrop  the song's cover, blurred and dimmed, behind everything
##   header    cover, title, and tags for the course, practice speed and range
##   score     top right, counting up, with your best on this chart
##   gauge     segmented; the clear line is marked and the segments beyond it are the accent
##   run panel under the lane: accuracy and the GOOD / OK / BAD counts, and a FAST / SLOW timing bar
##             that shows your last hits
##   song bar  a slim bar along the bottom edge: the song's density, a playhead, and every miss and
##             same-hand slip so far ticked under it
## Everything is drawn on the Player (`p`) with the shared kit in ui.gd.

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


static func backdrop(p: Player, W: float, H: float) -> void:
	p.draw_rect(Rect2(0, 0, W, H), Palette.bg)
	var cv = p.cover
	if cv:
		p.draw_texture_rect(cv[1], Rect2(0, 0, W, H), false, Color(1, 1, 1, 0.5))
	p.draw_rect(Rect2(0, 0, W, H), Color(Palette.bg, 0.42))
	UI.fade_v(p, Rect2(0, 0, W, 220), Color(Palette.bg, 0.6), Color(Palette.bg, 0.0))
	UI.fade_v(p, Rect2(0, H - 320, W, 320), Color(Palette.bg, 0.0), Color(Palette.bg, 0.75))
	if not p.course.is_empty():
		var tint: Color = cv[2] if cv else Browser.level_color(float(p.course.level)).darkened(0.1)
		UI.glow(p, Vector2(260, 200), 540.0, Color(tint, 0.16))


static func header(p: Player, W: float) -> void:
	var lc := Browser.level_color(float(p.course.level))
	var r := Rect2(24, 24, 96, 96)
	var cv = p.cover
	if cv:
		p.draw_texture_rect_region(cv[0], r, UI.cover_square(cv[0]))
	else:
		UI.fade_v(p, r, Color(lc, 0.5), Color(Palette.bg, 0.9))
		UI.text(p, str(p.song.get("title", "?")).left(1).to_upper(), r.get_center() + Vector2(0, 18), 54, Color(Palette.paper, 0.8), UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
	p.draw_rect(r, Color(1, 1, 1, 0.22), false, 1.0)
	UI.brackets(p, r, Color(lc.lightened(0.2), 0.9), 9.0, 6.0, 1.5)
	var tx := 150.0
	var title: String = p.song.get("title", p.chart.get("title", "?"))
	UI.text(p, UI.fit(title, W - tx - 380.0, 28, UI.BOLD), Vector2(tx + 1, 57), 28, Color(0, 0, 0, 0.4), UI.BOLD)
	UI.text(p, UI.fit(title, W - tx - 380.0, 28, UI.BOLD), Vector2(tx, 56), 28, Palette.paper, UI.BOLD)
	UI.text(p, UI.fit(str(p.song.get("sub", "")), W - tx - 380.0, 14), Vector2(tx, 80), 14, Color(Palette.paper, 0.7))
	var x := tx
	var name: String = "Ura" if p.course.name == "Edit" else p.course.name
	x = UI.chip(p, "%s  ★%s" % [name.to_upper(), p.course.level], x, 96.0, lc)
	if p.run:
		if not is_equal_approx(p.run.speed, 1.0):
			x = UI.chip(p, "%s×" % ("%.2f" % p.run.speed).trim_suffix("0"), x, 96.0, Palette.accent)
		if p.run.from > 1 or p.run.to > 0:
			x = UI.chip(p, "M%d–%s" % [p.run.from, str(p.run.to) if p.run.to > 0 else "END"], x, 96.0, Palette.accent)
	if p.run and p.run.layout != History.DEFAULT_LAYOUT:
		x = UI.chip(p, str(p.run.layout).to_upper(), x, 96.0, Palette.accent)
	if p.autoplay:
		UI.chip(p, "AUTOPLAY", x, 96.0, Palette.mist)


static func hud(p: Player, W: float, cur, br: String) -> void:
	score(p, W)
	gauge(p, W, br)
	run_panel(p, W)
	UI.text(p, "M%s" % (str(cur.m) if cur else "–"), Vector2(W - 32, 112), 10, Color(Palette.mist, 0.9), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)


static func score(p: Player, W: float) -> void:
	var right := W - 32.0
	UI.text(p, "SCORE", Vector2(right, 36), 10, Palette.mist, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	var shown := roundi(p._score_shown)
	UI.text(p, UI.grouped(shown), Vector2(right, 84), 44, Palette.paper, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
	if p.best_score > 0:
		var ahead: bool = shown > p.best_score
		UI.text(p, "BEST %s" % UI.grouped(p.best_score) + ("   NEW BEST" if ahead else ""), Vector2(right, 102), 10,
			Palette.accent if ahead else Color(Palette.mist, 0.9), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)


## the gauge: 50 segments, the clear line marked; the segments beyond it are the accent
static func gauge(p: Player, W: float, br: String) -> void:
	var gr: Rect2 = p._gauge_rect(W)
	var r = p.run
	var t := Time.get_ticks_msec()
	var clear: float = r.clear
	var segs := 50
	var sw := gr.size.x / segs
	var lit: float = p._gauge_shown / 100.0 * segs
	UI.text(p, "GAUGE", Vector2(gr.position.x, gr.position.y - 11), 10, Color(Palette.mist, 0.9), UI.CAPS)
	p.draw_rect(gr.grow(3.0), Color(0, 0, 0, 0.4))
	p.draw_rect(gr.grow(3.0), Color(1, 1, 1, 0.14), false, 1.0)
	for i in segs:
		var x := gr.position.x + i * sw
		var beyond: bool = (i + 0.5) * 100.0 / segs >= clear
		var base: Color = Palette.accent if beyond else Player.C_KA
		var k := clampf(lit - i, 0.0, 1.0)
		var seg := Rect2(x + 1.0, gr.position.y, sw - 2.0, gr.size.y)
		if k > 0.0:
			p.draw_rect(seg, Color(base, 0.4 + 0.6 * k))
			p.draw_rect(Rect2(seg.position, Vector2(seg.size.x, 3.0)), Color(1, 1, 1, 0.3 * k))
		else:
			p.draw_rect(seg, Color(base, 0.16 if beyond else 0.07))
	var fx: bool = Settings.get_v("fx_rings")
	var since_hit: int = t - p._flash_at
	if fx and since_hit < Player.HIT_FLASH_MS:  # the last hit brightens the lit part for a moment
		p.draw_rect(Rect2(gr.position, Vector2(gr.size.x * p._gauge_shown / 100.0, gr.size.y)), Color(1, 1, 1, 0.18 * (1.0 - float(since_hit) / Player.HIT_FLASH_MS)))
	var since_clear: int = t - p._clear_at
	var lift := 1.0
	if fx and since_clear < Player.CLEAR_FLASH_MS:  # crossing the clear line flashes the whole bar
		var k := 1.0 - float(since_clear) / Player.CLEAR_FLASH_MS
		p.draw_rect(gr.grow(3.0), Color(1, 1, 1, 0.35 * k))
		lift += 0.7 * (1.0 - Player._ease_out(float(since_clear) / Player.CLEAR_FLASH_MS))
	var mx := gr.position.x + gr.size.x * clear / 100.0
	p.draw_rect(Rect2(mx - 1, gr.position.y - 5.0 * lift, 2, gr.size.y + 10.0 * lift), Palette.paper)
	UI.text(p, "CLEAR %d%%" % int(clear), Vector2(mx, gr.end.y + 20.0), 10, Color(Palette.mist, 0.9), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	var pct_x := gr.end.x + 18.0
	UI.text(p, "%d%%" % roundi(p._gauge_shown), Vector2(pct_x, gr.position.y + 16.0), 20, Palette.paper if p._gauge_shown >= clear else Color(Palette.paper, 0.85), UI.NUM)
	if br != "":
		var name: String = Player.BRANCH_NAME[br]
		var col: Color = {"N": Color("#c9d1e0"), "E": Color("#7cc4ff"), "M": Color("#e09bff")}[br]
		UI.chip(p, name.to_upper(), pct_x + 64.0, gr.position.y - 3.0, col)


static func run_panel(p: Player, W: float) -> void:
	var r = p.run
	var s = r.stats
	var judged: int = s.good + s.ok + s.bad
	var mist := Palette.mist
	var paper := Palette.paper
	# left: accuracy and the counts
	var lx := 24.0
	var lw := 276.0
	UI.text(p, "ACCURACY", Vector2(lx, 392), 10, mist, UI.CAPS)
	UI.text(p, "%.1f%%" % (100.0 * s.good / judged) if judged > 0 else "–", Vector2(lx, 440), 46, paper, UI.NUM)
	UI.text(p, "OF NOTES HIT GOOD", Vector2(lx, 460), 9, Color(mist, 0.8), UI.CAPS)
	var rows := [["GOOD", s.good, Player.JUDGE_COL.good], ["OK", s.ok, Player.JUDGE_COL.ok], ["BAD", s.bad, Player.JUDGE_COL.bad]]
	for i in 3:
		var y := 496.0 + i * 32.0
		p.draw_rect(Rect2(lx, y - 14.0, 3.0, 18.0), rows[i][2])
		UI.text(p, rows[i][0], Vector2(lx + 14.0, y), 11, mist, UI.CAPS)
		UI.text(p, str(rows[i][1]), Vector2(lx + lw, y + 3.0), 24, paper, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
		if i < 2:
			p.draw_line(Vector2(lx, y + 14.0), Vector2(lx + lw, y + 14.0), Color(1, 1, 1, 0.07), 1.0)
	var cols := [["COMBO", s.combo], ["MAX", s.max_combo], ["SLIPS", s.slips if r.alt else "–"]]
	for i in 3:
		var cx := lx + i * 96.0
		UI.text(p, cols[i][0], Vector2(cx, 618), 9, Color(mist, 0.9), UI.CAPS)
		UI.text(p, str(cols[i][1]), Vector2(cx, 644), 22, paper, UI.NUM)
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
	UI.text(p, "TIMING", Vector2(x0, y - 12.0), 10, Palette.mist, UI.CAPS)
	UI.text(p, "◂ FAST", Vector2(x0 + 70.0, y - 12.0), 10, Color(Palette.mist, 0.7), UI.CAPS)
	UI.text(p, "SLOW ▸", Vector2(x0 + w, y - 12.0), 10, Color(Palette.mist, 0.7), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	var bar := Rect2(x0, y, w, 16.0)
	p.draw_rect(bar, Color(0, 0, 0, 0.35))
	var ok_w: float = Player.WIN.ok / win * half
	var good_w: float = Player.WIN.good / win * half
	p.draw_rect(Rect2(cx - ok_w, y, ok_w * 2.0, 16.0), Color(1, 1, 1, 0.07))
	p.draw_rect(Rect2(cx - good_w, y, good_w * 2.0, 16.0), Color(Player.JUDGE_COL.good, 0.2))
	p.draw_rect(bar, Color(1, 1, 1, 0.12), false, 1.0)
	p.draw_line(Vector2(cx, y - 3.0), Vector2(cx, y + 19.0), Color(Palette.paper, 0.7), 1.0)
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
		p.draw_rect(Rect2(x - 1.0, y - 4.0, 2.0, 24.0), Color(col, a))
		if tk[2] != "bad" and n < 10:
			sum += tk[1]
			n += 1
	if n >= 3:  # where your recent hits average out
		var avg: float = sum / n
		var ax := cx + clampf(avg / win, -1.0, 1.0) * half
		p.draw_colored_polygon(PackedVector2Array([Vector2(ax - 5.0, y + 28.0), Vector2(ax + 5.0, y + 28.0), Vector2(ax, y + 21.0)]), Palette.paper)
		UI.text(p, "AVERAGE %+.0f MS" % (avg * 1000.0), Vector2(cx, y + 46.0), 10, Color(Palette.mist, 0.9), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)


## The song as a slim bar along the bottom edge (out of the way of the lane): coloured by notes a
## second, brighter where you have played, with the playhead. Every miss (blue) and same-hand slip
## (orange) so far is ticked just under it.
static func _ribbon(p: Player, W: float, H: float) -> void:
	var r = p.run
	var now := p.chart_now()
	var t0: float = r.span[0]
	var t1: float = r.span[1]
	var prog := clampf((now - t0) / (t1 - t0), 0.0, 1.0)
	var x0 := 24.0
	var w := W - 48.0
	var by := H - 40.0
	var bh := 12.0
	UI.text(p, "SONG", Vector2(x0, by - 8.0), 10, Palette.mist, UI.CAPS)
	var lg := x0 + 52.0
	p.draw_rect(Rect2(lg, by - 16.0, 8.0, 8.0), BAD_COL)
	UI.text(p, "MISSED", Vector2(lg + 14.0, by - 8.0), 9, Color(Palette.mist, 0.8), UI.CAPS)
	if r.alt:
		p.draw_rect(Rect2(lg + 72.0, by - 16.0, 8.0, 8.0), SLIP_COL)
		UI.text(p, "SAME HAND", Vector2(lg + 86.0, by - 8.0), 9, Color(Palette.mist, 0.8), UI.CAPS)
	var span_s: float = (t1 - t0) / r.speed
	var el := prog * span_s
	UI.text(p, "%d:%02d / %d:%02d" % [int(el) / 60, int(el) % 60, int(span_s) / 60, int(span_s) % 60], Vector2(x0 + w, by - 8.0), 10, Palette.mist, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	p.draw_rect(Rect2(x0, by, w, bh), Color(0, 0, 0, 0.45))
	var dens: PackedFloat64Array = r.density
	var cells := int(w / 3.0)
	var cw := w / cells
	if dens.size() < BINS:  # no density yet (before the core's first tick): the bar, without the colours
		p.draw_rect(Rect2(x0, by, w * prog, bh), Color(Palette.rim, 0.35))
	else:
		for b in cells:
			var u := (float(b) + 0.5) / cells * (BINS - 1)
			var i0 := int(u)
			var nps: float = lerpf(dens[i0], dens[mini(i0 + 1, BINS - 1)], u - i0)
			var played := (float(b) + 0.5) / cells <= prog
			p.draw_rect(Rect2(x0 + b * cw, by, cw + 0.6, bh), Color(Browser.density_color(nps), 0.92 if played else 0.34))
	p.draw_rect(Rect2(x0, by, w, bh), Color(1, 1, 1, 0.16), false, 1.0)
	for m in r.marks:
		var mx := x0 + clampf((m[0] - t0) / (t1 - t0), 0.0, 1.0) * w
		if m[1] == 0:
			p.draw_rect(Rect2(mx - 1.0, by + bh + 2.0, 2.0, 7.0), Color(BAD_COL, 0.95))
		else:
			p.draw_rect(Rect2(mx - 1.0, by + bh + 10.0, 2.0, 6.0), Color(SLIP_COL, 0.9))
	var px := x0 + prog * w
	p.draw_line(Vector2(px, by - 4.0), Vector2(px, by + bh + 4.0), Color(Palette.paper, 0.95), 2.0)
