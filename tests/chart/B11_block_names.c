/* B11 (CHART_FORMAT.md section 6): "NAME is one word or "quoted text"" for
   both pattern forms and for `use`; `#` starts a comment except inside
   "..." (section 1); the short form and the block form side by side; "a
   `use` may come before its `pattern`" (6b); "two patterns with one name"
   is an error (6b). Also the spec's own example (section 9). */
#include "block_test.h"

static void	ref_120(void)
{
	ref_reset();
	ref_tempo(1, 0, 0, 0, 120);
}

int	main(void)
{
	t_chart	chart;

	/* a quoted name, short form: one word of two, a space inside */
	ref_120();
	{
		static const t_bnote	w[] = {
			NT(CHART_DON, 1, 0, 0, 0),
			NT(CHART_KA, 1, 0, 1, 4),
		};

		tkc_make(TKC_T120 "pattern \"fill A\" 1/4 d k\nuse \"fill A\" 1:0\nnotes\n");
		TKC_ACCEPT("quoted short", &chart);
		BLK_EXPECT("quoted name, short form", &chart, w);
	}
	/* quoted, block form: the spec's `verse fill`. From 15:2: 0 -> 15:2;
	   1+1/2 -> idx 3.5 = 15:3+1/2; roll 3 to 4+1/2 -> idx 5 = 16:1 to idx
	   6.5 = 16:2+1/2 */
	{
		static const t_bnote	w[] = {
			NT(CHART_DON, 15, 2, 0, 0),
			NT(CHART_KA, 15, 3, 1, 2),
			RL(CHART_ROLL, 16, 1, 0, 0, 16, 2, 1, 2),
		};

		tkc_make(TKC_T120 "pattern \"verse fill\"\n0 d\n1+1/2 k\n3 roll to 4+1/2\nend\n"
			"use \"verse fill\" 15:2\nnotes\n");
		TKC_ACCEPT("quoted block", &chart);
		BLK_EXPECT("quoted name, block form", &chart, w);
	}

	/* a `#` inside quotes is part of the name, in both forms and in `use`;
	   a `#` after the closing quote is a comment */
	{
		static const t_bnote	w[] = {
			NT(CHART_DON, 3, 0, 0, 0),
			NT(CHART_KA, 3, 1, 0, 0),
			NT(CHART_DON, 5, 0, 0, 0),
			NT(CHART_KA, 5, 0, 1, 4),
		};

		tkc_make(TKC_T120 "pattern \"verse #2\" # the block\n0 d\n1 k\nend # done\n"
			"pattern \"a # b\" 1/4 d k # the short one\n"
			"use \"verse #2\" 3:0 # a comment\nuse \"a # b\" 5:0 # another\nnotes\n");
		TKC_ACCEPT("# in quotes", &chart);
		BLK_EXPECT("a # inside quotes is the name", &chart, w);
	}
	/* a comment hiding a `use` position after the `#` outside quotes: the
	   second position is not read */
	tkc_make(TKC_T120 "pattern \"x # y\"\n0 d\nend\nuse \"x # y\" 1:0 # 2:0\nnotes\n");
	TKC_ACCEPT("comment after a use", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 1, "one use");
	/* outside quotes the `#` is a comment: `use x` then has no position */
	TKC_REFUSE_BODY("use with its positions in a comment",
		TKC_T120 "pattern x\n0 d\nend\nuse x # @@ 2:0\nnotes\n");

	/* the short and the block form side by side, uses before and after,
	   in any order, with notes lines between */
	{
		static const t_bnote	w[] = {
			NT(CHART_DON, 1, 0, 0, 0),
			NT(CHART_KA, 1, 0, 1, 2),
			NT(CHART_DON, 2, 0, 0, 0),
			NT(CHART_KA, 2, 1, 0, 0),
			NT(CHART_DON_BIG, 3, 0, 0, 0),
			NT(CHART_DON, 4, 0, 0, 0),
			NT(CHART_KA, 4, 0, 1, 2),
			NT(CHART_DON, 5, 0, 0, 0),
			NT(CHART_KA, 5, 1, 0, 0),
		};

		/* "short one" 1/2 d k at 1:0 and 4:0; "block one": 0 d, 1 k at 2:0
		   and 5:0; a note at 3:0 */
		tkc_make(TKC_T120 "use \"block one\" 2:0\nuse \"short one\" 1:0\n"
			"pattern \"short one\" 1/2 d k\n"
			"pattern \"block one\"\n0 d\n1 k\nend\n"
			"use \"short one\" 4:0\nuse \"block one\" 5:0\nnotes\n3:0 D\n");
		TKC_ACCEPT("both forms", &chart);
		BLK_EXPECT("short and block forms together", &chart, w);
	}

	/* a use before its block pattern; several use lines of one pattern */
	{
		static const t_bnote	w[] = {
			NT(CHART_DON, 1, 0, 0, 0),
			NT(CHART_DON, 2, 0, 0, 0),
			NT(CHART_DON, 3, 0, 0, 0),
		};

		tkc_make(TKC_T120 "use \"early bird\" 1:0\nuse \"early bird\" 2:0\n"
			"pattern \"early bird\"\n0 d\nend\nuse \"early bird\" 3:0\nnotes\n");
		TKC_ACCEPT("uses before and after", &chart);
		BLK_EXPECT("uses before and after the block", &chart, w);
	}

	/* a quoted name behaves like a plain word: the same body gives the
	   same chart */
	tkc_make(TKC_T120 "pattern fill\n0 d\n1+1/2 k\n4 roll to 6\nend\nuse fill 1:0 5:0\nnotes\n");
	TKC_SNAP("plain", &g_snap_a);
	tkc_make(TKC_T120 "pattern \"my fill\"\n0 d\n1+1/2 k\n4 roll to 6\nend\n"
		"use \"my fill\" 1:0 5:0\nnotes\n");
	TKC_SNAP("quoted", &g_snap_b);
	SNAP_SAME("quoted against plain name", &g_snap_a, &g_snap_b);
	CHECK_U(g_snap_a.course.note_count, 6, "2 uses of 3");

	/* names that differ: two block patterns whose names share a word are
	   two patterns */
	{
		static const t_bnote	w[] = {
			NT(CHART_DON, 1, 0, 0, 0),
			NT(CHART_KA, 2, 0, 0, 0),
		};

		tkc_make(TKC_T120 "pattern \"a b\"\n0 d\nend\npattern \"a c\"\n0 k\nend\n"
			"use \"a b\" 1:0\nuse \"a c\" 2:0\nnotes\n");
		TKC_ACCEPT("two names", &chart);
		BLK_EXPECT("\"a b\" and \"a c\" are two patterns", &chart, w);
	}

	/* names with other than ASCII text */
	tkc_make(TKC_T120 "pattern \"夏祭り #1\"\n0 d\nend\nuse \"夏祭り #1\" 1:0\nnotes\n");
	TKC_ACCEPT("UTF-8 name", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 1, "UTF-8 name");

	/* CHART_FORMAT.md section 9, with one change: its `use "verse fill"
	   15:2` puts the fill's roll at 16:1..16:2+1/2, inside the example's own
	   `16:0 roll to 16:3`, which section 5 refuses; the roll is moved to
	   17:0. Everything else is as written there (header values aside) */
	tja_reset();
	tja_add("taiko-chart 1\nid:           6f1c2a9e0b7d4c3a8e5f9b1d2c4a6e80\n"
		"title:        1・2・3\nartist:       After the Rain\n"
		"audio:        1・2・3.ogg\naudio-sha256: " TKC_SHA "\n"
		"rate:         48000\noffset:       5184             # bar 1 starts at sample 5184 (0.108 s)\n"
		"preview:      1823616\nname:         my Oni\nkind:         oni\n"
		"level:        7\ncreator:      wxz\nsource:       made\n\n"
		"tempo  1:0   182\nmeter  1     4/4\ngogo   33:0 - 41:0\n"
		"scroll 17:0  1.5\n\nsection intro 1-8\n"
		"pattern A 1/4  d . d k | d k k .\npattern \"verse fill\"\n"
		"0      d\n1+1/2  k\n3      roll to 4+1/2\nend\n"
		"use A 9:0 12:0 25:0\nuse \"verse fill\" 15:2\n\nnotes\n"
		"9:3+1/2  D\n17:0     roll to 17:3\n20:0     balloon 12 to 21:0\n");
	TKC_ACCEPT("section 9's example", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 24, "3 uses of 6, a fill of 3, 3 written");
	CHECK_U(tkc_note(&chart, 17)->count, 12, "the balloon's hits (the 18th note in time)");

	/* ---- refusals about names ---- */

	/* two patterns of one name, in either form, quoted or not, at the
	   second one's line */
	TKC_REFUSE_BODY("block twice", TKC_T120 "pattern \"a b\"\n0 d\nend\npattern \"a b\" # @@\n0 k\nend\nnotes\n");
	TKC_REFUSE_BODY("short then block", TKC_T120 "pattern \"a b\" 1/4 d\npattern \"a b\" # @@\n0 k\nend\nnotes\n");
	TKC_REFUSE_BODY("block then short", TKC_T120 "pattern \"a b\"\n0 d\nend\npattern \"a b\" 1/4 k # @@\nnotes\n");
	TKC_REFUSE_BODY("plain block twice", TKC_T120 "pattern A\n0 d\nend\npattern A # @@\n0 k\nend\nnotes\n");

	/* a use of a name no pattern has, at the use's line */
	TKC_REFUSE_BODY("use of an unknown quoted name",
		TKC_T120 "pattern \"a b\"\n0 d\nend\nuse \"a c\" 1:0 # @@\nnotes\n");
	TKC_REFUSE_BODY("use of a half name",
		TKC_T120 "pattern \"a b\"\n0 d\nend\nuse a 1:0 # @@\nnotes\n");

	/* a quote that never closes */
	TKC_REFUSE_BODY("block name with no closing quote",
		TKC_T120 "pattern \"a b # @@\n0 d\nend\nnotes\n");
	TKC_REFUSE_BODY("use name with no closing quote",
		TKC_T120 "pattern \"a b\"\n0 d\nend\nuse \"a b 1:0 # @@\nnotes\n");
	return (0);
}
