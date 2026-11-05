/* B9 (spec section 3): positions. BAR:BEAT or BAR:BEAT+NUM/DEN; BAR 1-based,
   BEAT 0-based below the bar's beat count (the meter's numerator), NUM/DEN
   with 0 < NUM < DEN <= 192, in lowest terms. Every line that holds a
   position uses the same rule. A bad position is refused at its line. */
#include "tkc_test.h"

#define NOTE_AT(pos) TKC_T120 "notes\n" pos " d # @@\n"

typedef struct s_case
{
	const char	*what;
	const char	*body;
}	t_case;

static const t_case	g_bad[] = {
	{"bar 0", NOTE_AT("0:0")},
	{"beat 4 in 4/4", NOTE_AT("1:4")},
	{"beat 9 in 4/4", NOTE_AT("1:9")},
	{"negative beat", NOTE_AT("1:-1")},
	{"negative bar", NOTE_AT("-1:0")},
	{"bar only", NOTE_AT("1")},
	{"colon, no beat", NOTE_AT("1:")},
	{"beat, no bar", NOTE_AT(":0")},
	{"bar is a letter", NOTE_AT("a:0")},
	{"beat is a letter", NOTE_AT("1:a")},
	{"decimal bar", NOTE_AT("1.5:0")},
	{"decimal beat", NOTE_AT("1:0.5")},
	{"plus, no fraction", NOTE_AT("1:0+")},
	{"plus, no denominator", NOTE_AT("1:0+1")},
	{"plus, no numerator", NOTE_AT("1:0+/3")},
	{"slash, no denominator", NOTE_AT("1:0+1/")},
	{"fraction 0/4: NUM is above 0", NOTE_AT("1:0+0/4")},
	{"fraction 4/4: NUM is below DEN", NOTE_AT("1:0+4/4")},
	{"fraction 1/1", NOTE_AT("1:0+1/1")},
	{"fraction 5/4", NOTE_AT("1:0+5/4")},
	{"fraction 2/4: not in lowest terms", NOTE_AT("1:0+2/4")},
	{"fraction 6/9: not in lowest terms", NOTE_AT("1:0+6/9")},
	{"fraction 96/192: not in lowest terms", NOTE_AT("1:0+96/192")},
	{"fraction 1/193: DEN is at most 192", NOTE_AT("1:0+1/193")},
	{"fraction 1/1000", NOTE_AT("1:0+1/1000")},
	{"fraction 1/0", NOTE_AT("1:0+1/0")},
	{"fraction 3 slashes", NOTE_AT("1:0+1/2/3")},
	{"two plus signs", NOTE_AT("1:0++1/2")},
	{"negative numerator", NOTE_AT("1:0+-1/2")},
	{"two colons", NOTE_AT("1::0")},
	{"a space before the plus", NOTE_AT("1:0 +1/2")},
	{"a space after the plus", NOTE_AT("1:0+ 1/2")},
	{"semicolon", NOTE_AT("1;0")},
	{"slash instead of colon", NOTE_AT("1/0")},
	/* the beat count is the bar's own meter's numerator */
	{"beat 6 in 6/8", TKC_T120 "meter 1 6/8\nnotes\n1:6 d # @@\n"},
	{"beat 7 in 7/8", TKC_T120 "meter 1 7/8\nnotes\n1:7 d # @@\n"},
	{"beat 3 in 3/4", TKC_T120 "meter 1 3/4\nnotes\n1:3 d # @@\n"},
	{"bar 1 is 4/4 though bar 2 is 6/8",
		TKC_T120 "meter 2 6/8\nnotes\n1:4 d # @@\n"},
	{"beat 3 in bar 2 (3/4 from bar 2)",
		TKC_T120 "meter 2 3/4\nnotes\n1:3 d\n2:3 d # @@\n"},
	{"a meter that ends: bar 3 is 4/4 again",
		TKC_T120 "meter 2 6/8\nmeter 3 4/4\nnotes\n2:5 d\n3:4 d # @@\n"},
};

static const char *const	g_good[] = {
	"1:0", "1:3", "1:3+1/2", "1:0+1/192", "1:0+191/192", "1:0+95/192",
	"1:0+1/2", "1:0+1/3", "1:0+2/3", "1:0+3/4", "1:0+7/12", "1:0+5/7",
	"12:2+1/3", "40:3+3/4", "1023:3+191/192",
};

int	main(void)
{
	t_chart		chart;
	unsigned	i;
	char		line[64];

	for (i = 0; i < sizeof g_bad / sizeof g_bad[0]; i++)
		TKC_REFUSE_BODY(g_bad[i].what, g_bad[i].body);

	for (i = 0; i < sizeof g_good / sizeof g_good[0]; i++)
	{
		tkc_make(TKC_T120 "notes\n");
		snprintf(line, sizeof line, "%s d\n", g_good[i]);
		tja_add(line);
		TKC_ACCEPT(g_good[i], &chart);
		CHECK_U(tkc_course(&chart)->note_count, 1, g_good[i]);
	}

	/* the beats that exist only in the bar's own meter are fine in it */
	tkc_make(TKC_T120 "meter 2 6/8\nmeter 4 7/8\nmeter 5 3/4\nnotes\n"
		"1:3+3/4 d\n2:5+1/2 d\n3:0 d\n4:6 d\n5:2+5/7 d\n");
	TKC_ACCEPT("beats of each meter", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 5, "note_count");

	/* a position's meter is the bar's, even when the meter line is
	   written after the line that holds the position (timing lines may
	   stand anywhere after the header) */
	tkc_make("scroll 2:5 2\ngogo 2:4 - 2:5\ntempo 1:0 120\nmeter 2 6/8\n"
		"notes\n2:5 d\n");
	TKC_ACCEPT("meter line after the lines that use it", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 1, "note_count");

	/* the position of a roll's end follows the same rule */
	TKC_REFUSE_BODY("roll end beat 4", TKC_T120 "notes\n1:0 roll to 1:4 # @@\n");
	TKC_REFUSE_BODY("roll end 1/193", TKC_T120 "notes\n1:0 roll to 2:0+1/193 # @@\n");
	TKC_REFUSE_BODY("balloon end 2/4", TKC_T120 "notes\n1:0 balloon 5 to 1:1+2/4 # @@\n");
	return (0);
}
