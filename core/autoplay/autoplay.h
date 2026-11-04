/* core/autoplay/autoplay.h: hits every note on time when autoplay is on.
   See core/autoplay/CONTRACT.md */
#ifndef AUTOPLAY_H
# define AUTOPLAY_H
# include "state/state.h"
# include "lib/lib_arena.h"

void	autoplay_update(t_autoplay *autoplay, const t_state *state,
			t_arena *scratch);

#endif
