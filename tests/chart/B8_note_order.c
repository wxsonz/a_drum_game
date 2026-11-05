/* B8: notes come out in time order (the file's lines need not be in order:
   a `use` is expanded among the `notes` lines). Notes written out of order
   give the same chart as the sorted file. */
#include "tkc_test.h"

int	main(void)
{
	t_chart	chart;
	unsigned	i;

	tkc_make(TKC_T120 "notes\n1:0 d\n1:2 k\n2:0 D\n2:1+1/3 K\n"
		"3:0 roll to 3:2\n4:0 balloon 3 to 4:1\n5:3 d\n");
	TKC_SNAP("sorted", &g_snap_a);
	tkc_make(TKC_T120 "notes\n5:3 d\n3:0 roll to 3:2\n2:1+1/3 K\n1:0 d\n"
		"4:0 balloon 3 to 4:1\n2:0 D\n1:2 k\n");
	TKC_SNAP("shuffled", &g_snap_b);
	SNAP_SAME("shuffled lines give the same chart", &g_snap_a, &g_snap_b);
	for (i = 1; i < g_snap_b.course.note_count; i++)
		CHECK(g_snap_b.notes[i].t_s > g_snap_b.notes[i - 1].t_s,
			"strictly increasing times");
	CHECK_U(g_snap_b.notes[0].kind, CHART_DON, "first note");
	CHECK_U(g_snap_b.notes[6].kind, CHART_DON, "last note");

	/* a roll written first is still placed by its own start */
	tkc_make(TKC_T120 "notes\n6:0 ROLL to 7:0\n1:0 d\n8:0 d\n");
	TKC_ACCEPT("roll first in the file", &chart);
	CHECK_U(tkc_note(&chart, 0)->kind, CHART_DON, "1:0 first");
	CHECK_U(tkc_note(&chart, 1)->kind, CHART_ROLL_BIG, "roll second");
	CHECK_U(tkc_note(&chart, 2)->kind, CHART_DON, "8:0 third");
	CHECK_NEAR(tkc_note(&chart, 1)->end_s, 12.0, "roll end 7:0");
	return (0);
}
