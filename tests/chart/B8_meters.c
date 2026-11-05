/* B8: meters. `meter BAR NUM/DEN` from bar BAR on; a beat is one 1/DEN note
   and lasts (4 / DEN) * 60 / BPM seconds (BPM counts quarter notes). 6/8
   is six eighth-note beats, three quarter notes long. Measures (one per
   bar) start where the bars before them end.
   Spec: CHART_FORMAT.md section 4 (meter, a beat). */
#include "tkc_test.h"

static void	one(const char *what, const char *meter, unsigned num,
				unsigned den, double bar_s)
{
	t_chart		chart;
	char		line[64];
	unsigned	last = num - 1;

	/* 120 BPM. Notes on beat 0, the last beat, and bar 2's first beat */
	snprintf(line, sizeof line, "meter 1 %s\n", meter);
	tkc_make(TKC_T120);
	tja_add(line);
	tja_add("notes\n");
	tja_add("1:0 d\n");
	snprintf(line, sizeof line, "1:%u k\n", last);
	tja_add(line);
	tja_add("2:0 d\n");
	TKC_ACCEPT(what, &chart);
	CHECK_U(tkc_course(&chart)->note_count, 3, what);
	CHECK_D(tkc_note(&chart, 0)->t_s, 0.0, what);
	CHECK_NEAR(tkc_note(&chart, 1)->t_s,
		(double)last * (4.0 / (double)den) * 0.5, what);
	CHECK_NEAR(tkc_note(&chart, 2)->t_s, bar_s, what);
	CHECK_U(tkc_course(&chart)->measure_count, 2, what);
	CHECK_NEAR(tkc_measure(&chart, 1)->t_s, bar_s, what);
	CHECK_U(tkc_measure(&chart, 1)->m, 2, what);
	CHECK_U(tkc_note(&chart, 2)->measure, 2, what);
}

int	main(void)
{
	t_chart	chart;

	/* 120 BPM: a quarter is 0.5 s */
	one("6/8", "6/8", 6, 8, 1.5);
	one("7/8", "7/8", 7, 8, 1.75);
	one("3/4", "3/4", 3, 4, 1.5);
	one("4/4", "4/4", 4, 4, 2.0);
	one("5/4", "5/4", 5, 4, 2.5);
	one("2/2", "2/2", 2, 2, 2.0);
	one("12/8", "12/8", 12, 8, 3.0);
	one("5/16", "5/16", 5, 16, 0.625);

	/* the 6/8 beat is an eighth: beat 3 of a 6/8 bar at 120 BPM is 0.75 s */
	tkc_make(TKC_T120 "meter 1 6/8\nnotes\n1:3 d\n1:5 d\n");
	TKC_ACCEPT("6/8 beats", &chart);
	CHECK_NEAR(tkc_note(&chart, 0)->t_s, 0.75, "6/8 beat 3");
	CHECK_NEAR(tkc_note(&chart, 1)->t_s, 1.25, "6/8 beat 5");

	/* meters change along the chart; every position is worked out through
	   the bars before it. Beats that exist only in that meter are accepted:
	   bar 2 has beat 5 (6/8), bar 6 has beat 6 (7/8) */
	ref_reset();
	ref_tempo(1, 0, 0, 0, 120);
	ref_meter(2, 6, 8);
	ref_meter(4, 3, 4);
	ref_meter(6, 7, 8);
	ref_meter(7, 4, 4);
	tkc_make(TKC_T120 "meter 2 6/8\nmeter 4 3/4\nmeter 6 7/8\nmeter 7 4/4\nnotes\n"
		"1:3 d\n2:0 d\n2:5 k\n3:2+1/2 d\n4:2 d\n5:0 k\n6:6 D\n7:3+1/4 K\n8:0 d\n");
	TKC_ACCEPT("meter changes", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 9, "note_count");
	CHECK_NOTE(&chart, 0, CHART_DON, ref_time(1, 3, 0, 0), 1);
	CHECK_NOTE(&chart, 1, CHART_DON, ref_time(2, 0, 0, 0), 2);
	CHECK_NOTE(&chart, 2, CHART_KA, ref_time(2, 5, 0, 0), 2);
	CHECK_NOTE(&chart, 3, CHART_DON, ref_time(3, 2, 1, 2), 3);
	CHECK_NOTE(&chart, 4, CHART_DON, ref_time(4, 2, 0, 0), 4);
	CHECK_NOTE(&chart, 5, CHART_KA, ref_time(5, 0, 0, 0), 5);
	CHECK_NOTE(&chart, 6, CHART_DON_BIG, ref_time(6, 6, 0, 0), 6);
	CHECK_NOTE(&chart, 7, CHART_KA_BIG, ref_time(7, 3, 1, 4), 7);
	CHECK_NOTE(&chart, 8, CHART_DON, ref_time(8, 0, 0, 0), 8);
	/* bar starts: 0, 2, 3.5, 5, 6.5, 8, 9.75, 11.75 */
	CHECK_U(tkc_course(&chart)->measure_count, 8, "measure_count");
	CHECK_NEAR(tkc_measure(&chart, 1)->t_s, 2.0, "bar 2 starts");
	CHECK_NEAR(tkc_measure(&chart, 2)->t_s, 3.5, "bar 3 starts (6/8 is 1.5 s)");
	CHECK_NEAR(tkc_measure(&chart, 3)->t_s, 5.0, "bar 4 starts");
	CHECK_NEAR(tkc_measure(&chart, 4)->t_s, 6.5, "bar 5 starts (3/4 is 1.5 s)");
	CHECK_NEAR(tkc_measure(&chart, 5)->t_s, 8.0, "bar 6 starts");
	CHECK_NEAR(tkc_measure(&chart, 6)->t_s, 9.75, "bar 7 starts (7/8 is 1.75 s)");
	CHECK_NEAR(tkc_measure(&chart, 7)->t_s, 11.75, "bar 8 starts");

	/* the default meter is 4/4: bar 3 here, with no meter line before it */
	tkc_make(TKC_T120 "meter 3 6/8\nnotes\n2:3 d\n3:5 k\n4:0 d\n");
	TKC_ACCEPT("default 4/4 then 6/8", &chart);
	CHECK_NEAR(tkc_note(&chart, 0)->t_s, 3.5, "2:3 in default 4/4");
	CHECK_NEAR(tkc_note(&chart, 1)->t_s, 4.0 + 1.25, "3:5 in 6/8");
	CHECK_NEAR(tkc_note(&chart, 2)->t_s, 5.5, "4:0 after a 6/8 bar");

	/* 6/8 at another tempo: a bar is 3 quarter notes, 180 / BPM seconds */
	tkc_make("tempo 1:0 90\nmeter 1 6/8\nnotes\n1:0 d\n1:3 k\n2:0 d\n");
	TKC_ACCEPT("6/8 at 90", &chart);
	CHECK_NEAR(tkc_note(&chart, 1)->t_s, 3.0 * (0.5 * 60.0 / 90.0), "6/8 at 90 beat 3");
	CHECK_NEAR(tkc_note(&chart, 2)->t_s, 2.0, "6/8 at 90 bar 2");
	return (0);
}
