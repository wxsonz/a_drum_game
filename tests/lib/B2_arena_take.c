/* B2: lib_arena_take returns the next aligned address and moves used past
   it; memory isn't cleared; if it doesn't fit it returns NULL and used
   doesn't change. The buffer is 64-aligned, so an aligned offset is an
   aligned address. */
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include "lib/lib_arena.h"

#define FAIL(...) do { fprintf(stderr, "FAIL %s: ", __FILE__); \
	fprintf(stderr, __VA_ARGS__); fputc('\n', stderr); return (1); } while (0)

static _Alignas(64) unsigned char	g_buf[256];

/* take, and check the address (offset from g_buf) and the new used */
static int	step(t_arena *a, size_t size, size_t align, size_t want_off)
{
	unsigned char	*p;

	p = lib_arena_take(a, size, align);
	if (p == NULL)
		FAIL("take(%zu, %zu) returned NULL, want offset %zu", size, align,
			want_off);
	if (p != g_buf + want_off)
		FAIL("take(%zu, %zu) gave offset %td, want %zu", size, align,
			p - g_buf, want_off);
	if (((uintptr_t)p % align) != 0)
		FAIL("take(%zu, %zu) address is not aligned", size, align);
	if (a->used != want_off + size)
		FAIL("after take(%zu, %zu) used is %zu, want %zu", size, align,
			a->used, want_off + size);
	return (0);
}

/* must fail: NULL and used unchanged */
static int	refuse(t_arena *a, size_t size, size_t align, const char *why)
{
	size_t	before;

	before = a->used;
	if (lib_arena_take(a, size, align) != NULL)
		FAIL("take(%zu, %zu) did not return NULL (%s)", size, align, why);
	if (a->used != before)
		FAIL("failed take(%zu, %zu) changed used from %zu to %zu (%s)", size,
			align, before, a->used, why);
	return (0);
}

int	main(void)
{
	t_arena	a;
	size_t	i;
	void	*p;

	/* a run of takes with growing alignment */
	lib_arena_init(&a, g_buf, sizeof(g_buf));
	if (step(&a, 3, 1, 0) || step(&a, 4, 4, 4) || step(&a, 1, 1, 8)
		|| step(&a, 8, 8, 16) || step(&a, 1, 1, 24) || step(&a, 16, 16, 32)
		|| step(&a, 1, 1, 48) || step(&a, 1, 64, 64))
		return (1);
	/* align 1 never pads; an already aligned used never pads */
	lib_arena_init(&a, g_buf, sizeof(g_buf));
	if (step(&a, 8, 8, 0) || step(&a, 8, 8, 8) || step(&a, 5, 1, 16)
		|| step(&a, 1, 1, 21))
		return (1);
	/* memory isn't cleared */
	memset(g_buf, 0xAB, sizeof(g_buf));
	lib_arena_init(&a, g_buf, sizeof(g_buf));
	if (step(&a, 32, 8, 0))
		return (1);
	for (i = 0; i < 32; i++)
		if (g_buf[i] != 0xAB)
			FAIL("take cleared byte %zu of the memory", i);
	/* two takes never overlap */
	lib_arena_init(&a, g_buf, sizeof(g_buf));
	if (step(&a, 10, 1, 0) || step(&a, 10, 1, 10))
		return (1);
	/* arena full: an exact fit works, one more byte fails */
	lib_arena_init(&a, g_buf, 16);
	if (step(&a, 16, 1, 0) || refuse(&a, 1, 1, "arena is full"))
		return (1);
	lib_arena_init(&a, g_buf, 16);
	if (refuse(&a, 17, 1, "bigger than the whole arena"))
		return (1);
	if (step(&a, 16, 1, 0))
		return (1);
	/* a failed take takes nothing: a smaller one still fits after it */
	lib_arena_init(&a, g_buf, 16);
	if (step(&a, 9, 1, 0) || refuse(&a, 8, 1, "9 + 8 > 16")
		|| step(&a, 7, 1, 9))
		return (1);
	/* align padding counts: the size alone would fit, with padding not */
	lib_arena_init(&a, g_buf, 11);
	if (step(&a, 5, 1, 0) || refuse(&a, 4, 8, "5 + pad 3 + 4 > 11"))
		return (1);
	if (step(&a, 4, 1, 5) || step(&a, 2, 1, 9)
		|| refuse(&a, 1, 1, "11 of 11 used"))
		return (1);
	lib_arena_init(&a, g_buf, 12);
	if (step(&a, 5, 1, 0) || step(&a, 4, 8, 8))
		return (1);
	lib_arena_init(&a, g_buf, 16);
	if (step(&a, 1, 1, 0) || step(&a, 8, 8, 8) || refuse(&a, 1, 1, "full"))
		return (1);
	/* cap 0 */
	lib_arena_init(&a, g_buf, 0);
	if (refuse(&a, 1, 1, "cap is 0"))
		return (1);
	/* sizes so big that used + size wraps around */
	lib_arena_init(&a, g_buf, 16);
	if (step(&a, 8, 1, 0) || refuse(&a, SIZE_MAX, 1, "SIZE_MAX")
		|| refuse(&a, SIZE_MAX - 4, 1, "used + size wraps to 3"))
		return (1);
	/* a misaligned base: the ADDRESS is aligned, not the offset */
	lib_arena_init(&a, g_buf + 1, 15);
	p = lib_arena_take(&a, 1, 8);
	if (p != g_buf + 8)
		FAIL("base+1, take(1, 8) gave %p, want %p", p, (void *)(g_buf + 8));
	if (a.used != 8)
		FAIL("base+1, take(1, 8): used is %zu, want 8", a.used);
	p = lib_arena_take(&a, 3, 4);
	if (p != g_buf + 12 || a.used != 14)
		FAIL("base+1, take(3, 4): want offset 12 and used 14, used %zu",
			a.used);
	/* a take that fits only without the padding must fail */
	lib_arena_init(&a, g_buf + 1, 8);
	if (refuse(&a, 8, 8, "base+1: pad 7 + 8 > 8"))
		return (1);
	if (refuse(&a, 2, 8, "base+1: pad 7 + 2 > 8"))
		return (1);
	p = lib_arena_take(&a, 1, 8);
	if (p != g_buf + 8 || a.used != 8)
		FAIL("base+1, take(1, 8) in cap 8: want offset 8 and used 8");
	if (refuse(&a, 1, 1, "base+1: full"))
		return (1);
	return (0);
}
