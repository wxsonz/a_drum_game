/* core/route/route_read.c: read functions over the route.
   See core/route/CONTRACT.md */
#include "route/route_read.h"
#include "state/state_input.h"

/* the hand to show for a note: the hand assigned, swapped when its seg's
   labels were flipped to the hand actually used */
uint8_t	route_hand_shown(const t_route *route, uint32_t note)
{
	uint8_t	hand;

	if (note >= NOTE_CAP)
		return (INPUT_HAND_NONE);
	hand = route->hand[note];
	if (route->flip[route->seg[note]])
	{
		if (hand == INPUT_LEFT)
			hand = INPUT_RIGHT;
		else if (hand == INPUT_RIGHT)
			hand = INPUT_LEFT;
	}
	return (hand);
}
