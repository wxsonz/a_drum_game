/* core/lib/lib_arena.h: arenas (rules/06_memory.md). See lib/CONTRACT.md */
#ifndef LIB_ARENA_H
# define LIB_ARENA_H
# include <stddef.h>

typedef struct s_arena
{
	unsigned char	*base;
	size_t			used;
	size_t			cap;
}	t_arena;

void	lib_arena_init(t_arena *arena, void *base, size_t cap);
void	*lib_arena_take(t_arena *arena, size_t size, size_t align);
void	lib_arena_reset(t_arena *arena);

#endif
