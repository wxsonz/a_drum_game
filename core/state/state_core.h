/* core/state/state_core.h: the core section (tick, arenas) and system ids.
   Written only by core.c and tick.c. Fields: game/FIELDS.md */
#ifndef STATE_CORE_H
# define STATE_CORE_H
# include <stdint.h>
# include "lib/lib_arena.h"

/* arena sizes (MEM-3): data holds the tables and the parsed chart */
# define CORE_ARENA_DATA_SIZE 4194304u
# define CORE_ARENA_TICK_SIZE 1048576u

/* one id per system, in tick order (STATE-7, SYS-7). No system uses
   random numbers yet. */
typedef enum e_system_id
{
	SYSTEM_INPUT,
	SYSTEM_RUN,
	SYSTEM_ROUTE,
	SYSTEM_AUTOPLAY,
	SYSTEM_JUDGE,
	SYSTEM_BRANCH,
	SYSTEM_SCORE,
	SYSTEM_VIEW,
	SYSTEM_COUNT
}	e_system_id;

typedef struct s_state_core
{
	uint64_t	tick;
	double		dt_s;
	uint64_t	seed;
	t_arena		arena_data;
	t_arena		arena_tick;
}	t_state_core;

#endif
