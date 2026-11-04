/* B3: lib_arena_reset sets used to 0 */
#include <stdio.h>
#include "lib/lib_arena.h"

#define FAIL(...) do { fprintf(stderr, "FAIL %s: ", __FILE__); \
	fprintf(stderr, __VA_ARGS__); fputc('\n', stderr); return (1); } while (0)

static _Alignas(64) unsigned char	g_buf[64];

int	main(void)
{
	t_arena	a;
	void	*p;

	lib_arena_init(&a, g_buf, sizeof(g_buf));
	lib_arena_reset(&a);
	if (a.used != 0)
		FAIL("reset of a fresh arena left used at %zu", a.used);
	if (lib_arena_take(&a, 10, 1) == NULL || lib_arena_take(&a, 4, 4) == NULL)
		FAIL("takes failed before the reset");
	if (a.used == 0)
		FAIL("used is 0 after two takes");
	lib_arena_reset(&a);
	if (a.used != 0)
		FAIL("used is %zu after reset, want 0", a.used);
	if (a.base != g_buf || a.cap != sizeof(g_buf))
		FAIL("reset changed base or cap");
	p = lib_arena_take(&a, 8, 8);
	if (p != g_buf)
		FAIL("the first take after reset is not the base");
	/* a full arena works again after a reset */
	if (lib_arena_take(&a, sizeof(g_buf) - 8, 1) == NULL)
		FAIL("could not fill the arena");
	if (lib_arena_take(&a, 1, 1) != NULL)
		FAIL("a full arena gave memory");
	lib_arena_reset(&a);
	if (a.used != 0)
		FAIL("used is %zu after reset of a full arena", a.used);
	if (lib_arena_take(&a, sizeof(g_buf), 1) != g_buf)
		FAIL("the whole arena is not free after the reset");
	return (0);
}
