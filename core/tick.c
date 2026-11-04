/* core/tick.c: one tick of the game, in order. See game/TICK.md */
#include "tick.h"
#include "lib/lib_arena.h"
#include "input/input.h"
#include "run/run.h"
#include "route/route.h"
#include "autoplay/autoplay.h"
#include "judge/judge.h"
#include "branch/branch.h"
#include "score/score.h"
#include "view/view.h"

void	tick_run(t_state *state)
{
	t_arena	*scratch;

	scratch = &state->core.arena_tick;
	lib_arena_reset(scratch);
	/* inbox -> start, stop, time, hits */
	input_update(&state->input, state, scratch);
	/* start, song time, end: before anything reads now_s */
	run_update(&state->run, state, scratch);
	/* lays the notes; reads last tick's branch.want and judge.judged */
	route_update(&state->route, state, scratch);
	/* needs this tick's route; reads last tick's judge.grade */
	autoplay_update(&state->autoplay, state, scratch);
	/* input hits, then autoplay hits, then misses */
	judge_update(&state->judge, state, scratch);
	/* after judge, as the old code decided after the frame's hits */
	branch_update(&state->branch, state, scratch);
	/* this tick's judgements and drum hits */
	score_update(&state->score, state, scratch);
	/* always last */
	view_update(&state->view, state, scratch);
	state->core.tick++;
}
