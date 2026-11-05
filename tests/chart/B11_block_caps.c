/* B11 + B4 (caps), CONTRACT B11: blocks expand "with the same overlap and
   cap rules (a roll or balloon from a block counts as one note, as
   everywhere)". Exactly at NOTE_CAP (20480) through blocks is fine and one
   note over is refused as `chart.tkc: course 'Oni' has more than 20480
   notes`; bar 1023 is the last bar (MEASURE_CAP 1024): a note, a roll's end
   or a spill reaching bar 1024 is refused as `... has more than ...`. */
#include "block_test.h"

#define H TKC_T120

/* "BEATS+K/16" for the offset K/16 beats */
static void	add_off(unsigned k16)
{
	char		buf[32];
	unsigned	w = k16 / 16;
	unsigned	r = k16 % 16;
	unsigned	g;

	if (r == 0)
		snprintf(buf, sizeof buf, "%u", w);
	else
	{
		g = tkc_gcd(r, 16);
		snprintf(buf, sizeof buf, "%u+%u/%u", w, r / g, 16 / g);
	}
	tja_add(buf);
}

/* `pattern P` of n don notes on the 1/16 grid, `end` */
static void	dense_block(unsigned n)
{
	unsigned	k;

	tja_add("pattern P\n");
	for (k = 0; k < n; k++)
	{
		add_off(k);
		tja_add(" d\n");
	}
	tja_add("end\n");
}

/* `use P` at every beat of the first `count` beats: 4 beats a bar */
static void	uses_per_beat(unsigned count)
{
	unsigned	i;
	char		line[48];

	for (i = 0; i < count; i++)
	{
		snprintf(line, sizeof line, "use P %u:%u\n", i / 4 + 1, i % 4);
		tja_add(line);
	}
}

int	main(void)
{
	t_chart		chart;
	unsigned	i;
	char		line[64];

	/* 8 notes a block, 2560 uses: exactly NOTE_CAP; one more is over */
	tkc_make(H);
	dense_block(8);
	uses_per_beat(NOTE_CAP / 8);
	tja_add("notes\n");
	TKC_ACCEPT("NOTE_CAP through a block", &chart);
	CHECK_U(tkc_course(&chart)->note_count, NOTE_CAP, "note_count at the cap");
	CHECK_U(chart.note_count, NOTE_CAP, "chart.note_count at the cap");
	tja_add("700:0 k\n");
	BLK_OVER("NOTE_CAP + 1 (a written note)", "course 'Oni' has more than 20480 notes");
	tkc_make(H);
	dense_block(8);
	uses_per_beat(NOTE_CAP / 8 + 1);
	tja_add("notes\n");
	BLK_OVER("NOTE_CAP + 8 (one use more)", "course 'Oni' has more than 20480 notes");

	/* a block of 9 notes: 2275 uses make 20475; 2276 make 20484 */
	tkc_make(H);
	dense_block(9);
	uses_per_beat(2275);
	tja_add("notes\n");
	TKC_ACCEPT("20475 notes", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 20475, "2275 uses of 9");
	tkc_make(H);
	dense_block(9);
	uses_per_beat(2276);
	tja_add("notes\n");
	BLK_OVER("2276 uses of 9", "course 'Oni' has more than 20480 notes");

	/* one big block: 128 notes in 8 beats, 160 uses two bars apart */
	tkc_make(H);
	dense_block(128);
	for (i = 0; i < NOTE_CAP / 128; i++)
	{
		snprintf(line, sizeof line, "use P %u:0\n", 2 * i + 1);
		tja_add(line);
	}
	tja_add("notes\n");
	TKC_ACCEPT("160 uses of 128", &chart);
	CHECK_U(tkc_course(&chart)->note_count, NOTE_CAP, "160 uses of 128");
	tkc_make(H);
	dense_block(128);
	for (i = 0; i < NOTE_CAP / 128 + 1; i++)
	{
		snprintf(line, sizeof line, "use P %u:0\n", 2 * i + 1);
		tja_add(line);
	}
	tja_add("notes\n");
	BLK_OVER("161 uses of 128", "course 'Oni' has more than 20480 notes");

	/* rolls and balloons count once each: a block of 4 rolls and 4
	   balloons is 8 notes, 2560 uses are exactly NOTE_CAP */
	tkc_make(H "pattern P\n0 roll to 0+1/16\n0+1/8 roll to 0+3/16\n"
		"0+1/4 ROLL to 0+5/16\n0+3/8 ROLL to 0+7/16\n"
		"0+1/2 balloon 3 to 0+9/16\n0+5/8 balloon 3 to 0+11/16\n"
		"0+3/4 balloon 3 to 0+13/16\n0+7/8 balloon 3 to 0+15/16\nend\n");
	uses_per_beat(NOTE_CAP / 8);
	tja_add("notes\n");
	TKC_ACCEPT("rolls and balloons at the cap", &chart);
	CHECK_U(tkc_course(&chart)->note_count, NOTE_CAP, "a roll is one note");
	CHECK_U(tkc_note(&chart, 0)->kind, CHART_ROLL, "first is a roll");
	CHECK_U(tkc_note(&chart, 0)->has_end, 1, "with an end");
	tja_add("700:0 k\n");
	BLK_OVER("rolls and balloons, one over", "course 'Oni' has more than 20480 notes");

	/* the course name in the refusal is the kind's */
	tkc_begin("kind", "ura");
	tja_add(H);
	dense_block(8);
	uses_per_beat(NOTE_CAP / 8 + 1);
	tja_add("notes\n");
	BLK_OVER("the ura course", "course 'Edit' has more than 20480 notes");

	/* measure numbers run 1..1023: through a block's offset */
	tkc_make(H "pattern P\n0 d\n4091 k\nend\nuse P 1:0\nnotes\n");
	TKC_ACCEPT("bar 1023 through a block", &chart);
	CHECK_U(tkc_course(&chart)->measure_count, 1023, "1023 bars");
	CHECK_U(tkc_note(&chart, 1)->measure, 1023, "the far note's bar");
	tkc_make(H "pattern P\n0 d\n4092 k\nend\nuse P 1:0\nnotes\n");
	BLK_OVER("bar 1024 through a block", "course 'Oni' has more than ");
	tkc_make(H "pattern P\n0 d\n4091 k\nend\nuse P 1:1\nnotes\n");
	BLK_OVER("bar 1024 by a use at 1:1", "course 'Oni' has more than ");
	tkc_make(H "pattern P\n0 d\n100 k\nend\nuse P 1000:2\nnotes\n");
	BLK_OVER("a use in bar 1000 spilling to 1025", "course 'Oni' has more than ");
	tkc_make(H "pattern P\n0 d\n100 k\nend\nuse P 900:2\nnotes\n");
	TKC_ACCEPT("a use in bar 900 spilling to 925", &chart);
	CHECK_U(tkc_course(&chart)->measure_count, 925, "925 bars");
	/* a roll's end counts as a bar holding something (B8) */
	tkc_make(H "pattern P\n0 roll to 4091\nend\nuse P 1:0\nnotes\n");
	TKC_ACCEPT("a roll ending in bar 1023", &chart);
	tkc_make(H "pattern P\n0 roll to 4092\nend\nuse P 1:0\nnotes\n");
	BLK_OVER("a roll ending in bar 1024", "course 'Oni' has more than ");
	tkc_make(H "pattern P\n0 balloon 3 to 4092\nend\nuse P 1:0\nnotes\n");
	BLK_OVER("a balloon ending in bar 1024", "course 'Oni' has more than ");
	/* a spill in 6/8 bars reaches bar 1024 sooner: 6 beats a bar, 1023
	   bars hold 6138 beats */
	tkc_make(H "meter 1 6/8\npattern P\n6137 d\nend\nuse P 1:0\nnotes\n");
	TKC_ACCEPT("6/8 bars: the last beat of bar 1023", &chart);
	CHECK_U(tkc_note(&chart, 0)->measure, 1023, "bar 1023 of 6/8");
	tkc_make(H "meter 1 6/8\npattern P\n6138 d\nend\nuse P 1:0\nnotes\n");
	BLK_OVER("6/8 bars: the first beat of bar 1024", "course 'Oni' has more than ");

	/* an offset that does not fit: refused, with whatever words */
	{
		t_core_error	err;

		tkc_make(H "pattern P\n4294967296 d\nend\nuse P 1:0\nnotes\n");
		CHECK(!run_tkc(&chart, &err), "an offset of 2^32 beats");
		CHECK(starts_with(err.text, "chart.tkc: "), "...is refused as chart.tkc: ...");
		tkc_make(H "pattern P\n99999999999999999999 d\nend\nuse P 1:0\nnotes\n");
		CHECK(!run_tkc(&chart, &err), "an offset of 10^20 beats");
		CHECK(starts_with(err.text, "chart.tkc: "), "...is refused as chart.tkc: ...");
		tkc_make(H "pattern P\n0 roll to 99999999999999999999\nend\nuse P 1:0\nnotes\n");
		CHECK(!run_tkc(&chart, &err), "a roll end of 10^20 beats");
		CHECK(starts_with(err.text, "chart.tkc: "), "...is refused as chart.tkc: ...");
	}
	/* a million beats is bar 250001: over the measure cap. The spec gives no
	   upper limit for BEATS, so the refusal may be the cap's or a line's */
	{
		t_core_error	err;

		tkc_make(H "pattern P\n1000000 d\nend\nuse P 1:0\nnotes\n");
		CHECK(!run_tkc(&chart, &err), "a million beats");
		CHECK(starts_with(err.text, "chart.tkc: "), "...is refused as chart.tkc: ...");
		tkc_make(H "pattern P\n99999 d\nend\nuse P 1:0\nnotes\n");
		BLK_OVER("99999 beats", "course 'Oni' has more than ");
	}
	return (0);
}
