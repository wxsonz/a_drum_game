/* core/run/run_internal.h: the steps of run_update, in tick order.
   See core/run/CONTRACT.md */
#ifndef RUN_INTERNAL_H
# define RUN_INTERNAL_H
# include "state/state.h"

void	run_start(const t_state *state, t_run *run);
void	run_track(const t_state *state, t_run *run);
void	run_end(const t_state *state, t_run *run);

#endif
