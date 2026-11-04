/* core/lib/lib_csv.c: CSV rows read straight from the bytes, no copy.
   See lib/CONTRACT.md */
#include <string.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include "lib/lib_csv.h"

/* true when the bytes from start to end hold only spaces and tabs */
static bool	is_blank(const char *bytes, size_t start, size_t end)
{
	size_t	i;

	i = start;
	while (i < end)
	{
		if (bytes[i] != ' ' && bytes[i] != '\t')
			return (false);
		i++;
	}
	return (true);
}

/* store the cell from start to end, trimmed of spaces and tabs */
static void	set_cell(t_lib_csv_row *row, uint32_t index, const char *start,
				const char *end)
{
	const char	*b;
	const char	*e;

	b = start;
	e = end;
	while (b < e && (*b == ' ' || *b == '\t'))
		b++;
	while (e > b && (e[-1] == ' ' || e[-1] == '\t'))
		e--;
	row->cells[index].ptr = b;
	row->cells[index].len = (size_t)(e - b);
}

void	lib_csv_start(t_lib_csv *csv, const char *bytes, size_t len)
{
	csv->bytes = bytes;
	csv->len = len;
	csv->pos = 0;
	csv->line = 0;
}

bool	lib_csv_next(t_lib_csv *csv, t_lib_csv_row *row)
{
	const char	*bytes;
	size_t		len;
	size_t		start;
	size_t		end;
	size_t		next;
	size_t		i;
	size_t		ce;
	uint32_t	cells;

	bytes = csv->bytes;
	len = csv->len;
	while (csv->pos < len)
	{
		/* 1. take one line: up to the \n or the end of the bytes,
		   with one \r before the end dropped */
		start = csv->pos;
		csv->line++;
		i = start;
		while (i < len && bytes[i] != '\n')
			i++;
		end = i;
		next = i;
		if (i < len)
			next = i + 1;
		if (end > start && bytes[end - 1] == '\r')
			end--;
		/* 2. a line of only spaces and tabs is skipped, but the
		   line number still counted it */
		if (is_blank(bytes, start, end))
		{
			csv->pos = next;
			continue;
		}
		/* 3. split the line at commas, trimming each cell; past
		   the cap the cells are dropped and overflow is set */
		cells = 0;
		row->overflow = false;
		i = start;
		while (1)
		{
			ce = i;
			while (ce < end && bytes[ce] != ',')
				ce++;
			if (cells < LIB_CSV_CELL_CAP)
				set_cell(row, cells, bytes + i, bytes + ce);
			else
				row->overflow = true;
			cells++;
			if (ce == end)
				break;
			i = ce + 1;
		}
		/* 4. store the row: the cap is the most count ever reports */
		row->count = (uint32_t)cells;
		if (cells > LIB_CSV_CELL_CAP)
			row->count = LIB_CSV_CELL_CAP;
		row->line = csv->line;
		csv->pos = next;
		return (true);
	}
	return (false);
}

bool	lib_slice_is(t_lib_slice s, const char *text)
{
	/* 1. text must be exactly s.len bytes long */
	if (strlen(text) != s.len)
		return (false);
	/* 2. compare exactly s.len bytes */
	if (s.len == 0)
		return (true);
	return (memcmp(s.ptr, text, s.len) == 0);
}
