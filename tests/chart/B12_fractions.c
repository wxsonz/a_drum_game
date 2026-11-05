/* B12: positions with fractions: progress is exact (section 4b): a span of
   whole bars from 12:0 to 13:0, and notes at 12:2+1/3, 12:0+1/192,
   12:3+191/192 and the rest, each bit for bit against p = q(P-A)/q(B-A),
   with q the exact quarter notes (the span is 4 quarter notes: a power of
   two, so a reader that rounds q to a double first still gets the same p
   for any fraction of the span's own bar; one that adds bar lengths in
   floating point would not). Also a span through 6/8 bars with fractions of
   a 6/8 beat. A span that is not a power of two long, and `scroll` lines at
   fractional positions of their own: B12_progress_exact.c.
   Spec: CHART_FORMAT.md section 3 (positions are exact rationals), 4b
   (progress). */
#include "curve_test.h"

typedef struct s_f
{
	unsigned	bar;
	unsigned	beat;
	unsigned	fn;
	unsigned	fd;
}	t_f;

static const t_f	g_f[] = {
	{11, 3, 0, 0}, {11, 3, 3, 4},
	{12, 0, 0, 0}, {12, 0, 1, 192}, {12, 0, 1, 3}, {12, 0, 1, 2},
	{12, 1, 0, 0}, {12, 1, 1, 8}, {12, 1, 3, 8}, {12, 1, 2, 3},
	{12, 2, 0, 0}, {12, 2, 1, 3}, {12, 2, 2, 3}, {12, 2, 5, 7},
	{12, 3, 0, 0}, {12, 3, 1, 4}, {12, 3, 191, 192},
	{13, 0, 0, 0}, {13, 0, 1, 3}, {13, 2, 0, 0},
};

int	main(void)
{
	static const char *const	curves[] = {"linear", "ease 0.42 0 0.58 1",
		"ease 0 1 0 1", "ease 1 0 1 0"};
	t_chart						chart;
	unsigned					i;
	unsigned					k;

	for (k = 0; k < COUNT(curves); k++)
	{
		cv_start("tempo 1:0 120\n");
		cv_scroll(12, 0, 0, 0, "1", curves[k]);
		cv_scroll(13, 0, 0, 0, "2", NULL);
		cv_notes();
		for (i = 0; i < COUNT(g_f); i++)
			cv_note(g_f[i].bar, g_f[i].beat, g_f[i].fn, g_f[i].fd, 'd');
		TKC_ACCEPT(curves[k], &chart);
		CV_CHECK(curves[k], &chart, 13);
		CV_ANCHOR(curves[k], &chart, 12, 0, 0, 0, 1.0);
		CV_ANCHOR(curves[k], &chart, 13, 0, 0, 0, 2.0);
		CV_ANCHOR(curves[k], &chart, 13, 0, 1, 3, 2.0);
		CV_ANCHOR(curves[k], &chart, 11, 3, 3, 4, 1.0);
	}

	/* the spec's own example position, in the middle of a linear span:
	   12:2+1/3 is 2 + 1/3 of 4 quarter notes in: p = 7/12 */
	cv_start("tempo 1:0 120\n");
	cv_scroll(12, 0, 0, 0, "1", "linear");
	cv_scroll(13, 0, 0, 0, "3", NULL);
	cv_notes();
	cv_note(12, 2, 1, 3, 'd');
	TKC_ACCEPT("12:2+1/3", &chart);
	CV_CHECK("12:2+1/3", &chart, 12);
	near_at(__FILE__, __LINE__, "12:2+1/3 is at p = 7/12",
		tkc_note(&chart, 0)->scroll, 1.0 + 2.0 * 7.0 / 12.0, 1e-12);

	/* three bars of 6/8 (3 quarter notes each), a span from 8:1 to 11:0 =
	   8.5 quarter notes, notes at fractions of a 6/8 beat */
	cv_start("tempo 1:0 100\n");
	cv_meter(8, 6, 8);
	cv_meter(11, 4, 4);
	cv_scroll(8, 1, 0, 0, "0.5", "ease 0.42 0 0.58 1");
	cv_scroll(11, 0, 0, 0, "1.5", NULL);
	cv_notes();
	cv_note(8, 1, 0, 0, 'd');
	cv_note(8, 1, 1, 3, 'k');
	cv_note(8, 2, 1, 2, 'd');
	cv_note(8, 5, 2, 3, 'k');
	cv_note(9, 0, 1, 5, 'd');
	cv_note(9, 3, 1, 7, 'd');
	cv_note(10, 4, 5, 12, 'k');
	cv_note(10, 5, 11, 12, 'd');
	cv_note(11, 0, 0, 0, 'k');
	TKC_ACCEPT("fractions in 6/8", &chart);
	CV_CHECK("fractions in 6/8", &chart, 11);
	return (0);
}
