/* B8: every note type. d k D K; roll and ROLL with an end; balloon with its
   hits. Notes carry t, end, bpm, scroll, m (the bar), gogo, kind, count;
   g -1 and no branch (no branches in version 1). A roll may end in a
   later bar. Spec: CHART_FORMAT.md section 5. */
#include "tkc_test.h"

static void	plain(const t_chart *c, uint32_t i, const char *what)
{
	const t_chart_note	*n = tkc_note(c, i);

	CHECK(n->group == -1, what);
	CHECK_U(n->branch, CHART_BRANCH_NONE, what);
	CHECK_U(n->gogo, 0, what);
	CHECK_D(n->scroll, 1.0, what);
	CHECK_D(n->bpm, 120.0, what);
}

int	main(void)
{
	t_chart				chart;
	const t_chart_note	*n;
	uint32_t			i;

	tkc_make(TKC_T120 "notes\n"
		"1:0 d\n1:1 k\n1:2 D\n1:3 K\n"
		"2:0 roll to 2:2\n"
		"3:0 ROLL to 3:3\n"
		"4:0 balloon 5 to 4:2\n"
		"5:0 balloon 1 to 5:1\n"
		"6:0 balloon 999 to 6:3+1/2\n"
		"7:2 roll to 8:1+1/2\n"
		"9:0 ROLL to 10:0+1/192\n"
		"11:0 d\n");
	TKC_ACCEPT("every kind", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 12, "note_count");
	CHECK_U(chart.note_count, 12, "chart.note_count");
	for (i = 0; i < 12; i++)
		plain(&chart, i, "note defaults");
	CHECK_NOTE(&chart, 0, CHART_DON, 0.0, 1);
	CHECK_NOTE(&chart, 1, CHART_KA, 0.5, 1);
	CHECK_NOTE(&chart, 2, CHART_DON_BIG, 1.0, 1);
	CHECK_NOTE(&chart, 3, CHART_KA_BIG, 1.5, 1);
	CHECK_NOTE(&chart, 4, CHART_ROLL, 2.0, 2);
	CHECK_NOTE(&chart, 5, CHART_ROLL_BIG, 4.0, 3);
	CHECK_NOTE(&chart, 6, CHART_BALLOON, 6.0, 4);
	CHECK_NOTE(&chart, 7, CHART_BALLOON, 8.0, 5);
	CHECK_NOTE(&chart, 8, CHART_BALLOON, 10.0, 6);
	CHECK_NOTE(&chart, 9, CHART_ROLL, 12.0 + 1.0, 7);
	CHECK_NOTE(&chart, 10, CHART_ROLL_BIG, 16.0, 9);
	CHECK_NOTE(&chart, 11, CHART_DON, 20.0, 11);
	/* hits have no end and no count */
	for (i = 0; i < 4; i++)
	{
		n = tkc_note(&chart, i);
		CHECK_U(n->has_end, 0, "a hit has no end");
		CHECK_D(n->end_s, 0.0, "a hit's end_s is 0");
		CHECK_U(n->count, 0, "a hit has count 0");
	}
	n = tkc_note(&chart, 4);
	CHECK_U(n->has_end, 1, "roll has_end");
	CHECK_NEAR(n->end_s, 3.0, "roll end 2:2");
	CHECK_U(n->count, 0, "a roll has count 0");
	n = tkc_note(&chart, 5);
	CHECK_U(n->has_end, 1, "ROLL has_end");
	CHECK_NEAR(n->end_s, 5.5, "ROLL end 3:3");
	n = tkc_note(&chart, 6);
	CHECK_U(n->has_end, 1, "balloon has_end");
	CHECK_NEAR(n->end_s, 7.0, "balloon end 4:2");
	CHECK_U(n->count, 5, "balloon 5 hits");
	CHECK_U(tkc_note(&chart, 7)->count, 1, "balloon 1 hit");
	CHECK_NEAR(tkc_note(&chart, 7)->end_s, 8.5, "balloon end 5:1");
	CHECK_U(tkc_note(&chart, 8)->count, 999, "balloon 999 hits");
	CHECK_NEAR(tkc_note(&chart, 8)->end_s, 10.0 + 1.75, "balloon end 6:3+1/2");
	/* a roll across a barline: bar 7 beat 2 to bar 8 beat 1+1/2 */
	n = tkc_note(&chart, 9);
	CHECK_U(n->has_end, 1, "roll across bars has_end");
	CHECK_NEAR(n->end_s, 14.0 + 0.75, "roll end 8:1+1/2");
	CHECK_U(n->measure, 7, "a roll's measure is the bar it starts in");
	/* the shortest roll: one 1/192 of a beat, in the next bar */
	n = tkc_note(&chart, 10);
	CHECK_NEAR(n->end_s, 18.0 + 0.5 / 192.0, "roll end 10:0+1/192");
	CHECK_U(n->measure, 9, "ROLL's measure");
	return (0);
}
