/* B9 (spec section 5): note lines `POS TYPE [ARGS]` under a `notes` line.
   Types d k D K, `roll to POS`, `ROLL to POS`, `balloon HITS to POS`
   (HITS an integer >= 1); a roll or balloon that ends at or before its
   start is an error; a note line outside `notes` is not a line. */
#include "tkc_test.h"

typedef struct s_case
{
	const char	*what;
	const char	*body;
}	t_case;

#define N(x) TKC_T120 "notes\n" x " # @@\n"

static const t_case	g_bad[] = {
	{"unknown type x", N("1:0 x")},
	{"type 1 (a TJA digit)", N("1:0 1")},
	{"type dd", N("1:0 dd")},
	{"type . (a rest is a pattern cell only)", N("1:0 .")},
	{"no type", N("1:0")},
	{"no position", N("d")},
	{"extra word after d", N("1:0 d extra")},
	{"two types", N("1:0 D k")},
	{"roll without `to`", N("1:0 roll")},
	{"roll to nothing", N("1:0 roll to")},
	{"roll without the word to", N("1:0 roll 1:2")},
	{"roll too", N("1:0 roll too 1:2")},
	{"roll end then more", N("1:0 roll to 1:2 extra")},
	{"ROLL without to", N("1:0 ROLL")},
	{"roll end is not a position", N("1:0 roll to soon")},
	{"balloon without hits", N("1:0 balloon to 1:2")},
	{"balloon without to", N("1:0 balloon 5 1:2")},
	{"balloon to nothing", N("1:0 balloon 5 to")},
	{"balloon 0 hits", N("1:0 balloon 0 to 1:2")},
	{"balloon -3 hits", N("1:0 balloon -3 to 1:2")},
	{"balloon 2.5 hits", N("1:0 balloon 2.5 to 1:2")},
	{"balloon hits a word", N("1:0 balloon many to 1:2")},
	{"balloon only", N("1:0 balloon")},
	{"balloon end then more", N("1:0 balloon 5 to 1:2 extra")},
	/* the end is after the start */
	{"roll ends where it starts", N("2:0 roll to 2:0")},
	{"roll ends before it starts", N("2:0 roll to 1:3")},
	{"ROLL ends before it starts", N("2:0 ROLL to 1:0")},
	{"roll ends a sliver before", N("2:1 roll to 2:0+191/192")},
	{"balloon ends where it starts", N("2:1 balloon 5 to 2:1")},
	{"balloon ends before it starts", N("2:1 balloon 5 to 2:0")},
	/* the `notes` line comes first */
	{"a note before `notes`", TKC_T120 "1:0 d # @@\nnotes\n"},
	{"a note with no `notes` line at all", TKC_T120 "1:0 d # @@\n"},
};

int	main(void)
{
	t_chart		chart;
	unsigned	i;

	for (i = 0; i < sizeof g_bad / sizeof g_bad[0]; i++)
		TKC_REFUSE_BODY(g_bad[i].what, g_bad[i].body);

	/* the edge cases that are fine */
	tkc_make(TKC_T120 "notes\n1:0 balloon 1 to 1:0+1/192\n2:0 roll to 2:0+1/192\n"
		"3:0 ROLL to 3:0+1/192\n4:3+191/192 roll to 5:0\n6:0 balloon 12 to 7:0\n");
	TKC_ACCEPT("shortest roll and balloon", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 5, "note_count");
	CHECK_U(tkc_note(&chart, 0)->count, 1, "balloon 1");
	CHECK_U(tkc_note(&chart, 4)->count, 12, "balloon 12");
	CHECK_NEAR(tkc_note(&chart, 3)->end_s, 8.0, "roll to 5:0");

	return (0);
}
