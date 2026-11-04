/* core/lib/lib_arena.c: bump arenas over one fixed buffer. See
   lib/CONTRACT.md */
#include <stddef.h>
#include <stdint.h>
#include "lib/lib_arena.h"

void	lib_arena_init(t_arena *arena, void *base, size_t cap)
{
	arena->base = base;
	arena->cap = cap;
	arena->used = 0;
}

void	*lib_arena_take(t_arena *arena, size_t size, size_t align)
{
	uintptr_t		addr;
	size_t			pad;
	size_t			room;
	unsigned char	*p;

	/* 1. the padding that aligns the current address */
	addr = (uintptr_t)arena->base + arena->used;
	pad = (align - (addr & (align - 1))) & (align - 1);
	/* 2. refuse when the padded size does not fit (checked so that
	   used + size can never wrap around) */
	room = arena->cap - arena->used;
	if (pad > room || size > room - pad)
		return (NULL);
	/* 3. hand out the memory and move used past it */
	p = arena->base + arena->used + pad;
	arena->used += pad + size;
	return (p);
}

void	lib_arena_reset(t_arena *arena)
{
	arena->used = 0;
}
