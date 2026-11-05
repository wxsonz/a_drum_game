/* B11 + B9 (CHART_FORMAT.md section 6, 6b): a block's refusals, each named at
   its line. A block with no `end`; an `end` with no block; a `pattern`,
   `use`, timing or `section` line inside a block; an absolute position in a
   block; a bad offset. Block lines count: every refusal below is at the
   line marked `# @@`, except where the spec leaves the line open (a block
   left open: the `pattern` line, the line that cut it, or the last line;
   BLK_REFUSE_ONE_OF says which are accepted). The words after
   `line N: ` are not pinned. */
#include "block_test.h"

typedef struct s_case
{
	const char	*what;
	const char	*body;
}	t_case;

/* a block P with the lines `x` and its `end`, a use and `notes`; Q is a
   finished block, so a nested `use Q` names something that exists */
#define IN(x) TKC_T120 "pattern Q\n0 k\nend\npattern P\n0 d\n" x "end\nuse P 2:0\nnotes\n"

/* a block P of the lines `x` alone, used once */
#define BLK(x) TKC_T120 "pattern P\n" x "end\nuse P 1:0\nnotes\n"

static const t_case	g_bad[] = {
	/* an `end` with no block open */
	{"end alone", TKC_T120 "end # @@\nnotes\n"},
	{"end after a short pattern", TKC_T120 "pattern A 1/4 d k\nend # @@\nnotes\n"},
	{"end twice", TKC_T120 "pattern A\n0 d\nend\nend # @@\nnotes\n"},
	{"end after a use", TKC_T120 "pattern A\n0 d\nend\nuse A 1:0\nend # @@\nnotes\n"},
	{"end after a section", TKC_T120 "section a 1-2\nend # @@\nnotes\n"},
	{"end among timing lines", TKC_T120 "tempo 2:0 90\nend # @@\nnotes\n"},
	{"end after notes", TKC_T120 "notes\n1:0 d\nend # @@\n"},
	{"end after a note line", TKC_T120 "notes\nend # @@\n1:0 d\n"},
	{"end with a word", TKC_T120 "pattern A\n0 d\nend now # @@\nnotes\n"},

	/* a nested pattern, use, timing or section line, each at its line */
	{"a block inside a block", IN("pattern R # @@\n")},
	{"a short pattern inside a block", IN("pattern R 1/4 d k # @@\n")},
	{"a block inside a block, first line", TKC_T120 "pattern P\npattern R # @@\n0 d\nend\nend\nnotes\n"},
	{"a use inside a block", IN("use Q 1:0 # @@\n")},
	{"a use inside a block, first line", TKC_T120 "pattern Q\n0 k\nend\npattern P\nuse Q 1:0 # @@\n0 d\nend\nnotes\n"},
	{"a use of the block itself", TKC_T120 "pattern P\n0 d\nuse P 1:0 # @@\nend\nnotes\n"},
	{"tempo inside a block", IN("tempo 2:0 90 # @@\n")},
	{"meter inside a block", IN("meter 2 3/4 # @@\n")},
	{"scroll inside a block", IN("scroll 2:0 2 # @@\n")},
	{"gogo inside a block", IN("gogo 2:0 - 3:0 # @@\n")},
	{"barline inside a block", IN("barline 2 off # @@\n")},
	{"section inside a block", IN("section a 1-2 # @@\n")},
	{"section inside a block, quoted label", IN("section \"a b\" 1-2 # @@\n")},
	{"notes inside a block", IN("notes # @@\n")},
	{"a header key inside a block", IN("level: 5 # @@\n")},

	/* an absolute position where an offset goes */
	{"absolute position, first line", BLK("1:0 d # @@\n")},
	{"absolute position, later line", BLK("0 d\n1:2 k # @@\n")},
	{"absolute position with a fraction", BLK("0 d\n1:0+1/2 k # @@\n")},
	{"absolute roll start", BLK("1:0 roll to 1 # @@\n")},
	{"absolute roll end", BLK("0 roll to 2:0 # @@\n")},
	{"absolute balloon", BLK("1:2 balloon 3 to 1:3 # @@\n")},
	{"absolute balloon end", BLK("0 balloon 3 to 1:3 # @@\n")},
	{"absolute position in a block never used",
		TKC_T120 "pattern P\n0 d\n1:2 k # @@\nend\nnotes\n"},

	/* a bad offset */
	{"negative offset", BLK("-1 d # @@\n")},
	{"plus sign", BLK("+1 d # @@\n")},
	{"decimal offset", BLK("1.5 d # @@\n")},
	{"fraction without beats", BLK("1/2 d # @@\n")},
	{"fraction of 0", BLK("0+0/2 d # @@\n")},
	{"fraction of 1", BLK("0+2/2 d # @@\n")},
	{"fraction above 1", BLK("0+3/2 d # @@\n")},
	{"denominator over 192", BLK("0+1/193 d # @@\n")},
	{"not in lowest terms", BLK("0+2/4 d # @@\n")},
	{"denominator 0", BLK("0+1/0 d # @@\n")},
	{"a space in the fraction", BLK("0+ 1/2 d # @@\n")},
	{"two slashes", BLK("0+1/2/3 d # @@\n")},
	{"exponent form", BLK("1e1 d # @@\n")},
	{"hex", BLK("0x1 d # @@\n")},
	{"letters", BLK("a d # @@\n")},
	{"comma", BLK("1, d # @@\n")},
	{"bar:beat with one part", BLK("1: d # @@\n")},
	{"no offset", BLK("d # @@\n")},
	{"an offset only", BLK("0 # @@\n")},
	{"a bad offset after good lines", BLK("0 d\n1 k\n2 D\n-3 K # @@\n")},
	{"a bad offset before good lines", BLK("-3 K # @@\n0 d\n1 k\n")},
	{"a bad offset in a block never used",
		TKC_T120 "pattern P\n0 d\n-1 k # @@\nend\nnotes\n"},
	{"roll end: negative", BLK("0 roll to -1 # @@\n")},
	{"roll end: decimal", BLK("0 roll to 1.5 # @@\n")},
	{"roll end: lowest terms", BLK("0 roll to 1+2/4 # @@\n")},
	{"roll end: fraction without beats", BLK("0 roll to 1/2 # @@\n")},
	{"balloon end: negative", BLK("0 balloon 3 to -1 # @@\n")},
	{"balloon end: denominator 193", BLK("0 balloon 3 to 1+1/193 # @@\n")},

	/* a bad note type or arguments */
	{"unknown type", BLK("0 x # @@\n")},
	{"two letters", BLK("0 dd # @@\n")},
	{"a word after a note", BLK("0 d extra # @@\n")},
	{"roll with no to", BLK("0 roll # @@\n")},
	{"roll with no end", BLK("0 roll to # @@\n")},
	{"roll without the word to", BLK("0 roll 2 # @@\n")},
	{"roll with a word after", BLK("0 roll to 2 extra # @@\n")},
	{"big roll with no end", BLK("0 ROLL to # @@\n")},
	{"balloon with no hits", BLK("0 balloon to 2 # @@\n")},
	{"balloon without to", BLK("0 balloon 3 2 # @@\n")},
	{"balloon with no end", BLK("0 balloon 3 to # @@\n")},
	{"balloon hits 0", BLK("0 balloon 0 to 2 # @@\n")},
	{"balloon hits negative", BLK("0 balloon -1 to 2 # @@\n")},
	{"balloon hits decimal", BLK("0 balloon 1.5 to 2 # @@\n")},
	{"balloon hits a word", BLK("0 balloon x to 2 # @@\n")},
	{"balloon hits over 4294967295", BLK("0 balloon 4294967296 to 2 # @@\n")},
	{"balloon hits in exponent form", BLK("0 balloon 1e2 to 2 # @@\n")},

	/* a roll or balloon that ends at or before it starts */
	{"roll ends where it starts", BLK("2 roll to 2 # @@\n")},
	{"roll ends before it starts", BLK("3 roll to 2 # @@\n")},
	{"roll ends at its start, with a fraction", BLK("2+1/2 ROLL to 2+1/2 # @@\n")},
	{"roll ends a fraction before its start", BLK("2+1/2 roll to 2+1/3 # @@\n")},
	{"balloon ends where it starts", BLK("2 balloon 3 to 2 # @@\n")},
	{"balloon ends before it starts", BLK("2 balloon 3 to 1 # @@\n")},
	{"roll to 0 from 0", BLK("0 roll to 0 # @@\n")},
};

int	main(void)
{
	t_chart		chart;
	unsigned	i;
	int			pat;
	int			last;

	for (i = 0; i < COUNT(g_bad); i++)
		TKC_REFUSE_BODY(g_bad[i].what, g_bad[i].body);

	/* a block with no `end`. The spec says only that it is an error: the
	   line may be the `pattern` line, the line that cut the block short or
	   the file's last line */
	pat = TKC_HEAD_LINES + 2;
	tkc_make(TKC_T120 "pattern P\n0 d\n");
	last = tkc_last_line();
	BLK_REFUSE_ONE_OF("no end, the file stops", pat, last, 0);
	tkc_make(TKC_T120 "pattern P\n0 d\nnotes\n1:0 k\n");
	last = tkc_last_line();
	BLK_REFUSE_ONE_OF("no end, `notes` follows", pat, pat + 2, last);
	tkc_make(TKC_T120 "pattern P\n0 d\nuse P 1:0\nnotes\n");
	BLK_REFUSE_ONE_OF("no end, `use` follows", pat, pat + 2, 0);
	tkc_make(TKC_T120 "pattern P\n0 d\npattern R\n0 k\nend\nnotes\n");
	BLK_REFUSE_ONE_OF("no end, a second block opens", pat, pat + 2, 0);
	tkc_make(TKC_T120 "pattern P\n");
	last = tkc_last_line();
	BLK_REFUSE_ONE_OF("no end, no lines", pat, last, 0);
	/* two blocks, the first never closed: `end` closes it, the second's
	   `pattern` is a nested one (at its line) */
	tkc_make(TKC_T120 "pattern P\n0 d\n");
	tja_add("pattern R\n0 k\nend\nnotes\n");
	BLK_REFUSE_ONE_OF("first block left open", pat, pat + 2, 0);

	/* a block alone, valid, then the same with one thing wrong each time:
	   the accepted forms */
	tkc_make(BLK("0 d\n"));
	TKC_ACCEPT("a plain block", &chart);
	tkc_make(BLK("0 d\n1 k\n"));
	TKC_ACCEPT("two lines", &chart);
	/* the words `use`, `tempo` and `end` may start an offset-less line only
	   as what they are: a pattern name may be any word (spec: one word) */
	tkc_make(TKC_T120 "pattern use\n0 d\nend\nuse use 1:0\nnotes\n");
	TKC_ACCEPT("a pattern named use", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 1, "named `use`");
	return (0);
}
