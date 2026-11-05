/* B11 + B9 (CHART_FORMAT.md section 5, 6): "An expanded note that lands on
   another note, or inside a roll: error." For block patterns: two notes at
   one offset, a note inside the block's own roll, two uses on each other,
   a use against `notes` lines, against short-form uses, through different
   meters, with fractions that are equal as numbers. And what is allowed:
   touching, a note exactly at a roll's end. The line is not pinned for an
   expanded note (any line), as in B9_overlaps. */
#include "block_test.h"

#define H TKC_T120

int	main(void)
{
	t_chart	chart;

	/* inside one block */
	tkc_make(H "pattern P\n0 d\n0 k\nend\nuse P 1:0\nnotes\n");
	TKC_REFUSE("two notes at one offset", TKC_ANY_LINE);
	tkc_make(H "pattern P\n1+1/2 d\n0 k\n1+1/2 D\nend\nuse P 1:0\nnotes\n");
	TKC_REFUSE("two notes at 1+1/2", TKC_ANY_LINE);
	tkc_make(H "pattern P\n0 roll to 4\n2 d\nend\nuse P 1:0\nnotes\n");
	TKC_REFUSE("a note inside the block's roll", TKC_ANY_LINE);
	tkc_make(H "pattern P\n2 d\n0 roll to 4\nend\nuse P 1:0\nnotes\n");
	TKC_REFUSE("a note inside the block's roll, written first", TKC_ANY_LINE);
	tkc_make(H "pattern P\n0 balloon 3 to 4\n3+1/2 d\nend\nuse P 1:0\nnotes\n");
	TKC_REFUSE("a note inside the block's balloon", TKC_ANY_LINE);
	tkc_make(H "pattern P\n0 roll to 4\n2 roll to 6\nend\nuse P 1:0\nnotes\n");
	TKC_REFUSE("a roll crossing the block's roll", TKC_ANY_LINE);
	tkc_make(H "pattern P\n0 ROLL to 8\n2 balloon 4 to 3\nend\nuse P 1:0\nnotes\n");
	TKC_REFUSE("a balloon inside the block's roll", TKC_ANY_LINE);
	tkc_make(H "pattern P\n0 d\n0 roll to 2\nend\nuse P 1:0\nnotes\n");
	TKC_REFUSE("a roll starting at a note", TKC_ANY_LINE);
	/* the same overlap across a bar line (a roll over bars, a note in the
	   next bar) */
	tkc_make(H "pattern P\n2 roll to 9\n6 k\nend\nuse P 1:0\nnotes\n");
	TKC_REFUSE("a note in a later bar of the block's roll", TKC_ANY_LINE);

	/* two uses of one block on each other: E = 0 d, 1 k */
	tkc_make(H "pattern E\n0 d\n1 k\nend\nuse E 1:0 1:1\nnotes\n");
	TKC_REFUSE("the second use's first note on the first's last", TKC_ANY_LINE);
	tkc_make(H "pattern E\n0 d\n1 k\nend\nuse E 1:0 1:0\nnotes\n");
	TKC_REFUSE("one use twice", TKC_ANY_LINE);
	tkc_make(H "pattern E\n0 d\n1 k\nend\nuse E 1:0\nuse E 1:0\nnotes\n");
	TKC_REFUSE("two use lines at one place", TKC_ANY_LINE);
	tkc_make(H "pattern E\n0 d\n1 k\nend\nuse E 1:1\nuse E 1:0\nnotes\n");
	TKC_REFUSE("two use lines, the later position first", TKC_ANY_LINE);
	tkc_make(H "pattern E\n0 d\n8 k\nend\nuse E 1:0 3:0\nnotes\n");
	TKC_REFUSE("the second use on the first's far note", TKC_ANY_LINE);
	/* a use inside the span of a use's roll */
	tkc_make(H "pattern R\n0 roll to 8\nend\npattern N\n0 d\nend\nuse R 1:0\nuse N 2:0\nnotes\n");
	TKC_REFUSE("a use of a note inside another use's roll", TKC_ANY_LINE);
	tkc_make(H "pattern R\n0 roll to 8\nend\nuse R 1:0 2:0\nnotes\n");
	TKC_REFUSE("a roll starting inside another use's roll", TKC_ANY_LINE);
	tkc_make(H "pattern R\n0 balloon 5 to 2\nend\nuse R 1:0 1:1\nnotes\n");
	TKC_REFUSE("a balloon starting inside another use's balloon", TKC_ANY_LINE);
	tkc_make(H "pattern R\n0 roll to 2\n4 d\nend\nuse R 1:0 1:1\nnotes\n");
	TKC_REFUSE("a roll starting inside, a note across", TKC_ANY_LINE);
	/* a roll crossing the next use's first note */
	tkc_make(H "pattern R\n0 roll to 9\nend\npattern N\n0 d\nend\nuse R 1:0\nuse N 3:0\nnotes\n");
	TKC_REFUSE("a note inside a roll over bars", TKC_ANY_LINE);

	/* against `notes` lines */
	tkc_make(H "pattern E\n0 d\n1 k\nend\nuse E 1:0\nnotes\n1:1 D\n");
	TKC_REFUSE("a block note on a written note", TKC_ANY_LINE);
	tkc_make(H "pattern E\n0 d\n1 k\nend\nuse E 1:0\nnotes\n1:0 D\n");
	TKC_REFUSE("the first block note on a written note", TKC_ANY_LINE);
	tkc_make(H "pattern E\n0 d\n3 k\nend\nuse E 1:0\nnotes\n1:1 roll to 1:3+1/2\n");
	TKC_REFUSE("a block note inside a written roll", TKC_ANY_LINE);
	tkc_make(H "pattern E\n0 roll to 4\nend\nuse E 1:0\nnotes\n1:3 d\n");
	TKC_REFUSE("a written note inside a block roll", TKC_ANY_LINE);
	tkc_make(H "pattern E\n0 roll to 4\nend\nuse E 1:0\nnotes\n1:1 balloon 3 to 1:2\n");
	TKC_REFUSE("a written balloon inside a block roll", TKC_ANY_LINE);
	tkc_make(H "pattern E\n0 balloon 3 to 2\nend\nuse E 1:0\nnotes\n1:0+1/2 roll to 1:1\n");
	TKC_REFUSE("a written roll inside a block balloon", TKC_ANY_LINE);
	tkc_make(H "pattern E\n0 d\n12 k\nend\nuse E 1:0\nnotes\n4:0 k\n");
	TKC_REFUSE("a note in a later bar", TKC_ANY_LINE);
	tkc_make(H "pattern E\n0 d\n12 k\nend\nuse E 2:0\nnotes\n5:0 k\n");
	TKC_REFUSE("a note in a later bar, use in bar 2", TKC_ANY_LINE);

	/* against a short-form use, and a short pattern's cell */
	tkc_make(H "pattern S 1/4 d k\npattern B\n0+1/4 D\nend\nuse S 1:0\nuse B 1:0\nnotes\n");
	TKC_REFUSE("a block note on a short cell", TKC_ANY_LINE);
	tkc_make(H "pattern S 1/4 d k\npattern B\n0 roll to 1\nend\nuse S 1:0\nuse B 1:0\nnotes\n");
	TKC_REFUSE("a block roll over a short cell", TKC_ANY_LINE);
	tkc_make(H "pattern S 1/1 d d d d\npattern B\n1 K\nend\nuse S 1:0\nuse B 1:0\nnotes\n");
	TKC_REFUSE("a block note on the second cell of 1/1", TKC_ANY_LINE);

	/* equal as numbers, written differently: 1/6 + 1/6 = 1/3 */
	tkc_make(H "pattern P\n0+1/6 d\nend\nuse P 1:0+1/6\nnotes\n1:0+1/3 k\n");
	TKC_REFUSE("1/6 + 1/6 on 1/3", TKC_ANY_LINE);
	tkc_make(H "pattern P\n0+1/3 d\nend\nuse P 1:1+2/3\nnotes\n1:2 k\n");
	TKC_REFUSE("1/3 + 2/3 on the next beat", TKC_ANY_LINE);
	tkc_make(H "pattern P\n0+1/2 d\nend\nuse P 1:3+1/2\nnotes\n2:0 k\n");
	TKC_REFUSE("1/2 + 1/2 on the next bar", TKC_ANY_LINE);
	/* 1/4 + 1/4 = 1/3 + 1/6 = 1/2, from two different blocks */
	tkc_make(H "pattern P\n0+1/4 d\nend\npattern Q\n0+1/6 k\nend\nuse P 1:1+1/4\nuse Q 1:1+1/3\nnotes\n");
	TKC_REFUSE("1/4 + 1/4 on 1/3 + 1/6", TKC_ANY_LINE);

	/* through different meters: meter 1 6/8, then 4/4. A block note `3 d`
	   from 1:4 is 2:1 (2 beats left in bar 1). On a written note at 2:1:
	   refused; a counter that took bars as 4 beats would put it at 1:7 */
	tkc_make(H "meter 1 6/8\nmeter 2 4/4\npattern P\n3 d\nend\nuse P 1:4\nnotes\n2:1 k\n");
	TKC_REFUSE("a spill into 4/4 onto a written note", TKC_ANY_LINE);
	/* inside a written roll 2:0 .. 2:2 */
	tkc_make(H "meter 1 6/8\nmeter 2 4/4\npattern P\n3 d\nend\nuse P 1:4\nnotes\n2:0 roll to 2:2\n");
	TKC_REFUSE("a spill into 4/4 inside a written roll", TKC_ANY_LINE);
	/* 4/4 into 6/8: from 1:2, `7` is 2:5; on a note there */
	tkc_make(H "meter 2 6/8\nmeter 3 4/4\npattern P\n7 d\nend\nuse P 1:2\nnotes\n2:5 k\n");
	TKC_REFUSE("a spill into 6/8 onto a written note", TKC_ANY_LINE);
	/* a roll's `to` through the meters ends on a written note's place: the
	   note is exactly at the end (allowed); one beat earlier is inside */
	tkc_make(H "meter 2 6/8\nmeter 3 4/4\npattern P\n0 roll to 7\nend\nuse P 1:2\nnotes\n2:5 k\n");
	TKC_ACCEPT("a note exactly at a block roll's end (6/8)", &chart);
	tkc_make(H "meter 2 6/8\nmeter 3 4/4\npattern P\n0 roll to 7\nend\nuse P 1:2\nnotes\n2:4 k\n");
	TKC_REFUSE("a note inside a block roll (6/8)", TKC_ANY_LINE);

	/* what is allowed: next to each other */
	tkc_make(H "pattern E\n0 d\n1 k\nend\nuse E 1:0 1:2\nnotes\n");
	TKC_ACCEPT("uses side by side", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 4, "4 notes");
	tkc_make(H "pattern E\n0 d\n1 k\nend\nuse E 1:0 1:1+1/2\nnotes\n");
	TKC_ACCEPT("uses offset by a fraction", &chart);
	tkc_make(H "pattern E\n0 d\n8 k\nend\nuse E 1:0 1:1\nnotes\n");
	TKC_ACCEPT("uses interleaved over bars", &chart);
	tkc_make(H "pattern R\n0 roll to 2\n2 d\nend\nuse R 1:0\nnotes\n");
	TKC_ACCEPT("a note exactly at the block roll's end", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 2, "roll and note");
	tkc_make(H "pattern R\n0 balloon 3 to 2\n2 k\nend\nuse R 1:0\nnotes\n");
	TKC_ACCEPT("a note exactly at the block balloon's end", &chart);
	tkc_make(H "pattern R\n0 roll to 2\nend\npattern N\n0 d\nend\nuse R 1:0\nuse N 1:2\nnotes\n");
	TKC_ACCEPT("a use's note at another use's roll end", &chart);
	tkc_make(H "pattern R\n0 roll to 2\nend\nuse R 1:0\nnotes\n1:2 d\n1:2+1/192 k\n");
	TKC_ACCEPT("written notes at and just after a block roll's end", &chart);
	tkc_make(H "pattern R\n0 roll to 2\nend\nuse R 1:0\nnotes\n1:3 d\n");
	TKC_ACCEPT("a written note after a block roll", &chart);
	tkc_make(H "pattern R\n1 roll to 2\nend\nuse R 1:0\nnotes\n1:0+191/192 d\n1:2 k\n");
	TKC_ACCEPT("notes just before a block roll's start and at its end", &chart);
	tkc_make(H "meter 1 6/8\nmeter 2 4/4\npattern P\n3 d\nend\nuse P 1:4\nnotes\n2:1+1/2 k\n1:5 K\n");
	TKC_ACCEPT("a spill into 4/4 beside written notes", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 3, "3 notes");
	return (0);
}
