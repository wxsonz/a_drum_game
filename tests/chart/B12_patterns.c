/* B12: the notes a `use` expands to get the speed at their expanded
   positions, as written notes do: short form and block form, with a use
   written before its pattern, uses at the span's start and at B, a use that
   spills past B, a block crossing 6/8 and 2/4 bars (offsets are beats of
   each bar's own meter), a roll and a balloon from a block, a pattern used
   inside and outside the span, and written notes mixed with them.
   Expected positions are counted by hand (comments); the speeds are the
   reference's, bit for bit; `CV_ANCHOR` pins the ones that are exactly a
   or b.
   Spec: CHART_FORMAT.md section 6 (patterns, use: "the notes a file plays
   are the `notes` lines plus every use expanded"), section 4b. */
#include "curve_test.h"

int	main(void)
{
	t_chart		chart;

	/* ---- short form: 1/4 beat cells. scroll 2:0 1 linear .. 6:0 3 ---- */
	cv_start("tempo 1:0 120\n");
	cv_scroll(2, 0, 0, 0, "1", "linear");
	cv_scroll(6, 0, 0, 0, "3", NULL);
	/* the use comes before its pattern (6b: OK) */
	tja_add("use A 1:2 2:0 3:2 5:3 6:0 6:2\n"
		"pattern A 1/4 d k d k\n"
		"use T 4:0 4:2\n"
		"pattern T 1/3 d k d\n");
	cv_notes();
	/* A: cells at +0, +1/4, +1/2, +3/4 of a beat; T: +0, +1/3, +2/3 */
	cv_expect(1, 2, 0, 0);
	cv_expect(1, 2, 1, 4);
	cv_expect(1, 2, 1, 2);
	cv_expect(1, 2, 3, 4);
	cv_expect(2, 0, 0, 0);
	cv_expect(2, 0, 1, 4);
	cv_expect(2, 0, 1, 2);
	cv_expect(2, 0, 3, 4);
	cv_expect(3, 2, 0, 0);
	cv_expect(3, 2, 1, 4);
	cv_expect(3, 2, 1, 2);
	cv_expect(3, 2, 3, 4);
	cv_expect(5, 3, 0, 0);
	cv_expect(5, 3, 1, 4);
	cv_expect(5, 3, 1, 2);
	cv_expect(5, 3, 3, 4);
	cv_expect(6, 0, 0, 0);
	cv_expect(6, 0, 1, 4);
	cv_expect(6, 0, 1, 2);
	cv_expect(6, 0, 3, 4);
	cv_expect(6, 2, 0, 0);
	cv_expect(6, 2, 1, 4);
	cv_expect(6, 2, 1, 2);
	cv_expect(6, 2, 3, 4);
	cv_expect(4, 0, 0, 0);
	cv_expect(4, 0, 1, 3);
	cv_expect(4, 0, 2, 3);
	cv_expect(4, 2, 0, 0);
	cv_expect(4, 2, 1, 3);
	cv_expect(4, 2, 2, 3);
	/* and written notes between them */
	cv_note(1, 0, 0, 0, 'D');
	cv_note(3, 0, 0, 0, 'K');
	cv_note(4, 1, 1, 2, 'd');
	cv_note(6, 3, 0, 0, 'k');
	TKC_ACCEPT("short-form uses in a span", &chart);
	CV_CHECK("short-form uses in a span", &chart, 6);
	CV_ANCHOR("a use's first note at A", &chart, 2, 0, 0, 0, 1.0);
	CV_ANCHOR("a use's first note at B", &chart, 6, 0, 0, 0, 3.0);
	CV_ANCHOR("a use's later notes at B, after it", &chart, 6, 0, 1, 4, 3.0);
	CV_ANCHOR("a use before A: the default", &chart, 1, 2, 3, 4, 1.0);
	CHECK(tkc_note(&chart, cv_idx(2, 0, 1, 4))->scroll > 1.0,
		"the second cell of the use at A is already inside the span");

	/* ---- block form across 6/8 and 2/4 bars ----
	   meter 3 6/8, meter 5 2/4, meter 6 4/4;
	   scroll 2:0 0.5 ease 0.42 0 0.58 1 .. 7:0 2.5: bars 2 (4 q), 3 (3), 4
	   (3), 5 (2), 6 (4) = 16 quarter notes. Beats from a use at 2:2:
	   0 2:2, 1 2:3, 2 3:0, 3 3:1, 4 3:2, 5 3:3, 6 3:4, 7 3:5, 8 4:0 .. 13
	   4:5, 14 5:0, 15 5:1, 16 6:0. From a use at 6:0: 0 6:0 .. 3 6:3, 4
	   7:0, 5 7:1, 6 7:2, 7 7:3, 8 8:0, 9 8:1 .. 11 8:3, 12 9:0, 13 9:1. */
	cv_start("tempo 1:0 120\n");
	cv_meter(3, 6, 8);
	cv_meter(5, 2, 4);
	cv_meter(6, 4, 4);
	cv_scroll(2, 0, 0, 0, "0.5", "ease 0.42 0 0.58 1");
	cv_scroll(7, 0, 0, 0, "2.5", NULL);
	tja_add("pattern B\n"
		"0 d\n"
		"1+1/2 k\n"
		"3 roll to 4+1/2\n"
		"6+1/3 D\n"
		"9 balloon 8 to 11\n"
		"13 K\n"
		"end\n"
		"use B 2:2 6:0\n");
	cv_notes();
	/* the use at 2:2 */
	cv_expect(2, 2, 0, 0);		/* 0 d */
	cv_expect(2, 3, 1, 2);		/* 1+1/2 k */
	cv_expect(3, 1, 0, 0);		/* 3 roll, to 4+1/2 = 3:2+1/2 */
	cv_expect(3, 4, 1, 3);		/* 6+1/3 D */
	cv_expect(4, 1, 0, 0);		/* 9 balloon, to 11 = 4:3 */
	cv_expect(4, 5, 0, 0);		/* 13 K */
	/* the use at 6:0 (the roll ends in bar 7, past B) */
	cv_expect(6, 0, 0, 0);		/* 0 d */
	cv_expect(6, 1, 1, 2);		/* 1+1/2 k */
	cv_expect(6, 3, 0, 0);		/* 3 roll, to 4+1/2 = 7:0+1/2 */
	cv_expect(7, 2, 1, 3);		/* 6+1/3 D */
	cv_expect(8, 1, 0, 0);		/* 9 balloon, to 11 = 8:3 */
	cv_expect(9, 1, 0, 0);		/* 13 K */
	/* written notes: one at A, one in bar 5, one at B (a note at 7:0 is
	   inside the roll that ends at 7:0+1/2: use 7:1) */
	cv_note(2, 0, 0, 0, 'd');
	cv_note(5, 1, 0, 0, 'k');
	cv_note(7, 1, 0, 0, 'k');
	TKC_ACCEPT("block-form uses across 6/8 and 2/4", &chart);
	CV_CHECK("block-form uses across 6/8 and 2/4", &chart, 9);
	CV_ANCHOR("written note at A", &chart, 2, 0, 0, 0, 0.5);
	CV_ANCHOR("a note of the second use that starts the roll, inside",
		&chart, 6, 3, 0, 0, cv_speed(6, 3, 0, 0));
	CV_ANCHOR("a note after B", &chart, 7, 2, 1, 3, 2.5);
	CV_ANCHOR("a note after B", &chart, 8, 1, 0, 0, 2.5);
	CV_ANCHOR("a note after B", &chart, 9, 1, 0, 0, 2.5);
	CHECK(tkc_note(&chart, cv_idx(3, 4, 1, 3))->scroll > 0.5,
		"a block note inside the span is above a");
	CHECK(tkc_note(&chart, cv_idx(3, 4, 1, 3))->scroll < 2.5,
		"and below b");
	CHECK_U(tkc_note(&chart, cv_idx(3, 1, 0, 0))->kind, CHART_ROLL,
		"the block's roll is a roll, at 3:1");
	CHECK_U(tkc_note(&chart, cv_idx(4, 1, 0, 0))->kind, CHART_BALLOON,
		"the block's balloon, at 4:1");
	CHECK_U(tkc_note(&chart, cv_idx(4, 1, 0, 0))->count, 8, "its hits");
	CHECK_U(tkc_note(&chart, cv_idx(6, 3, 0, 0))->kind, CHART_ROLL,
		"the roll that ends past B");

	/* ---- uses in two spans and the steps between them: scroll 2:0 1
	   linear, 4:0 2 (step), 6:0 0.5 ease 0 1 0 1, 8:0 3 (step). Short S
	   (cells +0, +1/2, +1, +3/2 beats) and block W (d at 0, k at 1, a roll
	   from 2 to 3) ---- */
	cv_start("tempo 1:0 120\n");
	cv_scroll(2, 0, 0, 0, "1", "linear");
	cv_scroll(4, 0, 0, 0, "2", NULL);
	cv_scroll(6, 0, 0, 0, "0.5", "ease 0 1 0 1");
	cv_scroll(8, 0, 0, 0, "3", NULL);
	tja_add("pattern S 1/2 d k d k\n"
		"pattern W\n"
		"0 d\n"
		"1 k\n"
		"2 roll to 3\n"
		"end\n"
		"use S 1:0 3:2 5:0 7:2 8:0\n"
		"use W 2:0 4:0 5:2 6:2 8:2\n");
	cv_notes();
	/* S */
	cv_expect(1, 0, 0, 0);
	cv_expect(1, 0, 1, 2);
	cv_expect(1, 1, 0, 0);
	cv_expect(1, 1, 1, 2);
	cv_expect(3, 2, 0, 0);
	cv_expect(3, 2, 1, 2);
	cv_expect(3, 3, 0, 0);
	cv_expect(3, 3, 1, 2);
	cv_expect(5, 0, 0, 0);
	cv_expect(5, 0, 1, 2);
	cv_expect(5, 1, 0, 0);
	cv_expect(5, 1, 1, 2);
	cv_expect(7, 2, 0, 0);
	cv_expect(7, 2, 1, 2);
	cv_expect(7, 3, 0, 0);
	cv_expect(7, 3, 1, 2);
	cv_expect(8, 0, 0, 0);
	cv_expect(8, 0, 1, 2);
	cv_expect(8, 1, 0, 0);
	cv_expect(8, 1, 1, 2);
	/* W: d, k, roll start (to the beat after) */
	cv_expect(2, 0, 0, 0);
	cv_expect(2, 1, 0, 0);
	cv_expect(2, 2, 0, 0);
	cv_expect(4, 0, 0, 0);
	cv_expect(4, 1, 0, 0);
	cv_expect(4, 2, 0, 0);
	cv_expect(5, 2, 0, 0);
	cv_expect(5, 3, 0, 0);
	cv_expect(6, 0, 0, 0);		/* the roll, to 6:1, from beat 2 of 5:2 */
	cv_expect(6, 2, 0, 0);
	cv_expect(6, 3, 0, 0);
	cv_expect(7, 0, 0, 0);		/* its roll, to 7:1 */
	cv_expect(8, 2, 0, 0);
	cv_expect(8, 3, 0, 0);
	cv_expect(9, 0, 0, 0);
	TKC_ACCEPT("uses in two spans", &chart);
	CV_CHECK("uses in two spans", &chart, 9);
	CV_ANCHOR("W at A", &chart, 2, 0, 0, 0, 1.0);
	CV_ANCHOR("W at the step line", &chart, 4, 0, 0, 0, 2.0);
	CV_ANCHOR("W's roll at the eased line", &chart, 6, 0, 0, 0, 0.5);
	CV_ANCHOR("S at B", &chart, 8, 0, 0, 0, 3.0);
	CV_ANCHOR("W's roll after B", &chart, 9, 0, 0, 0, 3.0);
	CV_ANCHOR("W's k after the step line", &chart, 4, 1, 0, 0, 2.0);
	CHECK_U(tkc_note(&chart, cv_idx(6, 0, 0, 0))->kind, CHART_ROLL,
		"the roll at 6:0 is a roll (from 5:2's use of W)");
	CHECK_U(tkc_note(&chart, cv_idx(6, 0, 0, 0))->has_end, 1, "with an end");
	return (0);
}
