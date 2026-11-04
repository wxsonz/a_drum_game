/* chart_is_hit, chart_kind_color, chart_is_big for every kind */
#include "chart_test.h"

int	main(void)
{
	/* kind: hit, color, big */
	static const struct { uint8_t kind; bool hit; uint8_t color; bool big; }
	want[CHART_KIND_COUNT] = {
		{CHART_DON, true, INPUT_DON, false},
		{CHART_KA, true, INPUT_KA, false},
		{CHART_DON_BIG, true, INPUT_DON, true},
		{CHART_KA_BIG, true, INPUT_KA, true},
		{CHART_ROLL, false, INPUT_COLOR_NONE, false},
		{CHART_ROLL_BIG, false, INPUT_COLOR_NONE, true},
		{CHART_BALLOON, false, INPUT_COLOR_NONE, false},
	};
	char			what[64];
	unsigned		i;

	for (i = 0; i < CHART_KIND_COUNT; i++)
	{
		snprintf(what, sizeof what, "kind %u: chart_is_hit", i);
		CHECK_U(chart_is_hit(want[i].kind), want[i].hit, what);
		snprintf(what, sizeof what, "kind %u: chart_kind_color", i);
		CHECK_U(chart_kind_color(want[i].kind), want[i].color, what);
		snprintf(what, sizeof what, "kind %u: chart_is_big", i);
		CHECK_U(chart_is_big(want[i].kind), want[i].big, what);
	}
	return (0);
}
