/* core/state/state.h: all game state, one section per system, in tick
   order. Fields: game/FIELDS.md */
#ifndef STATE_H
# define STATE_H
# include "state/state_core.h"
# include "state/state_data.h"
# include "state/state_chart.h"
# include "state/state_input.h"
# include "state/state_run.h"
# include "state/state_route.h"
# include "state/state_autoplay.h"
# include "state/state_judge.h"
# include "state/state_branch.h"
# include "state/state_score.h"
# include "state/state_view.h"

typedef struct s_state	t_state;

struct s_state
{
	t_state_core	core;
	t_data			data;
	t_chart			chart;
	t_input			input;
	t_run			run;
	t_route			route;
	t_autoplay		autoplay;
	t_judge			judge;
	t_branch		branch;
	t_score			score;
	t_view			view;
};

#endif
