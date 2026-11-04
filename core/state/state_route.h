/* core/state/state_route.h: the notes in play (branch path and measure
   range, by time) and the hand each hit note takes. Fields: game/FIELDS.md */
#ifndef STATE_ROUTE_H
# define STATE_ROUTE_H
# include <stdint.h>
# include "state/state_chart.h"

/* per-note arrays are indexed by course note index; hand, free and seg
   mean something only for hit notes in play. flip is indexed by seg. */
typedef struct s_route
{
	uint32_t	order[NOTE_CAP];
	uint32_t	count;
	uint32_t	hit_count;
	uint8_t		path[GROUP_CAP];
	uint8_t		hand[NOTE_CAP];
	uint8_t		free[NOTE_CAP];
	uint32_t	seg[NOTE_CAP];
	uint8_t		flip[NOTE_CAP];
	uint32_t	version;
	uint32_t	branch_seen;
}	t_route;

#endif
