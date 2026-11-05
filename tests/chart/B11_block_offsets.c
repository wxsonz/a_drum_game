/* B11 (CHART_FORMAT.md section 6): a pattern in the block form,
   `pattern NAME`, note lines `OFF TYPE [ARGS]` with relative offsets in
   beats (`BEATS` or `BEATS+NUM/DEN`; a roll's or balloon's `to OFF` too),
   then `end`. `use NAME POS...` puts it at each POS (offset 0 there). The
   notes a file plays are the `notes` lines plus every use expanded.
   This file: offsets in plain 4/4, fractions that carry into the next
   beat or bar, any note type, line layout, tempo/scroll/gogo at the
   expanded notes. Offsets counted through different meters are in
   B11_block_meters.c, long blocks and spills in B11_block_spill.c.
   Each expected position is counted by hand in a comment (beat index =
   4 * (bar - 1) + beat from 1:0 in 4/4). */
#include "block_test.h"

static void	ref_120(void)
{
	ref_reset();
	ref_tempo(1, 0, 0, 0, 120);
}

#define SPEC_BLOCK \
	"pattern F\n0 d\n1+1/2 k\n4 roll to 6\n9+1/3 D\n12 balloon 8 to 14\nend\n"

int	main(void)
{
	t_chart	chart;

	/* the spec's own offsets: 0 1+1/2 4 6 9+1/3 12 14, use at 1:0.
	   9 beats = two 4/4 bars + 1: 3:1+1/3. 12 = 4:0; 14 = 4:2. */
	ref_120();
	{
		static const t_bnote	w[] = {
			NT(CHART_DON, 1, 0, 0, 0),
			NT(CHART_KA, 1, 1, 1, 2),
			RL(CHART_ROLL, 2, 0, 0, 0, 2, 2, 0, 0),
			NT(CHART_DON_BIG, 3, 1, 1, 3),
			BL(4, 0, 0, 0, 8, 4, 2, 0, 0),
		};

		tkc_make(TKC_T120 SPEC_BLOCK "use F 1:0\nnotes\n");
		TKC_ACCEPT("block at 1:0", &chart);
		BLK_EXPECT("block at 1:0", &chart, w);
		CHECK_U(tkc_course(&chart)->measure_count, 4, "bars 1..4");
	}

	/* the same block at 1:2 (two beats left in bar 1): beat index 2 + off.
	   0 -> 1:2; 1+1/2 -> idx 3.5 = 1:3+1/2; 4 -> idx 6 = 2:2;
	   6 -> idx 8 = 3:0; 9+1/3 -> idx 11+1/3 = 3:3+1/3; 12 -> idx 14 = 4:2;
	   14 -> idx 16 = 5:0 */
	{
		static const t_bnote	w[] = {
			NT(CHART_DON, 1, 2, 0, 0),
			NT(CHART_KA, 1, 3, 1, 2),
			RL(CHART_ROLL, 2, 2, 0, 0, 3, 0, 0, 0),
			NT(CHART_DON_BIG, 3, 3, 1, 3),
			BL(4, 2, 0, 0, 8, 5, 0, 0, 0),
		};

		tkc_make(TKC_T120 SPEC_BLOCK "use F 1:2\nnotes\n");
		TKC_ACCEPT("block at 1:2", &chart);
		BLK_EXPECT("block at 1:2", &chart, w);
		CHECK_U(tkc_course(&chart)->measure_count, 5, "bars 1..5");
	}

	/* two uses in one line, the later one written first: time order out.
	   At 6:0: d 6:0, k 6:1+1/2, roll 7:0 to 7:2, D 8:1+1/3, balloon
	   9:0 to 9:2 */
	{
		static const t_bnote	w[] = {
			NT(CHART_DON, 1, 0, 0, 0),
			NT(CHART_KA, 1, 1, 1, 2),
			RL(CHART_ROLL, 2, 0, 0, 0, 2, 2, 0, 0),
			NT(CHART_DON_BIG, 3, 1, 1, 3),
			BL(4, 0, 0, 0, 8, 4, 2, 0, 0),
			NT(CHART_DON, 6, 0, 0, 0),
			NT(CHART_KA, 6, 1, 1, 2),
			RL(CHART_ROLL, 7, 0, 0, 0, 7, 2, 0, 0),
			NT(CHART_DON_BIG, 8, 1, 1, 3),
			BL(9, 0, 0, 0, 8, 9, 2, 0, 0),
		};

		tkc_make(TKC_T120 SPEC_BLOCK "use F 6:0 1:0\nnotes\n");
		TKC_ACCEPT("two uses", &chart);
		BLK_EXPECT("two uses, later written first", &chart, w);
	}

	/* every note type in a block, in 4/4: d k D K, roll, ROLL, balloon;
	   from 2:1 (beat index 1 counted from bar 2): 0 -> 2:1; 1 -> 2:2;
	   2 -> 2:3; 3 -> 3:0; 4 roll to 5 -> 3:1 to 3:2; 6 ROLL to 7+1/4 ->
	   3:3 to 4:0+1/4; 9 balloon 1 to 10 -> 4:2 to 4:3 */
	{
		static const t_bnote	w[] = {
			NT(CHART_DON, 2, 1, 0, 0),
			NT(CHART_KA, 2, 2, 0, 0),
			NT(CHART_DON_BIG, 2, 3, 0, 0),
			NT(CHART_KA_BIG, 3, 0, 0, 0),
			RL(CHART_ROLL, 3, 1, 0, 0, 3, 2, 0, 0),
			RL(CHART_ROLL_BIG, 3, 3, 0, 0, 4, 0, 1, 4),
			BL(4, 2, 0, 0, 1, 4, 3, 0, 0),
		};

		tkc_make(TKC_T120 "pattern All\n0 d\n1 k\n2 D\n3 K\n4 roll to 5\n"
			"6 ROLL to 7+1/4\n9 balloon 1 to 10\nend\nuse All 2:1\nnotes\n");
		TKC_ACCEPT("every type", &chart);
		BLK_EXPECT("every note type", &chart, w);
	}

	/* a roll that ends within the beat it starts in: `0 roll to 0+1/2`;
	   and a balloon of the most hits */
	{
		static const t_bnote	w[] = {
			RL(CHART_ROLL, 1, 0, 0, 0, 1, 0, 1, 2),
			BL(1, 1, 0, 0, 4294967295u, 1, 2, 0, 0),
		};

		tkc_make(TKC_T120 "pattern R\n0 roll to 0+1/2\n1 balloon 4294967295 to 2\nend\n"
			"use R 1:0\nnotes\n");
		TKC_ACCEPT("short roll, most hits", &chart);
		BLK_EXPECT("short roll, most hits", &chart, w);
	}

	/* the block need not hold a note at offset 0, and its lines need not
	   be in order: 2 D, 1 k, 0+1/4 d from 1:0 */
	{
		static const t_bnote	w[] = {
			NT(CHART_DON, 1, 0, 1, 4),
			NT(CHART_KA, 1, 1, 0, 0),
			NT(CHART_DON_BIG, 1, 2, 0, 0),
		};

		tkc_make(TKC_T120 "pattern W\n2 D\n1 k\n0+1/4 d\nend\nuse W 1:0\nnotes\n");
		TKC_ACCEPT("lines out of order", &chart);
		BLK_EXPECT("lines out of order", &chart, w);
	}
	{
		static const t_bnote	w[] = {NT(CHART_DON, 1, 2, 0, 0)};

		tkc_make(TKC_T120 "pattern L\n2 d\nend\nuse L 1:0\nnotes\n");
		TKC_ACCEPT("first note at offset 2", &chart);
		BLK_EXPECT("the use is offset 0, not the first note", &chart, w);
	}

	/* layout inside a block: blanks, tabs, runs of them, comment lines,
	   trailing comments, an `end` with a comment, lines starting with
	   blanks */
	{
		static const t_bnote	w[] = {
			NT(CHART_DON, 1, 0, 1, 4),
			NT(CHART_KA, 1, 1, 0, 0),
			NT(CHART_DON_BIG, 1, 2, 0, 0),
		};

		tkc_make(TKC_T120 "pattern W # the block\n   # a comment line\n\n"
			"\t2   D   # trailing\n1\tk\n  0+1/4\t \td\n\nend   # closes\n"
			"use W 1:0\nnotes\n");
		TKC_ACCEPT("block layout", &chart);
		BLK_EXPECT("blanks, tabs and comments in a block", &chart, w);
	}

	/* the same file with CRLF line ends reads the same */
	tkc_make(TKC_T120 SPEC_BLOCK "use F 1:2 8:0\nnotes\n1:0 d\n");
	TKC_SNAP("LF", &g_snap_a);
	blk_to_crlf();
	TKC_SNAP("CRLF", &g_snap_b);
	SNAP_SAME("CRLF block file", &g_snap_a, &g_snap_b);
	CHECK_U(g_snap_a.course.note_count, 11, "1 written + 2 uses of 5");

	/* fractions that add up to a whole beat carry into it: use at 1:1+2/3
	   and offset 0+1/3 is 1:2; use at 1:3+1/4 with 0+3/4 is 2:0; use at
	   1:1+1/2 with 0+1/2 is 1:2 */
	{
		ref_120();
		tkc_make(TKC_T120 "pattern U\n0+1/3 k\nend\nuse U 1:1+2/3\nnotes\n");
		TKC_ACCEPT("1/3 + 2/3", &chart);
		CHECK_U(tkc_course(&chart)->note_count, 1, "one note");
		CHECK_NOTE(&chart, 0, CHART_KA, ref_time(1, 2, 0, 0), 1);
		tkc_make(TKC_T120 "pattern V\n0+3/4 d\nend\nuse V 1:3+1/4\nnotes\n");
		TKC_ACCEPT("3/4 + 1/4 across the bar line", &chart);
		CHECK_NOTE(&chart, 0, CHART_DON, ref_time(2, 0, 0, 0), 2);
		tkc_make(TKC_T120 "pattern X\n0+1/2 d\nend\nuse X 1:1+1/2\nnotes\n");
		TKC_ACCEPT("1/2 + 1/2", &chart);
		CHECK_NOTE(&chart, 0, CHART_DON, ref_time(1, 2, 0, 0), 1);
	}

	/* a fraction that does not carry: 1:0+1/3 + 1/6 is 1:0+1/2 */
	tkc_make(TKC_T120 "pattern U\n0+1/6 k\nend\nuse U 1:0+1/3\nnotes\n");
	TKC_ACCEPT("1/3 + 1/6", &chart);
	CHECK_NOTE(&chart, 0, CHART_KA, ref_time(1, 0, 1, 2), 1);

	/* a roll's `to` with a fraction that carries: use 1:2+1/2, roll
	   `0 roll to 1+1/2` ends at idx 2.5 + 1.5 = 4 = 2:0 */
	{
		static const t_bnote	w[] = {
			RL(CHART_ROLL, 1, 2, 1, 2, 2, 0, 0, 0),
		};

		tkc_make(TKC_T120 "pattern R\n0 roll to 1+1/2\nend\nuse R 1:2+1/2\nnotes\n");
		TKC_ACCEPT("roll end carries into the next bar", &chart);
		BLK_EXPECT("roll end carries into the next bar", &chart, w);
	}

	/* block form = short form: the same rhythm, 1/4 grid `d . k k` */
	tkc_make(TKC_T120 "pattern A 1/4 d . k k\nuse A 1:0 3:2\nnotes\n");
	TKC_SNAP("short", &g_snap_a);
	tkc_make(TKC_T120 "pattern A\n0 d\n0+1/2 k\n0+3/4 k\nend\nuse A 1:0 3:2\nnotes\n");
	TKC_SNAP("block", &g_snap_b);
	SNAP_SAME("block against short form", &g_snap_a, &g_snap_b);
	CHECK_U(g_snap_a.course.note_count, 6, "6 notes");

	/* tempo, scroll and gogo apply to the expanded notes where they land:
	   tempo 2:0 90, scroll 2:0 2, gogo 2:0 - 3:0; block 0 d, 4 k,
	   5 roll to 9: d 1:0, k 2:0, roll 2:1 to 3:1 (idx 9) */
	ref_reset();
	ref_tempo(1, 0, 0, 0, 120);
	ref_tempo(2, 0, 0, 0, 90);
	tkc_make("tempo 1:0 120\ntempo 2:0 90\nscroll 2:0 2\ngogo 2:0 - 3:0\n"
		"pattern T\n0 d\n4 k\n5 roll to 9\nend\nuse T 1:0\nnotes\n");
	TKC_ACCEPT("tempo through a block", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 3, "3 notes");
	CHECK_NOTE(&chart, 0, CHART_DON, ref_time(1, 0, 0, 0), 1);
	CHECK_NOTE(&chart, 1, CHART_KA, ref_time(2, 0, 0, 0), 2);
	CHECK_NOTE(&chart, 2, CHART_ROLL, ref_time(2, 1, 0, 0), 2);
	CHECK_NEAR(tkc_note(&chart, 2)->end_s, ref_time(3, 1, 0, 0), "roll end through the tempo");
	CHECK_NEAR(tkc_note(&chart, 0)->bpm, 120, "bpm of 1:0");
	CHECK_NEAR(tkc_note(&chart, 1)->bpm, 90, "bpm of 2:0");
	CHECK_NEAR(tkc_note(&chart, 2)->bpm, 90, "bpm of 2:1");
	CHECK_NEAR(tkc_note(&chart, 0)->scroll, 1, "scroll of 1:0");
	CHECK_NEAR(tkc_note(&chart, 1)->scroll, 2, "scroll of 2:0");
	CHECK_NEAR(tkc_note(&chart, 2)->scroll, 2, "scroll of 2:1");
	CHECK_U(tkc_note(&chart, 0)->gogo, 0, "gogo of 1:0");
	CHECK_U(tkc_note(&chart, 1)->gogo, 1, "gogo of 2:0");
	CHECK_U(tkc_note(&chart, 2)->gogo, 1, "gogo of 2:1");

	/* a tempo change in the middle of a beat a use starts in */
	ref_reset();
	ref_tempo(1, 0, 0, 0, 120);
	ref_tempo(1, 1, 1, 2, 200);
	tkc_make("tempo 1:0 120\ntempo 1:1+1/2 200\npattern M\n0 d\n1 k\n2 roll to 3\nend\n"
		"use M 1:1\nnotes\n");
	TKC_ACCEPT("tempo change inside a beat", &chart);
	CHECK_NOTE(&chart, 0, CHART_DON, ref_time(1, 1, 0, 0), 1);
	CHECK_NOTE(&chart, 1, CHART_KA, ref_time(1, 2, 0, 0), 1);
	CHECK_NOTE(&chart, 2, CHART_ROLL, ref_time(1, 3, 0, 0), 1);
	CHECK_NEAR(tkc_note(&chart, 2)->end_s, ref_time(2, 0, 0, 0), "roll end 1:1 + 3 beats = 2:0");
	return (0);
}
