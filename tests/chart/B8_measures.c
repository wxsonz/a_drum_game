/* B8 (as decided 2026-11-05): one measure per bar, from bar 1 to the last
   bar holding a note's start or a roll's or balloon's end (bar 1 only with
   no notes), empty bars included; each has its t, bpm, scroll, m (the bar
   number, 1-based) and gogo. Timing lines past the last note add no bar.
   The course's end_s is the time after the last measure (as for TJA).
   Counts agree: course, chart.
   Spec: CHART_FORMAT.md sections 3-4; CONTRACT B8. */
#include "tkc_test.h"

/* 4/4 at 120: a bar is 2 s */
static void	bars(const t_chart *c, unsigned n, const char *what)
{
	unsigned	i;

	CHECK_U(tkc_course(c)->measure_count, n, what);
	CHECK_U(c->measure_count, n, what);
	CHECK_U(tkc_course(c)->measure_first, 0, what);
	for (i = 0; i < n; i++)
	{
		CHECK_U(tkc_measure(c, i)->m, i + 1, what);
		CHECK_NEAR(tkc_measure(c, i)->t_s, 2.0 * (double)i, what);
		CHECK_D(tkc_measure(c, i)->bpm, 120, what);
		CHECK_D(tkc_measure(c, i)->scroll, 1, what);
		CHECK_U(tkc_measure(c, i)->gogo, 0, what);
	}
	CHECK_NEAR(tkc_course(c)->end_s, 2.0 * (double)n, what);
}

static void	case_bars(const char *what, const char *notes, unsigned n)
{
	t_chart	chart;

	tkc_make(TKC_T120 "notes\n");
	tja_add(notes);
	TKC_ACCEPT(what, &chart);
	bars(&chart, n, what);
}

int	main(void)
{
	t_chart		chart;
	unsigned	i;

	/* all in bar 1: one measure */
	case_bars("one bar", "1:0 d\n1:3 k\n", 1);
	/* notes in bars 1 and 5: bars 2-4 are empty but exist */
	case_bars("empty bars between", "1:0 d\n5:2 k\n", 5);
	/* the first note is in bar 3 */
	case_bars("first note in bar 3", "3:1 d\n", 3);
	case_bars("200 bars", "1:0 d\n200:3 d\n", 200);
	case_bars("bar 1023", "1023:0 d\n", 1023);

	/* a roll or balloon that ends in a later bar than any note's start:
	   the bar holding its end is the last */
	case_bars("roll ends in bar 4", "1:0 d\n2:0 roll to 4:0\n", 4);
	case_bars("roll ends mid bar 3", "1:0 roll to 3:2\n", 3);
	case_bars("big roll to a bar start", "2:3 ROLL to 5:0\n", 5);
	case_bars("balloon ends in bar 6", "1:0 d\n2:0 balloon 5 to 6:3+1/2\n", 6);
	case_bars("roll ends in its own bar", "2:0 roll to 2:3\n", 2);
	case_bars("a later note beats an earlier roll end", "1:0 roll to 2:0\n4:0 d\n", 4);
	case_bars("roll written first, ending later than any note", "6:0 roll to 7:1\n1:0 d\n", 7);

	/* no notes: bar 1 only */
	case_bars("no notes", "", 1);

	/* uses count as notes */
	tkc_make(TKC_T120 "pattern A 1/4 d d\nuse A 7:0\nnotes\n");
	TKC_ACCEPT("a use in bar 7", &chart);
	bars(&chart, 7, "a use in bar 7");

	/* timing lines past the last note add no bars */
	tkc_make("tempo 1:0 120\ntempo 9:0 100\nmeter 12 6/8\nscroll 15:0 2\n"
		"gogo 20:0 - 30:0\nbarline 25 off\nsection late 40-50\nnotes\n1:0 d\n3:0 k\n");
	TKC_ACCEPT("timing lines past the end", &chart);
	bars(&chart, 3, "timing lines past the last note");

	/* end_s is the end of the last bar: 6/8, a tempo change, 7/8 */
	tkc_make(TKC_T120 "meter 2 6/8\nnotes\n1:0 d\n2:0 d\n");
	TKC_ACCEPT("6/8 last bar", &chart);
	CHECK_U(tkc_course(&chart)->measure_count, 2, "2 bars");
	CHECK_NEAR(tkc_course(&chart)->end_s, 2.0 + 1.5, "end_s after a 6/8 bar");
	tkc_make("tempo 1:0 120\ntempo 2:0 60\nnotes\n1:0 d\n2:0 d\n");
	TKC_ACCEPT("tempo change", &chart);
	CHECK_NEAR(tkc_course(&chart)->end_s, 2.0 + 4.0, "end_s after a 60 BPM bar");
	tkc_make("tempo 1:0 120\ntempo 2:2 60\nnotes\n1:0 d\n2:0 d\n");
	TKC_ACCEPT("tempo change mid-bar", &chart);
	CHECK_NEAR(tkc_course(&chart)->end_s, 2.0 + 1.0 + 2.0, "end_s after a bar with a mid-bar change");
	tkc_make(TKC_T120 "meter 1 7/8\nnotes\n1:0 d\n");
	TKC_ACCEPT("7/8", &chart);
	CHECK_NEAR(tkc_course(&chart)->end_s, 1.75, "end_s after one 7/8 bar");

	/* a note in every bar: each note's measure is its bar */
	tkc_make(TKC_T120 "notes\n");
	for (i = 1; i <= 40; i++)
	{
		char	line[32];

		snprintf(line, sizeof line, "%u:%u d\n", i, i % 4);
		tja_add(line);
	}
	TKC_ACCEPT("40 bars", &chart);
	bars(&chart, 40, "40 bars");
	for (i = 0; i < 40; i++)
		CHECK_NOTE(&chart, i, CHART_DON,
			2.0 * (double)i + 0.5 * (double)((i + 1) % 4), i + 1);
	return (0);
}
