/* core/judge/judge.h: grades each hit note and counts roll and balloon hits.
   See core/judge/CONTRACT.md */
#ifndef JUDGE_H
# define JUDGE_H
# include "state/state.h"
# include "lib/lib_arena.h"

void	judge_update(t_judge *judge, const t_state *state, t_arena *scratch);

#endif
