/* B12: the curves' speeds against closed forms, within 1e-9, with no
   bisection in the test: a guard for the case where the reader and the
   test's reference would share a mistake. Span 1:0 to 5:0 (16 quarter
   notes), a note every half beat, so p = i / 32 for note i.
   - linear and `ease 0.5 0.5 0.5 0.5` (y = x): speed = a + (b - a) * p
   - `ease 0 1 0 1`: x = u^3, y = 1 - (1 - u)^3
   - `ease 1 0 1 0`: x = 1 - (1 - u)^3, y = u^3
   - `ease 0.42 0 0.58 1`: symmetric, y(1 - p) = 1 - y(p); slower than
     linear at the start (y(p) < p for p < 1/2)
   - no curve of version 1 overshoots: every speed is between a and b, and
     a ramp is monotonic
   Spec: CHART_FORMAT.md section 4b. */
#include "curve_test.h"

typedef double	(*t_y)(double p);

static double	y_linear(double p)
{
	return (p);
}

static double	y_cube_x(double p)
{
	double	u = cbrt(p);

	return (1.0 - pow(1.0 - u, 3.0));
}

static double	y_cube_y(double p)
{
	double	u = 1.0 - cbrt(1.0 - p);

	return (u * u * u);
}

static void	build(const char *a, const char *b, const char *curve)
{
	unsigned	i;

	cv_start("tempo 1:0 120\n");
	cv_scroll(1, 0, 0, 0, a, curve);
	cv_scroll(5, 0, 0, 0, b, NULL);
	cv_notes();
	for (i = 0; i < 32; i++)
		cv_note(i / 8 + 1, (i % 8) / 2, i % 2, i % 2 ? 2 : 0, 'd');
	cv_note(5, 0, 0, 0, 'k');
}

static void	closed(const char *what, const char *curve, t_y y)
{
	static const char *const	ab[][2] = {{"1", "3"}, {"3", "1"},
		{"0.5", "2.5"}, {"2", "0.25"}};
	t_chart						chart;
	unsigned					j;
	unsigned					i;
	double						a;
	double						b;
	double						p;
	char						label[120];

	for (j = 0; j < COUNT(ab); j++)
	{
		build(ab[j][0], ab[j][1], curve);
		TKC_ACCEPT(what, &chart);
		a = strtod(ab[j][0], NULL);
		b = strtod(ab[j][1], NULL);
		for (i = 0; i < 32; i++)
		{
			p = i / 32.0;
			snprintf(label, sizeof label, "%s %s->%s note %u (p = %u/32)",
				what, ab[j][0], ab[j][1], i, i);
			near_at(__FILE__, __LINE__, label, tkc_note(&chart, i)->scroll,
				a + (b - a) * y(p), 1e-9);
		}
		snprintf(label, sizeof label, "%s the note at B", what);
		CHECK_D(tkc_note(&chart, 32)->scroll, b, label);
	}
}

int	main(void)
{
	t_chart		chart;
	unsigned	i;
	double		a = 1.0;
	double		b = 3.0;
	double		prev;
	double		s;
	double		t;
	char		label[96];

	closed("linear", "linear", y_linear);
	closed("ease 0 0 1 1", "ease 0 0 1 1", y_linear);
	closed("ease 0.5 0.5 0.5 0.5", "ease 0.5 0.5 0.5 0.5", y_linear);
	closed("ease 0 1 0 1", "ease 0 1 0 1", y_cube_x);
	closed("ease 1 0 1 0", "ease 1 0 1 0", y_cube_y);

	/* the in-out curve: symmetric, slow start; up and down */
	for (b = 3.0; b >= 1.0; b -= 2.0)
	{
		a = 4.0 - b;
		build(a == 1.0 ? "1" : "3", b == 3.0 ? "3" : "1",
			"ease 0.42 0 0.58 1");
		TKC_ACCEPT("in-out", &chart);
		for (i = 1; i < 32; i++)
		{
			s = tkc_note(&chart, i)->scroll;
			t = tkc_note(&chart, 32 - i)->scroll;
			snprintf(label, sizeof label, "in-out symmetry, notes %u and %u",
				i, 32 - i);
			near_at(__FILE__, __LINE__, label, s + t, a + b, 1e-9);
		}
		near_at(__FILE__, __LINE__, "in-out middle", tkc_note(&chart, 16)->scroll,
			(a + b) / 2, 1e-9);
		s = tkc_note(&chart, 4)->scroll;
		t = a + (b - a) * 4 / 32.0;
		CHECK((b > a) ? (s < t - 1e-3) : (s > t + 1e-3),
			"in-out is slower than linear at the start");
	}

	/* no overshoot, and a ramp never turns back: 12 curves, up and down
	   (Y1, Y2 in 0..1 keep the speed between a and b) */
	{
		static const char *const	cv[] = {"ease 0.42 0 0.58 1",
			"ease 0 1 0 1", "ease 1 0 1 0", "ease 0.1 0.9 0.9 0.1",
			"ease 0 0 0 0", "ease 1 1 1 1", "ease 0.9 0 0.1 1",
			"ease 0.2 1 0.8 0", "linear"};
		unsigned	k;
		unsigned	dir;

		for (k = 0; k < COUNT(cv); k++)
			for (dir = 0; dir < 2; dir++)
			{
				build(dir ? "3" : "1", dir ? "1" : "3", cv[k]);
				TKC_ACCEPT(cv[k], &chart);
				prev = dir ? 3.0 : 1.0;
				for (i = 0; i <= 32; i++)
				{
					s = tkc_note(&chart, i)->scroll;
					snprintf(label, sizeof label, "%s dir %u note %u", cv[k],
						dir, i);
					CHECK(s >= 1.0 && s <= 3.0, "inside a..b");
					CHECK(dir ? s <= prev : s >= prev,
						"a ramp does not turn back");
					prev = s;
				}
			}
	}
	return (0);
}
