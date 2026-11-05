/* tests/chart/tkc_test.h: shared by the chart.tkc tests (G-006, B7-B10).
   Builds a chart.tkc in memory on top of chart_test.h, reads it through
   chart_init, and checks the result. Written from game/CHART_FORMAT.md
   sections 1-6 and core/chart/CONTRACT.md B7-B10, before the reader.

   Refusals: the contract pins `chart.tkc: line N: <what>`, the line N
   (CHART_FORMAT.md 6b) and the words `two notes at BAR:BEAT`. So a refusal
   test checks the prefix `chart.tkc: line `, the exact line N and that
   <what> is not empty; only `two notes at ...` is checked word for word.
   Other wording may change (manager's decision, 2026-11-05). */
#ifndef TKC_TEST_H
# define TKC_TEST_H
# include "chart_test.h"

# define TKC_NAME "chart.tkc"
# define TKC_ID "0123456789abcdef0123456789abcdef"
# define TKC_SHA "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
# define TKC_ANY_LINE (-1)
# define TKC_HEAD_LINES 11
# define TKC_TOL 1e-9

/* what a reader sees after the header every test starts with:
   line 1 magic, lines 2..11 the ten required keys, in this order */
static const char *const	g_tkc_keys[10] = {"id", "title", "audio",
	"audio-sha256", "rate", "offset", "name", "kind", "level", "source"};
static const char *const	g_tkc_vals[10] = {TKC_ID, "Test song", "song.ogg",
	TKC_SHA, "48000", "0", "my Oni", "oni", "7", "made"};

static inline int	tkc_key_line(const char *key)
{
	int	i;

	for (i = 0; i < 10; i++)
		if (strcmp(g_tkc_keys[i], key) == 0)
			return (i + 2);
	FAIL("tkc_key_line: not a header key");
	return (0);
}

/* the magic line and the ten keys; `key` is given another value, or left
   out when `value` is NULL. `key` NULL changes nothing */
static inline void	tkc_begin(const char *key, const char *value)
{
	int	i;

	tja_reset();
	tja_add("taiko-chart 1\n");
	for (i = 0; i < 10; i++)
	{
		if (key != NULL && strcmp(key, g_tkc_keys[i]) == 0)
		{
			if (value == NULL)
				continue ;
			tja_add(g_tkc_keys[i]);
			tja_add(": ");
			tja_add(value);
			tja_add("\n");
			continue ;
		}
		tja_add(g_tkc_keys[i]);
		tja_add(": ");
		tja_add(g_tkc_vals[i]);
		tja_add("\n");
	}
}

/* the usual start: the header, then `body` (timing lines, notes) */
static inline void	tkc_make(const char *body)
{
	tkc_begin(NULL, NULL);
	tja_add(body);
}

# define TKC_T120 "tempo 1:0 120\n"

static inline bool	run_tkc(t_chart *chart, t_core_error *err)
{
	t_core_file	file;

	file.name = TKC_NAME;
	file.bytes = g_text;
	file.len = g_len;
	return (run_files(&file, 1, chart, err));
}

/* the text built so far must be accepted */
static inline void	tkc_accept_at(const char *file, int src_line,
						const char *what, t_chart *chart)
{
	t_core_error	err;

	if (!run_tkc(chart, &err))
		fail_fmt(file, src_line, what, err.text, "accepted");
}

# define TKC_ACCEPT(what, chart) tkc_accept_at(__FILE__, __LINE__, what, chart)

/* the text built so far must be refused with `chart.tkc: line N: <what>`.
   `pinned`: the wording is in the contract, so it is always exact */
static inline void	tkc_refuse_at(const char *file, int src_line,
						const char *what, int line, const char *text,
						bool pinned)
{
	t_chart			chart;
	t_core_error	err;
	char			want[300];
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
	if (line != TKC_ANY_LINE && n != line)
	{
		snprintf(want, sizeof want, "chart.tkc: line %d: ...", line);
		fail_fmt(file, src_line, what, err.text, want);
	}
	if (text != NULL && pinned)
	{
		if (line == TKC_ANY_LINE)
			snprintf(want, sizeof want, "chart.tkc: line %ld: %s", n, text);
		else
			snprintf(want, sizeof want, "chart.tkc: line %d: %s", line, text);
		if (strcmp(err.text, want) != 0)
			fail_fmt(file, src_line, what, err.text, want);
	}
}

# define TKC_REFUSE(what, line) \
	tkc_refuse_at(__FILE__, __LINE__, what, line, NULL, false)
# define TKC_REFUSE_PINNED(what, line, text) \
	tkc_refuse_at(__FILE__, __LINE__, what, line, text, true)

/* a body (after the ten-key header) with `@@` in a comment on the line that
   must be named: `... # @@`. Refused at that line. */
static inline void	tkc_refuse_marked_at(const char *file, int src_line,
						const char *what, const char *body, const char *text,
						bool pinned)
{
	const char	*mark = strstr(body, "@@");
	const char	*p;
	int			line = TKC_HEAD_LINES + 1;

	if (mark == NULL)
		fail_fmt(file, src_line, what, "no @@ in the body", "a marked line");
	for (p = body; p < mark; p++)
		if (*p == '\n')
			line++;
	tkc_make(body);
	tkc_refuse_at(file, src_line, what, line, text, pinned);
}

# define TKC_REFUSE_BODY(what, body) \
	tkc_refuse_marked_at(__FILE__, __LINE__, what, body, NULL, false)
# define TKC_REFUSE_BODY_PINNED(what, body, text) \
	tkc_refuse_marked_at(__FILE__, __LINE__, what, body, text, true)

/* the header with one key changed (or left out), then a minimal chart */
static inline void	tkc_refuse_key_at(const char *file, int src_line,
						const char *what, const char *key, const char *value,
						int line, const char *text)
{
	tkc_begin(key, value);
	tja_add(TKC_T120 "notes\n1:0 d\n");
	tkc_refuse_at(file, src_line, what, line, text, false);
}

# define TKC_REFUSE_KEY(what, key, value) \
	tkc_refuse_key_at(__FILE__, __LINE__, what, key, value, \
		tkc_key_line(key), NULL)

/* a missing key names the last header line (6b): with one key left out the
   header is the magic and nine keys, lines 1..10 */
# define TKC_REFUSE_MISSING(what, key) \
	tkc_refuse_key_at(__FILE__, __LINE__, what, key, NULL, \
		TKC_HEAD_LINES - 1, NULL)

/* the number of the file's last line, as built so far */
static inline int	tkc_last_line(void)
{
	int		n = 0;
	size_t	i;

	for (i = 0; i < g_len; i++)
		if (g_text[i] == '\n')
			n++;
	if (g_len > 0 && g_text[g_len - 1] != '\n')
		n++;
	return (n);
}

/* ---- reading what the reader made ---- */

static inline const t_chart_course	*tkc_course(const t_chart *c)
{
	return (chart_course(c, 0));
}

static inline const t_chart_note	*tkc_note(const t_chart *c, uint32_t i)
{
	return (chart_note(c, chart_course(c, 0), i));
}

static inline const t_chart_measure	*tkc_measure(const t_chart *c, uint32_t i)
{
	return (chart_measure(c, chart_course(c, 0), i));
}

static inline void	near_at(const char *file, int line, const char *what,
						double got, double want, double tol)
{
	char	a[40];
	char	b[40];

	if (fabs(got - want) <= tol)
		return ;
	snprintf(a, sizeof a, "%.17g", got);
	snprintf(b, sizeof b, "%.17g", want);
	fail_fmt(file, line, what, a, b);
}

# define CHECK_NEAR(got, want, what) \
	near_at(__FILE__, __LINE__, what, (double)(got), (double)(want), TKC_TOL)

/* one note: kind, time (within TKC_TOL), measure */
static inline void	note_at(const char *file, int line, const t_chart *c,
						uint32_t i, uint8_t kind, double t, uint32_t m)
{
	char				what[48];
	const t_chart_note	*n = tkc_note(c, i);

	snprintf(what, sizeof what, "note %u kind", i);
	if (n->kind != kind)
		fail_fmt(file, line, what, "other kind", "the kind written");
	snprintf(what, sizeof what, "note %u t_s", i);
	near_at(file, line, what, n->t_s, t, TKC_TOL);
	snprintf(what, sizeof what, "note %u measure", i);
	if (n->measure != m)
	{
		char	a[16];
		char	b[16];

		snprintf(a, sizeof a, "%u", n->measure);
		snprintf(b, sizeof b, "%u", m);
		fail_fmt(file, line, what, a, b);
	}
}

# define CHECK_NOTE(c, i, kind, t, m) \
	note_at(__FILE__, __LINE__, c, i, kind, t, m)

/* ---- a reference for times, worked out on its own (long double,
   quarter notes) so the tests do not trust the reader's arithmetic ---- */

typedef struct s_rmeter
{
	unsigned	bar;
	unsigned	num;
	unsigned	den;
}	t_rmeter;

typedef struct s_rtempo
{
	unsigned	bar;
	unsigned	beat;
	unsigned	fn;
	unsigned	fd;
	double		bpm;
}	t_rtempo;

static t_rmeter		g_rm[64];
static unsigned		g_rm_n;
static t_rtempo		g_rt[64];
static unsigned		g_rt_n;

static inline void	ref_reset(void)
{
	g_rm_n = 0;
	g_rt_n = 0;
}

/* in ascending order of bar */
static inline void	ref_meter(unsigned bar, unsigned num, unsigned den)
{
	g_rm[g_rm_n].bar = bar;
	g_rm[g_rm_n].num = num;
	g_rm[g_rm_n].den = den;
	g_rm_n++;
}

/* in ascending order of position; the first is at 1:0 */
static inline void	ref_tempo(unsigned bar, unsigned beat, unsigned fn,
						unsigned fd, double bpm)
{
	g_rt[g_rt_n].bar = bar;
	g_rt[g_rt_n].beat = beat;
	g_rt[g_rt_n].fn = fn;
	g_rt[g_rt_n].fd = fd;
	g_rt[g_rt_n].bpm = bpm;
	g_rt_n++;
}

static inline void	ref_meter_at(unsigned bar, unsigned *num, unsigned *den)
{
	unsigned	i;

	*num = 4;
	*den = 4;
	for (i = 0; i < g_rm_n; i++)
	{
		if (g_rm[i].bar > bar)
			break ;
		*num = g_rm[i].num;
		*den = g_rm[i].den;
	}
}

/* quarter notes from 1:0 to bar:beat+fn/fd */
static inline long double	ref_qn(unsigned bar, unsigned beat, unsigned fn,
								unsigned fd)
{
	long double	q = 0;
	unsigned	b;
	unsigned	num;
	unsigned	den;

	for (b = 1; b < bar; b++)
	{
		ref_meter_at(b, &num, &den);
		q += (long double)num * 4.0L / (long double)den;
	}
	ref_meter_at(bar, &num, &den);
	q += ((long double)beat + (fd ? (long double)fn / (long double)fd : 0.0L))
		* 4.0L / (long double)den;
	return (q);
}

/* seconds from 1:0 (not the audio offset) */
static inline double	ref_time(unsigned bar, unsigned beat, unsigned fn,
							unsigned fd)
{
	long double	q = ref_qn(bar, beat, fn, fd);
	long double	t = 0;
	long double	from;
	long double	to;
	unsigned	i;

	for (i = 0; i < g_rt_n; i++)
	{
		from = ref_qn(g_rt[i].bar, g_rt[i].beat, g_rt[i].fn, g_rt[i].fd);
		if (q <= from)
			break ;
		to = q;
		if (i + 1 < g_rt_n)
		{
			long double	next = ref_qn(g_rt[i + 1].bar, g_rt[i + 1].beat,
					g_rt[i + 1].fn, g_rt[i + 1].fd);

			if (next < to)
				to = next;
		}
		t += (to - from) * 60.0L / (long double)g_rt[i].bpm;
	}
	return ((double)t);
}

/* the tempo in force at a position (a change at the position counts) */
static inline double	ref_bpm(unsigned bar, unsigned beat, unsigned fn,
							unsigned fd)
{
	long double	q = ref_qn(bar, beat, fn, fd);
	double		bpm = g_rt_n ? g_rt[0].bpm : 120.0;
	unsigned	i;

	for (i = 0; i < g_rt_n; i++)
		if (ref_qn(g_rt[i].bar, g_rt[i].beat, g_rt[i].fn, g_rt[i].fd) <= q)
			bpm = g_rt[i].bpm;
	return (bpm);
}

/* ---- generated text ---- */

static inline unsigned	tkc_gcd(unsigned a, unsigned b)
{
	unsigned	t;

	while (b != 0)
	{
		t = a % b;
		a = b;
		b = t;
	}
	return (a);
}

/* a note line on a grid of 1/8 beat in 4/4: 32 slots a bar. Slot 0 is 1:0 */
static inline void	tkc_add_slot_note(unsigned slot, char type)
{
	char		buf[64];
	unsigned	bar = slot / 32 + 1;
	unsigned	in_bar = slot % 32;
	unsigned	beat = in_bar / 8;
	unsigned	r = in_bar % 8;
	unsigned	g;

	if (r == 0)
		snprintf(buf, sizeof buf, "%u:%u %c\n", bar, beat, type);
	else
	{
		g = tkc_gcd(r, 8);
		snprintf(buf, sizeof buf, "%u:%u+%u/%u %c\n", bar, beat, r / g,
			8 / g, type);
	}
	tja_add(buf);
}

/* ---- two parses side by side: the arena is reused by every chart_init,
   so what a test compares later is copied out first ---- */

# define SNAP_CAP 1024

typedef struct s_snap
{
	t_chart_course	course;
	double			offset_s;
	uint32_t		groups;
	t_chart_note	notes[SNAP_CAP];
	t_chart_measure	measures[SNAP_CAP];
}	t_snap;

static inline void	snap_take(t_snap *s, const t_chart *c)
{
	uint32_t	i;

	if (c->course_count != 1)
		FAIL("snap_take: not one course");
	s->course = *chart_course(c, 0);
	if (s->course.note_count > SNAP_CAP || s->course.measure_count > SNAP_CAP)
		FAIL("snap_take: chart too long for a snapshot");
	for (i = 0; i < s->course.note_count; i++)
		s->notes[i] = *tkc_note(c, i);
	for (i = 0; i < s->course.measure_count; i++)
		s->measures[i] = *tkc_measure(c, i);
	s->offset_s = c->offset_s;
	s->groups = c->group_count;
}

# define SNAP_U(a, b, what) CHECK_U(a, b, what)

/* the same notes and measures: counts, kinds, ends, the course's end_s and
   the rest equal, times within TKC_TOL (B10) */
static inline void	snap_same_at(const char *file, int line, const char *what,
						const t_snap *a, const t_snap *b)
{
	char		w[200];
	uint32_t	i;

	snprintf(w, sizeof w, "%.100s: course name", what);
	if (strcmp(a->course.name, b->course.name) != 0)
		fail_fmt(file, line, w, a->course.name, b->course.name);
	snprintf(w, sizeof w, "%.100s: course base", what);
	if (strcmp(a->course.base, b->course.base) != 0)
		fail_fmt(file, line, w, a->course.base, b->course.base);
	snprintf(w, sizeof w, "%.100s: course level", what);
	if (strcmp(a->course.level, b->course.level) != 0)
		fail_fmt(file, line, w, a->course.level, b->course.level);
	snprintf(w, sizeof w, "%.100s: course bpm", what);
	near_at(file, line, w, a->course.bpm, b->course.bpm, TKC_TOL);
	snprintf(w, sizeof w, "%.100s: course end_s", what);
	near_at(file, line, w, a->course.end_s, b->course.end_s, TKC_TOL);
	snprintf(w, sizeof w, "%.100s: offset_s", what);
	near_at(file, line, w, a->offset_s, b->offset_s, TKC_TOL);
	snprintf(w, sizeof w, "%.100s: group_count", what);
	if (a->groups != b->groups || a->course.group_count != b->course.group_count)
		fail_fmt(file, line, w, "differs", "equal");
	snprintf(w, sizeof w, "%.100s: note_count", what);
	if (a->course.note_count != b->course.note_count)
	{
		char	x[16];
		char	y[16];

		snprintf(x, sizeof x, "%u", a->course.note_count);
		snprintf(y, sizeof y, "%u", b->course.note_count);
		fail_fmt(file, line, w, x, y);
	}
	snprintf(w, sizeof w, "%.100s: measure_count", what);
	if (a->course.measure_count != b->course.measure_count)
	{
		char	x[16];
		char	y[16];

		snprintf(x, sizeof x, "%u", a->course.measure_count);
		snprintf(y, sizeof y, "%u", b->course.measure_count);
		fail_fmt(file, line, w, x, y);
	}
	for (i = 0; i < a->course.note_count; i++)
	{
		const t_chart_note	*p = &a->notes[i];
		const t_chart_note	*q = &b->notes[i];

		snprintf(w, sizeof w, "%.100s: note %u kind", what, i);
		if (p->kind != q->kind)
			fail_fmt(file, line, w, "differs", "equal");
		snprintf(w, sizeof w, "%.100s: note %u t_s", what, i);
		near_at(file, line, w, p->t_s, q->t_s, TKC_TOL);
		snprintf(w, sizeof w, "%.100s: note %u has_end", what, i);
		if (p->has_end != q->has_end)
			fail_fmt(file, line, w, "differs", "equal");
		snprintf(w, sizeof w, "%.100s: note %u end_s", what, i);
		near_at(file, line, w, p->end_s, q->end_s, TKC_TOL);
		snprintf(w, sizeof w, "%.100s: note %u bpm", what, i);
		near_at(file, line, w, p->bpm, q->bpm, TKC_TOL);
		snprintf(w, sizeof w, "%.100s: note %u scroll", what, i);
		near_at(file, line, w, p->scroll, q->scroll, TKC_TOL);
		snprintf(w, sizeof w, "%.100s: note %u measure", what, i);
		if (p->measure != q->measure)
			fail_fmt(file, line, w, "differs", "equal");
		snprintf(w, sizeof w, "%.100s: note %u gogo", what, i);
		if (p->gogo != q->gogo)
			fail_fmt(file, line, w, "differs", "equal");
		snprintf(w, sizeof w, "%.100s: note %u count", what, i);
		if (p->count != q->count)
			fail_fmt(file, line, w, "differs", "equal");
		snprintf(w, sizeof w, "%.100s: note %u group", what, i);
		if (p->group != q->group)
			fail_fmt(file, line, w, "differs", "equal");
		snprintf(w, sizeof w, "%.100s: note %u branch", what, i);
		if (p->branch != q->branch)
			fail_fmt(file, line, w, "differs", "equal");
	}
	for (i = 0; i < a->course.measure_count; i++)
	{
		const t_chart_measure	*p = &a->measures[i];
		const t_chart_measure	*q = &b->measures[i];

		snprintf(w, sizeof w, "%.100s: measure %u m", what, i);
		if (p->m != q->m)
			fail_fmt(file, line, w, "differs", "equal");
		snprintf(w, sizeof w, "%.100s: measure %u t_s", what, i);
		near_at(file, line, w, p->t_s, q->t_s, TKC_TOL);
		snprintf(w, sizeof w, "%.100s: measure %u bpm", what, i);
		near_at(file, line, w, p->bpm, q->bpm, TKC_TOL);
		snprintf(w, sizeof w, "%.100s: measure %u scroll", what, i);
		near_at(file, line, w, p->scroll, q->scroll, TKC_TOL);
		snprintf(w, sizeof w, "%.100s: measure %u gogo", what, i);
		if (p->gogo != q->gogo)
			fail_fmt(file, line, w, "differs", "equal");
	}
}

# define SNAP_SAME(what, a, b) snap_same_at(__FILE__, __LINE__, what, a, b)

static t_snap	g_snap_a __attribute__((unused));
static t_snap	g_snap_b __attribute__((unused));

/* the text built so far, read as chart.tkc into `s` (accepted) */
static inline void	tkc_snap_at(const char *file, int line, const char *what,
						t_snap *s)
{
	t_chart	chart;

	tkc_accept_at(file, line, what, &chart);
	snap_take(s, &chart);
}

# define TKC_SNAP(what, s) tkc_snap_at(__FILE__, __LINE__, what, s)

#endif
