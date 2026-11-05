/* B12: the progress is counted in quarter notes, so a tempo change inside
   the span (at a whole beat, at a fraction, at the span's own start and
   end) changes no speed: every note's and measure's scroll equals, bit for
   bit, the reference (which has no tempo in it) and the scroll of the same
   chart with no tempo change. The times still follow the tempo.
   Spec: CHART_FORMAT.md section 4b ("exact, and the same whatever the
   tempo"), section 4 (tempo lines). */
#include "curve_test.h"

static void	build(const char *tempos, const char *curve)
{
	cv_start("tempo 1:0 120\n");
	tja_add(tempos);
	cv_scroll(2, 0, 0, 0, "1", curve);
	cv_scroll(6, 0, 0, 0, "3", NULL);
	cv_notes();
	cv_fill(1, 7);
}

/* the times and bpm of every note, from the reference of tkc_test.h */
static void	times(const char *what, const t_chart *c)
{
	char		label[120];
	char		pos[32];
	unsigned	i;
	const t_cvn	*n;

	for (i = 0; i < g_cvn_n; i++)
	{
		n = &g_cvn[i];
		cv_pos_text(pos, sizeof pos, n->at.bar, n->at.beat, n->at.fn,
			n->at.fd);
		snprintf(label, sizeof label, "%s: t_s at %s", what, pos);
		near_at(__FILE__, __LINE__, label, tkc_note(c, i)->t_s,
			ref_time(n->at.bar, n->at.beat, n->at.fn, n->at.fd), TKC_TOL);
		snprintf(label, sizeof label, "%s: bpm at %s", what, pos);
		near_at(__FILE__, __LINE__, label, tkc_note(c, i)->bpm,
			ref_bpm(n->at.bar, n->at.beat, n->at.fn, n->at.fd), TKC_TOL);
	}
}

int	main(void)
{
	static const char *const	curves[] = {"linear", "ease 0.42 0 0.58 1",
		"ease 0 1 0 1"};
	t_chart						chart;
	unsigned					k;

	for (k = 0; k < COUNT(curves); k++)
	{
		/* no tempo change */
		build("", curves[k]);
		TKC_SNAP(curves[k], &g_snap_a);
		TKC_ACCEPT(curves[k], &chart);
		CV_CHECK("no tempo change", &chart, 7);

		/* three changes inside the span: whole beat, a fraction, a bar */
		build("tempo 3:1 200\ntempo 4:2+1/2 90\ntempo 5:0 60\n", curves[k]);
		TKC_SNAP(curves[k], &g_snap_b);
		TKC_ACCEPT(curves[k], &chart);
		CV_CHECK("tempo changes inside the span", &chart, 7);
		CV_SAME_SCROLL("with and without tempo changes", &g_snap_a, &g_snap_b);
		ref_reset();
		ref_tempo(1, 0, 0, 0, 120);
		ref_tempo(3, 1, 0, 0, 200);
		ref_tempo(4, 2, 1, 2, 90);
		ref_tempo(5, 0, 0, 0, 60);
		times("tempo changes inside the span", &chart);

		/* tempo changes exactly at the span's start and end, and a tempo
		   written after the scroll lines */
		cv_start("tempo 1:0 120\n");
		cv_scroll(2, 0, 0, 0, "1", curves[k]);
		cv_scroll(6, 0, 0, 0, "3", NULL);
		tja_add("tempo 6:0 240\ntempo 2:0 90\n");
		cv_notes();
		cv_fill(1, 7);
		TKC_SNAP(curves[k], &g_snap_b);
		TKC_ACCEPT(curves[k], &chart);
		CV_CHECK("tempo changes at A and at B", &chart, 7);
		CV_SAME_SCROLL("tempo at A and B", &g_snap_a, &g_snap_b);
		ref_reset();
		ref_tempo(1, 0, 0, 0, 120);
		ref_tempo(2, 0, 0, 0, 90);
		ref_tempo(6, 0, 0, 0, 240);
		times("tempo changes at A and at B", &chart);

		/* very different tempos, a tempo change in every bar of the span */
		build("tempo 2:1 1000\ntempo 3:1 0.5\ntempo 4:1 999999\n"
			"tempo 5:1 33.3\ntempo 5:3 480\n", curves[k]);
		TKC_SNAP(curves[k], &g_snap_b);
		TKC_ACCEPT(curves[k], &chart);
		CV_CHECK("a tempo change in every bar", &chart, 7);
		CV_SAME_SCROLL("a tempo change in every bar", &g_snap_a, &g_snap_b);
	}
	return (0);
}
