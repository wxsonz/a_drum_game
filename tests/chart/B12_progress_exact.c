/* B12: progress is exact when the span is not a power of two quarter
   notes long and its own lines sit at fractions: `scroll` lines at
   11:2+1/3 and 13:1+1/2, notes at thirds, fifths, sevenths, twelfths and
   192nds. p = q(P-A) / q(B-A) is the exact ratio of two exact lengths
   (CHART_FORMAT.md section 4b: "exact"), rounded once to a double; the
   reference in curve_test.h does exactly that with integers. A reader that
   rounds each length (or each bar's length) to a double and divides could
   differ in the last bit of p and so of the speed: this file is where that
   shows. Also checked within 1e-9 against the hand-made closed form for
   `linear`.
   Spec: CHART_FORMAT.md section 3 (a position is exact), 4b. */
#include "curve_test.h"

typedef struct s_f
{
	unsigned	bar;
	unsigned	beat;
	unsigned	fn;
	unsigned	fd;
}	t_f;

static const t_f	g_f[] = {
	{11, 2, 0, 0}, {11, 2, 1, 3}, {11, 2, 2, 3}, {11, 3, 0, 0},
	{11, 3, 1, 5}, {11, 3, 4, 5},
	{12, 0, 0, 0}, {12, 0, 1, 7}, {12, 1, 5, 12}, {12, 1, 11, 12},
	{12, 2, 1, 192}, {12, 2, 191, 192}, {12, 3, 1, 3},
	{13, 0, 0, 0}, {13, 0, 3, 7}, {13, 1, 0, 0}, {13, 1, 1, 3},
	{13, 1, 1, 2}, {13, 1, 2, 3}, {13, 2, 0, 0},
};

static void	notes(void)
{
	unsigned	i;

	cv_notes();
	for (i = 0; i < COUNT(g_f); i++)
		cv_note(g_f[i].bar, g_f[i].beat, g_f[i].fn, g_f[i].fd, 'd');
}

int	main(void)
{
	static const char *const	curves[] = {"linear", "ease 0.42 0 0.58 1",
		"ease 0 1 0 1", "ease 1 0 1 0", "ease 0.25 0.1 0.25 1"};
	t_chart						chart;
	unsigned					k;
	unsigned					i;
	t_rat						qa;
	t_rat						qb;
	double						p;
	char						label[96];

	for (k = 0; k < COUNT(curves); k++)
	{
		/* 4/4 all through: A = 11:2+1/3, B = 13:1+1/2 (the span: 5/3 + 4
		   + 3/2 = 43/6 quarter notes) */
		cv_start("tempo 1:0 120\n");
		cv_scroll(11, 2, 1, 3, "0.4", curves[k]);
		cv_scroll(13, 1, 1, 2, "2.6", NULL);
		notes();
		TKC_ACCEPT(curves[k], &chart);
		CV_CHECK(curves[k], &chart, 13);
		CV_ANCHOR(curves[k], &chart, 11, 2, 1, 3, 0.4);
		CV_ANCHOR(curves[k], &chart, 13, 1, 1, 2, 2.6);
		CV_ANCHOR(curves[k], &chart, 11, 2, 0, 0, 1.0);
		CV_ANCHOR(curves[k], &chart, 13, 1, 2, 3, 2.6);
		if (k != 0)
			continue ;
		/* linear: the closed form, with p from the hand count */
		qa = cv_qp(11, 2, 1, 3);
		qb = cv_qp(13, 1, 1, 2);
		CHECK_U(cv_sub(qb, qa).n, 43, "the span is 43/6 quarter notes: n");
		CHECK_U(cv_sub(qb, qa).d, 6, "the span is 43/6 quarter notes: d");
		for (i = 0; i < g_cvn_n; i++)
		{
			if (cv_cmp(g_cvn[i].q, qa) < 0 || cv_cmp(g_cvn[i].q, qb) >= 0)
				continue ;
			p = (double)cv_sub(g_cvn[i].q, qa).n / cv_sub(g_cvn[i].q, qa).d
				/ (43.0 / 6.0);
			snprintf(label, sizeof label, "linear note %u (p = %.6f)", i, p);
			near_at(__FILE__, __LINE__, label, tkc_note(&chart, i)->scroll,
				0.4 + (2.6 - 0.4) * p, 1e-9);
		}
	}

	/* a span of three quarter notes (A = 12:0, B = 12:3, one bar), notes at
	   thirds of a beat: p = 1/9, 2/9, 4/9...; a span of 5 bars of 7/8 */
	for (k = 0; k < COUNT(curves); k++)
	{
		cv_start("tempo 1:0 120\n");
		cv_scroll(12, 0, 0, 0, "1", curves[k]);
		cv_scroll(12, 3, 0, 0, "2", NULL);
		cv_notes();
		cv_note(12, 0, 1, 3, 'd');
		cv_note(12, 0, 2, 3, 'k');
		cv_note(12, 1, 1, 3, 'd');
		cv_note(12, 1, 2, 3, 'k');
		cv_note(12, 2, 1, 3, 'd');
		cv_note(12, 2, 2, 3, 'k');
		cv_note(12, 3, 1, 3, 'd');
		TKC_ACCEPT(curves[k], &chart);
		CV_CHECK(curves[k], &chart, 12);

		cv_start("tempo 1:0 120\n");
		cv_meter(2, 7, 8);
		cv_meter(7, 4, 4);
		cv_scroll(2, 3, 1, 3, "1", curves[k]);
		cv_scroll(7, 0, 0, 0, "2", NULL);
		cv_notes();
		cv_note(2, 3, 2, 3, 'd');
		cv_note(2, 6, 0, 0, 'k');
		cv_note(3, 0, 1, 7, 'd');
		cv_note(4, 2, 5, 11, 'd');
		cv_note(5, 4, 1, 3, 'k');
		cv_note(6, 6, 191, 192, 'd');
		cv_note(7, 0, 0, 0, 'd');
		TKC_ACCEPT(curves[k], &chart);
		CV_CHECK(curves[k], &chart, 7);
	}
	return (0);
}
