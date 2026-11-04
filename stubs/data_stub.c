/* stubs/data_stub.c: stands in for core/data/ until it has code. */
#include <stddef.h>
#include "data/data.h"
#include "data/data_read.h"

bool	data_init(t_data *data, const t_core_config *cfg, t_arena *arena,
			t_core_error *err)
{
	(void)data;
	(void)cfg;
	(void)arena;
	(void)err;
	return (true);
}

const t_data_judge	*data_judge(const t_data *data, uint8_t grade)
{
	(void)data;
	(void)grade;
	return (NULL);
}

double	data_clear_pct(const t_data *data, const char *base)
{
	(void)data;
	(void)base;
	return (0.0);
}
