/* core/data/data_internal.h: internal helpers for core/data/. */
#ifndef DATA_INTERNAL_H
# define DATA_INTERNAL_H
# include <stdbool.h>
# include <stdint.h>
# include "core.h"
# include "lib/lib_arena.h"
# include "state/state_data.h"

typedef struct s_data_ctx
{
	const char		*file;
	t_core_error	*err;
}	t_data_ctx;

typedef struct s_data_col
{
	int32_t		idx;
	const char	*name;
}	t_data_col;

#endif
