/* core/data/data_read.c: read functions over the data tables.
   See core/data/CONTRACT.md */
#include <stddef.h>
#include <stdint.h>
#include <string.h>
#include "data/data_read.h"
#include "state/state_data.h"
#include "state/state_judge.h"

const t_data_judge	*data_judge(const t_data *data, uint8_t grade)
{
	/* 1. validate state pointer */
	if (!data || !data->judge)
		return (NULL);

	/* 2. return matching row */
	if (grade == JUDGE_GOOD)
		return (&data->judge[data->row_good]);
	if (grade == JUDGE_OK)
		return (&data->judge[data->row_ok]);
	if (grade == JUDGE_BAD)
		return (&data->judge[data->row_bad]);
	return (NULL);
}

double	data_clear_pct(const t_data *data, const char *base)
{
	uint32_t	i;

	/* 1. check pointers and default */
	if (!data || !data->play)
		return (0.0);
	if (!base || !data->course)
		return (data->play->clear_default_pct);

	/* 2. find course by name */
	i = 0;
	while (i < data->course_count)
	{
		if (strcmp(data->course[i].name, base) == 0)
			return (data->course[i].clear_pct);
		i++;
	}

	/* 3. fall back to play clear_default_pct */
	return (data->play->clear_default_pct);
}
