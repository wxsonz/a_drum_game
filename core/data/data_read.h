/* core/data/data_read.h: read functions over the data tables.
   See core/data/CONTRACT.md */
#ifndef DATA_READ_H
# define DATA_READ_H
# include <stdint.h>
# include "state/state_data.h"
# include "state/state_judge.h"

const t_data_judge	*data_judge(const t_data *data, uint8_t grade);
double				data_clear_pct(const t_data *data, const char *base);

#endif
