extends SceneTree
## History: saving runs (and reading them back), the numbers drawn from a record, and which runs
## count as "the same conditions" for a best score. Uses its own file, never the real history.
##   godot --headless --path . --audio-driver Dummy --script res://tests/history_test.gd

var _fails := 0


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_fails += 1


func _run(t: float, score: int, extra := {}) -> Dictionary:
	var r := {"t": t, "dir": "Song", "course": "Oni", "level": "7", "speed": 1.0, "from": 1, "to": 0, "partial": false,
		"forfeit": false, "cleared": true, "good": 80, "ok": 15, "bad": 5, "total": 100, "score": score, "gauge": 90.0,
		"max_combo": 40, "slips": 5, "checked": 90, "hits": 95, "mean_ms": 3.0, "sd_ms": 12.0, "offset_ms": 0}
	r.merge(extra, true)
	return r


func _init() -> void:
	History.file = "user://history_test.jsonl"
	DirAccess.remove_absolute(History.file)
	History._loaded = false
	_check(History.all().is_empty(), "no file: no runs")

	_check(History.record(_run(100.0, 800000)), "a normal run is saved")
	_check(not History.record(_run(101.0, 0, {"good": 2, "ok": 1, "bad": 3})), "a run that ended after 6 notes is not")
	_check(History.record(_run(102.0, 900000)), "a second run is saved")
	History._loaded = false  # as after a restart: read it back from disk
	_check(History.all().size() == 2, "both runs come back from the file (%d)" % History.all().size())
	_check(int(History.all()[1].score) == 900000, "in order, oldest first")

	var r := _run(0.0, 0)
	_check(is_equal_approx(History.accuracy(r), 80.0), "accuracy = GOOD / notes")
	_check(is_equal_approx(History.hit_rate(r), 95.0), "hit rate = (GOOD + OK) / notes")
	_check(is_equal_approx(History.alternation(r), 100.0 * 85 / 90), "alternation = checked notes without a slip")
	_check(is_nan(History.alternation(_run(0.0, 0, {"checked": 0}))), "no checked notes: no alternation number")
	_check(is_equal_approx(History.streak(r), 40.0), "combo as a % of the notes")
	_check(is_equal_approx(History.spread(r), 12.0) and is_equal_approx(History.bias(r), 3.0), "timing spread and bias")
	_check(is_nan(History.spread(_run(0.0, 0, {"hits": 4}))), "too few timed hits: no timing numbers")

	_check(History.best_before(_run(200.0, 0)) == 900000, "best before a later run = highest score so far")
	_check(History.best_before(_run(101.0, 0)) == 800000, "...only counting earlier runs")
	_check(History.best_before(_run(200.0, 0, {"course": "Ura"})) == -1, "another course: nothing to compare")
	_check(History.best_before(_run(200.0, 0, {"speed": 0.8})) == -1, "another speed: nothing to compare")
	_check(History.best_before(_run(200.0, 0, {"from": 5, "to": 9})) == -1, "another range: nothing to compare")
	_check(History.best_before(_run(200.0, 0, {"forfeit": true})) == -1, "a run left early is not compared")

	# where in the song: 20 measures, bucketed by 10 (two measures each)
	_check(History.bucket_of(1, 20, 10) == 0 and History.bucket_of(2, 20, 10) == 0 and History.bucket_of(3, 20, 10) == 1
		and History.bucket_of(20, 20, 10) == 9, "measures land in equal shares of the song")
	var rs: Array = []
	for i in 8:  # measures 7-8 go badly in the first 4 runs, and well in the last 4; 15 is a steady small problem
		var bm := {}
		for m in range(1, 21):
			var bad := 0
			if (m == 7 or m == 8) and i < 4:
				bad = 3
			if m == 15 and i % 2 == 0:
				bad = 1
			bm[str(m)] = [4 - bad, 0, bad, 0]
		rs.append(_run(300.0 + i, 800000, {"m_total": 20, "bm": bm}))
	rs.append(_run(400.0, 1, {"m_total": 0}))  # an old run, no measure data: ignored
	var c := History.cells(rs[0], 10)
	_check(c.size() == 40 and c[3 * 4 + History.BAD] == 6, "cells: a bucket adds its measures (6 BAD in measures 7-8)")
	var sp := History.spots(rs, 10)
	_check(sp.used == 8, "runs without measure data are left out (%d used)" % sp.used)
	_check(History.notes_in(sp.cells, 0) == 8 * 8 and sp.runs[0] == 8, "notes and runs per bucket")
	var w := History.worst(rs, 10, 0, 5)
	_check(w.size() == 2, "two problem passages found (%d)" % w.size())
	_check(w.size() > 1 and w[0].rate > w[1].rate, "worst first")
	_check(w.size() > 0 and w[0].b0 == 3 and w[0].events == 24, "...measures 7-8: 24 BAD in 64 notes")
	_check(w.size() > 0 and w[0].trend < -0.3, "...and it is improving (newer runs are better)")
	_check(w.size() > 1 and w[1].b0 == 7 and absf(w[1].trend) < maxf(0.05, 2.0 * w[1].trend_se), "measure 15 is steady")
	_check(w.size() > 0 and absf(w[0].trend) > 2.0 * w[0].trend_se, "...and the improvement is bigger than chance")
	var few := History.worst(rs.slice(0, 3), 10, 0, 5)
	_check(few.size() > 0 and is_nan(few[0].trend), "too few runs: no trend")

	# key layouts: each has its own scores
	_check(History.layout_of(_run(0.0, 0)) == "kddk", "a run from before layouts counts as kddk")
	_check(History.best_before(_run(200.0, 0, {"layout": "kkdd"})) == -1, "kkdd has no best yet: kddk runs don't count")
	_check(History.is_alternating("kddk") and History.is_alternating("dkdk") and History.is_alternating("dkkd") and History.is_alternating("kdkd"), "both colours on each hand: alternating")
	_check(not History.is_alternating("kkdd") and not History.is_alternating("ddkk"), "one colour per hand: not")
	_check(History.log_row(_run(100.0, 1, {"layout": "kkdd", "level": "7"})).contains("kkdd"), "the log row names a layout other than the default")
	_check(not History.log_row(_run(100.0, 1, {"level": "7"})).contains("kddk"), "...and stays as it was for kddk")
	# lamps and a chart's summary
	_check(History.lamp_of(_run(0.0, 0, {"bad": 0, "ok": 0})) == History.LAMP_PERFECT, "no OK, no BAD: all good")
	_check(History.lamp_of(_run(0.0, 0, {"bad": 0})) == History.LAMP_FULL_COMBO, "no BAD: full combo")
	_check(History.lamp_of(_run(0.0, 0)) == History.LAMP_CLEARED, "cleared")
	_check(History.lamp_of(_run(0.0, 0, {"cleared": false})) == History.LAMP_FAILED, "not cleared")
	History._loaded = false
	DirAccess.remove_absolute(History.file)
	var v0 := History.version
	History.record(_run(1.0, 700000, {"cleared": false}))
	History.record(_run(2.0, 850000, {"bad": 0}))
	History.record(_run(3.0, 999999, {"partial": true, "bad": 0, "ok": 0}))
	History.record(_run(4.0, 100, {"forfeit": true, "dir": "Other"}))
	_check(History.version == v0 + 4, "every saved run bumps the version")
	History.record(_run(5.0, 500000, {"layout": "kkdd", "bad": 0, "ok": 0}))
	_check(not History.chart_stats().has("x") and int(History.chart_stats()["Song|Oni"].best) == 850000, "a kkdd run doesn't touch kddk's best")
	_check(int(History.chart_stats("kkdd")["Song|Oni"].best) == 500000 and History.chart_stats("kkdd")["Song|Oni"].lamp == History.LAMP_PERFECT, "kkdd has its own best and lamp")
	_check(History.layouts_used("ddkk") == ["kkdd", "ddkk"] or History.layouts_used("ddkk").has("kkdd"), "layouts with runs are listed")
	var cs := History.chart_stats()
	var st: Dictionary = cs["Song|Oni"]
	_check(st.runs == 3 and st.lamp == History.LAMP_FULL_COMBO, "lamp comes from whole-song runs only (a partial all-good run doesn't count)")
	_check(st.best == 850000 and is_equal_approx(st.acc, 100.0 * 80 / 95), "best score and accuracy over whole-song runs")
	_check(st.recent.size() == 2, "the sparkline uses those runs too")
	_check(cs["Other|Oni"].lamp == History.LAMP_PRACTICED and cs["Other|Oni"].best == 0, "a chart only left early is just practiced")

	DirAccess.remove_absolute(History.file)
	print("FAILED %d" % _fails if _fails else "all passed")
	quit(1 if _fails else 0)
