/* tests/chart/curve_test.h: shared by the B12 tests (G-007, speed curves).
   On top of block_test.h / tkc_test.h. Written from game/CHART_FORMAT.md
   sections 4 and 4b and core/chart/CONTRACT.md B12, from the spec only.

   What the reference does (section 4b, written out here, not taken from
   the reader):
   - progress p of a position P in the span A..B: p = q(P-A) / q(B-A),
     q a length in quarter notes (a bar of NUM/DEN is 4*NUM/DEN). The test
     keeps q as an exact fraction of two integers, so p is one division of
     two integers that doubles hold exactly: the correctly rounded value of
     the exact ratio (nothing accumulates).
   - u by bisection: lo = 0, hi = 1, 64 times m = (lo + hi) / 2, if x(m) < p
     then lo = m else hi = m; u = (lo + hi) / 2. With w = 1 - u,
     x(u) = 3*w*w*u*X1 + 3*w*u*u*X2 + u*u*u (y the same with Y1, Y2), in
     doubles, in this order. Speed = a + (b - a) * y(u).
   - a position takes the speed of the last `scroll` line at or before it
     (so at B the next line rules); before the first line the speed is 1.
   Everything is compared with memcmp: bit for bit, as the contract says.

   How a test is written: cv_start("tempo ..."), then cv_meter / cv_scroll
   (they write the line and keep it), `pattern` and `use` lines with
   tja_add, cv_notes(), then cv_note / cv_note_s (they write the line and
   keep the position) or cv_expect (a position that comes from a `use`:
   nothing is written). TKC_ACCEPT, then CV_CHECK compares every note and
   every measure with the reference. */
#ifndef CURVE_TEST_H
# define CURVE_TEST_H
# include "block_test.h"

/* ---- exact fractions ---- */

typedef struct s_rat
{
	long long	n;
	long long	d;
}	t_rat;

static inline long long	cv_gcd(long long a, long long b)
{
	long long	t;

	if (a < 0)
		a = -a;
	if (b < 0)
		b = -b;
	while (b != 0)
	{
		t = a % b;
		a = b;
		b = t;
	}
	return (a);
}

static inline t_rat	cv_rat(long long n, long long d)
{
	t_rat		r;
	long long	g;

	if (d < 0)
	{
		n = -n;
		d = -d;
	}
	g = cv_gcd(n, d);
	if (g == 0)
		g = 1;
	r.n = n / g;
	r.d = d / g;
	return (r);
}

static inline t_rat	cv_add(t_rat a, t_rat b)
{
	return (cv_rat(a.n * b.d + b.n * a.d, a.d * b.d));
}

static inline t_rat	cv_sub(t_rat a, t_rat b)
{
	return (cv_rat(a.n * b.d - b.n * a.d, a.d * b.d));
}

static inline int	cv_cmp(t_rat a, t_rat b)
{
	long long	x = a.n * b.d;
	long long	y = b.n * a.d;

	return ((x > y) - (x < y));
}

/* ---- meters, in quarter notes ---- */

typedef struct s_cvm
{
	unsigned	bar;
	unsigned	num;
	unsigned	den;
}	t_cvm;

static t_cvm		g_cvm[32];
static unsigned		g_cvm_n;

static inline void	cv_pos_text(char *buf, size_t cap, unsigned bar,
						unsigned beat, unsigned fn, unsigned fd)
{
	if (fd == 0)
		snprintf(buf, cap, "%u:%u", bar, beat);
	else
		snprintf(buf, cap, "%u:%u+%u/%u", bar, beat, fn, fd);
}

static inline void	cv_meter_of(unsigned bar, unsigned *num, unsigned *den)
{
	unsigned	i;

	*num = 4;
	*den = 4;
	for (i = 0; i < g_cvm_n; i++)
	{
		if (g_cvm[i].bar > bar)
			break ;
		*num = g_cvm[i].num;
		*den = g_cvm[i].den;
	}
}

/* quarter notes from 1:0 to bar:beat+fn/fd (fd 0: a whole beat) */
static inline t_rat	cv_qp(unsigned bar, unsigned beat, unsigned fn,
						unsigned fd)
{
	t_rat		q = cv_rat(0, 1);
	unsigned	b;
	unsigned	num;
	unsigned	den;
	long long	fnn = fd != 0 ? (long long)fn : 0;
	long long	fdd = fd != 0 ? (long long)fd : 1;

	for (b = 1; b < bar; b++)
	{
		cv_meter_of(b, &num, &den);
		q = cv_add(q, cv_rat(4LL * num, den));
	}
	cv_meter_of(bar, &num, &den);
	return (cv_add(q, cv_rat(4LL * ((long long)beat * fdd + fnn),
				(long long)den * fdd)));
}

/* ---- the scroll lines ---- */

typedef struct s_cvl
{
	t_bpos	at;
	t_rat	q;
	double	x;
	int		ease;
	double	c[4];	/* X1 Y1 X2 Y2 */
}	t_cvl;

static t_cvl		g_cvl[32];
static unsigned		g_cvl_n;

/* the notes a chart must have, in time order */
typedef struct s_cvn
{
	t_bpos	at;
	t_rat	q;
}	t_cvn;

static t_cvn		g_cvn[512];
static unsigned		g_cvn_n;

/* the header, then `timing` (tempo lines...); forgets every line kept */
static inline void	cv_start(const char *timing)
{
	tkc_begin(NULL, NULL);
	tja_add(timing);
	g_cvm_n = 0;
	g_cvl_n = 0;
	g_cvn_n = 0;
}

static inline void	cv_notes(void)
{
	tja_add("notes\n");
}

/* `meter BAR NUM/DEN`, kept in ascending order of bar */
static inline void	cv_meter(unsigned bar, unsigned num, unsigned den)
{
	char	buf[48];

	snprintf(buf, sizeof buf, "meter %u %u/%u\n", bar, num, den);
	tja_add(buf);
	g_cvm[g_cvm_n].bar = bar;
	g_cvm[g_cvm_n].num = num;
	g_cvm[g_cvm_n].den = den;
	g_cvm_n++;
}

/* `scroll POS X [curve]`: `curve` NULL (a step), "linear" or "ease X1 Y1 X2
   Y2" (the words as written in the file). The lines may be added in any
   order; they are kept in order of position. */
static inline void	cv_scroll(unsigned bar, unsigned beat, unsigned fn,
						unsigned fd, const char *x, const char *curve)
{
	char		pos[32];
	char		buf[160];
	t_cvl		l;
	const char	*s;
	char		*e;
	unsigned	i;
	unsigned	at;

	memset(&l, 0, sizeof l);
	l.at.bar = bar;
	l.at.beat = beat;
	l.at.fn = fn;
	l.at.fd = fd;
	l.q = cv_qp(bar, beat, fn, fd);
	l.x = strtod(x, NULL);
	if (curve != NULL)
	{
		l.ease = 1;
		if (strcmp(curve, "linear") == 0)
		{
			l.c[2] = 1.0;
			l.c[3] = 1.0;
		}
		else
		{
			if (strncmp(curve, "ease ", 5) != 0)
				FAIL("cv_scroll: not `linear` or `ease X1 Y1 X2 Y2`");
			s = curve + 5;
			for (i = 0; i < 4; i++)
			{
				l.c[i] = strtod(s, &e);
				s = e;
			}
		}
	}
	cv_pos_text(pos, sizeof pos, bar, beat, fn, fd);
	snprintf(buf, sizeof buf, "scroll %s %s%s%s\n", pos, x,
		curve != NULL ? " " : "", curve != NULL ? curve : "");
	tja_add(buf);
	if (g_cvl_n >= 32)
		FAIL("cv_scroll: too many lines");
	for (at = g_cvl_n; at > 0 && cv_cmp(g_cvl[at - 1].q, l.q) > 0; at--)
		g_cvl[at] = g_cvl[at - 1];
	g_cvl[at] = l;
	g_cvl_n++;
}

/* ---- the reference ---- */

static inline double	cv_bz(double u, double c1, double c2)
{
	double	w = 1 - u;

	return (3 * w * w * u * c1 + 3 * w * u * u * c2 + u * u * u);
}

/* the speed at progress p of a span from a to b along curve c */
static inline double	cv_ease(double p, double a, double b, const double *c)
{
	double	lo = 0;
	double	hi = 1;
	double	m;
	double	u;
	int		i;

	for (i = 0; i < 64; i++)
	{
		m = (lo + hi) / 2;
		if (cv_bz(m, c[0], c[2]) < p)
			lo = m;
		else
			hi = m;
	}
	u = (lo + hi) / 2;
	return (a + (b - a) * cv_bz(u, c[1], c[3]));
}

/* p = q(P-A) / q(B-A): one division of two integers */
static inline double	cv_progress(t_rat q, t_rat qa, t_rat qb)
{
	t_rat	num = cv_sub(q, qa);
	t_rat	den = cv_sub(qb, qa);

	return ((double)(num.n * den.d) / (double)(num.d * den.n));
}

static inline double	cv_speed_q(t_rat q)
{
	int			idx = -1;
	unsigned	i;

	for (i = 0; i < g_cvl_n; i++)
		if (cv_cmp(g_cvl[i].q, q) <= 0)
			idx = (int)i;
	if (idx < 0)
		return (1.0);
	if (!g_cvl[idx].ease)
		return (g_cvl[idx].x);
	if ((unsigned)idx + 1 >= g_cvl_n)
		FAIL("cv_speed: an eased line with no later line (a test mistake)");
	return (cv_ease(cv_progress(q, g_cvl[idx].q, g_cvl[idx + 1].q),
			g_cvl[idx].x, g_cvl[idx + 1].x, g_cvl[idx].c));
}

static inline double	cv_speed(unsigned bar, unsigned beat, unsigned fn,
							unsigned fd)
{
	return (cv_speed_q(cv_qp(bar, beat, fn, fd)));
}

/* ---- the notes ---- */

/* a position the chart must have a note at (nothing is written) */
static inline void	cv_expect(unsigned bar, unsigned beat, unsigned fn,
						unsigned fd)
{
	t_cvn		n;
	unsigned	at;

	n.at.bar = bar;
	n.at.beat = beat;
	n.at.fn = fn;
	n.at.fd = fd;
	n.q = cv_qp(bar, beat, fn, fd);
	if (g_cvn_n >= 512)
		FAIL("cv_expect: too many notes");
	for (at = g_cvn_n; at > 0 && cv_cmp(g_cvn[at - 1].q, n.q) > 0; at--)
		g_cvn[at] = g_cvn[at - 1];
	g_cvn[at] = n;
	g_cvn_n++;
}

/* the note line `POS rest` (rest: `d`, `roll to 3:0`, `balloon 5 to 3:2`) */
static inline void	cv_note_s(unsigned bar, unsigned beat, unsigned fn,
						unsigned fd, const char *rest)
{
	char	pos[32];

	cv_pos_text(pos, sizeof pos, bar, beat, fn, fd);
	tja_add(pos);
	tja_add(" ");
	tja_add(rest);
	tja_add("\n");
	cv_expect(bar, beat, fn, fd);
}

static inline void	cv_note(unsigned bar, unsigned beat, unsigned fn,
						unsigned fd, char type)
{
	char	rest[2];

	rest[0] = type;
	rest[1] = '\0';
	cv_note_s(bar, beat, fn, fd, rest);
}

/* every bar `first`..`last` (4/4 bars): a don on each beat, a ka a third of
   a beat after beat bar%4, a ka two thirds after beat (bar+1)%4: six notes
   a bar, all at different positions */
static inline void	cv_fill(unsigned first, unsigned last)
{
	unsigned	bar;
	unsigned	beat;

	for (bar = first; bar <= last; bar++)
	{
		for (beat = 0; beat < 4; beat++)
			cv_note(bar, beat, 0, 0, 'd');
		cv_note(bar, bar % 4, 1, 3, 'k');
		cv_note(bar, (bar + 1) % 4, 2, 3, 'k');
	}
}

/* ---- checks ---- */

static inline void	cv_bits_at(const char *file, int line, const char *what,
						double got, double want)
{
	char	a[40];
	char	b[40];

	if (memcmp(&got, &want, sizeof got) == 0)
		return ;
	snprintf(a, sizeof a, "%.17g", got);
	snprintf(b, sizeof b, "%.17g", want);
	fail_fmt(file, line, what, a, b);
}

# define CHECK_BITS(got, want, what) \
	cv_bits_at(__FILE__, __LINE__, what, (got), (want))

static inline void	cv_count_at(const char *file, int line, const char *what,
						const char *field, unsigned got, unsigned want)
{
	char	label[200];
	char	a[16];
	char	b[16];

	if (got == want)
		return ;
	snprintf(label, sizeof label, "%.100s: %s", what, field);
	snprintf(a, sizeof a, "%u", got);
	snprintf(b, sizeof b, "%u", want);
	fail_fmt(file, line, label, a, b);
}

/* every note's scroll and its bar, every measure's scroll and its m,
   against the reference, bit for bit; `bars` measures */
static inline void	cv_check_at(const char *file, int line, const char *what,
						const t_chart *c, unsigned bars)
{
	char		label[200];
	char		pos[32];
	unsigned	i;
	const t_cvn	*n;

	cv_count_at(file, line, what, "note_count", tkc_course(c)->note_count,
		g_cvn_n);
	for (i = 0; i < g_cvn_n; i++)
	{
		n = &g_cvn[i];
		cv_pos_text(pos, sizeof pos, n->at.bar, n->at.beat, n->at.fn,
			n->at.fd);
		snprintf(label, sizeof label, "%.100s: the note at %s: measure",
			what, pos);
		cv_count_at(file, line, label, "bar", tkc_note(c, i)->measure,
			n->at.bar);
		snprintf(label, sizeof label, "%.100s: the note at %s: scroll",
			what, pos);
		cv_bits_at(file, line, label, tkc_note(c, i)->scroll,
			cv_speed_q(n->q));
	}
	cv_count_at(file, line, what, "measure_count",
		tkc_course(c)->measure_count, bars);
	for (i = 0; i < bars; i++)
	{
		snprintf(label, sizeof label, "%.100s: measure of bar %u: m", what,
			i + 1);
		cv_count_at(file, line, label, "m", tkc_measure(c, i)->m, i + 1);
		snprintf(label, sizeof label, "%.100s: measure of bar %u: scroll",
			what, i + 1);
		cv_bits_at(file, line, label, tkc_measure(c, i)->scroll,
			cv_speed(i + 1, 0, 0, 0));
	}
}

# define CV_CHECK(what, c, bars) cv_check_at(__FILE__, __LINE__, what, c, bars)

/* the index of the note at a position, among the notes kept */
static inline unsigned	cv_idx(unsigned bar, unsigned beat, unsigned fn,
						unsigned fd)
{
	t_rat		q = cv_qp(bar, beat, fn, fd);
	unsigned	i;

	for (i = 0; i < g_cvn_n; i++)
		if (cv_cmp(g_cvn[i].q, q) == 0)
			return (i);
	FAIL("cv_idx: no note kept at that position (a test mistake)");
	return (0);
}

/* the note at a position has exactly `want` (and so has the reference:
   a check of the test's own arithmetic) */
static inline void	cv_anchor_at(const char *file, int line, const char *what,
						const t_chart *c, unsigned bar, unsigned beat,
						unsigned fn, unsigned fd, double want)
{
	char	label[200];

	snprintf(label, sizeof label, "%.100s: the reference itself", what);
	cv_bits_at(file, line, label, cv_speed(bar, beat, fn, fd), want);
	snprintf(label, sizeof label, "%.100s: the note's scroll", what);
	cv_bits_at(file, line, label,
		tkc_note(c, cv_idx(bar, beat, fn, fd))->scroll, want);
}

# define CV_ANCHOR(what, c, bar, beat, fn, fd, want) \
	cv_anchor_at(__FILE__, __LINE__, what, c, bar, beat, fn, fd, want)

/* the measure of a bar has exactly `want` (reference too) */
static inline void	cv_anchor_m_at(const char *file, int line, const char *what,
						const t_chart *c, unsigned bar, double want)
{
	char	label[200];

	snprintf(label, sizeof label, "%.100s: the reference itself", what);
	cv_bits_at(file, line, label, cv_speed(bar, 0, 0, 0), want);
	snprintf(label, sizeof label, "%.100s: the measure's scroll", what);
	cv_bits_at(file, line, label, tkc_measure(c, bar - 1)->scroll, want);
}

# define CV_ANCHOR_M(what, c, bar, want) \
	cv_anchor_m_at(__FILE__, __LINE__, what, c, bar, want)

/* the same speeds in two parses (snapshots), bit for bit: notes and
   measures; the note and measure counts must be equal */
static inline void	cv_same_scroll_at(const char *file, int line,
						const char *what, const t_snap *a, const t_snap *b)
{
	char		label[200];
	unsigned	i;

	cv_count_at(file, line, what, "note_count", a->course.note_count,
		b->course.note_count);
	cv_count_at(file, line, what, "measure_count", a->course.measure_count,
		b->course.measure_count);
	for (i = 0; i < a->course.note_count; i++)
	{
		snprintf(label, sizeof label, "%.100s: note %u scroll", what, i);
		cv_bits_at(file, line, label, a->notes[i].scroll, b->notes[i].scroll);
	}
	for (i = 0; i < a->course.measure_count; i++)
	{
		snprintf(label, sizeof label, "%.100s: measure %u scroll", what, i);
		cv_bits_at(file, line, label, a->measures[i].scroll,
			b->measures[i].scroll);
	}
}

# define CV_SAME_SCROLL(what, a, b) \
	cv_same_scroll_at(__FILE__, __LINE__, what, a, b)

#endif
