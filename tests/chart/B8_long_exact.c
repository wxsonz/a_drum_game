/* B8: times are worked out from exact positions; nothing accumulates
   rounding. A chart of 1000 bars at an awkward tempo, with tempo and meter
   changes along it, is on the exact answer to 1e-10 s. */
#include "tkc_test.h"

#define TOL_LONG 1e-10

static void	near_long(const t_chart *c, uint32_t i, unsigned bar, unsigned beat,
				unsigned fn, unsigned fd)
{
	char	what[64];

	snprintf(what, sizeof what, "note %u at %u:%u+%u/%u", i, bar, beat, fn, fd);
	near_at(__FILE__, __LINE__, what, tkc_note(c, i)->t_s,
		ref_time(bar, beat, fn, fd), TOL_LONG);
}

int	main(void)
{
	t_chart		chart;
	unsigned	i;
	char		line[64];
	static const unsigned	bars[] = {1, 2, 99, 250, 251, 500, 777, 1000};

	/* one awkward tempo to bar 1000 */
	ref_reset();
	ref_tempo(1, 0, 0, 0, 173.33);
	tkc_make("tempo 1:0 173.33\nnotes\n");
	for (i = 0; i < sizeof bars / sizeof bars[0]; i++)
	{
		snprintf(line, sizeof line, "%u:3+1/3 d\n", bars[i]);
		tja_add(line);
	}
	TKC_ACCEPT("1000 bars", &chart);
	for (i = 0; i < sizeof bars / sizeof bars[0]; i++)
		near_long(&chart, i, bars[i], 3, 1, 3);

	/* tempo and meter changes along the way */
	ref_reset();
	ref_tempo(1, 0, 0, 0, 133.7);
	ref_tempo(100, 2, 1, 7, 201.1);
	ref_tempo(300, 0, 0, 0, 77.77);
	ref_tempo(301, 1, 3, 5, 164);
	ref_meter(50, 6, 8);
	ref_meter(150, 7, 8);
	ref_meter(400, 3, 4);
	ref_meter(401, 4, 4);
	tkc_make("tempo 1:0 133.7\ntempo 100:2+1/7 201.1\ntempo 300:0 77.77\n"
		"tempo 301:1+3/5 164\nmeter 50 6/8\nmeter 150 7/8\nmeter 400 3/4\n"
		"meter 401 4/4\nnotes\n"
		"49:3 d\n50:5 d\n100:2+1/7 d\n149:0 d\n150:6 d\n300:0 d\n"
		"301:1+3/5 d\n399:2 d\n400:2+1/2 d\n401:0 d\n1000:3+191/192 d\n");
	TKC_ACCEPT("changes", &chart);
	near_long(&chart, 0, 49, 3, 0, 0);
	near_long(&chart, 1, 50, 5, 0, 0);
	near_long(&chart, 2, 100, 2, 1, 7);
	near_long(&chart, 3, 149, 0, 0, 0);
	near_long(&chart, 4, 150, 6, 0, 0);
	near_long(&chart, 5, 300, 0, 0, 0);
	near_long(&chart, 6, 301, 1, 3, 5);
	near_long(&chart, 7, 399, 2, 0, 0);
	near_long(&chart, 8, 400, 2, 1, 2);
	near_long(&chart, 9, 401, 0, 0, 0);
	near_long(&chart, 10, 1000, 3, 191, 192);
	CHECK_NEAR(tkc_note(&chart, 6)->bpm, 164, "bpm at 301:1+3/5");
	return (0);
}
