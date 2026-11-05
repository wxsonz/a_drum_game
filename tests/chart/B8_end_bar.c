/* B8 + B9 (CHART_FORMAT.md section 4, `end BAR`): "the chart's last bar
   (optional): bars run from 1 to BAR, or to the last bar holding a note if
   that is later ... At most one." CONTRACT B8: measures for bars 1 .. the
   last bar holding a note's start or a roll's or balloon's end, or the
   `end BAR` line's bar when that is later (bar 1 only with no notes and no
   `end`); end_s is the time after the last measure. Also: the pair with a
   TJA that keeps empty outro bars, and the refusals at the line. */
#include "block_test.h"

static void	ref_120(void)
{
	ref_reset();
	ref_tempo(1, 0, 0, 0, 120);
}

/* the measures and end_s a chart must have when its last bar is `bars` */
static void	bars_are(const t_chart *c, unsigned bars, const char *what)
{
	unsigned	i;
	char		w[96];

	snprintf(w, sizeof w, "%.60s: measure_count", what);
	CHECK_U(tkc_course(c)->measure_count, bars, w);
	for (i = 0; i < bars; i++)
	{
		snprintf(w, sizeof w, "%.60s: measure %u", what, i + 1);
		CHECK_U(tkc_measure(c, i)->m, i + 1, w);
		CHECK_NEAR(tkc_measure(c, i)->t_s, ref_time(i + 1, 0, 0, 0), w);
	}
	snprintf(w, sizeof w, "%.60s: end_s", what);
	CHECK_NEAR(tkc_course(c)->end_s, ref_time(bars + 1, 0, 0, 0), w);
}

int	main(void)
{
	t_chart	chart;

	ref_120();
	/* before, at and after the last note's bar (a note in bar 3) */
	tkc_make(TKC_T120 "notes\n3:0 d\n");
	TKC_ACCEPT("no end line", &chart);
	bars_are(&chart, 3, "no end");
	tkc_make(TKC_T120 "end 1\nnotes\n3:0 d\n");
	TKC_ACCEPT("end before the last note", &chart);
	bars_are(&chart, 3, "end 1, note in bar 3");
	tkc_make(TKC_T120 "end 2\nnotes\n3:0 d\n");
	TKC_ACCEPT("end 2", &chart);
	bars_are(&chart, 3, "end 2, note in bar 3");
	tkc_make(TKC_T120 "end 3\nnotes\n3:0 d\n");
	TKC_ACCEPT("end at the last note", &chart);
	bars_are(&chart, 3, "end 3, note in bar 3");
	tkc_make(TKC_T120 "end 4\nnotes\n3:0 d\n");
	TKC_ACCEPT("end one after", &chart);
	bars_are(&chart, 4, "end 4, note in bar 3");
	tkc_make(TKC_T120 "end 8\nnotes\n3:0 d\n");
	TKC_ACCEPT("end well after", &chart);
	bars_are(&chart, 8, "end 8, note in bar 3");
	CHECK_U(tkc_course(&chart)->note_count, 1, "the note is still the only one");
	CHECK_NOTE(&chart, 0, CHART_DON, ref_time(3, 0, 0, 0), 3);

	/* no notes at all: bar 1 alone, or the end's bar */
	tkc_make(TKC_T120 "notes\n");
	TKC_ACCEPT("no notes, no end", &chart);
	bars_are(&chart, 1, "no notes");
	tkc_make(TKC_T120 "end 1\nnotes\n");
	TKC_ACCEPT("no notes, end 1", &chart);
	bars_are(&chart, 1, "no notes, end 1");
	tkc_make(TKC_T120 "end 5\nnotes\n");
	TKC_ACCEPT("no notes, end 5", &chart);
	bars_are(&chart, 5, "no notes, end 5");
	CHECK_U(tkc_course(&chart)->note_count, 0, "no notes");

	/* a roll's or balloon's end counts as before: the later of the two */
	tkc_make(TKC_T120 "end 4\nnotes\n1:0 roll to 5:1\n");
	TKC_ACCEPT("end before a roll's end", &chart);
	bars_are(&chart, 5, "roll to bar 5, end 4");
	tkc_make(TKC_T120 "end 6\nnotes\n1:0 balloon 3 to 5:1\n");
	TKC_ACCEPT("end after a balloon's end", &chart);
	bars_are(&chart, 6, "balloon to bar 5, end 6");

	/* the end line anywhere before `notes`, among timing lines, after
	   uses; comments; CRLF */
	tkc_make("end 6 # the outro\ntempo 1:0 120\nnotes\n1:0 d\n");
	TKC_SNAP("first", &g_snap_a);
	tkc_make("tempo 1:0 120\npattern A 1/2 d\nuse A 1:0\nsection a 1-2\n   end   6\nnotes\n");
	TKC_SNAP("last", &g_snap_b);
	SNAP_SAME("end 6 first or last", &g_snap_a, &g_snap_b);
	CHECK_U(g_snap_a.course.measure_count, 6, "6 bars");
	blk_to_crlf();
	TKC_SNAP("CRLF", &g_snap_b);
	SNAP_SAME("end 6 with CRLF", &g_snap_a, &g_snap_b);

	/* the outro bars carry the timing: tempo 3:0 90, meter 4 3/4, scroll
	   and gogo; end 6 */
	ref_reset();
	ref_tempo(1, 0, 0, 0, 120);
	ref_tempo(3, 0, 0, 0, 90);
	ref_meter(4, 3, 4);
	tkc_make("tempo 1:0 120\ntempo 3:0 90\nmeter 4 3/4\nscroll 5:0 2\ngogo 5:0 - 7:0\n"
		"end 6\nnotes\n1:0 d\n");
	TKC_ACCEPT("outro with timing", &chart);
	bars_are(&chart, 6, "outro with tempo and meter");
	CHECK_NEAR(tkc_measure(&chart, 1)->bpm, 120, "bar 2 tempo");
	CHECK_NEAR(tkc_measure(&chart, 2)->bpm, 90, "bar 3 tempo");
	CHECK_NEAR(tkc_measure(&chart, 5)->bpm, 90, "bar 6 tempo");
	CHECK_NEAR(tkc_measure(&chart, 3)->scroll, 1, "bar 4 scroll");
	CHECK_NEAR(tkc_measure(&chart, 4)->scroll, 2, "bar 5 scroll");
	CHECK_NEAR(tkc_measure(&chart, 5)->scroll, 2, "bar 6 scroll");
	CHECK_U(tkc_measure(&chart, 3)->gogo, 0, "bar 4 gogo");
	CHECK_U(tkc_measure(&chart, 4)->gogo, 1, "bar 5 gogo");
	CHECK_U(tkc_measure(&chart, 5)->gogo, 1, "bar 6 gogo");

	/* B10-style: a TJA that keeps empty outro bars is the same chart as a
	   .tkc with `end` (CHART_FORMAT.md section 8). TJA: a note in bar 1,
	   five more empty bars; 120 BPM */
	tja_reset();
	tja_add("BPM:120\nOFFSET:0\nCOURSE:Oni\nLEVEL:7\n#START\n1000,\n,\n,\n,\n,\n,\n#END\n");
	{
		t_core_error	err;

		if (!run_text(&chart, &err))
			fail_fmt(__FILE__, __LINE__, "the TJA with empty bars", err.text, "accepted");
		snap_take(&g_snap_a, &chart);
	}
	CHECK_U(g_snap_a.course.measure_count, 6, "TEST BUG: the TJA keeps 6 bars");
	ref_120();
	tkc_make("tempo 1:0 120\nend 6\nnotes\n1:0 d\n");
	TKC_SNAP(".tkc with end 6", &g_snap_b);
	SNAP_SAME("end 6 against a TJA with empty bars", &g_snap_b, &g_snap_a);
	/* and without `end` the .tkc loses them: 1 bar, as the card says */
	tkc_make("tempo 1:0 120\nnotes\n1:0 d\n");
	TKC_SNAP(".tkc without end", &g_snap_b);
	CHECK_U(g_snap_b.course.measure_count, 1, "no end: one bar");

	/* the cap: bar 1023 is the last, 1024 is over */
	tkc_make(TKC_T120 "end 1023\nnotes\n1:0 d\n");
	TKC_ACCEPT("end 1023", &chart);
	CHECK_U(tkc_course(&chart)->measure_count, 1023, "1023 bars");
	tkc_make(TKC_T120 "end 1024\nnotes\n1:0 d\n");
	BLK_OVER("end 1024", "course 'Oni' has more than ");

	/* at most one; the line named is the second */
	TKC_REFUSE_BODY("end twice", TKC_T120 "end 5\nend 5 # @@\nnotes\n");
	TKC_REFUSE_BODY("end twice, other bars", TKC_T120 "end 5\nend 3 # @@\nnotes\n");
	TKC_REFUSE_BODY("end twice, apart", TKC_T120 "end 5\ntempo 2:0 90\nsection a 1-2\nend 9 # @@\nnotes\n");

	/* bad forms, at their line */
	TKC_REFUSE_BODY("end 0", TKC_T120 "end 0 # @@\nnotes\n");
	TKC_REFUSE_BODY("end -1", TKC_T120 "end -1 # @@\nnotes\n");
	TKC_REFUSE_BODY("end +3", TKC_T120 "end +3 # @@\nnotes\n");
	TKC_REFUSE_BODY("end 1.5", TKC_T120 "end 1.5 # @@\nnotes\n");
	TKC_REFUSE_BODY("end exponent", TKC_T120 "end 1e1 # @@\nnotes\n");
	TKC_REFUSE_BODY("end a position", TKC_T120 "end 3:0 # @@\nnotes\n");
	TKC_REFUSE_BODY("end a fraction", TKC_T120 "end 3/4 # @@\nnotes\n");
	TKC_REFUSE_BODY("end a word", TKC_T120 "end a # @@\nnotes\n");
	TKC_REFUSE_BODY("end two bars", TKC_T120 "end 3 4 # @@\nnotes\n");
	TKC_REFUSE_BODY("end with a word after", TKC_T120 "end 3 x # @@\nnotes\n");
	TKC_REFUSE_BODY("end with a comma", TKC_T120 "end 3, # @@\nnotes\n");
	TKC_REFUSE_BODY("end past 32 bits", TKC_T120 "end 4294967296 # @@\nnotes\n");
	TKC_REFUSE_BODY("end alone, no block", TKC_T120 "end # @@\nnotes\n");
	/* after `notes` only note lines may follow */
	TKC_REFUSE_BODY("end after notes", TKC_T120 "notes\n1:0 d\nend 5 # @@\n");
	TKC_REFUSE_BODY("end right after the notes line", TKC_T120 "notes\nend 5 # @@\n1:0 d\n");
	/* a timing line does not go into a block */
	TKC_REFUSE_BODY("end BAR inside a block", TKC_T120 "pattern P\n0 d\nend 5 # @@\nend\nnotes\n");

	/* `end` alone still closes a block; `end BAR` after it is the line */
	tkc_make(TKC_T120 "pattern P\n0 d\nend\nend 4\nuse P 1:0\nnotes\n");
	TKC_ACCEPT("a block, then end 4", &chart);
	bars_are(&chart, 4, "a block, then end 4");
	tkc_make(TKC_T120 "end 4\npattern P\n0 d\nend\nuse P 1:0\nnotes\n");
	TKC_ACCEPT("end 4, then a block", &chart);
	bars_are(&chart, 4, "end 4, then a block");
	return (0);
}
