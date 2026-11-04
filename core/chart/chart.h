/* core/chart/chart.h: parses chart.tja at init, every course of it
   (G-004). See core/chart/CONTRACT.md */
#ifndef CHART_H
# define CHART_H
# include <stdbool.h>
# include "core.h"
# include "state/state.h"
# include "lib/lib_arena.h"

bool	chart_init(t_chart *chart, const t_core_config *cfg, t_arena *arena,
			t_core_error *err);

#endif
