/* core/data/data.h: parses the data tables at init (DATA-5).
   See core/data/CONTRACT.md */
#ifndef DATA_H
# define DATA_H
# include <stdbool.h>
# include "core.h"
# include "state/state.h"
# include "lib/lib_arena.h"

bool	data_init(t_data *data, const t_core_config *cfg, t_arena *arena,
			t_core_error *err);

#endif
