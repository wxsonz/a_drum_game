/* B8 (+ spec section 6): `section LABEL BAR-BAR` names a stretch of bars for
   the maker; play ignores it. Same notes, measures and times with and
   without section lines. Labels: one word or "quoted text" (which may hold
   spaces, `#` and `-`). Sections that touch but do not overlap are fine. */
#include "tkc_test.h"

#define BODY_TAIL "notes\n1:0 d\n3:2 k\n9:1 d\n12:3 K\n"

int	main(void)
{
	t_chart	chart;

	tkc_make(TKC_T120 BODY_TAIL);
	TKC_SNAP("no sections", &g_snap_a);
	CHECK_U(g_snap_a.course.note_count, 4, "4 notes");

	tkc_make(TKC_T120 "section intro 1-8\nsection drop 9-12\n" BODY_TAIL);
	TKC_SNAP("two sections", &g_snap_b);
	SNAP_SAME("two sections change nothing", &g_snap_a, &g_snap_b);

	tkc_make(TKC_T120 "section \"first part\" 1-4\nsection \"a # b - c\" 5-8\n"
		"section last 9-12\n" BODY_TAIL);
	TKC_SNAP("quoted labels", &g_snap_b);
	SNAP_SAME("quoted labels change nothing", &g_snap_a, &g_snap_b);

	/* one bar, the whole chart, and sections apart from each other */
	tkc_make(TKC_T120 "section a 1-1\nsection b 3-3\nsection c 5-12\n" BODY_TAIL);
	TKC_SNAP("one-bar sections", &g_snap_b);
	SNAP_SAME("one-bar sections change nothing", &g_snap_a, &g_snap_b);

	/* sections may stand among the timing lines, in any order */
	tkc_make("section late 9-12\ntempo 1:0 120\nsection early 1-8\n" BODY_TAIL);
	TKC_SNAP("sections among timing lines", &g_snap_b);
	SNAP_SAME("sections among timing lines", &g_snap_a, &g_snap_b);

	/* with other structure and timing around them */
	tkc_make("tempo 1:0 120\nmeter 2 6/8\nscroll 3:0 1.5\ngogo 4:0 - 6:0\n"
		"section x 1-3\nsection y 4-12\n" BODY_TAIL);
	TKC_SNAP("sections with timing", &g_snap_a);
	tkc_make("tempo 1:0 120\nmeter 2 6/8\nscroll 3:0 1.5\ngogo 4:0 - 6:0\n"
		BODY_TAIL);
	TKC_SNAP("same without sections", &g_snap_b);
	SNAP_SAME("sections with timing change nothing", &g_snap_a, &g_snap_b);
	(void)chart;
	return (0);
}
