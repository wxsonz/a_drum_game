/* core/route/route.h: lays the notes in play and gives each hit note its hand.
   See core/route/CONTRACT.md */
#ifndef ROUTE_H
# define ROUTE_H
# include "state/state.h"
# include "lib/lib_arena.h"

void	route_update(t_route *route, const t_state *state, t_arena *scratch);

#endif
