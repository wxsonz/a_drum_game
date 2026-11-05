/* B9 (spec section 6): structure lines. section LABEL BAR-BAR (LABEL one
   word or "quoted text"; sections may not overlap); pattern NAME GRID
   CELLS (GRID 1/N, N in 1 2 3 4 6 8 12 16; CELLS d k D K . and `|`);
   use NAME POS... (the pattern must exist; positions as everywhere). */
#include "tkc_test.h"

typedef struct s_case
{
	const char	*what;
	const char	*body;
}	t_case;

#define END "notes\n1:0 d\n"
#define P1 "pattern A 1/4 d k\n"

static const t_case	g_bad[] = {
	/* section */
	{"sections overlap at a bar", TKC_T120 "section a 1-8\nsection b 8-12 # @@\n" END},
	{"sections overlap, nested", TKC_T120 "section a 1-8\nsection b 3-4 # @@\n" END},
	{"sections overlap, same range", TKC_T120 "section a 2-5\nsection b 2-5 # @@\n" END},
	{"sections overlap, the later first", TKC_T120 "section a 5-9\nsection b 1-5 # @@\n" END},
	{"sections overlap, one bar", TKC_T120 "section a 4-4\nsection b 4-4 # @@\n" END},
	{"quoted section overlaps", TKC_T120 "section \"a b\" 1-8\nsection \"c d\" 2-3 # @@\n" END},
	{"section with no range", TKC_T120 "section intro # @@\n" END},
	{"section with nothing", TKC_T120 "section # @@\n" END},
	{"section range only", TKC_T120 "section 1-8 # @@\n" END},
	{"section range 1-", TKC_T120 "section a 1- # @@\n" END},
	{"section range -8", TKC_T120 "section a -8 # @@\n" END},
	{"section range letters", TKC_T120 "section a x-y # @@\n" END},
	{"section range as positions", TKC_T120 "section a 1:0-8:0 # @@\n" END},
	{"section bar 0", TKC_T120 "section a 0-8 # @@\n" END},
	{"section range with a space", TKC_T120 "section a 1 8 # @@\n" END},
	{"section range with 1..8", TKC_T120 "section a 1..8 # @@\n" END},
	{"section unterminated quote", TKC_T120 "section \"intro 1-8 # @@\n" END},
	{"section two-word label unquoted", TKC_T120 "section my intro 1-8 # @@\n" END},
	{"section extra word", TKC_T120 "section a 1-8 more # @@\n" END},
	/* pattern */
	{"grid 1/5", TKC_T120 "pattern A 1/5 d k # @@\n" END},
	{"grid 1/7", TKC_T120 "pattern A 1/7 d k # @@\n" END},
	{"grid 1/9", TKC_T120 "pattern A 1/9 d k # @@\n" END},
	{"grid 1/10", TKC_T120 "pattern A 1/10 d k # @@\n" END},
	{"grid 1/24", TKC_T120 "pattern A 1/24 d k # @@\n" END},
	{"grid 1/32", TKC_T120 "pattern A 1/32 d k # @@\n" END},
	{"grid 1/0", TKC_T120 "pattern A 1/0 d k # @@\n" END},
	{"grid 2/4", TKC_T120 "pattern A 2/4 d k # @@\n" END},
	{"grid 3/4", TKC_T120 "pattern A 3/4 d k # @@\n" END},
	{"grid 4", TKC_T120 "pattern A 4 d k # @@\n" END},
	{"grid 1/-4", TKC_T120 "pattern A 1/-4 d k # @@\n" END},
	{"grid a/4", TKC_T120 "pattern A a/4 d k # @@\n" END},
	{"grid is a cell", TKC_T120 "pattern A d k # @@\n" END},
	{"pattern with nothing", TKC_T120 "pattern # @@\n" END},
	{"pattern with a name only", TKC_T120 "pattern A # @@\n" END},
	{"cell x", TKC_T120 "pattern A 1/4 d x k # @@\n" END},
	{"cell 1", TKC_T120 "pattern A 1/4 d 1 # @@\n" END},
	{"cell a roll", TKC_T120 "pattern A 1/4 d roll # @@\n" END},
	{"cell with a position", TKC_T120 "pattern A 1/4 d 1:0 # @@\n" END},
	{"cell lower-case big x", TKC_T120 "pattern A 1/4 d o # @@\n" END},
	/* use */
	{"use of an unknown pattern", TKC_T120 P1 "use B 1:0 # @@\n" END},
	{"use before any pattern", TKC_T120 "use A 1:0 # @@\n" END},
	{"use with no pattern name", TKC_T120 P1 "use # @@\n" END},
	{"use with no position", TKC_T120 P1 "use A # @@\n" END},
	{"use bad position", TKC_T120 P1 "use A 1:4 # @@\n" END},
	{"use bad second position", TKC_T120 P1 "use A 1:0 3:9 # @@\n" END},
	{"use a bad fraction", TKC_T120 P1 "use A 1:0+2/4 # @@\n" END},
	{"use with a bar only", TKC_T120 P1 "use A 3 # @@\n" END},
	{"use with a comma", TKC_T120 P1 "use A 1:0, 2:0 # @@\n" END},
};

int	main(void)
{
	t_chart		chart;
	unsigned	i;

	for (i = 0; i < sizeof g_bad / sizeof g_bad[0]; i++)
		TKC_REFUSE_BODY(g_bad[i].what, g_bad[i].body);

	/* sections that touch or sit apart are fine; labels of several shapes */
	tkc_make(TKC_T120 "section a 1-8\nsection b 9-12\nsection c 20-30\n"
		"section d 14-14\nsection \"e # f\" 15-19\n" END);
	TKC_ACCEPT("sections that do not overlap", &chart);

	/* every allowed grid is fine */
	tkc_make(TKC_T120 "pattern A 1/1 d\npattern B 1/2 d\npattern C 1/3 d\n"
		"pattern D 1/4 d\npattern E 1/6 d\npattern F 1/8 d\npattern G 1/12 d\n"
		"pattern H 1/16 d\n" END);
	TKC_ACCEPT("grids 1 2 3 4 6 8 12 16", &chart);

	/* every cell kind, with a reading bar between */
	tkc_make(TKC_T120 "pattern A 1/4 d k D K . | . d\nuse A 1:0\nnotes\n");
	TKC_ACCEPT("every cell", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 5, "d k D K d");
	return (0);
}
