/* stubs/chart_stub.c: stands in for core/chart/ until it has code. */
#include <stddef.h>
#include "chart/chart.h"
#include "chart/chart_read.h"

bool	chart_init(t_chart *chart, const t_core_config *cfg, t_arena *arena,
			t_core_error *err)
{
	(void)chart;
	(void)cfg;
	(void)arena;
	(void)err;
	return (true);
}

const t_chart_course	*chart_course(const t_chart *chart, uint32_t course)
{
	(void)chart;
	(void)course;
	return (NULL);
}

const t_chart_note	*chart_note(const t_chart *chart,
						const t_chart_course *course, uint32_t i)
{
	(void)chart;
	(void)course;
	(void)i;
	return (NULL);
}

const t_chart_measure	*chart_measure(const t_chart *chart,
							const t_chart_course *course, uint32_t i)
{
	(void)chart;
	(void)course;
	(void)i;
	return (NULL);
}

const t_chart_group	*chart_group(const t_chart *chart,
						const t_chart_course *course, uint32_t i)
{
	(void)chart;
	(void)course;
	(void)i;
	return (NULL);
}

bool	chart_is_hit(uint8_t kind)
{
	(void)kind;
	return (false);
}

uint8_t	chart_kind_color(uint8_t kind)
{
	(void)kind;
	return (0);
}

bool	chart_is_big(uint8_t kind)
{
	(void)kind;
	return (false);
}
