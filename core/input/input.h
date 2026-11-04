/* core/input/input.h: turns the inbox into this tick's start, stop, song
   time and hits. See core/input/CONTRACT.md */
#ifndef INPUT_H
# define INPUT_H
# include "state/state.h"
# include "lib/lib_arena.h"

void	input_push(t_input *input, const t_cmd *cmd);
void	input_update(t_input *input, const t_state *state, t_arena *scratch);

#endif
