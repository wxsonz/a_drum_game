/* B9 (spec section 4): the timing lines. tempo POS BPM (decimal > 0; one is
   required at 1:0), meter BAR NUM/DEN (a bar start: BAR alone), scroll POS
   X (decimal > 0), gogo POS - POS, barline BAR off|on. Timing lines may
   stand in any order after the header. Refusals name their line. */
#include "tkc_test.h"

typedef struct s_case
{
	const char	*what;
	const char	*body;
}	t_case;

#define END "notes\n1:0 d\n"
#define T120 TKC_T120

static const t_case	g_bad[] = {
	/* tempo */
	{"tempo BPM 0", "tempo 1:0 0 # @@\n" END},
	{"tempo BPM negative", "tempo 1:0 -120 # @@\n" END},
	{"tempo BPM a word", "tempo 1:0 fast # @@\n" END},
	{"tempo BPM with a unit", "tempo 1:0 120bpm # @@\n" END},
	{"tempo with no BPM", "tempo 1:0 # @@\n" END},
	{"tempo BPM two numbers", "tempo 1:0 120 130 # @@\n" END},
	{"tempo with no position", "tempo # @@\n" END},
	{"tempo bar only", "tempo 1 120 # @@\n" END},
	{"tempo later BPM 0", T120 "tempo 3:0 0 # @@\n" END},
	{"tempo later BPM negative", T120 "tempo 3:2 -1 # @@\n" END},
	{"tempo beat out of the bar", T120 "tempo 2:4 100 # @@\n" END},
	/* meter */
	{"meter 0/4", T120 "meter 2 0/4 # @@\n" END},
	{"meter 4/0", T120 "meter 2 4/0 # @@\n" END},
	{"meter without a slash", T120 "meter 2 4 # @@\n" END},
	{"meter /4", T120 "meter 2 /4 # @@\n" END},
	{"meter 4/", T120 "meter 2 4/ # @@\n" END},
	{"meter a/4", T120 "meter 2 a/4 # @@\n" END},
	{"meter 4/4/4", T120 "meter 2 4/4/4 # @@\n" END},
	{"meter -4/4", T120 "meter 2 -4/4 # @@\n" END},
	{"meter 4/-4", T120 "meter 2 4/-4 # @@\n" END},
	{"meter 4.5/4", T120 "meter 2 4.5/4 # @@\n" END},
	{"meter with no value", T120 "meter 2 # @@\n" END},
	{"meter with nothing", T120 "meter # @@\n" END},
	{"meter extra word", T120 "meter 2 4/4 4/4 # @@\n" END},
	{"meter bar 0", T120 "meter 0 4/4 # @@\n" END},
	{"meter bar negative", T120 "meter -1 4/4 # @@\n" END},
	{"meter bar a letter", T120 "meter x 4/4 # @@\n" END},
	{"meter at a beat: bar starts only", T120 "meter 2:0 4/4 # @@\n" END},
	{"meter bar decimal", T120 "meter 2.5 4/4 # @@\n" END},
	/* scroll */
	{"scroll 0", T120 "scroll 1:0 0 # @@\n" END},
	{"scroll negative", T120 "scroll 1:0 -1 # @@\n" END},
	{"scroll a word", T120 "scroll 1:0 fast # @@\n" END},
	{"scroll with no value", T120 "scroll 1:0 # @@\n" END},
	{"scroll bad position", T120 "scroll 1:7 2 # @@\n" END},
	{"scroll two values", T120 "scroll 1:0 1 2 # @@\n" END},
	/* gogo */
	{"gogo without the dash", T120 "gogo 1:0 1:2 # @@\n" END},
	{"gogo with no end", T120 "gogo 1:0 - # @@\n" END},
	{"gogo with a plus", T120 "gogo 1:0 + 1:2 # @@\n" END},
	{"gogo with no dash and no end", T120 "gogo 1:0 # @@\n" END},
	{"gogo with nothing", T120 "gogo # @@\n" END},
	{"gogo bad start", T120 "gogo 1:9 - 2:0 # @@\n" END},
	{"gogo bad end", T120 "gogo 1:0 - 1:4 # @@\n" END},
	{"gogo start not a position", T120 "gogo x - 1:2 # @@\n" END},
	{"gogo extra word", T120 "gogo 1:0 - 1:2 now # @@\n" END},
	/* barline */
	{"barline maybe", T120 "barline 1 maybe # @@\n" END},
	{"barline with no state", T120 "barline 1 # @@\n" END},
	{"barline with no bar", T120 "barline off # @@\n" END},
	{"barline at a beat", T120 "barline 1:3 off # @@\n" END},
	{"barline at a bar's 1:0 (a bar, not a position)", T120 "barline 1:0 off # @@\n" END},
	{"barline bar 0", T120 "barline 0 off # @@\n" END},
	{"barline bar a letter", T120 "barline x off # @@\n" END},
	{"barline extra word", T120 "barline 1 off now # @@\n" END},
};

int	main(void)
{
	t_chart		chart;
	unsigned	i;

	for (i = 0; i < sizeof g_bad / sizeof g_bad[0]; i++)
		TKC_REFUSE_BODY(g_bad[i].what, g_bad[i].body);

	/* a tempo is required at 1:0: no tempo line, or the first one later; the
	   error names the last line of the file (6b) */
	tkc_make("notes\n1:0 d\n");
	TKC_REFUSE("no tempo line", tkc_last_line());
	tkc_make("tempo 2:0 120\nnotes\n1:0 d\n");
	TKC_REFUSE("first tempo at 2:0", tkc_last_line());
	tkc_make("tempo 1:0+1/2 120\nnotes\n1:0 d\n");
	TKC_REFUSE("first tempo at 1:0+1/2", tkc_last_line());
	tkc_make("tempo 1:1 120\nnotes\n1:0 d\n");
	TKC_REFUSE("first tempo at 1:1", tkc_last_line());
	tkc_make("scroll 1:0 2\ngogo 1:0 - 2:0\nbarline 1 off\nmeter 2 6/8\nnotes\n1:0 d\n");
	TKC_REFUSE("other timing lines but no tempo", tkc_last_line());

	/* a missing `notes` line also names the last line of the file (6b) */
	tkc_make(TKC_T120);
	TKC_REFUSE("no notes line", tkc_last_line());
	tkc_make(TKC_T120 "meter 2 6/8\nscroll 3:0 2\npattern A 1/4 d k\nuse A 1:0\n");
	TKC_REFUSE("no notes line, other lines", tkc_last_line());
	tkc_make(TKC_T120 "meter 2 6/8");
	TKC_REFUSE("no notes line, no final newline", tkc_last_line());

	/* the accepted forms: a decimal BPM and scroll, meter at bar 1, no-op lines */
	tkc_make("tempo 1:0 120.5\ntempo 2:0 0.001\nmeter 1 4/4\n"
		"scroll 1:0 0.001\nscroll 2:0 100\nnotes\n1:0 d\n");
	TKC_ACCEPT("decimals", &chart);
	CHECK_D(tkc_course(&chart)->bpm, 120.5, "bpm 120.5");
	tkc_make("tempo 1:0 120\ntempo 3:0 120\nmeter 2 4/4\nscroll 1:0 1\n"
		"barline 1 on\nnotes\n1:0 d\n");
	TKC_ACCEPT("lines that change nothing", &chart);

	/* any order after the header: the timing lines reversed, the same chart */
	tkc_make("tempo 1:0 120\ntempo 3:2 90\nmeter 2 6/8\nmeter 4 4/4\n"
		"scroll 2:0 2\nscroll 5:0 1\ngogo 3:0 - 4:0\nbarline 5 off\n"
		"notes\n1:0 d\n2:5 k\n3:3 D\n4:1 K\n6:0 d\n");
	TKC_SNAP("timing lines in order", &g_snap_a);
	tkc_make("barline 5 off\ngogo 3:0 - 4:0\nscroll 5:0 1\nscroll 2:0 2\n"
		"meter 4 4/4\nmeter 2 6/8\ntempo 3:2 90\ntempo 1:0 120\n"
		"notes\n1:0 d\n2:5 k\n3:3 D\n4:1 K\n6:0 d\n");
	TKC_SNAP("timing lines reversed", &g_snap_b);
	SNAP_SAME("timing lines in any order", &g_snap_a, &g_snap_b);
	return (0);
}
