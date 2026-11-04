/* core/branch/branch.h: decides which branch each branch group plays.
   See core/branch/CONTRACT.md */
#ifndef BRANCH_H
# define BRANCH_H
# include "state/state.h"
# include "lib/lib_arena.h"

void	branch_update(t_branch *branch, const t_state *state, t_arena *scratch);

#endif
