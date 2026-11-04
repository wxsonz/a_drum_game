/* B4: lines end at \n; a \r before it is dropped; lines with only spaces
   or tabs are skipped; row.line is the 1-based line number. */
#include <stdio.h>
#include <string.h>
#include "lib/lib_csv.h"

#define FAIL(...) do { fprintf(stderr, "FAIL %s: ", __FILE__); \
	fprintf(stderr, __VA_ARGS__); fputc('\n', stderr); return (1); } while (0)

/* the next row must exist, be on line `line`, have `count` cells and
   cells[0] equal to `first` */
static int	row_is(t_lib_csv *c, uint32_t line, uint32_t count,
				const char *first)
{
	t_lib_csv_row	row;

	memset(&row, 0xFF, sizeof(row));
	if (!lib_csv_next(c, &row))
		FAIL("no row, want the one on line %u (%s)", line, first);
	if (row.line != line)
		FAIL("row '%s' is on line %u, want %u", first, row.line, line);
	if (row.count != count)
		FAIL("row on line %u has %u cells, want %u", line, row.count, count);
	if (!lib_slice_is(row.cells[0], first))
		FAIL("row on line %u: first cell is '%.*s', want '%s'", line,
			(int)row.cells[0].len, row.cells[0].ptr, first);
	if (row.overflow)
		FAIL("row on line %u has overflow", line);
	return (0);
}

static int	none_left(t_lib_csv *c, const char *where)
{
	t_lib_csv_row	row;

	memset(&row, 0, sizeof(row));
	if (lib_csv_next(c, &row))
		FAIL("%s: a row is left, want none", where);
	if (lib_csv_next(c, &row))
		FAIL("%s: a row appeared on the second call after the end", where);
	return (0);
}

int	main(void)
{
	t_lib_csv		c;
	t_lib_csv_row	row;
	const char		*t;

	/* plain lines */
	t = "a,b\nc,d\n";
	lib_csv_start(&c, t, strlen(t));
	if (row_is(&c, 1, 2, "a") || row_is(&c, 2, 2, "c") || none_left(&c, "lf"))
		return (1);
	/* CRLF: the \r is not in the last cell */
	t = "a,b\r\nc,d\r\n";
	lib_csv_start(&c, t, strlen(t));
	if (row_is(&c, 1, 2, "a"))
		return (1);
	lib_csv_start(&c, t, strlen(t));
	if (!lib_csv_next(&c, &row) || row.count != 2)
		FAIL("crlf: first row not read");
	if (row.cells[1].len != 1 || !lib_slice_is(row.cells[1], "b"))
		FAIL("crlf: last cell is %zu bytes, want 'b' with no \\r",
			row.cells[1].len);
	if (row_is(&c, 2, 2, "c") || none_left(&c, "crlf"))
		return (1);
	/* a single-cell line with CRLF */
	t = "abc\r\n";
	lib_csv_start(&c, t, strlen(t));
	if (!lib_csv_next(&c, &row) || row.count != 1
		|| !lib_slice_is(row.cells[0], "abc"))
		FAIL("crlf: single cell is not 'abc'");
	/* blank lines are skipped, but still counted */
	t = "\n\na\n   \n\t \t\n\nb\n";
	lib_csv_start(&c, t, strlen(t));
	if (row_is(&c, 3, 1, "a") || row_is(&c, 7, 1, "b")
		|| none_left(&c, "blank"))
		return (1);
	/* blank lines with CRLF */
	t = "\r\n  \r\nx\r\n\t\r\ny\r\n";
	lib_csv_start(&c, t, strlen(t));
	if (row_is(&c, 3, 1, "x") || row_is(&c, 5, 1, "y")
		|| none_left(&c, "blank crlf"))
		return (1);
	/* only blank lines, and nothing at all */
	t = "\n  \n\t\n\r\n";
	lib_csv_start(&c, t, strlen(t));
	if (none_left(&c, "only blank lines"))
		return (1);
	lib_csv_start(&c, "", 0);
	if (none_left(&c, "empty input"))
		return (1);
	t = "   ";
	lib_csv_start(&c, t, strlen(t));
	if (none_left(&c, "only spaces, no newline"))
		return (1);
	/* a line with spaces around its content is a row, not blank */
	t = "  a  \n";
	lib_csv_start(&c, t, strlen(t));
	if (row_is(&c, 1, 1, "a") || none_left(&c, "padded"))
		return (1);
	/* a line with only a comma is a row of two empty cells */
	t = ",\n";
	lib_csv_start(&c, t, strlen(t));
	if (row_is(&c, 1, 2, "") || none_left(&c, "comma"))
		return (1);
	/* the last line without a newline is still a row (assumed: the
	   contract says lines end at \n, and does not say what the end of the
	   bytes does) */
	t = "a\nb";
	lib_csv_start(&c, t, strlen(t));
	if (row_is(&c, 1, 1, "a") || row_is(&c, 2, 1, "b")
		|| none_left(&c, "no final newline"))
		return (1);
	/* len stops the read: the bytes after len are never part of a row */
	t = "a,b\nc,d\n";
	lib_csv_start(&c, t, 4);
	if (row_is(&c, 1, 2, "a") || none_left(&c, "len 4"))
		return (1);
	lib_csv_start(&c, t, 0);
	if (none_left(&c, "len 0"))
		return (1);
	/* the first line number is 1 */
	t = "q\n";
	lib_csv_start(&c, t, strlen(t));
	if (row_is(&c, 1, 1, "q"))
		return (1);
	return (0);
}
