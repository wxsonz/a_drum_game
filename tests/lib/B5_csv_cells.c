/* B5: cells are split at ',' and trimmed of spaces and tabs; a row with more
   than LIB_CSV_CELL_CAP cells keeps the first ones and sets overflow;
   lib_csv_next returns false when no row is left. */
#include <stdio.h>
#include <string.h>
#include "lib/lib_csv.h"

#define FAIL(...) do { fprintf(stderr, "FAIL %s: ", __FILE__); \
	fprintf(stderr, __VA_ARGS__); fputc('\n', stderr); return (1); } while (0)

/* a row with a canary after it: a write past the row is seen */
typedef struct s_guard
{
	t_lib_csv_row	row;
	unsigned char	canary[64];
}	t_guard;

/* read the first row of `text` into g, with g full of junk before */
static int	read_row(t_guard *g, const char *text, const char *what)
{
	t_lib_csv	c;
	size_t		i;

	memset(g, 0xFF, sizeof(*g));
	memset(g->canary, 0x5A, sizeof(g->canary));
	lib_csv_start(&c, text, strlen(text));
	if (!lib_csv_next(&c, &g->row))
		FAIL("%s: no row", what);
	for (i = 0; i < sizeof(g->canary); i++)
		if (g->canary[i] != 0x5A)
			FAIL("%s: wrote past the end of the row", what);
	return (0);
}

/* the cells of the row must be exactly want[0..n-1] */
static int	cells_are(const char *text, const char *const *want, uint32_t n,
				const char *what)
{
	t_guard		g;
	uint32_t	i;

	if (read_row(&g, text, what))
		return (1);
	if (g.row.count != n)
		FAIL("%s: %u cells, want %u", what, g.row.count, n);
	if (g.row.overflow)
		FAIL("%s: overflow is set", what);
	for (i = 0; i < n; i++)
		if (!lib_slice_is(g.row.cells[i], want[i]))
			FAIL("%s: cell %u is '%.*s', want '%s'", what, i,
				(int)g.row.cells[i].len, g.row.cells[i].ptr, want[i]);
	return (0);
}

/* a row of `n` cells "c0,c1,c2..." */
static int	many(uint32_t n, const char *what)
{
	char		text[1024];
	size_t		len;
	uint32_t	i;
	t_guard		g;
	char		name[16];
	uint32_t	kept;

	len = 0;
	for (i = 0; i < n; i++)
		len += (size_t)snprintf(text + len, sizeof(text) - len, "%sc%u",
				i ? "," : "", i);
	if (read_row(&g, text, what))
		return (1);
	kept = n < LIB_CSV_CELL_CAP ? n : LIB_CSV_CELL_CAP;
	if (g.row.count != kept)
		FAIL("%s: count is %u, want %u", what, g.row.count, kept);
	if (g.row.overflow != (n > LIB_CSV_CELL_CAP))
		FAIL("%s: overflow is %d, want %d", what, g.row.overflow,
			n > LIB_CSV_CELL_CAP);
	for (i = 0; i < kept; i++)
	{
		snprintf(name, sizeof(name), "c%u", i);
		if (!lib_slice_is(g.row.cells[i], name))
			FAIL("%s: cell %u is '%.*s', want '%s'", what, i,
				(int)g.row.cells[i].len, g.row.cells[i].ptr, name);
	}
	return (0);
}

int	main(void)
{
	t_lib_csv		c;
	t_guard			g;
	const char		*t;
	const char		*w1[] = {"a", "b", "c"};
	const char		*w2[] = {"a", "", "c"};
	const char		*w3[] = {"a", "b", ""};
	const char		*w4[] = {"", ""};
	const char		*w5[] = {"abc"};
	const char		*w6[] = {"a b", "c d"};
	const char		*w7[] = {"x"};
	const char		*w8[] = {"a", "", "b"};

	/* split at commas */
	if (cells_are("a,b,c", w1, 3, "plain") || cells_are("abc", w5, 1, "one"))
		return (1);
	/* trim spaces and tabs, both sides */
	if (cells_are("  a , b\t,\tc  ", w1, 3, "trim")
		|| cells_are(" \t a\t \t,b ,  c\t", w1, 3, "trim mixed"))
		return (1);
	/* spaces inside a cell stay */
	if (cells_are("a b, c d ", w6, 2, "inner spaces"))
		return (1);
	/* empty cells: in the middle, at the end, only commas, only blanks */
	if (cells_are("a,,c", w2, 3, "empty middle")
		|| cells_are("a,b,", w3, 3, "empty last")
		|| cells_are(",", w4, 2, "comma only")
		|| cells_are(" \t, ", w4, 2, "blank cells")
		|| cells_are("a, \t ,b", w8, 3, "blank middle cell"))
		return (1);
	/* a trim does not eat the CR of a CRLF line into the cells */
	if (cells_are("a,b,c\r\n", w1, 3, "crlf"))
		return (1);
	/* cells point into the bytes, no copy */
	t = "  a , bb";
	if (read_row(&g, t, "ptr"))
		return (1);
	if (g.row.cells[0].ptr != t + 2 || g.row.cells[0].len != 1)
		FAIL("ptr: cell 0 is not the byte at offset 2");
	if (g.row.cells[1].ptr != t + 6 || g.row.cells[1].len != 2)
		FAIL("ptr: cell 1 is not the 2 bytes at offset 6");
	/* the cap: below, at, and above it */
	if (many(1, "1 cell") || many(LIB_CSV_CELL_CAP - 1, "cap - 1 cells")
		|| many(LIB_CSV_CELL_CAP, "cap cells")
		|| many(LIB_CSV_CELL_CAP + 1, "cap + 1 cells")
		|| many(LIB_CSV_CELL_CAP + 8, "cap + 8 cells")
		|| many(200, "200 cells"))
		return (1);
	/* a short row after an overflow row has no overflow and the right
	   count, with the same row struct */
	{
		char	big[512];
		size_t	len;
		uint32_t	i;

		len = 0;
		for (i = 0; i < LIB_CSV_CELL_CAP + 5; i++)
			len += (size_t)snprintf(big + len, sizeof(big) - len, "%s%u",
					i ? "," : "", i);
		big[len++] = '\n';
		memcpy(big + len, "p,q\nr\n", 7);
		lib_csv_start(&c, big, strlen(big));
		memset(&g, 0, sizeof(g));
		if (!lib_csv_next(&c, &g.row) || !g.row.overflow)
			FAIL("reuse: the long row is not read with overflow");
		if (g.row.line != 1)
			FAIL("reuse: long row on line %u, want 1", g.row.line);
		if (!lib_csv_next(&c, &g.row))
			FAIL("reuse: no row after the long one");
		if (g.row.overflow || g.row.count != 2 || g.row.line != 2
			|| !lib_slice_is(g.row.cells[0], "p")
			|| !lib_slice_is(g.row.cells[1], "q"))
			FAIL("reuse: row 'p,q' wrong (count %u, overflow %d, line %u)",
				g.row.count, g.row.overflow, g.row.line);
		if (!lib_csv_next(&c, &g.row) || g.row.count != 1 || g.row.overflow
			|| !lib_slice_is(g.row.cells[0], "r"))
			FAIL("reuse: row 'r' wrong");
		/* no row left: false, and false again */
		if (lib_csv_next(&c, &g.row))
			FAIL("a row is left after the last one");
		if (lib_csv_next(&c, &g.row))
			FAIL("a row appeared on a second call after the end");
	}
	/* no row left on an empty start */
	lib_csv_start(&c, "", 0);
	if (lib_csv_next(&c, &g.row))
		FAIL("a row came out of empty bytes");
	/* a single cell row ends the input */
	t = "x";
	if (cells_are(t, w7, 1, "no newline"))
		return (1);
	return (0);
}
