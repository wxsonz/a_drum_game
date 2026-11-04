/* core/chart/chart_read.c: the read functions over a parsed chart. Indexes
   are course-local. See core/chart/CONTRACT.md */
#include "chart/chart_read.h"
#include "state/state_input.h"

const t_chart_course	*chart_course(const t_chart *chart, uint32_t course)
{
	return (&chart->courses[course]);
}

const t_chart_note	*chart_note(const t_chart *chart,
				const t_chart_course *course, uint32_t i)
{
	return (&chart->notes[course->note_first + i]);
}

const t_chart_measure	*chart_measure(const t_chart *chart,
				const t_chart_course *course, uint32_t i)
{
	return (&chart->measures[course->measure_first + i]);
}

const t_chart_group	*chart_group(const t_chart *chart,
				const t_chart_course *course, uint32_t i)
{
	return (&chart->groups[course->group_first + i]);
}

bool	chart_is_hit(uint8_t kind)
{
	if (kind == CHART_DON || kind == CHART_KA || kind == CHART_DON_BIG
		|| kind == CHART_KA_BIG)
		return (true);
	return (false);
}

uint8_t	chart_kind_color(uint8_t kind)
{
	if (kind == CHART_DON || kind == CHART_DON_BIG)
		return (INPUT_DON);
	if (kind == CHART_KA || kind == CHART_KA_BIG)
		return (INPUT_KA);
	return (INPUT_COLOR_NONE);
}

bool	chart_is_big(uint8_t kind)
{
	if (kind == CHART_DON_BIG || kind == CHART_KA_BIG
		|| kind == CHART_ROLL_BIG)
		return (true);
	return (false);
}
