/* core/core.h: everything an engine may call (rules/07_engine.md).
   Must compile as C and C++. */
#ifndef CORE_H
# define CORE_H
# include <stddef.h>
# include <stdint.h>
# include "state/state_input.h"
# include "state/state_view.h"
# ifdef __cplusplus
extern "C" {
# endif

typedef struct s_state	t_state;

/* files: judge.csv, course.csv, play.csv (data/) and chart.tja (G-004) */
typedef struct s_core_file
{
	const char	*name;
	const char	*bytes;
	size_t		len;
}	t_core_file;

typedef struct s_core_config
{
	uint64_t			seed;
	uint32_t			ups;
	const t_core_file	*files;
	uint32_t			file_count;
}	t_core_config;

typedef struct s_core_error
{
	char	text[256];
}	t_core_error;

size_t			core_memory_size(void);
t_state			*core_init(void *memory, const t_core_config *cfg,
					t_core_error *err);
void			core_cmd(t_state *state, const t_cmd *cmd);
void			core_tick(t_state *state);
const t_view	*core_view(const t_state *state);

# ifdef __cplusplus
}
# endif
#endif
