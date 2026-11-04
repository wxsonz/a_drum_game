/* tests/route/B7_hand_shown.c: B7, route_hand_shown(route, note) is
   hand[note], swapped L/R when flip[seg[note]] is 1. State set directly. */
#include <stdio.h>
#include <stdint.h>
#include "route/route_read.h"
#include "state/state_input.h"

static t_route	g_route;
static int		g_fail;

static void	check(const char *what, uint32_t note, uint8_t want)
{
	uint8_t	got;

	got = route_hand_shown(&g_route, note);
	if (got != want)
	{
		printf("FAIL B7_hand_shown %s: note %u got %u, want %u\n",
			what, (unsigned)note, (unsigned)got, (unsigned)want);
		g_fail = 1;
	}
}

int	main(void)
{
	/* notes 0..5: segs 0 0 1 1 2 3; flips by seg: 0 1 0 1 */
	g_route.hand[0] = INPUT_RIGHT;
	g_route.hand[1] = INPUT_LEFT;
	g_route.hand[2] = INPUT_RIGHT;
	g_route.hand[3] = INPUT_LEFT;
	g_route.hand[4] = INPUT_RIGHT;
	g_route.hand[5] = INPUT_LEFT;
	g_route.seg[0] = 0;
	g_route.seg[1] = 0;
	g_route.seg[2] = 1;
	g_route.seg[3] = 1;
	g_route.seg[4] = 2;
	g_route.seg[5] = 3;
	g_route.flip[1] = 1;
	g_route.flip[3] = 1;
	/* seg 0 not flipped */
	check("seg 0, R as laid", 0, INPUT_RIGHT);
	check("seg 0, L as laid", 1, INPUT_LEFT);
	/* seg 1 flipped */
	check("seg 1 flipped, R shows L", 2, INPUT_LEFT);
	check("seg 1 flipped, L shows R", 3, INPUT_RIGHT);
	/* seg 2 not flipped, seg 3 flipped: the flip is read by the note's seg,
	   not by the note index (flip[4] is 0, flip[3] is 1) */
	check("seg 2 as laid", 4, INPUT_RIGHT);
	check("seg 3 flipped", 5, INPUT_RIGHT);
	/* a flip of seg 0 turns every note of that seg, both hands */
	g_route.flip[0] = 1;
	check("seg 0 now flipped, R shows L", 0, INPUT_LEFT);
	check("seg 0 now flipped, L shows R", 1, INPUT_RIGHT);
	/* flip back */
	g_route.flip[0] = 0;
	check("seg 0 flipped back", 0, INPUT_RIGHT);
	if (g_fail == 0)
		printf("B7_hand_shown: pass\n");
	return (g_fail);
}
