/* core/core.c: the five calls an engine may use (rules/07_engine.md).
   One core_init is one run (G-004). */
#include <assert.h>
#include <stdint.h>
#include <string.h>
#include "core.h"
#include "tick.h"
#include "state/state.h"
#include "lib/lib_arena.h"
#include "data/data.h"
#include "chart/chart.h"
#include "input/input.h"

/* the engine's block may start anywhere: the state starts at the next
   CORE_ALIGN boundary, so the block holds that much extra */
#define CORE_ALIGN 64u

static size_t	core_align_up(size_t n);

size_t	core_memory_size(void)
{
	return (CORE_ALIGN + core_align_up(sizeof(t_state))
		+ CORE_ARENA_DATA_SIZE + CORE_ARENA_TICK_SIZE);
}

t_state	*core_init(void *memory, const t_core_config *cfg, t_core_error *err)
{
	unsigned char	*base;
	t_state			*state;

	assert(cfg->ups > 0 && "core_init: ups must be above 0");
	err->text[0] = '\0';
	/* 1. zero the whole block, so every run starts from the same bytes */
	memset(memory, 0, core_memory_size());
	/* 2. place the state and the two arenas (MEM-3) */
	uintptr_t	at;

	at = (uintptr_t)memory;
	base = (unsigned char *)memory + (core_align_up(at) - at);
	state = (t_state *)base;
	base += core_align_up(sizeof(t_state));
	lib_arena_init(&state->core.arena_data, base, CORE_ARENA_DATA_SIZE);
	base += CORE_ARENA_DATA_SIZE;
	lib_arena_init(&state->core.arena_tick, base, CORE_ARENA_TICK_SIZE);
	/* 3. the core section */
	state->core.tick = 0;
	state->core.dt_s = 1.0 / (double)cfg->ups;
	state->core.seed = cfg->seed;
	/* 4. the data tables, then the chart (TICK-9). No system has an init:
	   a zeroed section is each one's start. */
	if (!data_init(&state->data, cfg, &state->core.arena_data, err))
		return (NULL);
	if (!chart_init(&state->chart, cfg, &state->core.arena_data, err))
		return (NULL);
	return (state);
}

void	core_cmd(t_state *state, const t_cmd *cmd)
{
	input_push(&state->input, cmd);
}

void	core_tick(t_state *state)
{
	tick_run(state);
}

const t_view	*core_view(const t_state *state)
{
	return (&state->view);
}

static size_t	core_align_up(size_t n)
{
	return ((n + CORE_ALIGN - 1) / CORE_ALIGN * CORE_ALIGN);
}
