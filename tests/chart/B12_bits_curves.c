/* B12: `scroll POS X ease X1 Y1 X2 Y2`: a note's and a measure's scroll is,
   bit for bit, what section 4b's bisection gives, for the curves
   0.42 0 0.58 1 (ease in-out), 0 1 0 1, 1 0 1 0, 0.5 0.5 0.5 0.5, and a few
   more; each curve ramps up and down, with a note on every beat plus
   thirds of a beat.
   Spec: CHART_FORMAT.md section 4b (the cubic Bezier through (0,0), (X1,Y1),
   (X2,Y2), (1,1); `x(u)` and `y(u)` in this order; 64 halvings). */
#include "curve_test.h"

static const char *const	g_curves[] = {
	"ease 0.42 0 0.58 1",
	"ease 0 1 0 1",
	"ease 1 0 1 0",
	"ease 0.5 0.5 0.5 0.5",
	"ease 0.25 0.1 0.25 1",
	"ease 0.1 0.9 0.9 0.1",
	"ease 0.3 0.7 0.7 0.3",
	"ease 1 1 0 0",
	"ease 0 0 0 0",
	"ease 1 1 1 1",
	"ease 0.33 0.17 0.71 0.93",
	"linear",
	"ease 0 0 1 1",
};

int	main(void)
{
	t_chart		chart;
	unsigned	i;
	char		what[96];

	for (i = 0; i < COUNT(g_curves); i++)
	{
		/* 0.5 -> 2.5 (up), then 2.5 -> 1.5 would need a third line: use
		   two curves back to back and a step at the end */
		cv_start("tempo 1:0 120\n");
		cv_scroll(2, 0, 0, 0, "0.5", g_curves[i]);
		cv_scroll(5, 0, 0, 0, "2.5", g_curves[i]);
		cv_scroll(8, 0, 0, 0, "1.5", NULL);
		cv_notes();
		cv_fill(1, 9);
		snprintf(what, sizeof what, "%s", g_curves[i]);
		TKC_ACCEPT(what, &chart);
		CV_CHECK(what, &chart, 9);
		CV_ANCHOR(what, &chart, 2, 0, 0, 0, 0.5);
		CV_ANCHOR(what, &chart, 5, 0, 0, 0, 2.5);
		CV_ANCHOR(what, &chart, 8, 0, 0, 0, 1.5);
		CV_ANCHOR_M(what, &chart, 5, 2.5);
	}

	/* the same curves with a ramp down only, at other decimals */
	for (i = 0; i < COUNT(g_curves); i++)
	{
		cv_start("tempo 1:0 77.5\n");
		cv_scroll(1, 2, 0, 0, "3.7", g_curves[i]);
		cv_scroll(7, 1, 0, 0, "0.3", NULL);
		cv_notes();
		cv_fill(1, 8);
		snprintf(what, sizeof what, "down, %s", g_curves[i]);
		TKC_ACCEPT(what, &chart);
		CV_CHECK(what, &chart, 8);
		CV_ANCHOR(what, &chart, 1, 2, 0, 0, 3.7);
		CV_ANCHOR(what, &chart, 7, 1, 0, 0, 0.3);
	}

	/* the words of the line may be spaced any way: tabs, runs of blanks, a
	   comment after it (section 1) */
	cv_start("tempo 1:0 120\n");
	cv_scroll(2, 0, 0, 0, "1", "ease 0.42 0 0.58 1");
	cv_scroll(4, 0, 0, 0, "2", NULL);
	cv_notes();
	cv_fill(1, 5);
	TKC_ACCEPT("plain", &chart);
	CV_CHECK("plain", &chart, 5);
	tkc_begin(NULL, NULL);
	tja_add("tempo 1:0 120\n"
		"scroll\t2:0   1 \t ease\t0.42  0\t0.58   1   # a curve\n"
		"scroll 4:0 2\t# the end of it\n");
	cv_notes();
	g_cvn_n = 0;
	cv_fill(1, 5);
	TKC_ACCEPT("blanks and a comment", &chart);
	CV_CHECK("blanks and a comment (same curve)", &chart, 5);
	return (0);
}
