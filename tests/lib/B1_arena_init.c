/* B1: lib_arena_init sets base, cap and used 0 */
#include <stdio.h>
#include <string.h>
#include "lib/lib_arena.h"

#define FAIL(...) do { fprintf(stderr, "FAIL %s: ", __FILE__); \
	fprintf(stderr, __VA_ARGS__); fputc('\n', stderr); return (1); } while (0)

int	main(void)
{
	static unsigned char	buf[256];
	static unsigned char	other[64];
	t_arena					a;

	memset(&a, 0xFF, sizeof(a));
	lib_arena_init(&a, buf, sizeof(buf));
	if (a.base != buf)
		FAIL("base is not the given buffer");
	if (a.cap != sizeof(buf))
		FAIL("cap is %zu, want %zu", a.cap, sizeof(buf));
	if (a.used != 0)
		FAIL("used is %zu after init of a garbage struct, want 0", a.used);
	a.used = 40;
	lib_arena_init(&a, other, sizeof(other));
	if (a.base != other || a.cap != sizeof(other))
		FAIL("a second init did not replace base and cap");
	if (a.used != 0)
		FAIL("a second init left used at %zu, want 0", a.used);
	lib_arena_init(&a, buf, 0);
	if (a.cap != 0 || a.used != 0 || a.base != buf)
		FAIL("init with cap 0 gave cap %zu used %zu", a.cap, a.used);
	return (0);
}
