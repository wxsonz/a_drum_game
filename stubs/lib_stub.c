/* stubs/lib_stub.c: stands in for core/lib/ until it has code. */
#include <stddef.h>
#include "lib/lib_arena.h"
#include "lib/lib_csv.h"
#include "lib/lib_num.h"

void	lib_arena_init(t_arena *arena, void *base, size_t cap)
{
	arena->base = base;
	arena->used = 0;
	arena->cap = cap;
}

void	*lib_arena_take(t_arena *arena, size_t size, size_t align)
{
	(void)arena;
	(void)size;
	(void)align;
	return (NULL);
}

void	lib_arena_reset(t_arena *arena)
{
	arena->used = 0;
}

void	lib_csv_start(t_lib_csv *csv, const char *bytes, size_t len)
{
	(void)csv;
	(void)bytes;
	(void)len;
}

bool	lib_csv_next(t_lib_csv *csv, t_lib_csv_row *row)
{
	(void)csv;
	(void)row;
	return (false);
}

bool	lib_slice_is(t_lib_slice s, const char *text)
{
	(void)s;
	(void)text;
	return (false);
}

bool	lib_num_is_float(const char *s, size_t len)
{
	(void)s;
	(void)len;
	return (false);
}

bool	lib_num_parse_float(const char *s, size_t len, double *out)
{
	(void)s;
	(void)len;
	(void)out;
	return (false);
}

int64_t	lib_num_to_int(const char *s, size_t len)
{
	(void)s;
	(void)len;
	return (0);
}
