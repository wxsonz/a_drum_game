/* core/run/run.h: starts the run, keeps its song time, and ends it.
   See core/run/CONTRACT.md */
#ifndef RUN_H
# define RUN_H
# include "state/state.h"
# include "lib/lib_arena.h"

void	run_update(t_run *run, const t_state *state, t_arena *scratch);

#endif
