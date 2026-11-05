/* B12: a step `scroll` is unchanged (and the curves leave everything else
   alone). The old tests (B8_gogo_scroll.c and the rest) still run; here:
   - step lines, in any order, give exactly their X to every note and bar
     from their position on (and 1 before the first), next to a curve
   - a chart with curves has the same times, bpm, gogo, kinds, ends and
     counts as the same chart with the scroll lines taken out: only the
     scroll differs
   - a flat curve is a step; `scroll` after a curve's end is the step's X
   - scroll decimals: the speed is the decimal's double (0.1, 1.25, 1e-6
     written as 0.000001, 1000000)
   Spec: CHART_FORMAT.md section 4 (`scroll POS X`: from POS on, speed X;
   default 1), 4b ("A step `scroll` line holds its speed until the next
   one"). */
#include "curve_test.h"

int	main(void)
{
	t_chart		chart;
	unsigned	i;

	/* steps only, written in a scrambled order, with decimals */
	cv_start("tempo 1:0 120\n");
	cv_scroll(7, 0, 0, 0, "1000000", NULL);
	cv_scroll(3, 2, 0, 0, "0.1", NULL);
	cv_scroll(5, 0, 0, 0, "1.25", NULL);
	cv_scroll(2, 0, 0, 0, "0.000001", NULL);
	cv_scroll(6, 1, 1, 2, "3", NULL);
	cv_notes();
	cv_fill(1, 8);
	TKC_ACCEPT("steps only", &chart);
	CV_CHECK("steps only", &chart, 8);
	CV_ANCHOR("before the first step line", &chart, 1, 3, 0, 0, 1.0);
	CV_ANCHOR("at the first step line", &chart, 2, 0, 0, 0, 0.000001);
	CV_ANCHOR("decimal 0.1", &chart, 3, 2, 0, 0, 0.1);
	CV_ANCHOR("decimal 1.25", &chart, 5, 0, 0, 0, 1.25);
	CV_ANCHOR("a step at a fraction", &chart, 6, 2, 0, 0, 3.0);
	CV_ANCHOR("1000000", &chart, 7, 0, 0, 0, 1000000.0);
	CV_ANCHOR_M("bar of the 0.1", &chart, 4, 0.1);
	CV_ANCHOR_M("bar of the 1.25", &chart, 5, 1.25);
	CV_ANCHOR_M("the step at 6:1+1/2 is after bar 6's start", &chart, 6, 1.25);
	CV_ANCHOR_M("bar 7", &chart, 7, 1000000.0);

	/* the same with a step before and after a curve: the curve's two ends
	   are the steps around it */
	cv_start("tempo 1:0 120\n");
	cv_scroll(2, 0, 0, 0, "2", NULL);
	cv_scroll(4, 0, 0, 0, "0.5", "linear");
	cv_scroll(6, 0, 0, 0, "1.5", NULL);
	cv_scroll(8, 0, 0, 0, "1", NULL);
	cv_notes();
	cv_fill(1, 9);
	TKC_ACCEPT("step, curve, step, step", &chart);
	CV_CHECK("step, curve, step, step", &chart, 9);
	CV_ANCHOR("the step before the curve holds up to its start", &chart,
		3, 3, 0, 0, 2.0);
	CV_ANCHOR("the curve's a", &chart, 4, 0, 0, 0, 0.5);
	CV_ANCHOR("the step after the curve holds", &chart, 7, 3, 0, 0, 1.5);
	CV_ANCHOR("the next step", &chart, 8, 0, 0, 0, 1.0);

	/* a chart with curves and the same chart without any scroll line:
	   everything but the scroll is equal, bit for bit */
	cv_start("tempo 1:0 120\ntempo 3:2 175\n");
	cv_meter(4, 6, 8);
	cv_meter(6, 4, 4);
	tja_add("gogo 2:0 - 3:0\ngogo 5:2 - 7:1\n");
	cv_scroll(2, 0, 0, 0, "2", "ease 0.42 0 0.58 1");
	cv_scroll(5, 0, 0, 0, "0.5", NULL);
	cv_scroll(6, 0, 0, 0, "1", "linear");
	cv_scroll(8, 0, 0, 0, "3", NULL);
	cv_notes();
	cv_note(1, 0, 0, 0, 'd');
	cv_note(2, 1, 0, 0, 'k');
	cv_note_s(3, 0, 0, 0, "roll to 3:2");
	cv_note_s(3, 3, 0, 0, "balloon 4 to 4:1");
	cv_note(4, 2, 0, 0, 'D');
	cv_note(5, 3, 0, 0, 'K');
	cv_note_s(6, 1, 0, 0, "ROLL to 7:0");
	cv_note(7, 2, 1, 3, 'd');
	cv_note(8, 0, 0, 0, 'd');
	TKC_SNAP("with curves", &g_snap_a);
	TKC_ACCEPT("with curves", &chart);
	CV_CHECK("with curves", &chart, 8);
	tkc_begin(NULL, NULL);
	tja_add("tempo 1:0 120\ntempo 3:2 175\nmeter 4 6/8\nmeter 6 4/4\n"
		"gogo 2:0 - 3:0\ngogo 5:2 - 7:1\n");
	cv_notes();
	cv_note(1, 0, 0, 0, 'd');
	cv_note(2, 1, 0, 0, 'k');
	tja_add("3:0 roll to 3:2\n3:3 balloon 4 to 4:1\n");
	cv_note(4, 2, 0, 0, 'D');
	cv_note(5, 3, 0, 0, 'K');
	tja_add("6:1 ROLL to 7:0\n");
	cv_note(7, 2, 1, 3, 'd');
	cv_note(8, 0, 0, 0, 'd');
	TKC_SNAP("without scroll lines", &g_snap_b);
	CHECK_U(g_snap_a.course.note_count, g_snap_b.course.note_count,
		"the same notes");
	CHECK_U(g_snap_a.course.measure_count, g_snap_b.course.measure_count,
		"the same measures");
	/* the cv_note calls above were only for the text; the table has the
	   notes twice now: the checks below do not use it */
	for (i = 0; i < g_snap_a.course.note_count; i++)
	{
		const t_chart_note	*p = &g_snap_a.notes[i];
		const t_chart_note	*q = &g_snap_b.notes[i];

		CHECK_D(p->t_s, q->t_s, "note t_s, bit for bit");
		CHECK_D(p->end_s, q->end_s, "note end_s");
		CHECK_D(p->bpm, q->bpm, "note bpm");
		CHECK_U(p->has_end, q->has_end, "note has_end");
		CHECK_U(p->kind, q->kind, "note kind");
		CHECK_U(p->count, q->count, "note count");
		CHECK_U(p->gogo, q->gogo, "note gogo");
		CHECK_U(p->measure, q->measure, "note measure");
		CHECK_D(q->scroll, 1.0, "no scroll lines: 1");
	}
	for (i = 0; i < g_snap_a.course.measure_count; i++)
	{
		CHECK_D(g_snap_a.measures[i].t_s, g_snap_b.measures[i].t_s,
			"measure t_s");
		CHECK_D(g_snap_a.measures[i].bpm, g_snap_b.measures[i].bpm,
			"measure bpm");
		CHECK_U(g_snap_a.measures[i].gogo, g_snap_b.measures[i].gogo,
			"measure gogo");
		CHECK_U(g_snap_a.measures[i].m, g_snap_b.measures[i].m, "measure m");
		CHECK_D(g_snap_b.measures[i].scroll, 1.0, "no scroll lines: 1");
	}
	CHECK_D(g_snap_a.course.end_s, g_snap_b.course.end_s, "end_s");
	CHECK_D(g_snap_a.course.bpm, g_snap_b.course.bpm, "course bpm");

	/* a chart with only step lines is also equal to the old reading of
	   them: a note's speed is the last line at or before it */
	cv_start("tempo 1:0 120\n");
	cv_scroll(2, 0, 0, 0, "2", NULL);
	cv_scroll(3, 2, 0, 0, "0.5", NULL);
	cv_scroll(5, 0, 0, 0, "1", NULL);
	cv_notes();
	cv_note(1, 3, 0, 0, 'd');
	cv_note(2, 0, 0, 0, 'd');
	cv_note(3, 1, 0, 0, 'k');
	cv_note(3, 2, 0, 0, 'd');
	cv_note(3, 3, 0, 0, 'd');
	cv_note(4, 0, 0, 0, 'k');
	cv_note(5, 0, 0, 0, 'd');
	cv_note(6, 0, 0, 0, 'd');
	TKC_ACCEPT("steps (the old test)", &chart);
	CV_CHECK("steps (the old test)", &chart, 6);
	CHECK_D(tkc_note(&chart, 2)->scroll, 2.0, "3:1");
	CHECK_D(tkc_note(&chart, 3)->scroll, 0.5, "3:2");
	CHECK_D(tkc_measure(&chart, 2)->scroll, 2.0, "bar 3 (0.5 starts mid-bar)");
	CHECK_D(tkc_measure(&chart, 3)->scroll, 0.5, "bar 4");
	return (0);
}
