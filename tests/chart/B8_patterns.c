/* B8 (+ spec section 6): a `pattern` is a named rhythm of cells on a grid of
   1/N beat (d k D K, `.` a rest, `|` only for reading); `use NAME POS...`
   puts it at each POS. The notes a file plays are the `notes` lines plus
   every use expanded, in time order. Cells may run past a bar line.
   Spec: CHART_FORMAT.md section 6. */
#include "tkc_test.h"

typedef struct s_want
{
	unsigned	bar;
	unsigned	beat;
	unsigned	fn;
	unsigned	fd;
	uint8_t		kind;
}	t_want;

static void	expect_notes(const t_chart *c, const t_want *w, unsigned n,
				const char *what)
{
	unsigned	i;

	CHECK_U(tkc_course(c)->note_count, n, what);
	for (i = 0; i < n; i++)
		CHECK_NOTE(c, i, w[i].kind, ref_time(w[i].bar, w[i].beat, w[i].fn,
				w[i].fd), w[i].bar);
}

/* a pattern of two cells at every grid the spec allows */
static void	grid(unsigned n)
{
	t_chart	chart;
	char	line[64];

	ref_reset();
	ref_tempo(1, 0, 0, 0, 120);
	snprintf(line, sizeof line, "pattern P 1/%u d k\nuse P 1:0\nnotes\n", n);
	tkc_make(TKC_T120);
	tja_add(line);
	TKC_ACCEPT(line, &chart);
	CHECK_U(tkc_course(&chart)->note_count, 2, line);
	CHECK_NOTE(&chart, 0, CHART_DON, 0.0, 1);
	CHECK_NOTE(&chart, 1, CHART_KA, 0.5 / (double)n, 1);
}

int	main(void)
{
	t_chart	chart;

	/* the spec's own pattern: 1/4 grid, 8 cells = two beats */
	ref_reset();
	ref_tempo(1, 0, 0, 0, 120);
	{
		static const t_want	w[] = {
			{1, 0, 0, 0, CHART_DON}, {1, 0, 1, 2, CHART_DON},
			{1, 0, 3, 4, CHART_KA}, {1, 1, 0, 0, CHART_DON},
			{1, 1, 1, 4, CHART_KA}, {1, 1, 1, 2, CHART_KA},
		};

		tkc_make(TKC_T120 "pattern A 1/4  d . d k | d k k .\nuse A 1:0\nnotes\n");
		TKC_ACCEPT("spec pattern", &chart);
		expect_notes(&chart, w, 6, "spec pattern");
	}

	/* the same without the `|`, and with big notes */
	tkc_make(TKC_T120 "pattern A 1/4 d . d k d k k .\nuse A 1:0\nnotes\n");
	TKC_SNAP("no bar", &g_snap_a);
	tkc_make(TKC_T120 "pattern A 1/4 d . d k | d k k . |\nuse A 1:0\nnotes\n");
	TKC_SNAP("bars", &g_snap_b);
	SNAP_SAME("`|` means nothing", &g_snap_a, &g_snap_b);
	CHECK_U(g_snap_a.course.note_count, 6, "6 notes");

	tkc_make(TKC_T120 "pattern B 1/2 D K . d\nuse B 2:0\nnotes\n");
	TKC_ACCEPT("big cells", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 3, "D K . d");
	CHECK_NOTE(&chart, 0, CHART_DON_BIG, 2.0, 2);
	CHECK_NOTE(&chart, 1, CHART_KA_BIG, 2.25, 2);
	CHECK_NOTE(&chart, 2, CHART_DON, 2.75, 2);

	/* every grid the spec allows: N in 1, 2, 3, 4, 6, 8, 12, 16 */
	grid(1);
	grid(2);
	grid(3);
	grid(4);
	grid(6);
	grid(8);
	grid(12);
	grid(16);

	/* a triplet pattern, then a 1/12 pattern with a rest run */
	{
		static const t_want	w[] = {
			{1, 0, 0, 0, CHART_DON}, {1, 0, 1, 3, CHART_DON},
			{1, 0, 2, 3, CHART_DON}, {1, 1, 0, 0, CHART_KA},
			{1, 1, 1, 3, CHART_KA}, {1, 1, 2, 3, CHART_KA},
		};

		tkc_make(TKC_T120 "pattern T 1/3 d d d k k k\nuse T 1:0\nnotes\n");
		TKC_ACCEPT("triplets", &chart);
		expect_notes(&chart, w, 6, "triplets");
	}
	{
		static const t_want	w[] = {
			{1, 0, 0, 0, CHART_DON}, {1, 0, 5, 12, CHART_KA},
			{1, 0, 11, 12, CHART_DON_BIG},
		};

		tkc_make(TKC_T120 "pattern S 1/12 d . . . . k . . . . . D\nuse S 1:0\nnotes\n");
		TKC_ACCEPT("1/12", &chart);
		expect_notes(&chart, w, 3, "1/12 pattern");
	}

	/* many uses at once: every use places the same rhythm (linked) */
	tkc_make(TKC_T120 "pattern A 1/4 d . d k | d k k .\nuse A 1:0 3:0 5:2\nnotes\n");
	TKC_ACCEPT("three uses", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 18, "3 uses of 6 notes");
	{
		static const unsigned	bars[3] = {1, 3, 5};
		static const unsigned	beats[3] = {0, 0, 2};
		unsigned				u;
		unsigned				k;

		for (u = 0; u < 3; u++)
			for (k = 0; k < 6; k++)
			{
				const t_chart_note	*a = tkc_note(&chart, k);
				const t_chart_note	*b = tkc_note(&chart, u * 6 + k);
				double				start;

				start = ref_time(bars[u], beats[u], 0, 0);
				CHECK_U(b->kind, a->kind, "same kinds in every use");
				CHECK_NEAR(b->t_s - start, a->t_s, "same offsets in every use");
			}
	}

	/* two `use` lines of the same pattern, and a second pattern */
	tkc_make(TKC_T120 "pattern A 1/2 d k\npattern B 1/2 k d\nuse A 1:0\nuse B 2:0 3:0\nuse A 4:0\nnotes\n");
	TKC_ACCEPT("two patterns", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 8, "4 uses of 2 notes");
	CHECK_U(tkc_note(&chart, 0)->kind, CHART_DON, "A first");
	CHECK_U(tkc_note(&chart, 2)->kind, CHART_KA, "B first");
	CHECK_U(tkc_note(&chart, 4)->kind, CHART_KA, "B at bar 3");
	CHECK_U(tkc_note(&chart, 6)->kind, CHART_DON, "A at bar 4");

	/* the notes lines and the uses together, in time order */
	ref_reset();
	ref_tempo(1, 0, 0, 0, 120);
	{
		static const t_want	w[] = {
			{1, 0, 0, 0, CHART_DON_BIG}, {1, 1, 1, 4, CHART_KA_BIG},
			{1, 2, 0, 0, CHART_DON}, {1, 3, 0, 0, CHART_KA},
			{3, 0, 0, 0, CHART_ROLL}, {3, 2, 0, 0, CHART_DON},
			{3, 3, 0, 0, CHART_KA},
		};

		tkc_make(TKC_T120 "pattern B 1/2 d . k\nuse B 1:2 3:2\nnotes\n"
			"3:0 roll to 3:1\n1:0 D\n1:1+1/4 K\n");
		TKC_ACCEPT("notes and uses", &chart);
		expect_notes(&chart, w, 7, "notes and uses in time order");
		CHECK_U(tkc_note(&chart, 4)->has_end, 1, "the roll keeps its end");
		CHECK_NEAR(tkc_note(&chart, 4)->end_s, 4.5, "roll end 3:1");
	}

	/* cells run past a bar line: grid 1/1, three cells from 1:3 reach bar 2 */
	ref_reset();
	ref_tempo(1, 0, 0, 0, 120);
	{
		static const t_want	w[] = {
			{1, 3, 0, 0, CHART_DON}, {2, 0, 0, 0, CHART_KA},
			{2, 1, 0, 0, CHART_DON_BIG},
		};

		tkc_make(TKC_T120 "pattern P 1/1 d k D\nuse P 1:3\nnotes\n");
		TKC_ACCEPT("across a bar line", &chart);
		expect_notes(&chart, w, 3, "pattern across a bar line");
	}
	/* in a 6/8 chart a beat is an eighth: 1/1 cells from 1:5 reach bar 2 */
	ref_reset();
	ref_tempo(1, 0, 0, 0, 120);
	ref_meter(1, 6, 8);
	{
		static const t_want	w[] = {
			{1, 5, 0, 0, CHART_DON}, {2, 0, 0, 0, CHART_KA},
			{2, 1, 0, 0, CHART_DON},
		};

		tkc_make(TKC_T120 "meter 1 6/8\npattern P 1/1 d k d\nuse P 1:5\nnotes\n");
		TKC_ACCEPT("across a 6/8 bar line", &chart);
		expect_notes(&chart, w, 3, "pattern across a 6/8 bar line");
	}

	/* rests only, and a pattern never used: no notes from them */
	tkc_make(TKC_T120 "pattern R 1/4 . . . .\npattern U 1/4 d d d d\nuse R 1:0\nnotes\n2:0 d\n");
	TKC_ACCEPT("rests and unused", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 1, "only the notes line plays");
	CHECK_NOTE(&chart, 0, CHART_DON, 2.0, 2);

	/* a chart made of uses alone: `notes` with nothing under it */
	tkc_make(TKC_T120 "pattern A 1/2 d k\nuse A 1:0\nnotes\n");
	TKC_ACCEPT("uses only", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 2, "uses only");

	/* names are one word: digits, dashes, underscores */
	tkc_make(TKC_T120 "pattern intro_beat-2 1/4 d k\nuse intro_beat-2 1:0\nnotes\n");
	TKC_ACCEPT("a name with - and _", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 2, "named intro_beat-2");

	/* a pattern at the end of a long chart: the cells' bar is counted */
	tkc_make(TKC_T120 "pattern A 1/4 d d\nuse A 500:0\nnotes\n");
	TKC_ACCEPT("far use", &chart);
	CHECK_NOTE(&chart, 0, CHART_DON, 998.0, 500);
	CHECK_U(tkc_course(&chart)->measure_count, 500, "measures reach the use");
	return (0);
}
