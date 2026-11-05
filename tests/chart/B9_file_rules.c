/* B9 (spec section 1, section 7 step 1): the file. Line 1 is exactly
   `taiko-chart 1`; the file is UTF-8 with no byte-order mark. Anything else
   on line 1 means it is not a chart (version 2, no version, other case,
   extra blanks, a comment or blank line first, a BOM). A whole file is
   invalid when one line is. Refusals: `chart.tkc: line 1: <what>`.
   (The wordings are proposals: see tkc_test.h.) */
#include "tkc_test.h"

#define MAGIC_TEXT "line 1 is not taiko-chart 1"

/* the ten-key header and a minimal chart under the given first line */
static void	with_first(const char *first)
{
	tkc_make(TKC_T120 "notes\n1:0 d\n");
	{
		char	rest[TEXT_CAP];

		strcpy(rest, g_text + strlen("taiko-chart 1\n"));
		tja_reset();
		tja_add(first);
		tja_add(rest);
	}
}

static void	refuse_first(const char *what, const char *first)
{
	with_first(first);
	TKC_REFUSE(what, 1);
}

int	main(void)
{
	t_chart	chart;

	refuse_first("version 2", "taiko-chart 2\n");
	refuse_first("version 0", "taiko-chart 0\n");
	refuse_first("version 10", "taiko-chart 10\n");
	refuse_first("version 1.0", "taiko-chart 1.0\n");
	refuse_first("no version", "taiko-chart\n");
	refuse_first("version 1x", "taiko-chart 1x\n");
	refuse_first("another case", "Taiko-chart 1\n");
	refuse_first("upper case", "TAIKO-CHART 1\n");
	refuse_first("two spaces: line 1 is exactly the text", "taiko-chart  1\n");
	refuse_first("a tab", "taiko-chart\t1\n");
	refuse_first("a leading space", " taiko-chart 1\n");
	refuse_first("another name", "taiko-chrat 1\n");
	refuse_first("a TJA line", "TITLE:song\n");
	refuse_first("a blank line first", "\ntaiko-chart 1\n");
	refuse_first("a comment first", "# my chart\ntaiko-chart 1\n");
	refuse_first("a BOM before the magic", "\xEF\xBB\xBF" "taiko-chart 1\n");
	refuse_first("magic on line 2 only", "id: " TKC_ID "\ntaiko-chart 1\n");

	/* an empty file, a file of the magic line alone */
	tja_reset();
	TKC_REFUSE("empty file", TKC_ANY_LINE);
	tja_reset();
	tja_add("taiko-chart 1\n");
	TKC_REFUSE("magic alone: no tempo, no header", TKC_ANY_LINE);
	tja_reset();
	tja_add("taiko-chart 1");
	TKC_REFUSE("magic alone, no newline", TKC_ANY_LINE);

	/* CRLF after the magic line is a line end, not part of the text */
	with_first("taiko-chart 1\r\n");
	TKC_ACCEPT("CRLF after the magic", &chart);

	/* UTF-8: any text may be UTF-8; bytes that are not UTF-8 are refused at
	   their line (the title is line 3) */
	tkc_begin("title", "caf\xC3\xA9 \xE3\x82\x86\xE3\x81\x86\xE3\x82\x84\xE3\x81\x91 \xF0\x9F\xA5\x81");
	tja_add(TKC_T120 "notes\n1:0 d\n");
	TKC_ACCEPT("UTF-8 title, 2, 3 and 4 byte forms", &chart);
	tkc_begin("title", "bad \xFF byte");
	tja_add(TKC_T120 "notes\n1:0 d\n");
	TKC_REFUSE("0xFF in the title", 3);
	tkc_begin("title", "cut \xE3\x82");
	tja_add(TKC_T120 "notes\n1:0 d\n");
	TKC_REFUSE("a cut 3-byte sequence", 3);
	tkc_begin("audio", "\x83\x56\x83\x74\x83\x67.ogg");
	tja_add(TKC_T120 "notes\n1:0 d\n");
	TKC_REFUSE("Shift-JIS in audio", 4);
	return (0);
}
