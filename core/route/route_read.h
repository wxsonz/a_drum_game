/* core/route/route_read.h: read functions over the route.
   See core/route/CONTRACT.md */
#ifndef ROUTE_READ_H
# define ROUTE_READ_H
# include <stdint.h>
# include "state/state_route.h"

uint8_t	route_hand_shown(const t_route *route, uint32_t note);

#endif
