/* tests/score/score_test.h: shared by the score C tests (header only). The
   .txt tests can't change data/ or the chart, nor fill a tick's queues with
   hundreds of items; these build a t_state by hand and call score_update. */
#ifndef SCORE_TEST_H
# define SCORE_TEST_H
# include <stdio.h>
# include <string.h>
# include "score/score.h"
# include "state/state.h"
# include "lib/lib_arena.h"

# define CHECK_D(got, want, what) \
	do { double g_ = (got); double w_ = (want); if (g_ != w_) { \
		printf("FAIL %s: %s: got %.17g, want %.17g\n", __FILE__, what, \
			g_, w_); return (1); } } while (0)
# define CHECK_U(got, want, what) \
	do { unsigned long g_ = (got); unsigned long w_ = (want); if (g_ != w_) { \
		printf("FAIL %s: %s: got %lu, want %lu\n", __FILE__, what, \
			g_, w_); return (1); } } while (0)

static t_state			g_state;
static unsigned char	g_scratch_mem[4096];
static t_arena			g_scratch;

static inline void	st_update(void)
{
	lib_arena_init(&g_scratch, g_scratch_mem, sizeof(g_scratch_mem));
	score_update(&g_state.score, &g_state, &g_scratch);
}

#endif
