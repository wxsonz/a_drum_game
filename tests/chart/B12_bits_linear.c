/* B12: `scroll POS X linear` runs the speed from X to the next scroll
   line's X; every note's and every measure's scroll equals, bit for bit
   (memcmp, not within 1e-9), what section 4b's bisection (written out in
   curve_test.h, same order of operations) gives for its position.
   Spec: CHART_FORMAT.md section 4 (the `scroll ... linear` row) and 4b
   (progress, bisection, speed = a + (b - a) * y(u), a barline gets the
   speed at its bar's start). */
#include "curve_test.h"

int	main(void)
{
	t_chart	chart;

	/* two linear spans in a row of eased lines (1 -> 3, then 3 -> 0.25),
	   then a step line; 66 notes in 11 bars, thirds included */
	cv_start("tempo 1:0 120\n");
	cv_scroll(2, 0, 0, 0, "1", "linear");
	cv_scroll(6, 0, 0, 0, "3", "linear");
	cv_scroll(10, 0, 0, 0, "0.25", NULL);
	cv_notes();
	cv_fill(1, 11);
	TKC_ACCEPT("two linear spans", &chart);
	CV_CHECK("two linear spans", &chart, 11);
	CV_ANCHOR("note at the first span's start is exactly a", &chart,
		2, 0, 0, 0, 1.0);
	CV_ANCHOR("note at the next eased line is exactly that line's speed",
		&chart, 6, 0, 0, 0, 3.0);
	CV_ANCHOR("note at the step line is exactly its speed", &chart,
		10, 0, 0, 0, 0.25);
	CV_ANCHOR("notes before every line have the default 1", &chart,
		1, 0, 0, 0, 1.0);
	CV_ANCHOR_M("bar of the span's start", &chart, 2, 1.0);
	CV_ANCHOR_M("bar of the next line", &chart, 6, 3.0);
	CV_ANCHOR_M("bar of the step line", &chart, 10, 0.25);
	CV_ANCHOR_M("a bar after the step line", &chart, 11, 0.25);

	/* the same with a note on each beat, spans of one bar, a line at the
	   very first position (bar 1 is inside the first span) */
	cv_start("tempo 1:0 90\n");
	cv_scroll(1, 0, 0, 0, "0.5", "linear");
	cv_scroll(2, 0, 0, 0, "4", "linear");
	cv_scroll(3, 0, 0, 0, "0.5", NULL);
	cv_notes();
	cv_fill(1, 4);
	TKC_ACCEPT("one-bar spans from 1:0", &chart);
	CV_CHECK("one-bar spans from 1:0", &chart, 4);
	CV_ANCHOR("a at 1:0", &chart, 1, 0, 0, 0, 0.5);
	CV_ANCHOR("b at 2:0", &chart, 2, 0, 0, 0, 4.0);
	CV_ANCHOR("step at 3:0", &chart, 3, 0, 0, 0, 0.5);
	CV_ANCHOR_M("bar 1 is the first line's start", &chart, 1, 0.5);
	CV_ANCHOR_M("bar 2", &chart, 2, 4.0);

	/* a long span with unequal decimals and a note on every beat: 1.3 to
	   0.7 over twelve bars (a ramp down; 0.1 and 0.3 are not exact in
	   binary, so the order of operations shows) */
	cv_start("tempo 1:0 150\n");
	cv_scroll(2, 0, 0, 0, "1.3", "linear");
	cv_scroll(14, 0, 0, 0, "0.7", NULL);
	cv_notes();
	cv_fill(1, 15);
	TKC_ACCEPT("a long ramp down", &chart);
	CV_CHECK("a long ramp down", &chart, 15);
	CV_ANCHOR("a", &chart, 2, 0, 0, 0, 1.3);
	CV_ANCHOR("b", &chart, 14, 0, 0, 0, 0.7);

	/* the speed of a note is what its span gives, so it does not depend on
	   whether the chart has other lines: notes only inside the span */
	cv_start("tempo 1:0 120\n");
	cv_scroll(3, 2, 0, 0, "2", "linear");
	cv_scroll(8, 1, 0, 0, "0.25", NULL);
	cv_notes();
	cv_note(3, 3, 0, 0, 'k');
	cv_note(5, 0, 0, 0, 'd');
	cv_note(7, 2, 1, 2, 'D');
	cv_note(8, 0, 0, 0, 'K');
	cv_note(8, 1, 0, 0, 'd');
	TKC_ACCEPT("a span from the middle of a bar to the middle of a bar", &chart);
	CV_CHECK("mid-bar span", &chart, 8);
	CV_ANCHOR_M("bar 3 starts before the span: default", &chart, 3, 1.0);
	CV_ANCHOR_M("bar 4 starts inside it", &chart, 4, cv_speed(4, 0, 0, 0));
	return (0);
}
