/* B8 (as decided 2026-11-05): `barline BAR off` / `barline BAR on` are
   checked and kept for the maker, but the core does not act on them (like
   its TJA reader and #BARLINEOFF): every bar keeps its measure, every note
   its bar number. The chart with barline lines is the chart without them.
   Spec: CHART_FORMAT.md section 4 (barline row). Bad barline lines are in
   B9_timing_lines. */
#include "tkc_test.h"

#define NOTES "notes\n1:0 d\n2:0 d\n3:0 d\n4:0 d\n5:0 d\n6:0 d\n"

int	main(void)
{
	tkc_make(TKC_T120 NOTES);
	TKC_SNAP("no barline lines", &g_snap_a);
	CHECK_U(g_snap_a.course.measure_count, 6, "every barline");

	tkc_make(TKC_T120 "barline 3 off\nbarline 5 on\n" NOTES);
	TKC_SNAP("off then on", &g_snap_b);
	SNAP_SAME("barline off/on changes nothing", &g_snap_a, &g_snap_b);

	tkc_make(TKC_T120 "barline 3 off\n" NOTES);
	TKC_SNAP("off to the end", &g_snap_b);
	SNAP_SAME("barline off to the end changes nothing", &g_snap_a, &g_snap_b);

	tkc_make(TKC_T120 "barline 1 off\nbarline 2 on\nbarline 3 off\n"
		"barline 4 on\nbarline 5 off\nbarline 6 on\n" NOTES);
	TKC_SNAP("off and on, many", &g_snap_b);
	SNAP_SAME("many barline lines change nothing", &g_snap_a, &g_snap_b);

	tkc_make(TKC_T120 "barline 1 on\nbarline 4 off\n" NOTES);
	TKC_SNAP("on then off", &g_snap_b);
	SNAP_SAME("on then off changes nothing", &g_snap_a, &g_snap_b);

	/* in any order, and a barline line past the last bar is still a line */
	tkc_make("barline 9 off\nbarline 2 off\n" TKC_T120 NOTES);
	TKC_SNAP("any order", &g_snap_b);
	SNAP_SAME("barline lines in any order, one past the end", &g_snap_a, &g_snap_b);
	return (0);
}
