/* core/chart/chart_read.h: read functions over the parsed chart.
   Indexes are course-local. See core/chart/CONTRACT.md */
#ifndef CHART_READ_H
# define CHART_READ_H
# include <stdbool.h>
# include <stdint.h>
# include "state/state_chart.h"

const t_chart_course	*chart_course(const t_chart *chart, uint32_t course);
const t_chart_note		*chart_note(const t_chart *chart,
							const t_chart_course *course, uint32_t i);
const t_chart_measure	*chart_measure(const t_chart *chart,
							const t_chart_course *course, uint32_t i);
const t_chart_group		*chart_group(const t_chart *chart,
							const t_chart_course *course, uint32_t i);
bool					chart_is_hit(uint8_t kind);
uint8_t					chart_kind_color(uint8_t kind);
bool					chart_is_big(uint8_t kind);

#endif
