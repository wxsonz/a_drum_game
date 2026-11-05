/* B11 (CHART_FORMAT.md section 6): "A block may span any number of bars";
   "A use may run past the end of its row, section or bar: it simply
   continues (spills) as far as it needs." A block of hundreds of beats, uses
   offset by a fraction that cross an 8-bar boundary or a section's end,
   uses written between each other, and the measures a spill reaches
   (B8: bars 1 .. the last bar holding a note's start or a roll's end). */
#include "block_test.h"

static void	ref_120(void)
{
	ref_reset();
	ref_tempo(1, 0, 0, 0, 120);
}

int	main(void)
{
	t_chart	chart;

	/* a long block: F = 0 d, 399 k, 1000 D. Use at 1:0: 0 -> 1:0; 399 ->
	   100:3 (bar 100 holds idx 396..399); 1000 -> 251:0. Use at 2:1 (idx 5
	   from bar 1): 5 -> 2:1; 404 -> bar 102 (idx 404..407) 102:0; 1005 ->
	   bar 252 (idx 1004..1007) 252:1 */
	ref_120();
	{
		static const t_bnote	w[] = {
			NT(CHART_DON, 1, 0, 0, 0),
			NT(CHART_DON, 2, 1, 0, 0),
			NT(CHART_KA, 100, 3, 0, 0),
			NT(CHART_KA, 102, 0, 0, 0),
			NT(CHART_DON_BIG, 251, 0, 0, 0),
			NT(CHART_DON_BIG, 252, 1, 0, 0),
		};

		tkc_make(TKC_T120 "pattern F\n0 d\n399 k\n1000 D\nend\nuse F 2:1 1:0\nnotes\n");
		TKC_ACCEPT("a block of 1000 beats", &chart);
		BLK_EXPECT("a block over 250 bars", &chart, w);
		CHECK_U(tkc_course(&chart)->measure_count, 252, "bars 1..252");
	}

	/* a roll alone: the last bar is the roll's end's, as for a written
	   roll. `0 roll to 17` from 1:0 ends at idx 17 = 5:1 */
	{
		static const t_bnote	w[] = {RL(CHART_ROLL, 1, 0, 0, 0, 5, 1, 0, 0)};

		tkc_make(TKC_T120 "pattern L\n0 roll to 17\nend\nuse L 1:0\nnotes\n");
		TKC_ACCEPT("a long roll", &chart);
		BLK_EXPECT("a roll over four bars", &chart, w);
		CHECK_U(tkc_course(&chart)->measure_count, 5, "bars 1..5, the roll's end bar");
	}
	/* a balloon alone, from 1:3 for 8 beats: idx 3 + 8 = 11 = 3:3 */
	{
		static const t_bnote	w[] = {BL(1, 3, 0, 0, 9, 3, 3, 0, 0)};

		tkc_make(TKC_T120 "pattern B\n0 balloon 9 to 8\nend\nuse B 1:3\nnotes\n");
		TKC_ACCEPT("a long balloon", &chart);
		BLK_EXPECT("a balloon over two bar lines", &chart, w);
		CHECK_U(tkc_course(&chart)->measure_count, 3, "bars 1..3");
	}

	/* uses offset by a fraction that cross the 8-bar boundary of
	   `section a 1-8` / `section b 9-16`: S = 0 d, 1+1/2 k, 5 D.
	   At 8:2+1/2: 0 -> 8:2+1/2; 1+1/2 -> idx 4 = 9:0 exactly; 5 -> idx 7+1/2
	   = 9:3+1/2. At 16:3+1/3: 0 -> 16:3+1/3; 1+1/2 -> 4+5/6 = 17:0+5/6;
	   5 -> 8+1/3 = 18:0+1/3 (past the last section too) */
	{
		static const t_bnote	w[] = {
			NT(CHART_DON, 8, 2, 1, 2),
			NT(CHART_KA, 9, 0, 0, 0),
			NT(CHART_DON_BIG, 9, 3, 1, 2),
			NT(CHART_DON, 16, 3, 1, 3),
			NT(CHART_KA, 17, 0, 5, 6),
			NT(CHART_DON_BIG, 18, 0, 1, 3),
		};

		tkc_make(TKC_T120 "section a 1-8\nsection b 9-16\n"
			"pattern S\n0 d\n1+1/2 k\n5 D\nend\nuse S 8:2+1/2 16:3+1/3\nnotes\n");
		TKC_ACCEPT("spills past sections", &chart);
		BLK_EXPECT("fractional uses crossing the 8-bar boundary", &chart, w);
		CHECK_U(tkc_course(&chart)->measure_count, 18, "bars 1..18");
	}
	/* the sections change nothing */
	tkc_make(TKC_T120 "pattern S\n0 d\n1+1/2 k\n5 D\nend\nuse S 8:2+1/2 16:3+1/3\nnotes\n");
	TKC_SNAP("no sections", &g_snap_a);
	tkc_make(TKC_T120 "section a 1-8\nsection b 9-16\n"
		"pattern S\n0 d\n1+1/2 k\n5 D\nend\nuse S 8:2+1/2 16:3+1/3\nnotes\n");
	TKC_SNAP("with sections", &g_snap_b);
	SNAP_SAME("sections change nothing", &g_snap_a, &g_snap_b);

	/* a fraction that lands exactly on the bar line, and a use on the last
	   beat of the section: T = 0+1/2 k; N = 0 d, 1 k.
	   T at 8:3+1/2 -> 9:0; T at 16:3+1/2 -> 17:0; N at 4:3 -> 4:3, 5:0 */
	{
		static const t_bnote	w[] = {
			NT(CHART_DON, 4, 3, 0, 0),
			NT(CHART_KA, 5, 0, 0, 0),
			NT(CHART_KA, 9, 0, 0, 0),
			NT(CHART_KA, 17, 0, 0, 0),
		};

		tkc_make(TKC_T120 "section a 1-4\nsection b 5-8\nsection c 9-16\n"
			"pattern T\n0+1/2 k\nend\npattern N\n0 d\n1 k\nend\n"
			"use T 8:3+1/2 16:3+1/2\nuse N 4:3\nnotes\n");
		TKC_ACCEPT("exactly on a bar line", &chart);
		BLK_EXPECT("a spill that lands on the next bar's first beat", &chart, w);
	}

	/* uses written between each other: E = 0 d, 8 k, used at 1:0 and 1:1:
	   d 1:0, d 1:1, k 3:0, k 3:1 (the second use starts before the first
	   ends) */
	{
		static const t_bnote	w[] = {
			NT(CHART_DON, 1, 0, 0, 0),
			NT(CHART_DON, 1, 1, 0, 0),
			NT(CHART_KA, 3, 0, 0, 0),
			NT(CHART_KA, 3, 1, 0, 0),
		};

		tkc_make(TKC_T120 "pattern E\n0 d\n8 k\nend\nuse E 1:0 1:1\nnotes\n");
		TKC_ACCEPT("interleaved uses", &chart);
		BLK_EXPECT("a use that starts inside another use's span", &chart, w);
	}
	/* and with `notes` lines in the gaps of the span */
	tkc_make(TKC_T120 "pattern E\n0 d\n8 k\nend\nuse E 1:0\nnotes\n"
		"1:2 D\n2:0 roll to 2:2\n3:1 K\n");
	TKC_ACCEPT("notes in the span of a use", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 5, "2 + 3 notes");
	CHECK_NOTE(&chart, 2, CHART_ROLL, ref_time(2, 0, 0, 0), 2);
	CHECK_NOTE(&chart, 3, CHART_KA, ref_time(3, 0, 0, 0), 3);
	return (0);
}
