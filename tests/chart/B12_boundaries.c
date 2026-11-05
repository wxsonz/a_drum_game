/* B12: where a span starts and ends, and what lies next to it.
   - a note exactly at the span's start has speed a (exactly); a note one
     192nd of a beat before it keeps the earlier line's speed
   - a note exactly at the next `scroll` line has that line's speed
     ("at B itself the next line rules"), whether that line is a step or
     itself eased (the speed at its own start is its X)
   - a step `scroll` after an eased one; two eased spans in a row; ramps up
     and down; a span of one 192nd of a beat; a span with a == b
   - a roll or a balloon starting inside a span has its start's speed (it
     may end after the span's end), also exactly at A and at B
   - eased lines written in any order in the file; notes after the last line
   - a barline gets the speed at its bar's start (measures)
   Spec: CHART_FORMAT.md section 4b ("A note gets the speed at its
   position (a roll or balloon: at its start). A bar's barline gets the
   speed at the bar's start. At B itself the next line rules."). */
#include "curve_test.h"

static void	lines(int shuffled)
{
	if (shuffled)
	{
		cv_scroll(20, 0, 0, 0, "0.2", NULL);
		cv_scroll(14, 0, 0, 0, "0.25", "ease 0 1 0 1");
		cv_scroll(5, 0, 0, 0, "0.5", "ease 0.42 0 0.58 1");
		cv_scroll(18, 0, 0, 0, "3", "linear");
		cv_scroll(3, 0, 0, 0, "2", NULL);
		cv_scroll(12, 0, 0, 0, "1", "linear");
		cv_scroll(16, 0, 0, 0, "1.5", NULL);
		cv_scroll(9, 0, 0, 0, "4", NULL);
		return ;
	}
	cv_scroll(3, 0, 0, 0, "2", NULL);
	cv_scroll(5, 0, 0, 0, "0.5", "ease 0.42 0 0.58 1");
	cv_scroll(9, 0, 0, 0, "4", NULL);
	cv_scroll(12, 0, 0, 0, "1", "linear");
	cv_scroll(14, 0, 0, 0, "0.25", "ease 0 1 0 1");
	cv_scroll(16, 0, 0, 0, "1.5", NULL);
	cv_scroll(18, 0, 0, 0, "3", "linear");
	cv_scroll(20, 0, 0, 0, "0.2", NULL);
}

static void	chain_notes(void)
{
	unsigned	bar;

	/* a note on every bar start, on beat 2, and a third into beat 1 */
	for (bar = 1; bar <= 21; bar++)
	{
		cv_note(bar, 0, 0, 0, 'd');
		cv_note(bar, 2, 0, 0, 'k');
		cv_note(bar, 1, 1, 3, 'd');
	}
	/* and next to the lines: one 192nd before and after */
	cv_note(2, 3, 0, 0, 'd');
	cv_note(4, 3, 191, 192, 'd');
	cv_note(5, 0, 1, 192, 'd');
	cv_note(8, 3, 191, 192, 'd');
	cv_note(9, 0, 1, 192, 'd');
	cv_note(11, 3, 0, 0, 'd');
	cv_note(14, 0, 1, 192, 'd');
	cv_note(17, 3, 0, 0, 'd');
}

static void	check_chain(const char *what, const t_chart *chart)
{
	CV_CHECK(what, chart, 22);
	/* before everything, then the step line's own position */
	CV_ANCHOR(what, chart, 1, 0, 0, 0, 1.0);
	CV_ANCHOR(what, chart, 2, 3, 0, 0, 1.0);
	CV_ANCHOR(what, chart, 3, 0, 0, 0, 2.0);
	/* one 192nd before A: the step line's speed; at A: a */
	CV_ANCHOR(what, chart, 4, 3, 191, 192, 2.0);
	CV_ANCHOR(what, chart, 5, 0, 0, 0, 0.5);
	/* B is a step line: its speed, one after and the bar's */
	CV_ANCHOR(what, chart, 9, 0, 0, 0, 4.0);
	CV_ANCHOR(what, chart, 9, 0, 1, 192, 4.0);
	CV_ANCHOR(what, chart, 11, 3, 0, 0, 4.0);
	/* a step then an eased line: at its start a */
	CV_ANCHOR(what, chart, 12, 0, 0, 0, 1.0);
	/* B is itself eased: its own X at its start */
	CV_ANCHOR(what, chart, 14, 0, 0, 0, 0.25);
	/* a step after the second eased span */
	CV_ANCHOR(what, chart, 16, 0, 0, 0, 1.5);
	CV_ANCHOR(what, chart, 17, 3, 0, 0, 1.5);
	CV_ANCHOR(what, chart, 18, 0, 0, 0, 3.0);
	CV_ANCHOR(what, chart, 20, 0, 0, 0, 0.2);
	CV_ANCHOR(what, chart, 21, 2, 0, 0, 0.2);
	CV_ANCHOR_M(what, chart, 5, 0.5);
	CV_ANCHOR_M(what, chart, 9, 4.0);
	CV_ANCHOR_M(what, chart, 12, 1.0);
	CV_ANCHOR_M(what, chart, 14, 0.25);
	CV_ANCHOR_M(what, chart, 16, 1.5);
	CV_ANCHOR_M(what, chart, 18, 3.0);
	CV_ANCHOR_M(what, chart, 20, 0.2);
	CV_ANCHOR_M(what, chart, 22, 0.2);
}

static void	roll_end(const char *what, const t_chart *c, unsigned bar,
				unsigned beat, uint8_t kind, unsigned eb, unsigned ebeat,
				unsigned count)
{
	const t_chart_note	*n = tkc_note(c, cv_idx(bar, beat, 0, 0));

	CHECK_U(n->kind, kind, what);
	CHECK_U(n->has_end, 1, what);
	near_at(__FILE__, __LINE__, what, n->end_s, ref_time(eb, ebeat, 0, 0),
		TKC_TOL);
	near_at(__FILE__, __LINE__, what, n->t_s, ref_time(bar, beat, 0, 0),
		TKC_TOL);
	CHECK_U(n->count, count, what);
}

int	main(void)
{
	t_chart		chart;
	unsigned	i;

	/* the chain: step 2, eased 0.5 (in-out), step 4, linear 1, eased 0.25
	   (0 1 0 1), step 1.5, linear 3, step 0.2; with `end 22` */
	cv_start("tempo 1:0 120\nend 22\n");
	lines(0);
	cv_notes();
	chain_notes();
	TKC_SNAP("the chain", &g_snap_a);
	TKC_ACCEPT("the chain", &chart);
	check_chain("the chain", &chart);

	/* the same lines written in another order in the file: same speeds */
	cv_start("tempo 1:0 120\nend 22\n");
	lines(1);
	cv_notes();
	chain_notes();
	TKC_SNAP("the chain, lines shuffled", &g_snap_b);
	TKC_ACCEPT("the chain, lines shuffled", &chart);
	check_chain("the chain, lines shuffled", &chart);
	CV_SAME_SCROLL("lines in another order", &g_snap_a, &g_snap_b);

	/* rolls and balloons: the speed at their start, even when they end
	   after B (tempo 120, a quarter note is 0.5 s) */
	ref_reset();
	ref_tempo(1, 0, 0, 0, 120);
	cv_start("tempo 1:0 120\n");
	cv_scroll(2, 0, 0, 0, "1", "linear");
	cv_scroll(6, 0, 0, 0, "3", NULL);
	cv_notes();
	cv_note_s(2, 0, 0, 0, "roll to 2:2");
	cv_note_s(2, 3, 0, 0, "balloon 5 to 3:1");
	cv_note_s(3, 2, 0, 0, "ROLL to 4:1");
	cv_note(4, 2, 0, 0, 'd');
	cv_note(4, 3, 0, 0, 'D');
	cv_note(5, 0, 0, 0, 'K');
	cv_note_s(5, 2, 0, 0, "roll to 7:2");
	cv_note(7, 2, 0, 0, 'd');
	cv_note_s(8, 0, 0, 0, "balloon 3 to 8:2");
	cv_note(8, 3, 0, 0, 'k');
	TKC_ACCEPT("rolls and balloons in a span", &chart);
	CV_CHECK("rolls and balloons in a span", &chart, 8);
	CV_ANCHOR("a roll at A", &chart, 2, 0, 0, 0, 1.0);
	CV_ANCHOR("a roll that ends after B: its start's", &chart, 5, 2, 0, 0,
		cv_speed(5, 2, 0, 0));
	CV_ANCHOR("a note exactly at that roll's end, after B", &chart, 7, 2, 0, 0,
		3.0);
	CHECK(tkc_note(&chart, cv_idx(5, 2, 0, 0))->scroll < 3.0,
		"the roll from 5:2 starts inside the span, below b");
	CHECK(tkc_note(&chart, cv_idx(5, 2, 0, 0))->scroll > 1.0,
		"and above a");
	roll_end("roll 2:0", &chart, 2, 0, CHART_ROLL, 2, 2, 0);
	roll_end("balloon 2:3", &chart, 2, 3, CHART_BALLOON, 3, 1, 5);
	roll_end("big roll 3:2", &chart, 3, 2, CHART_ROLL_BIG, 4, 1, 0);
	roll_end("roll 5:2", &chart, 5, 2, CHART_ROLL, 7, 2, 0);
	roll_end("balloon 8:0", &chart, 8, 0, CHART_BALLOON, 8, 2, 3);

	/* a roll that ends exactly at B, a big roll that starts exactly at B,
	   a balloon after it */
	cv_start("tempo 1:0 120\n");
	cv_scroll(2, 0, 0, 0, "1", "ease 0.42 0 0.58 1");
	cv_scroll(6, 0, 0, 0, "3", NULL);
	cv_notes();
	cv_note_s(5, 2, 0, 0, "roll to 6:0");
	cv_note_s(6, 0, 0, 0, "ROLL to 6:2");
	cv_note_s(6, 3, 0, 0, "balloon 4 to 7:0");
	TKC_ACCEPT("rolls at B", &chart);
	CV_CHECK("rolls at B", &chart, 7);
	CV_ANCHOR("a big roll starting at B", &chart, 6, 0, 0, 0, 3.0);
	roll_end("roll 5:2 to B", &chart, 5, 2, CHART_ROLL, 6, 0, 0);

	/* a span of one 192nd of a beat: a at its start, b at its end */
	cv_start("tempo 1:0 120\n");
	cv_scroll(3, 0, 0, 0, "1", "linear");
	cv_scroll(3, 0, 1, 192, "2", NULL);
	cv_notes();
	cv_note(2, 3, 0, 0, 'd');
	cv_note(3, 0, 0, 0, 'd');
	cv_note(3, 0, 1, 192, 'k');
	cv_note(3, 0, 1, 96, 'k');
	cv_note(3, 1, 0, 0, 'd');
	TKC_ACCEPT("a very short span", &chart);
	CV_CHECK("a very short span", &chart, 3);
	CV_ANCHOR("start", &chart, 3, 0, 0, 0, 1.0);
	CV_ANCHOR("end", &chart, 3, 0, 1, 192, 2.0);
	CV_ANCHOR("after", &chart, 3, 0, 1, 96, 2.0);

	/* a == b: a flat span is that speed exactly, whatever the curve */
	{
		static const char *const	cv[] = {"linear", "ease 0.42 0 0.58 1",
			"ease 0 1 0 1", "ease 1 0 1 0", "ease 0.1 0.9 0.9 0.1"};
		unsigned					k;

		for (k = 0; k < COUNT(cv); k++)
		{
			cv_start("tempo 1:0 120\n");
			cv_scroll(2, 0, 0, 0, "1.7", cv[k]);
			cv_scroll(6, 0, 0, 0, "1.7", NULL);
			cv_notes();
			cv_fill(1, 7);
			TKC_ACCEPT(cv[k], &chart);
			CV_CHECK(cv[k], &chart, 7);
			for (i = 0; i < g_cvn_n; i++)
				if (g_cvn[i].at.bar >= 2)
					CHECK_D(tkc_note(&chart, i)->scroll, 1.7,
						"a flat span keeps its speed");
			for (i = 1; i < 7; i++)
				CHECK_D(tkc_measure(&chart, i)->scroll, 1.7,
					"a flat span: the measures too");
		}
	}

	/* notes after the last line keep its speed, however far: a step line
	   at the end of a long chart */
	cv_start("tempo 1:0 120\n");
	cv_scroll(2, 0, 0, 0, "0.5", "linear");
	cv_scroll(3, 0, 0, 0, "2.5", NULL);
	cv_notes();
	cv_fill(1, 40);
	TKC_ACCEPT("long after the last line", &chart);
	CV_CHECK("long after the last line", &chart, 40);
	CV_ANCHOR("far after", &chart, 40, 3, 0, 0, 2.5);
	return (0);
}
