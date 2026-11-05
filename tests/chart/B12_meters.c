/* B12: the progress counts quarter notes through the bars of the span,
   whatever their meter: a bar of NUM/DEN is 4 * NUM / DEN quarter notes. A
   span crossing 6/8, 3/4, 7/8, 2/4 and 4/4 bars. Three ways each: bit for
   bit against the reference (which counts quarter notes), and, for
   `linear`, against the hand-counted quarter notes (listed here in
   quarter notes times four) as speed = a + (b - a) * (q - qA) / (qB - qA)
   within 1e-12; a reader counting beats instead of quarter notes fails
   both.
   Spec: CHART_FORMAT.md section 4b (progress) and section 4 (a beat is one
   1/DEN note; a 6/8 bar is three quarter notes long). */
#include "curve_test.h"

typedef struct s_pt
{
	unsigned	bar;
	unsigned	beat;
	unsigned	fn;
	unsigned	fd;
	long		q4;		/* quarter notes * 4 from 1:0, counted by hand */
}	t_pt;

/* the speed a linear span A..B gives at q (all in quarter notes * 4) */
static double	lin(long q4, long a4, long b4, double a, double b)
{
	if (q4 < a4)
		return (1.0);
	if (q4 >= b4)
		return (b);
	return (a + (b - a) * (double)(q4 - a4) / (double)(b4 - a4));
}

/* the notes at `pts`, every bar start in `bars` (bar b starts at
   bar_q4[b - 1]): a spans A..B of `a4`, `b4` from speed a to b */
static void	run(const char *what, const t_pt *pts, unsigned n,
				const long *bar_q4, unsigned bars, long a4, long b4,
				double a, double b)
{
	t_chart		chart;
	unsigned	i;
	char		label[160];
	char		pos[32];
	t_rat		q;

	for (i = 0; i < n; i++)
		cv_note(pts[i].bar, pts[i].beat, pts[i].fn, pts[i].fd, 'd');
	TKC_ACCEPT(what, &chart);
	for (i = 0; i < n; i++)
	{
		/* the test's own count of quarter notes against the hand count */
		q = cv_qp(pts[i].bar, pts[i].beat, pts[i].fn, pts[i].fd);
		cv_pos_text(pos, sizeof pos, pts[i].bar, pts[i].beat, pts[i].fn,
			pts[i].fd);
		snprintf(label, sizeof label, "%s: hand count at %s", what, pos);
		CHECK_U(q.n * 4 / q.d, pts[i].q4, label);
		CHECK_U(q.n * 4 % q.d, 0, label);
		snprintf(label, sizeof label, "%s: note at %s", what, pos);
		near_at(__FILE__, __LINE__, label, tkc_note(&chart, i)->scroll,
			lin(pts[i].q4, a4, b4, a, b), 1e-12);
	}
	for (i = 0; i < bars; i++)
	{
		q = cv_qp(i + 1, 0, 0, 0);
		snprintf(label, sizeof label, "%s: hand count of bar %u start", what,
			i + 1);
		CHECK_U(q.n * 4 / q.d, bar_q4[i], label);
		snprintf(label, sizeof label, "%s: measure of bar %u", what, i + 1);
		near_at(__FILE__, __LINE__, label, tkc_measure(&chart, i)->scroll,
			lin(bar_q4[i], a4, b4, a, b), 1e-12);
	}
	CV_CHECK(what, &chart, bars);
}

int	main(void)
{
	/* 1. 4/4 | 6/8 6/8 | 4/4 4/4 | span 1:0 .. 6:0 = 18 quarter notes */
	static const t_pt	p1[] = {
		{1, 0, 0, 0, 0}, {1, 3, 0, 0, 12}, {2, 0, 0, 0, 16},
		{2, 3, 0, 0, 22}, {2, 5, 0, 0, 26}, {3, 0, 0, 0, 28},
		{3, 4, 0, 0, 36}, {4, 0, 0, 0, 40}, {4, 2, 0, 0, 48},
		{5, 3, 0, 0, 68}, {5, 3, 1, 2, 70}, {6, 0, 0, 0, 72},
		{6, 2, 0, 0, 80}, {7, 0, 0, 0, 88},
	};
	static const long	b1[] = {0, 16, 28, 40, 56, 72, 88};
	/* 2. 6/8 6/8 | 3/4 | 4/4 4/4 | 7/8 | 4/4; span 1:2 .. 7:0 (19.5 q) */
	static const t_pt	p2[] = {
		{1, 0, 0, 0, 0}, {1, 1, 0, 0, 2}, {1, 2, 0, 0, 4},
		{1, 5, 0, 0, 10}, {2, 0, 0, 0, 12}, {2, 4, 0, 0, 20},
		{3, 0, 0, 0, 24}, {3, 2, 0, 0, 32}, {4, 1, 0, 0, 40},
		{4, 3, 0, 0, 48}, {5, 0, 0, 0, 52}, {5, 2, 1, 2, 62},
		{6, 0, 0, 0, 68}, {6, 6, 0, 0, 80}, {7, 0, 0, 0, 82},
		{7, 2, 0, 0, 90}, {8, 0, 0, 0, 98},
	};
	static const long	b2[] = {0, 12, 24, 36, 52, 68, 82, 98};
	/* 3. 4/4 | 6/8 6/8; span 1:2 .. 2:3 (a start in 4/4, an end inside 6/8) */
	static const t_pt	p3[] = {
		{1, 0, 0, 0, 0}, {1, 2, 0, 0, 8}, {1, 3, 0, 0, 12},
		{2, 0, 0, 0, 16}, {2, 1, 0, 0, 18}, {2, 2, 0, 0, 20},
		{2, 3, 0, 0, 22}, {2, 4, 0, 0, 24}, {3, 0, 0, 0, 28},
	};
	static const long	b3[] = {0, 16, 28};

	cv_start("tempo 1:0 120\n");
	cv_meter(2, 6, 8);
	cv_meter(4, 4, 4);
	cv_scroll(1, 0, 0, 0, "1", "linear");
	cv_scroll(6, 0, 0, 0, "2", NULL);
	cv_notes();
	run("4/4, two 6/8 bars, 4/4", p1, COUNT(p1), b1, COUNT(b1), 0, 72, 1, 2);

	cv_start("tempo 1:0 120\n");
	cv_meter(1, 6, 8);
	cv_meter(3, 3, 4);
	cv_meter(4, 4, 4);
	cv_meter(6, 7, 8);
	cv_meter(7, 4, 4);
	cv_scroll(1, 2, 0, 0, "0.5", "linear");
	cv_scroll(7, 0, 0, 0, "3", NULL);
	cv_notes();
	run("6/8, 3/4, 4/4, 7/8, 4/4", p2, COUNT(p2), b2, COUNT(b2), 4, 82, 0.5, 3);

	cv_start("tempo 1:0 120\n");
	cv_meter(2, 6, 8);
	cv_scroll(1, 2, 0, 0, "1", "linear");
	cv_scroll(2, 3, 0, 0, "3", NULL);
	cv_notes();
	run("a span ending inside a 6/8 bar", p3, COUNT(p3), b3, COUNT(b3), 8, 22,
		1, 3);

	/* a curve other than linear on the first chart's meters: bit for bit */
	cv_start("tempo 1:0 120\n");
	cv_meter(2, 6, 8);
	cv_meter(4, 4, 4);
	cv_scroll(1, 0, 0, 0, "1", "ease 0.42 0 0.58 1");
	cv_scroll(6, 0, 0, 0, "2", NULL);
	cv_notes();
	{
		t_chart		chart;
		unsigned	i;

		for (i = 0; i < COUNT(p1); i++)
			cv_note(p1[i].bar, p1[i].beat, p1[i].fn, p1[i].fd, 'd');
		TKC_ACCEPT("ease over mixed meters", &chart);
		CV_CHECK("ease over mixed meters", &chart, 7);
	}
	return (0);
}
