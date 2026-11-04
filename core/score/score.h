/* core/score/score.h: turns judgements into the run's numbers.
   See core/score/CONTRACT.md */
#ifndef SCORE_H
# define SCORE_H
# include "state/state.h"
# include "lib/lib_arena.h"

void	score_update(t_score *score, const t_state *state, t_arena *scratch);

#endif
