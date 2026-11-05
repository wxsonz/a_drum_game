/* core/chart/chart_tkc_curve.c: the speed a position gets inside an eased
   scroll span (game/CHART_FORMAT.md section 4b). See core/chart/CONTRACT.md
   B12. Doubles, in the spec's order of operations, no fma, no closed form:
   the chart maker works the same sums and must get the same bits */
#include <assert.h>
#include "chart/chart_internal.h"

/* a length in quarter notes as an exact fraction, d above 0 */
typedef struct s_tkc_frac
{
	int64_t	n;
	int64_t	d;
}	t_tkc_frac;

/* 1. exact lengths. A position's distance from another is a whole number
   of bars (each 4 * NUM / DEN quarter notes) plus the parts of two bars,
   so it is worked as a fraction, never as a difference of two big doubles */
static int64_t	tkc_gcd64(int64_t a, int64_t b)
{
	int64_t	rest;

	while (b != 0)
	{
		rest = a % b;
		a = b;
		b = rest;
	}
	return (a);
}

/* r = a + b, in lowest terms; false when a number would not fit */
static bool	tkc_frac_add(t_tkc_frac *r, t_tkc_frac a, t_tkc_frac b)
{
	int64_t	g = tkc_gcd64(a.d, b.d);
	int64_t	x;
	int64_t	y;
	int64_t	n;
	int64_t	d;

	if (__builtin_mul_overflow(a.n, b.d / g, &x)
		|| __builtin_mul_overflow(b.n, a.d / g, &y)
		|| __builtin_add_overflow(x, y, &n)
		|| __builtin_mul_overflow(a.d, b.d / g, &d))
		return (false);
	g = tkc_gcd64(n < 0 ? -n : n, d);
	r->n = n / g;
	r->d = d / g;
	return (true);
}

/* a position's distance from its own bar's start: (beat + NUM/DEN) beats
   of 4 / (the bar's DEN) quarter notes */
static t_tkc_frac	tkc_frac_in_bar(const t_tkc *t, const t_tkc_pos *pos)
{
	t_tkc_frac	f;

	f.n = ((int64_t)pos->beat * pos->den + pos->num) * 4;
	f.d = (int64_t)pos->den * t->bars[pos->bar].den;
	return (f);
}

/* the whole bars from `from` up to (not including) `to`, run by run of
   one meter */
static bool	tkc_frac_bars(const t_tkc *t, uint32_t from, uint32_t to,
				t_tkc_frac *out)
{
	t_tkc_frac	run;
	uint32_t	bar = from;
	uint32_t	end;
	uint32_t	i;

	out->n = 0;
	out->d = 1;
	while (bar < to)
	{
		end = to;
		for (i = 0; i < t->meter_count; i++)
			if (t->meters[i].bar > bar && t->meters[i].bar < end)
				end = t->meters[i].bar;
		run.n = (int64_t)(end - bar) * 4 * t->bars[bar].num;
		run.d = t->bars[bar].den;
		if (!tkc_frac_add(out, *out, run))
			return (false);
		bar = end;
	}
	return (true);
}

/* q(P - A): P is not before A */
static bool	tkc_frac_len(const t_tkc *t, const t_tkc_pos *a,
				const t_tkc_pos *p, t_tkc_frac *out)
{
	t_tkc_frac	part;

	if (!tkc_frac_bars(t, a->bar, p->bar, out))
		return (false);
	part = tkc_frac_in_bar(t, p);
	if (!tkc_frac_add(out, *out, part))
		return (false);
	part = tkc_frac_in_bar(t, a);
	part.n = -part.n;
	return (tkc_frac_add(out, *out, part));
}

/* 2. the progress p = q(P - A) / q(B - A): the exact ratio, rounded once.
   Only when a length or the ratio will not fit in 53 bits (a chart with
   many odd meters between the lines) is it the quotient of the doubles */
static double	tkc_progress(const t_tkc *t, const t_tkc_event *from,
					const t_tkc_pos *pos)
{
	const t_tkc_pos	*to = &from[1].pos;
	t_tkc_frac		up;
	t_tkc_frac		down;
	int64_t			num;
	int64_t			den;
	int64_t			g;

	if (tkc_frac_len(t, &from->pos, pos, &up)
		&& tkc_frac_len(t, &from->pos, to, &down)
		&& !__builtin_mul_overflow(up.n, down.d, &num)
		&& !__builtin_mul_overflow(up.d, down.n, &den))
	{
		g = tkc_gcd64(num, den);
		num /= g;
		den /= g;
		if (num <= ((int64_t)1 << 53) && den <= ((int64_t)1 << 53))
			return ((double)num / (double)den);
	}
	return ((tkc_quarters(t, pos) - tkc_quarters(t, &from->pos))
		/ (tkc_quarters(t, to) - tkc_quarters(t, &from->pos)));
}

/* 3. one coordinate of the cubic Bezier through 0, a, b, 1 at u, in this
   order of operations */
static double	tkc_bezier(double a, double b, double u)
{
	double	w = 1.0 - u;

	return (3.0 * w * w * u * a + 3.0 * w * u * u * b + u * u * u);
}

/* the speed at a position in the span of the eased scroll line `from`
   (the next line, which the reader checked is there, ends it): `u` found
   by 64 bisections on x(u) = p, then a + (b - a) * y(u) */
double	tkc_curve_speed(const t_tkc *t, const t_tkc_event *from,
			const t_tkc_pos *pos)
{
	const t_tkc_event	*to = from + 1;
	double				p;
	double				lo = 0.0;
	double				hi = 1.0;
	double				mid;
	int					i;

	assert(to < t->scrolls + t->scroll_count && "eased scroll has no next");
	p = tkc_progress(t, from, pos);
	for (i = 0; i < 64; i++)
	{
		mid = (lo + hi) / 2.0;
		if (tkc_bezier(from->bez[0], from->bez[2], mid) < p)
			lo = mid;
		else
			hi = mid;
	}
	mid = (lo + hi) / 2.0;
	return (from->value + (to->value - from->value)
		* tkc_bezier(from->bez[1], from->bez[3], mid));
}
