/* core/view/view.h: builds everything the engine reads.
   See core/view/CONTRACT.md */
#ifndef VIEW_H
# define VIEW_H
# include "state/state.h"
# include "lib/lib_arena.h"

void	view_update(t_view *view, const t_state *state, t_arena *scratch);

#endif
