/* B12: what is refused, at its line (`chart.tkc: line N: <what>`; only N is
   pinned), and what is accepted next to it.
   Refused (CHART_FORMAT.md section 4: "An eased `scroll` with no later
   `scroll` line is an error"; "X1, X2, Y1, Y2 decimals in 0..1"; the row's
   grammar `ease X1 Y1 X2 Y2` / `linear`; 6b: exponent form):
   - an eased scroll with no later scroll line, at the eased line: alone;
     only earlier scroll lines; only later lines of other kinds; two eased
     lines, the second one is the faulty one; in any order in the file
   - X1, Y1, X2 or Y2 below 0 or above 1, each place, several values
   - three, two, one, no and five numbers; a word where a number is
   - a word after `linear`; a word that is not `ease` or `linear`; numbers
     without the word
   - exponent form in a curve number and in a scroll's X
   - a scroll's X out of range on an eased line; a position past the bar's
     beats on an eased line
   - an eased and a step line at one position (6b: any one of them)
   Accepted: the limits 0 and 1 (also `0.0`, `1.0`, `1.000`), blanks and
   tabs, a comment, CRLF, the eased line written after its next line, and
   `linear` the same as `ease 0 0 1 1`, bit for bit. */
#include "curve_test.h"

#define NOTES "notes\n2:0 d\n"

/* a body: `scroll 2:0 1 <curve> # @@`, a step line at 4:0, notes */
static void	refuse_curve(const char *what, const char *curve)
{
	char	body[512];

	snprintf(body, sizeof body, TKC_T120 "scroll 2:0 1 %s # @@\n"
		"scroll 4:0 2\n" NOTES, curve);
	tkc_refuse_marked_at(__FILE__, __LINE__, what, body, NULL, false);
}

static void	accept_curve(const char *what, const char *curve)
{
	t_chart	chart;
	char	body[512];

	snprintf(body, sizeof body, TKC_T120 "scroll 2:0 1 %s\n"
		"scroll 4:0 2\n" NOTES, curve);
	tkc_make(body);
	tkc_accept_at(__FILE__, __LINE__, what, &chart);
}

int	main(void)
{
	static const char *const	bad_num[] = {"1.01", "1.5", "2", "100",
		"1.000001", "-0.1", "-1", "-0.000001"};
	static const char *const	three[] = {"ease", "ease 0.1",
		"ease 0.1 0.2", "ease 0.1 0.2 0.3", "ease 0.1 0.2 0.3 0.4 0.5",
		"ease 0.1 0.2 0.3 0.4 0.5 0.6", "ease 0.1 a 0.3 0.4",
		"ease a b c d", "ease 0.1 0.2 0.3 x", "ease 0.1 0.2 0.3 0.4 x",
		"ease 0.1 0.2 0.3 0.4 linear", "ease linear", "ease ease",
		"ease 0.1 0.2 0.3 -", "ease 0.1 0.2 0.3 ."};
	static const char *const	lin[] = {"linear x", "linear 1", "linear 0",
		"linear ease", "linear linear", "linear 0 0 1 1",
		"linear ease 0 0 1 1", "linear 0.5"};
	static const char *const	words[] = {"0 0 1 1", "0.5", "smooth",
		"ease-in", "easy 0 0 1 1", "lin", "steps", "ease_in 0 0 1 1",
		"curve 0 0 1 1", "bezier 0 0 1 1"};
	static const char *const	expo[] = {"ease 1e-1 0 1 1",
		"ease 0 0 1 1e0", "ease 0.5E0 0 1 1", "ease 0 5e-1 1 1",
		"ease 0 0 1e+0 1", "ease 0 0 1 1E-0", "ease 0 0 0.1e1 1",
		"ease 0.5e-0 0.5 0.5 0.5"};
	static const char *const	good[] = {"ease 0 0 1 1", "ease 0.0 0.0 1.0 1.0",
		"ease 0.000 0 1.000 1", "ease 1 1 0 0", "ease 1 0 1 0",
		"ease 0 1 0 1", "ease 0 0 0 0", "ease 1 1 1 1",
		"ease 0.000001 0.999999 0.000001 0.999999", "linear"};
	unsigned					i;
	unsigned					k;
	unsigned					v;
	char						what[160];
	char						curve[80];
	t_chart						chart;
	static const char *const	cn[4] = {"X1", "Y1", "X2", "Y2"};

	/* ---- no later scroll line: refused at the eased line ---- */
	TKC_REFUSE_BODY("linear with no later scroll",
		TKC_T120 "scroll 2:0 1 linear # @@\n" NOTES);
	TKC_REFUSE_BODY("ease with no later scroll",
		TKC_T120 "scroll 2:0 1 ease 0.42 0 0.58 1 # @@\n" NOTES);
	TKC_REFUSE_BODY("no later scroll: an earlier step line does not count",
		TKC_T120 "scroll 1:0 2\nscroll 3:0 1 linear # @@\n" NOTES);
	TKC_REFUSE_BODY("no later scroll: an earlier eased line does not count",
		TKC_T120 "scroll 1:0 2 linear\nscroll 3:0 1 linear # @@\n" NOTES);
	TKC_REFUSE_BODY("no later scroll: only other timing lines come later",
		TKC_T120 "scroll 2:0 1 linear # @@\ntempo 3:0 150\nmeter 4 3/4\n"
		"gogo 5:0 - 6:0\nbarline 7 off\nend 9\n" NOTES);
	TKC_REFUSE_BODY("no later scroll: the same line then a note section",
		TKC_T120 "scroll 9:0 1 linear # @@\nnotes\n9:0 d\n10:0 d\n");
	TKC_REFUSE_BODY("the second eased line is the faulty one",
		TKC_T120 "scroll 2:0 1 linear\nscroll 4:0 2 linear # @@\n" NOTES);
	TKC_REFUSE_BODY("written first, positioned last",
		TKC_T120 "scroll 5:0 1 ease 0 0 1 1 # @@\nscroll 2:0 3\n" NOTES);
	TKC_REFUSE_BODY("written first, positioned last (a later pair is fine)",
		TKC_T120 "scroll 5:0 1 linear # @@\nscroll 2:0 3 linear\n"
		"scroll 3:0 1\n" NOTES);
	TKC_REFUSE_BODY("after a pattern use",
		TKC_T120 "pattern A 1/4 d k\nuse A 2:0\nscroll 3:0 1 linear # @@\n"
		"notes\n");
	TKC_REFUSE_BODY("an eased line at the very first position",
		TKC_T120 "scroll 1:0 1 linear # @@\n" NOTES);
	TKC_REFUSE_BODY("an eased line at the last position of a bar",
		TKC_T120 "scroll 2:3+191/192 1 linear # @@\n" NOTES);

	/* ---- a curve number outside 0..1, in each place ---- */
	for (v = 0; v < COUNT(bad_num); v++)
		for (i = 0; i < 4; i++)
		{
			const char	*val[4] = {"0.25", "0.5", "0.75", "1"};

			val[i] = bad_num[v];
			snprintf(curve, sizeof curve, "ease %s %s %s %s", val[0], val[1],
				val[2], val[3]);
			snprintf(what, sizeof what, "%s = %s", cn[i], bad_num[v]);
			refuse_curve(what, curve);
		}

	/* ---- the wrong number of numbers, a word for a number ---- */
	for (k = 0; k < COUNT(three); k++)
		refuse_curve(three[k], three[k]);

	/* ---- a word after linear, words that are neither, no word ---- */
	for (k = 0; k < COUNT(lin); k++)
		refuse_curve(lin[k], lin[k]);
	for (k = 0; k < COUNT(words); k++)
		refuse_curve(words[k], words[k]);

	/* ---- exponent form ---- */
	for (k = 0; k < COUNT(expo); k++)
		refuse_curve(expo[k], expo[k]);
	TKC_REFUSE_BODY("exponent form in the eased line's X",
		TKC_T120 "scroll 2:0 1e0 linear # @@\nscroll 4:0 2\n" NOTES);
	/* the next line is itself the bad one: the spec does not say whether
	   the eased line (it has no valid line after it) or the bad line is the
	   one named; both are lines of the fault: 13 or 14 */
	tkc_make(TKC_T120 "scroll 2:0 1 linear\nscroll 4:0 2e0\n" NOTES);
	BLK_REFUSE_ONE_OF("exponent form in the next line's X", 13, 14, 0);
	TKC_REFUSE_BODY("exponent form in the X of a step",
		TKC_T120 "scroll 4:0 2E-0 # @@\n" NOTES);

	/* ---- X out of its range on an eased line; a bad position ---- */
	TKC_REFUSE_BODY("X 0 on an eased line",
		TKC_T120 "scroll 2:0 0 linear # @@\nscroll 4:0 2\n" NOTES);
	TKC_REFUSE_BODY("X below 0.000001 on an eased line",
		TKC_T120 "scroll 2:0 0.0000001 linear # @@\nscroll 4:0 2\n" NOTES);
	TKC_REFUSE_BODY("X above 1000000 on an eased line",
		TKC_T120 "scroll 2:0 1000001 ease 0 0 1 1 # @@\nscroll 4:0 2\n"
		NOTES);
	TKC_REFUSE_BODY("X negative on an eased line",
		TKC_T120 "scroll 2:0 -1 linear # @@\nscroll 4:0 2\n" NOTES);
	tkc_make(TKC_T120 "scroll 2:0 1 linear\nscroll 4:0 0\n" NOTES);
	BLK_REFUSE_ONE_OF("the next line's X 0 (13 or 14, as above)", 13, 14, 0);
	TKC_REFUSE_BODY("a beat past the bar on an eased line",
		TKC_T120 "scroll 2:4 1 linear # @@\nscroll 4:0 2\n" NOTES);
	TKC_REFUSE_BODY("a bad fraction on an eased line",
		TKC_T120 "scroll 2:0+2/4 1 linear # @@\nscroll 4:0 2\n" NOTES);
	TKC_REFUSE_BODY("a position that is not one",
		TKC_T120 "scroll 2 1 linear # @@\nscroll 4:0 2\n" NOTES);
	TKC_REFUSE_BODY("no X",
		TKC_T120 "scroll 2:0 linear # @@\nscroll 4:0 2\n" NOTES);

	/* ---- an eased and a step line at one position (6b): refused, at one
	   of the two lines ---- */
	tkc_make(TKC_T120 "scroll 2:0 1 linear\nscroll 2:0 2\nscroll 4:0 3\n"
		NOTES);
	TKC_REFUSE("an eased and a step line at one position", TKC_ANY_LINE);
	tkc_make(TKC_T120 "scroll 2:0 1 linear\nscroll 4:0 2 linear\n"
		"scroll 4:0 2\n" NOTES);
	TKC_REFUSE("two scroll lines at the end of a span", TKC_ANY_LINE);

	/* ---- accepted: the limits ---- */
	for (k = 0; k < COUNT(good); k++)
		accept_curve(good[k], good[k]);
	tkc_make(TKC_T120 "scroll 2:0 0.000001 linear\nscroll 4:0 1000000\n"
		NOTES);
	TKC_ACCEPT("X from 0.000001 to 1000000", &chart);
	tkc_make(TKC_T120 "scroll 2:0 1000000 linear\nscroll 4:0 0.000001\n"
		NOTES);
	TKC_ACCEPT("X from 1000000 to 0.000001", &chart);

	/* ---- accepted: layout ---- */
	tkc_make(TKC_T120 "scroll\t2:0\t1\tease\t0.1\t0.2\t0.3\t0.4\t# a\n"
		"   scroll    4:0    2    # b\n" NOTES);
	TKC_ACCEPT("tabs, runs of blanks, comments, leading blanks", &chart);
	tkc_make(TKC_T120 "scroll 4:0 2\nscroll 2:0 1 ease 0.1 0.2 0.3 0.4\n"
		NOTES);
	TKC_ACCEPT("the eased line written after its next line", &chart);
	tkc_make(TKC_T120 "scroll 2:0 1 linear# not a word\nscroll 4:0 2\n" NOTES);
	/* a `#` right after `linear` starts a comment (section 1): the word
	   `linear`, then a comment */
	TKC_ACCEPT("a comment right after the word", &chart);

	tkc_make(TKC_T120 "scroll 2:0 1 linear\nscroll 4:0 2\n" NOTES);
	blk_to_crlf();
	TKC_ACCEPT("CRLF line ends", &chart);
	tkc_make(TKC_T120 "scroll 2:0 1 linear\r\nscroll 4:0 2\r\n" NOTES);
	TKC_ACCEPT("CRLF line ends, written by hand", &chart);

	/* ---- `linear` is `ease 0 0 1 1`, bit for bit; a second span after an
	   eased one, the speed of the eased line, with the line's own text
	   ---- */
	cv_start("tempo 1:0 120\n");
	tja_add("scroll 2:0 1 linear\nscroll 5:0 3 linear\nscroll 8:0 1\n");
	cv_notes();
	cv_fill(1, 8);
	TKC_SNAP("linear", &g_snap_a);
	cv_start("tempo 1:0 120\n");
	tja_add("scroll 2:0 1 ease 0 0 1 1\nscroll 5:0 3 ease 0 0 1 1\n"
		"scroll 8:0 1\n");
	cv_notes();
	cv_fill(1, 8);
	TKC_SNAP("ease 0 0 1 1", &g_snap_b);
	CV_SAME_SCROLL("linear is ease 0 0 1 1", &g_snap_a, &g_snap_b);
	return (0);
}
