/* B9 (spec section 5-6): overlap errors. Two notes at one position; a roll
   or balloon that starts at a note; a note inside a roll or balloon; a roll
   inside a roll; an expanded `use` note that lands on another note or
   inside a roll. The first is pinned by the contract: `two notes at 9:2`.
   Where two lines are involved the test names the line written later when
   both readings (sorted or in file order) agree, else any line. */
#include "tkc_test.h"

#define N(x) TKC_T120 "notes\n" x

int	main(void)
{
	t_chart	chart;

	/* two notes at one position: the contract's own example */
	TKC_REFUSE_BODY_PINNED("two notes at 9:2", N("9:2 d\n9:2 k # @@\n"), "two notes at 9:2");
	TKC_REFUSE_BODY_PINNED("same kind twice", N("9:2 d\n9:2 d # @@\n"), "two notes at 9:2");
	TKC_REFUSE_BODY_PINNED("don and big ka", N("1:0 d\n9:2 D\n9:2 K # @@\n"), "two notes at 9:2");
	TKC_REFUSE_BODY_PINNED("at a fraction", N("3:1+1/3 d\n3:1+1/3 k # @@\n"), "two notes at 3:1+1/3");
	TKC_REFUSE_BODY_PINNED("at 1:0", N("1:0 K\n1:0 D # @@\n"), "two notes at 1:0");
	TKC_REFUSE_BODY_PINNED("not next to each other", N("5:0 d\n6:0 d\n7:0 k\n5:0 k # @@\n"), "two notes at 5:0");
	TKC_REFUSE_BODY_PINNED("the third at the same place", N("2:2 d\n3:0 d\n3:0 k # @@\n4:0 d\n"), "two notes at 3:0");

	/* a roll or balloon starts where a note is */
	TKC_REFUSE_BODY("roll starts at a note", N("1:0 d\n1:0 roll to 1:2 # @@\n"));
	TKC_REFUSE_BODY("ROLL starts at a note", N("1:0 D\n1:0 ROLL to 1:2 # @@\n"));
	TKC_REFUSE_BODY("balloon starts at a note", N("1:0 k\n1:0 balloon 4 to 1:2 # @@\n"));
	TKC_REFUSE_BODY("note at a roll's start", N("2:0 roll to 2:2\n2:0 d # @@\n"));
	TKC_REFUSE_BODY("two rolls start together", N("2:0 roll to 2:2\n2:0 ROLL to 2:3 # @@\n"));

	/* a note inside a roll or balloon (written after it, so also later in time) */
	TKC_REFUSE_BODY("note inside a roll", N("2:0 roll to 2:3\n2:1 d # @@\n"));
	TKC_REFUSE_BODY("note just after a roll's start", N("2:0 roll to 2:3\n2:0+1/192 k # @@\n"));
	TKC_REFUSE_BODY("note just before a roll's end", N("2:0 roll to 2:3\n2:2+191/192 k # @@\n"));
	TKC_REFUSE_BODY("note inside a big roll", N("2:0 ROLL to 3:0\n2:3 D # @@\n"));
	TKC_REFUSE_BODY("note in a later bar of a long roll", N("2:0 roll to 6:0\n4:2 d # @@\n"));
	TKC_REFUSE_BODY("note inside a balloon", N("4:0 balloon 5 to 4:3\n4:1 d # @@\n"));
	/* a note inside, written before the roll: either line may be named */
	tkc_make(N("2:1 d\n2:0 roll to 2:3\n"));
	TKC_REFUSE("note written before the roll it is inside", TKC_ANY_LINE);
	tkc_make(N("4:1 k\n4:0 balloon 5 to 4:3\n"));
	TKC_REFUSE("note written before the balloon it is inside", TKC_ANY_LINE);

	/* a roll starts inside, covers, or crosses another roll */
	TKC_REFUSE_BODY("roll starts inside a roll", N("2:0 roll to 2:3\n2:1 roll to 2:2 # @@\n"));
	TKC_REFUSE_BODY("roll crosses the end of a roll", N("2:0 roll to 2:2\n2:1 roll to 2:3 # @@\n"));
	TKC_REFUSE_BODY("balloon starts inside a roll", N("2:0 ROLL to 2:3\n2:1 balloon 3 to 2:2 # @@\n"));
	TKC_REFUSE_BODY("roll starts inside a balloon", N("2:0 balloon 3 to 2:3\n2:2 roll to 3:0 # @@\n"));
	tkc_make(N("2:1 roll to 2:2\n2:0 ROLL to 2:3\n"));
	TKC_REFUSE("a roll that covers an earlier-written roll", TKC_ANY_LINE);

	/* touching is not overlapping: a note after the end, a note before the
	   start, a roll that starts after the first one ends */
	tkc_make(N("2:0 d\n2:0+1/192 roll to 2:2\n2:2+1/192 k\n3:0 roll to 3:1\n"
		"3:1+1/192 ROLL to 3:2\n3:3 balloon 3 to 4:0\n4:0+1/192 d\n"));
	TKC_ACCEPT("rolls and notes next to each other", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 7, "note_count");

	/* a roll may cross a bar line with no note inside; notes in other bars */
	tkc_make(N("1:0 d\n2:0 roll to 4:0\n5:0 d\n"));
	TKC_ACCEPT("a long roll", &chart);

	/* an expanded use note on another note, or on another use */
	tkc_make(TKC_T120 "pattern A 1/4 d k\nuse A 1:0\nnotes\n1:0 D\n");
	TKC_REFUSE("use lands on a note", TKC_ANY_LINE);
	tkc_make(TKC_T120 "pattern A 1/4 d k\nuse A 1:0\nnotes\n1:0+1/4 D\n");
	TKC_REFUSE("use's second cell lands on a note", TKC_ANY_LINE);
	tkc_make(TKC_T120 "pattern A 1/4 d k\nuse A 1:0 1:0\nnotes\n");
	TKC_REFUSE("use at the same place twice", TKC_ANY_LINE);
	tkc_make(TKC_T120 "pattern A 1/4 d k\nuse A 1:0\nuse A 1:0\nnotes\n");
	TKC_REFUSE("two use lines at the same place", TKC_ANY_LINE);
	tkc_make(TKC_T120 "pattern A 1/2 d d d d\nuse A 1:0 1:1\nnotes\n");
	TKC_REFUSE("two uses overlapping each other", TKC_ANY_LINE);
	tkc_make(TKC_T120 "pattern A 1/4 d d\npattern B 1/4 k . k\nuse A 1:0\nuse B 1:0+1/4\nnotes\n");
	TKC_REFUSE("two patterns, a cell on a cell", TKC_ANY_LINE);
	/* an expanded note inside a roll */
	tkc_make(TKC_T120 "pattern A 1/4 d k\nuse A 2:1\nnotes\n2:0 roll to 2:3\n");
	TKC_REFUSE("use lands inside a roll", TKC_ANY_LINE);
	return (0);
}
