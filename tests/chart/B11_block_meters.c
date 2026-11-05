/* B11 (CHART_FORMAT.md section 6): "Beats are counted forward from the use
   through the bars it crosses, each bar's beats in that bar's own meter."
   A use in a 6/8 bar spilling into 4/4 and the other way round, a roll's
   and a balloon's relative `to` across a meter change, several meters in
   one block. Beat index below: beats counted from the first beat of the
   use's own bar, through the bars' own beat counts. A beat is one 1/DEN
   note, so a 6/8 beat is an eighth (0.25 s at 120). */
#include "block_test.h"

int	main(void)
{
	t_chart	chart;

	/* 6/8 bar 1, then 4/4: G = 0 d, 1 k, 2 d, 3+1/2 k, 5 K, 6 D.
	   Use at 1:4 (bar 1 has beats 0..5, so 2 are left): 0 -> 1:4; 1 -> 1:5;
	   2 -> 2:0; 3+1/2 -> 2:1+1/2; 5 -> 2:3; 6 -> 3:0 */
	ref_reset();
	ref_tempo(1, 0, 0, 0, 120);
	ref_meter(1, 6, 8);
	ref_meter(2, 4, 4);
	{
		static const t_bnote	w[] = {
			NT(CHART_DON, 1, 4, 0, 0),
			NT(CHART_KA, 1, 5, 0, 0),
			NT(CHART_DON, 2, 0, 0, 0),
			NT(CHART_KA, 2, 1, 1, 2),
			NT(CHART_KA_BIG, 2, 3, 0, 0),
			NT(CHART_DON_BIG, 3, 0, 0, 0),
		};

		tkc_make("tempo 1:0 120\nmeter 1 6/8\nmeter 2 4/4\n"
			"pattern G\n0 d\n1 k\n2 d\n3+1/2 k\n5 K\n6 D\nend\n"
			"use G 1:4\nnotes\n");
		TKC_ACCEPT("6/8 into 4/4", &chart);
		BLK_EXPECT("a use in 6/8 spilling into 4/4", &chart, w);
	}
	/* the same G in plain 4/4 bars (from bar 2 on): at 5:2: 0 -> 5:2;
	   1 -> 5:3; 2 -> 6:0; 3+1/2 -> 6:1+1/2; 5 -> 6:3; 6 -> 7:0.
	   Both uses together */
	{
		static const t_bnote	w[] = {
			NT(CHART_DON, 1, 4, 0, 0),
			NT(CHART_KA, 1, 5, 0, 0),
			NT(CHART_DON, 2, 0, 0, 0),
			NT(CHART_KA, 2, 1, 1, 2),
			NT(CHART_KA_BIG, 2, 3, 0, 0),
			NT(CHART_DON_BIG, 3, 0, 0, 0),
			NT(CHART_DON, 5, 2, 0, 0),
			NT(CHART_KA, 5, 3, 0, 0),
			NT(CHART_DON, 6, 0, 0, 0),
			NT(CHART_KA, 6, 1, 1, 2),
			NT(CHART_KA_BIG, 6, 3, 0, 0),
			NT(CHART_DON_BIG, 7, 0, 0, 0),
		};

		tkc_make("tempo 1:0 120\nmeter 1 6/8\nmeter 2 4/4\n"
			"pattern G\n0 d\n1 k\n2 d\n3+1/2 k\n5 K\n6 D\nend\n"
			"use G 1:4 5:2\nnotes\n");
		TKC_ACCEPT("6/8 and 4/4 uses", &chart);
		BLK_EXPECT("a use in 6/8 and one in 4/4", &chart, w);
	}

	/* 4/4 bar 1, then 6/8 (bar 2), then 4/4 again: H = 0 d, 2 k, 7 d, 8 K.
	   Use at 1:2: 0 -> 1:2; 2 -> 2:0; 7 -> 2:5 (bar 2 holds offsets
	   2..7); 8 -> 3:0 */
	ref_reset();
	ref_tempo(1, 0, 0, 0, 120);
	ref_meter(2, 6, 8);
	ref_meter(3, 4, 4);
	{
		static const t_bnote	w[] = {
			NT(CHART_DON, 1, 2, 0, 0),
			NT(CHART_KA, 2, 0, 0, 0),
			NT(CHART_DON, 2, 5, 0, 0),
			NT(CHART_KA_BIG, 3, 0, 0, 0),
		};

		tkc_make("tempo 1:0 120\nmeter 2 6/8\nmeter 3 4/4\n"
			"pattern H\n0 d\n2 k\n7 d\n8 K\nend\nuse H 1:2\nnotes\n");
		TKC_ACCEPT("4/4 into 6/8", &chart);
		BLK_EXPECT("a use in 4/4 spilling into 6/8 and out", &chart, w);
	}
	/* use at 1:3+1/2: 0 -> 1:3+1/2; 2 -> 3.5 + 2 = 5.5 = 2:1+1/2;
	   7 -> 10.5 = 3:0+1/2 (bar 2 holds indexes 4..9); 8 -> 3:1+1/2 */
	{
		static const t_bnote	w[] = {
			NT(CHART_DON, 1, 3, 1, 2),
			NT(CHART_KA, 2, 1, 1, 2),
			NT(CHART_DON, 3, 0, 1, 2),
			NT(CHART_KA_BIG, 3, 1, 1, 2),
		};

		tkc_make("tempo 1:0 120\nmeter 2 6/8\nmeter 3 4/4\n"
			"pattern H\n0 d\n2 k\n7 d\n8 K\nend\nuse H 1:3+1/2\nnotes\n");
		TKC_ACCEPT("4/4 into 6/8, a fraction", &chart);
		BLK_EXPECT("a fractional use in 4/4 spilling into 6/8", &chart, w);
	}

	/* a roll's and a balloon's `to` across the change: J = 0 roll to 7,
	   8 balloon 5 to 9+1/2, 10 k, 11 D, 13 ROLL to 14+1/3.
	   Use at 1:2 (4/4, 6/8, 4/4, 4/4): 0 -> 1:2; 7 -> 2:5; 8 -> 3:0;
	   9+1/2 -> 3:1+1/2; 10 -> 3:2; 11 -> 3:3; 13 -> idx 15 = 4:1;
	   14+1/3 -> idx 16+1/3 = 4:2+1/3 */
	{
		static const t_bnote	w[] = {
			RL(CHART_ROLL, 1, 2, 0, 0, 2, 5, 0, 0),
			BL(3, 0, 0, 0, 5, 3, 1, 1, 2),
			NT(CHART_KA, 3, 2, 0, 0),
			NT(CHART_DON_BIG, 3, 3, 0, 0),
			RL(CHART_ROLL_BIG, 4, 1, 0, 0, 4, 2, 1, 3),
		};

		tkc_make("tempo 1:0 120\nmeter 2 6/8\nmeter 3 4/4\n"
			"pattern J\n0 roll to 7\n8 balloon 5 to 9+1/2\n10 k\n11 D\n"
			"13 ROLL to 14+1/3\nend\nuse J 1:2\nnotes\n");
		TKC_ACCEPT("rolls across a meter change", &chart);
		BLK_EXPECT("roll and balloon ends across 6/8", &chart, w);
	}
	/* a roll that ends exactly on the next bar's first beat: `to` 2 from 1:2 */
	{
		static const t_bnote	w[] = {RL(CHART_ROLL, 1, 2, 0, 0, 2, 0, 0, 0)};

		tkc_make("tempo 1:0 120\nmeter 2 6/8\nmeter 3 4/4\n"
			"pattern K\n0 roll to 2\nend\nuse K 1:2\nnotes\n");
		TKC_ACCEPT("a roll to the bar line", &chart);
		BLK_EXPECT("a roll ending on the next bar's first beat", &chart, w);
	}

	/* four meters in one block: 3/4, 7/8, 5/4, 4/4. Bars hold beat
	   indexes: bar 1 0..2, bar 2 3..9, bar 3 10..14, bar 4 15..18 (4/4 from
	   bar 4 on, so bar 5 holds 19..22, bar 6 23..26). Use at 1:1 (index 1):
	   0 d -> 1:1; 2 k -> idx 3 = 2:0; 9 d -> idx 10 = 3:0; 14 k -> idx 15 =
	   4:0; 18 D -> idx 19 = 5:0; 21+1/2 K -> idx 22.5 = 5:3+1/2;
	   22 roll to 24+1/2 -> idx 23 = 6:0 to idx 25.5 = 6:2+1/2 */
	ref_reset();
	ref_tempo(1, 0, 0, 0, 182);
	ref_meter(1, 3, 4);
	ref_meter(2, 7, 8);
	ref_meter(3, 5, 4);
	ref_meter(4, 4, 4);
	{
		static const t_bnote	w[] = {
			NT(CHART_DON, 1, 1, 0, 0),
			NT(CHART_KA, 2, 0, 0, 0),
			NT(CHART_DON, 3, 0, 0, 0),
			NT(CHART_KA, 4, 0, 0, 0),
			NT(CHART_DON_BIG, 5, 0, 0, 0),
			NT(CHART_KA_BIG, 5, 3, 1, 2),
			RL(CHART_ROLL, 6, 0, 0, 0, 6, 2, 1, 2),
		};

		tkc_make("tempo 1:0 182\nmeter 1 3/4\nmeter 2 7/8\nmeter 3 5/4\n"
			"meter 4 4/4\npattern Q\n0 d\n2 k\n9 d\n14 k\n18 D\n21+1/2 K\n"
			"22 roll to 24+1/2\nend\nuse Q 1:1\nnotes\n");
		TKC_ACCEPT("four meters", &chart);
		BLK_EXPECT("one block through 3/4, 7/8, 5/4 and 4/4", &chart, w);
		CHECK_U(tkc_course(&chart)->measure_count, 6, "bars 1..6");
	}

	/* a block that starts in a 7/8 bar with a large offset, and a use at
	   the last beat of a bar: beats are the use's bar's, then the next
	   bar's own. Meters: 1 7/8, 2 3/4, then 4/4 from bar 3. Use at 1:6:
	   0 -> 1:6; 1 -> 2:0; 3 -> 2:2; 4 -> 3:0 */
	ref_reset();
	ref_tempo(1, 0, 0, 0, 120);
	ref_meter(1, 7, 8);
	ref_meter(2, 3, 4);
	ref_meter(3, 4, 4);
	{
		static const t_bnote	w[] = {
			NT(CHART_DON, 1, 6, 0, 0),
			NT(CHART_KA, 2, 0, 0, 0),
			NT(CHART_DON, 2, 2, 0, 0),
			NT(CHART_KA, 3, 0, 0, 0),
		};

		tkc_make("tempo 1:0 120\nmeter 1 7/8\nmeter 2 3/4\nmeter 3 4/4\n"
			"pattern Z\n0 d\n1 k\n3 d\n4 k\nend\nuse Z 1:6\nnotes\n");
		TKC_ACCEPT("last beat of a 7/8 bar", &chart);
		BLK_EXPECT("a use on the last beat of a bar", &chart, w);
	}

	/* the meter line may come after the use and the pattern: any order */
	{
		static const t_bnote	w[] = {
			NT(CHART_DON, 1, 6, 0, 0),
			NT(CHART_KA, 2, 0, 0, 0),
			NT(CHART_DON, 2, 2, 0, 0),
			NT(CHART_KA, 3, 0, 0, 0),
		};

		tkc_make("use Z 1:6\npattern Z\n0 d\n1 k\n3 d\n4 k\nend\n"
			"meter 3 4/4\nmeter 2 3/4\nmeter 1 7/8\ntempo 1:0 120\nnotes\n");
		TKC_ACCEPT("timing lines after the use", &chart);
		BLK_EXPECT("meters written after the use count", &chart, w);
	}

	/* two uses of one block in bars of different meters give the same
	   offsets measured in beats, not in time: a 6/8 beat is half a 4/4 beat */
	ref_reset();
	ref_tempo(1, 0, 0, 0, 120);
	ref_meter(1, 6, 8);
	ref_meter(2, 4, 4);
	tkc_make("tempo 1:0 120\nmeter 1 6/8\nmeter 2 4/4\npattern E\n0 d\n1 k\nend\n"
		"use E 1:0 2:0\nnotes\n");
	TKC_ACCEPT("one block in two meters", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 4, "2 uses of 2");
	CHECK_NEAR(tkc_note(&chart, 1)->t_s - tkc_note(&chart, 0)->t_s, 0.25, "an eighth in 6/8");
	CHECK_NEAR(tkc_note(&chart, 3)->t_s - tkc_note(&chart, 2)->t_s, 0.5, "a quarter in 4/4");
	CHECK_NOTE(&chart, 2, CHART_DON, ref_time(2, 0, 0, 0), 2);
	return (0);
}
