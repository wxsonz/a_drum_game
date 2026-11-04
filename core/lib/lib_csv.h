/* core/lib/lib_csv.h: reading CSV bytes, one row at a time, without
   copying. See lib/CONTRACT.md */
#ifndef LIB_CSV_H
# define LIB_CSV_H
# include <stdbool.h>
# include <stddef.h>
# include <stdint.h>

# define LIB_CSV_CELL_CAP 32

typedef struct s_lib_slice
{
	const char	*ptr;
	size_t		len;
}	t_lib_slice;

typedef struct s_lib_csv
{
	const char	*bytes;
	size_t		len;
	size_t		pos;
	uint32_t	line;
}	t_lib_csv;

typedef struct s_lib_csv_row
{
	t_lib_slice	cells[LIB_CSV_CELL_CAP];
	uint32_t	count;
	uint32_t	line;
	bool		overflow;
}	t_lib_csv_row;

void	lib_csv_start(t_lib_csv *csv, const char *bytes, size_t len);
bool	lib_csv_next(t_lib_csv *csv, t_lib_csv_row *row);
bool	lib_slice_is(t_lib_slice s, const char *text);

#endif
