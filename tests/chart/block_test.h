/* tests/chart/block_test.h: shared by the B11 tests (patterns in the block
   form, quoted names). On top of tkc_test.h. Written from
   game/CHART_FORMAT.md section 6 and core/chart/CONTRACT.md B11, before the
   reader change. Expected positions are worked out by hand in each test (a
   comment shows the count) and turned into times by the reference of
   tkc_test.h, so the tests do not trust the reader's arithmetic. */
#ifndef BLOCK_TEST_H
# define BLOCK_TEST_H
# include "tkc_test.h"

# define COUNT(a) (sizeof (a) / sizeof (a)[0])

typedef struct s_bpos
{
	unsigned	bar;
	unsigned	beat;
	unsigned	fn;
	unsigned	fd;
}	t_bpos;

/* one expected note: kind, start, and for a roll or balloon its end (bar 0:
   no end) and a balloon's hits */
typedef struct s_bnote
{
	uint8_t		kind;
	t_bpos		at;
	t_bpos		end;
	uint32_t	hits;
}	t_bnote;

/* a hit note at BAR:BEAT+FN/FD (FD 0: a whole beat) */
# define NT(kind, bar, beat, fn, fd) \
	{kind, {bar, beat, fn, fd}, {0, 0, 0, 0}, 0}
/* a roll (CHART_ROLL or CHART_ROLL_BIG) and its end */
# define RL(kind, bar, beat, fn, fd, eb, ebeat, efn, efd) \
	{kind, {bar, beat, fn, fd}, {eb, ebeat, efn, efd}, 0}
/* a balloon of HITS and its end */
# define BL(bar, beat, fn, fd, hits, eb, ebeat, efn, efd) \
	{CHART_BALLOON, {bar, beat, fn, fd}, {eb, ebeat, efn, efd}, hits}

static inline double	blk_time(const t_bpos *p)
{
	return (ref_time(p->bar, p->beat, p->fn, p->fd));
}

/* the notes of `c` are exactly `w[0..n)`, in this order: counts, kinds,
   start and end times (within TKC_TOL), the bar, has_end, balloon hits.
   `what` names the test. The tempo, meters of the test are set in the
   reference first (ref_reset, ref_tempo, ref_meter) */
static inline void	blk_expect_at(const char *file, int line, const char *what,
						const t_chart *c, const t_bnote *w, unsigned n)
{
	char		label[160];
	unsigned	i;

	snprintf(label, sizeof label, "%.100s: note_count", what);
	if (tkc_course(c)->note_count != n)
	{
		char	a[16];
		char	b[16];

		snprintf(a, sizeof a, "%u", tkc_course(c)->note_count);
		snprintf(b, sizeof b, "%u", n);
		fail_fmt(file, line, label, a, b);
	}
	for (i = 0; i < n; i++)
	{
		const t_chart_note	*g = tkc_note(c, i);

		snprintf(label, sizeof label, "%.100s: note %u", what, i);
		note_at(file, line, c, i, w[i].kind, blk_time(&w[i].at), w[i].at.bar);
		if (w[i].end.bar == 0)
		{
			if (g->has_end)
				fail_fmt(file, line, label, "has an end", "no end");
			continue ;
		}
		if (!g->has_end)
			fail_fmt(file, line, label, "no end", "an end");
		near_at(file, line, label, g->end_s, blk_time(&w[i].end), TKC_TOL);
		if (w[i].kind == CHART_BALLOON && g->count != w[i].hits)
		{
			char	a[16];
			char	b[16];

			snprintf(a, sizeof a, "%u", g->count);
			snprintf(b, sizeof b, "%u", w[i].hits);
			fail_fmt(file, line, label, a, b);
		}
	}
}

# define BLK_EXPECT(what, c, w) \
	blk_expect_at(__FILE__, __LINE__, what, c, w, COUNT(w))

/* the line number a refusal names (any `chart.tkc: line N: <what>`) */
static inline int	blk_refused_line_at(const char *file, int src_line,
						const char *what)
{
	t_chart			chart;
	t_core_error	err;
	const char		*p;
	char			*end;
	long			n;

	if (run_tkc(&chart, &err))
		fail_fmt(file, src_line, what, "accepted", "refused");
	if (!starts_with(err.text, "chart.tkc: line "))
		fail_fmt(file, src_line, what, err.text, "chart.tkc: line N: ...");
	p = err.text + strlen("chart.tkc: line ");
	n = strtol(p, &end, 10);
	if (end == p || end[0] != ':' || end[1] != ' ' || end[2] == '\0')
		fail_fmt(file, src_line, what, err.text, "chart.tkc: line N: <what>");
	return ((int)n);
}

/* refused at line a, b or c (the spec does not say which of them for some
   refusals: a block left open, an `end` of nothing...). Pass 0 for unused. */
static inline void	blk_refuse_one_of_at(const char *file, int src_line,
						const char *what, int a, int b, int c)
{
	int		n = blk_refused_line_at(file, src_line, what);
	char	got[64];
	char	want[96];

	if (n == a || n == b || n == c)
		return ;
	snprintf(got, sizeof got, "line %d", n);
	snprintf(want, sizeof want, "line %d, %d or %d", a, b, c);
	fail_fmt(file, src_line, what, got, want);
}

# define BLK_REFUSE_ONE_OF(what, a, b, c) \
	blk_refuse_one_of_at(__FILE__, __LINE__, what, a, b, c)

/* a cap refusal: no line, `chart.tkc: <tail>...` */
static inline void	blk_over_at(const char *file, int src_line,
						const char *what, const char *tail)
{
	t_chart			chart;
	t_core_error	err;
	char			want[128];

	if (run_tkc(&chart, &err))
		fail_fmt(file, src_line, what, "accepted", "refused");
	snprintf(want, sizeof want, "chart.tkc: %s", tail);
	if (strncmp(err.text, want, strlen(want)) != 0)
		fail_fmt(file, src_line, what, err.text, want);
}

# define BLK_OVER(what, tail) blk_over_at(__FILE__, __LINE__, what, tail)

/* the text built so far with every LF turned into CRLF */
static inline void	blk_to_crlf(void)
{
	static char	tmp[TEXT_CAP];
	size_t		i;
	size_t		n = 0;

	for (i = 0; i < g_len; i++)
	{
		if (g_text[i] == '\n')
			tmp[n++] = '\r';
		tmp[n++] = g_text[i];
	}
	memcpy(g_text, tmp, n);
	g_len = n;
	g_text[n] = '\0';
}

#endif
