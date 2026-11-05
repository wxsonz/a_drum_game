/* B8: tempo changes: at a bar start, mid-bar, mid-beat. A note at a change
   already has the new tempo (from POS on). A measure's bpm is the tempo at
   its bar line. Times are worked out through the tempo map in order.
   Spec: CHART_FORMAT.md section 4 (tempo, the time of a position). */
#include "tkc_test.h"

typedef struct s_note
{
	unsigned	bar;
	unsigned	beat;
	unsigned	fn;
	unsigned	fd;
	const char	*text;
}	t_note;

static const t_note	g_n[] = {
	{1, 3, 0, 0, "1:3"},
	{2, 0, 0, 0, "2:0"},		/* the tempo changes here: 150 */
	{2, 3, 0, 0, "2:3"},
	{3, 1, 0, 0, "3:1"},
	{3, 2, 0, 0, "3:2"},		/* 90 from here */
	{3, 3, 0, 0, "3:3"},
	{4, 1, 1, 3, "4:1+1/3"},
	{4, 1, 1, 2, "4:1+1/2"},	/* 200 from here */
	{4, 3, 0, 0, "4:3"},
	{5, 0, 0, 0, "5:0"},
	{6, 0, 0, 0, "6:0"},		/* 60.5 */
	{7, 0, 0, 0, "7:0"},
};

#define N_COUNT (sizeof g_n / sizeof g_n[0])

int	main(void)
{
	t_chart		chart;
	unsigned	i;
	unsigned	bar;
	char		line[48];
	char		what[64];

	ref_reset();
	ref_tempo(1, 0, 0, 0, 120);
	ref_tempo(2, 0, 0, 0, 150);
	ref_tempo(3, 2, 0, 0, 90);
	ref_tempo(4, 1, 1, 2, 200);
	ref_tempo(6, 0, 0, 0, 60.5);
	tkc_make("tempo 1:0 120\ntempo 2:0 150\ntempo 3:2 90\ntempo 4:1+1/2 200\n"
		"tempo 6:0 60.5\nnotes\n");
	for (i = 0; i < N_COUNT; i++)
	{
		snprintf(line, sizeof line, "%s d\n", g_n[i].text);
		tja_add(line);
	}
	TKC_ACCEPT("tempo changes", &chart);
	CHECK_U(tkc_course(&chart)->note_count, N_COUNT, "note_count");
	CHECK_D(tkc_course(&chart)->bpm, 120, "course bpm");
	for (i = 0; i < N_COUNT; i++)
	{
		snprintf(what, sizeof what, "note %s", g_n[i].text);
		CHECK_NOTE(&chart, i, CHART_DON,
			ref_time(g_n[i].bar, g_n[i].beat, g_n[i].fn, g_n[i].fd),
			g_n[i].bar);
		CHECK_NEAR(tkc_note(&chart, i)->bpm,
			ref_bpm(g_n[i].bar, g_n[i].beat, g_n[i].fn, g_n[i].fd), what);
	}
	/* by hand: 2:0 is 2 s; 2:3 is 2 + 3 * 0.4; 3:2 is 2 + 4 * 0.4 + 2 * 0.4 */
	CHECK_NEAR(tkc_note(&chart, 1)->t_s, 2.0, "2:0");
	CHECK_NEAR(tkc_note(&chart, 2)->t_s, 3.2, "2:3 at 150");
	CHECK_NEAR(tkc_note(&chart, 4)->t_s, 4.4, "3:2");
	CHECK_NEAR(tkc_note(&chart, 5)->t_s, 4.4 + 60.0 / 90.0, "3:3 at 90");
	/* one measure per bar, its bpm the tempo at the bar line */
	CHECK_U(tkc_course(&chart)->measure_count, 7, "measure_count");
	for (bar = 1; bar <= 7; bar++)
	{
		snprintf(what, sizeof what, "measure of bar %u", bar);
		CHECK_U(tkc_measure(&chart, bar - 1)->m, bar, what);
		CHECK_NEAR(tkc_measure(&chart, bar - 1)->t_s, ref_time(bar, 0, 0, 0), what);
		CHECK_NEAR(tkc_measure(&chart, bar - 1)->bpm, ref_bpm(bar, 0, 0, 0), what);
	}
	CHECK_NEAR(tkc_measure(&chart, 2)->bpm, 150, "bar 3's tempo at its line is 150 (90 starts mid-bar)");
	CHECK_NEAR(tkc_measure(&chart, 3)->bpm, 90, "bar 4's tempo at its line is 90");

	/* a tempo change mid-bar inside a 6/8 bar, and a bar after it in 4/4 */
	ref_reset();
	ref_tempo(1, 0, 0, 0, 120);
	ref_tempo(2, 3, 0, 0, 90);
	ref_meter(2, 6, 8);
	ref_meter(3, 4, 4);
	tkc_make("tempo 1:0 120\ntempo 2:3 90\nmeter 2 6/8\nmeter 3 4/4\nnotes\n"
		"1:0 d\n2:2 k\n2:3 d\n2:5 k\n3:0 d\n3:1 d\n");
	TKC_ACCEPT("tempo mid 6/8 bar", &chart);
	CHECK_NOTE(&chart, 1, CHART_KA, ref_time(2, 2, 0, 0), 2);
	CHECK_NOTE(&chart, 2, CHART_DON, ref_time(2, 3, 0, 0), 2);
	CHECK_NOTE(&chart, 3, CHART_KA, ref_time(2, 5, 0, 0), 2);
	CHECK_NOTE(&chart, 4, CHART_DON, ref_time(3, 0, 0, 0), 3);
	CHECK_NOTE(&chart, 5, CHART_DON, ref_time(3, 1, 0, 0), 3);
	CHECK_NEAR(tkc_note(&chart, 1)->bpm, 120, "2:2 still 120");
	CHECK_NEAR(tkc_note(&chart, 2)->bpm, 90, "2:3 is 90");
	CHECK_NEAR(tkc_measure(&chart, 2)->bpm, 90, "bar 3 at 90");

	/* only one tempo, set at a non-binary value */
	ref_reset();
	ref_tempo(1, 0, 0, 0, 182);
	tkc_make("tempo 1:0 182\nnotes\n1:0+1/3 d\n3:3+2/3 d\n");
	TKC_ACCEPT("182", &chart);
	CHECK_NOTE(&chart, 0, CHART_DON, ref_time(1, 0, 1, 3), 1);
	CHECK_NOTE(&chart, 1, CHART_DON, ref_time(3, 3, 2, 3), 3);
	return (0);
}
