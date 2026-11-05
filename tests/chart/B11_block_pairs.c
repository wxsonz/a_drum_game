/* B10 + B11: the same chart written three ways gives the same notes and
   measures, every time within 1e-9 s, every other field equal, the
   course's end_s too: (1) as a .tkc with block patterns and `use` lines,
   (2) as a .tkc with the same notes written out, (3) as the .tja the
   maker's export (CHART_FORMAT.md section 8) would write. Five pairs:
   the spec's block in 4/4 with a roll and a balloon; a 6/8 bar into 4/4 in
   two uses; relative roll and balloon ends across 6/8 with a tempo and
   scroll change; fractional uses across the 8-bar boundary of two sections
   (the sections and the empty bars between); 3/4, 7/8 and 4/4 in one
   block. Each is also checked on its own against the reference times in
   tkc_test.h (the TJA side first, so a mistake in a pair shows as such);
   rolls' and balloons' ends too. Positions were counted by hand in
   B11_block_offsets.c, B11_block_meters.c and B11_block_spill.c. */
#include "block_test.h"

typedef struct s_pair
{
	const char	*name;
	const char	*bpm;			/* TJA BPM: */
	const char	*tja_offset;	/* TJA OFFSET: seconds */
	const char	*rate;			/* tkc rate: */
	const char	*offset;		/* tkc offset: samples */
	const char	*balloon;		/* TJA BALLOON: or NULL */
	const char	*tja;			/* between #START and #END */
	const char	*block;			/* .tkc with blocks, after the header */
	const char	*flat;			/* .tkc written out, after the header */
	void		(*ref)(void);
	const t_bpos	*pos;		/* each note's start, in time order */
	const t_bpos	*end;		/* each note's end (bar 0: none) */
	unsigned	pos_count;
	unsigned	bars;			/* measures */
}	t_pair;

/* ---- 1. the spec's block, 4/4 at 120: d, k at 1+1/2, a roll, D at
   9+1/3, a balloon of 8 ---- */

static void	ref_1(void)
{
	ref_reset();
	ref_tempo(1, 0, 0, 0, 120);
}

static const t_bpos	g_pos_1[] = {
	{1, 0, 0, 0}, {1, 1, 1, 2}, {2, 0, 0, 0}, {3, 1, 1, 3}, {4, 0, 0, 0},
};
static const t_bpos	g_end_1[] = {
	{0, 0, 0, 0}, {0, 0, 0, 0}, {2, 2, 0, 0}, {0, 0, 0, 0}, {4, 2, 0, 0},
};

/* ---- 2. a 6/8 bar into 4/4, two uses ---- */

static void	ref_2(void)
{
	ref_reset();
	ref_tempo(1, 0, 0, 0, 150);
	ref_meter(1, 6, 8);
	ref_meter(2, 4, 4);
}

static const t_bpos	g_pos_2[] = {
	{1, 4, 0, 0}, {1, 5, 0, 0}, {2, 0, 0, 0}, {2, 1, 1, 2}, {2, 3, 0, 0},
	{3, 0, 0, 0}, {5, 2, 0, 0}, {5, 3, 0, 0}, {6, 0, 0, 0}, {6, 1, 1, 2},
	{6, 3, 0, 0}, {7, 0, 0, 0},
};
static const t_bpos	g_end_2[12];

/* ---- 3. a roll and a balloon across 6/8, tempo 90 and scroll 1.5 from
   bar 3 ---- */

static void	ref_3(void)
{
	ref_reset();
	ref_tempo(1, 0, 0, 0, 120);
	ref_tempo(3, 0, 0, 0, 90);
	ref_meter(2, 6, 8);
	ref_meter(3, 4, 4);
}

static const t_bpos	g_pos_3[] = {
	{1, 2, 0, 0}, {3, 0, 0, 0}, {3, 2, 0, 0}, {3, 3, 0, 0}, {4, 1, 0, 0},
};
static const t_bpos	g_end_3[] = {
	{2, 5, 0, 0}, {3, 1, 1, 2}, {0, 0, 0, 0}, {0, 0, 0, 0}, {4, 2, 1, 3},
};

/* ---- 4. fractional uses across the boundary of sections 1-8 / 9-16 ---- */

static void	ref_4(void)
{
	ref_reset();
	ref_tempo(1, 0, 0, 0, 182);
}

static const t_bpos	g_pos_4[] = {
	{8, 2, 1, 2}, {9, 0, 0, 0}, {9, 3, 1, 2}, {16, 3, 1, 3}, {17, 0, 5, 6},
	{18, 0, 1, 3},
};
static const t_bpos	g_end_4[6];

/* ---- 5. 3/4, 7/8, 4/4 in one block ---- */

static void	ref_5(void)
{
	ref_reset();
	ref_tempo(1, 0, 0, 0, 182);
	ref_meter(1, 3, 4);
	ref_meter(2, 7, 8);
	ref_meter(3, 4, 4);
}

static const t_bpos	g_pos_5[] = {
	{1, 1, 0, 0}, {2, 0, 0, 0}, {2, 1, 1, 3}, {3, 0, 0, 0}, {3, 1, 1, 2},
};
static const t_bpos	g_end_5[5];

static const t_pair	g_pairs[] = {
	{"1: the spec's block", "120", "0", "48000", "0", "8",
		/* bar 1 d at idx 0 and k at 3/8; bar 2 roll 2:0 to 2:2; bar 3 D at
		   1/3 of the bar; bar 4 balloon 4:0 to 4:2 */
		"10020000,\n5080,\n030,\n7080,\n",
		"tempo 1:0 120\npattern F\n0 d\n1+1/2 k\n4 roll to 6\n9+1/3 D\n"
		"12 balloon 8 to 14\nend\nuse F 1:0\nnotes\n",
		"tempo 1:0 120\nnotes\n1:0 d\n1:1+1/2 k\n2:0 roll to 2:2\n"
		"3:1+1/3 D\n4:0 balloon 8 to 4:2\n",
		ref_1, g_pos_1, g_end_1, COUNT(g_pos_1), 4},
	{"2: 6/8 into 4/4, two uses", "150", "-0.5", "48000", "24000", NULL,
		"#MEASURE 6/8\n000012,\n#MEASURE 4/4\n10020040,\n3,\n,\n0012,\n"
		"10020040,\n3,\n",
		"tempo 1:0 150\nmeter 1 6/8\nmeter 2 4/4\npattern G\n0 d\n1 k\n2 d\n"
		"3+1/2 k\n5 K\n6 D\nend\nuse G 1:4 5:2\nnotes\n",
		"tempo 1:0 150\nmeter 1 6/8\nmeter 2 4/4\nnotes\n"
		"1:4 d\n1:5 k\n2:0 d\n2:1+1/2 k\n2:3 K\n3:0 D\n"
		"5:2 d\n5:3 k\n6:0 d\n6:1+1/2 k\n6:3 K\n7:0 D\n",
		ref_2, g_pos_2, g_end_2, COUNT(g_pos_2), 7},
	{"3: roll and balloon across 6/8", "120", "0", "44100", "0", "5",
		/* bar 1 roll start at 1:2; bar 2 (6/8) its end at beat 5; bar 3
		   balloon 3:0 .. 3:1+1/2, k 3:2, D 3:3; bar 4 ROLL 4:1 .. 4:2+1/3 */
		"0050,\n#MEASURE 6/8\n000008,\n#MEASURE 4/4\n#BPMCHANGE 90\n"
		"#SCROLL 1.5\n70082030,\n000600080000,\n",
		"tempo 1:0 120\ntempo 3:0 90\nmeter 2 6/8\nmeter 3 4/4\nscroll 3:0 1.5\n"
		"pattern J\n0 roll to 7\n8 balloon 5 to 9+1/2\n10 k\n11 D\n"
		"13 ROLL to 14+1/3\nend\nuse J 1:2\nnotes\n",
		"tempo 1:0 120\ntempo 3:0 90\nmeter 2 6/8\nmeter 3 4/4\nscroll 3:0 1.5\n"
		"notes\n1:2 roll to 2:5\n3:0 balloon 5 to 3:1+1/2\n3:2 k\n3:3 D\n"
		"4:1 ROLL to 4:2+1/3\n",
		ref_3, g_pos_3, g_end_3, COUNT(g_pos_3), 4},
	{"4: fractional uses over a section boundary", "182", "-0.25", "48000",
		"12000", NULL,
		",\n,\n,\n,\n,\n,\n,\n"
		"00000100,\n20000003,\n"
		",\n,\n,\n,\n,\n,\n"
		"000001,\n"
		"00000" "2" "000000000" "000000000" ",\n"
		"0" "3" "0000000000" ",\n",
		"tempo 1:0 182\nsection a 1-8\nsection b 9-16\npattern S\n0 d\n"
		"1+1/2 k\n5 D\nend\nuse S 8:2+1/2 16:3+1/3\nnotes\n",
		"tempo 1:0 182\nnotes\n8:2+1/2 d\n9:0 k\n9:3+1/2 D\n"
		"16:3+1/3 d\n17:0+5/6 k\n18:0+1/3 D\n",
		ref_4, g_pos_4, g_end_4, COUNT(g_pos_4), 18},
	{"5: 3/4, 7/8 and 4/4 in one block", "182", "0", "44100", "0", NULL,
		"#MEASURE 3/4\n010,\n"
		"#MEASURE 7/8\n2" "000" "1" "0000000000000000" ",\n"
		"#MEASURE 4/4\n40030000,\n",
		"tempo 1:0 182\nmeter 1 3/4\nmeter 2 7/8\nmeter 3 4/4\n"
		"pattern Q\n0 d\n2 k\n3+1/3 d\n9 K\n10+1/2 D\nend\nuse Q 1:1\nnotes\n",
		"tempo 1:0 182\nmeter 1 3/4\nmeter 2 7/8\nmeter 3 4/4\nnotes\n"
		"1:1 d\n2:0 k\n2:1+1/3 d\n3:0 K\n3:1+1/2 D\n",
		ref_5, g_pos_5, g_end_5, COUNT(g_pos_5), 3},
};

/* the snapshot against the reference: counts, starts, ends, bars */
static void	against_ref(const t_pair *p, const t_snap *s, const char *side)
{
	unsigned	i;
	char		what[160];

	snprintf(what, sizeof what, "pair %.40s: %s note count", p->name, side);
	CHECK_U(s->course.note_count, p->pos_count, what);
	snprintf(what, sizeof what, "pair %.40s: %s measure count", p->name, side);
	CHECK_U(s->course.measure_count, p->bars, what);
	for (i = 0; i < p->pos_count; i++)
	{
		snprintf(what, sizeof what, "pair %.40s: %s note %u start", p->name, side, i);
		near_at(__FILE__, __LINE__, what, s->notes[i].t_s, blk_time(&p->pos[i]),
			TKC_TOL);
		if (p->end[i].bar == 0)
			continue ;
		snprintf(what, sizeof what, "pair %.40s: %s note %u end", p->name, side, i);
		near_at(__FILE__, __LINE__, what, s->notes[i].end_s, blk_time(&p->end[i]),
			TKC_TOL);
	}
	for (i = 0; i < p->bars; i++)
	{
		snprintf(what, sizeof what, "pair %.40s: %s bar %u time", p->name, side, i + 1);
		near_at(__FILE__, __LINE__, what, s->measures[i].t_s,
			ref_time(i + 1, 0, 0, 0), TKC_TOL);
	}
}

static void	tkc_header(const t_pair *p)
{
	tja_reset();
	tja_add("taiko-chart 1\nid: " TKC_ID "\ntitle: pair\naudio: a.ogg\n"
		"audio-sha256: " TKC_SHA "\nrate: ");
	tja_add(p->rate);
	tja_add("\noffset: ");
	tja_add(p->offset);
	tja_add("\nname: n\nkind: oni\nlevel: 7\nsource: made\n");
}

static void	one(const t_pair *p)
{
	t_chart		chart;
	char		what[128];

	p->ref();
	/* the TJA side */
	tja_reset();
	tja_add("BPM:");
	tja_add(p->bpm);
	tja_add("\nOFFSET:");
	tja_add(p->tja_offset);
	tja_add("\nCOURSE:Oni\nLEVEL:7\n");
	if (p->balloon != NULL)
	{
		tja_add("BALLOON:");
		tja_add(p->balloon);
		tja_add("\n");
	}
	tja_add("#START\n");
	tja_add(p->tja);
	tja_add("#END\n");
	snprintf(what, sizeof what, "pair %.40s: the TJA", p->name);
	if (!run_text(&chart, &(t_core_error){{0}}))
		fail_fmt(__FILE__, __LINE__, what, "refused", "accepted");
	snap_take(&g_snap_a, &chart);
	/* the TJA must agree with the reference: otherwise the pair is wrong */
	against_ref(p, &g_snap_a, "TEST BUG, TJA");
	/* the .tkc written out */
	tkc_header(p);
	tja_add(p->flat);
	snprintf(what, sizeof what, "pair %.40s: the .tkc written out", p->name);
	TKC_SNAP(what, &g_snap_b);
	against_ref(p, &g_snap_b, "written out");
	snprintf(what, sizeof what, "pair %.40s: written out against .tja", p->name);
	SNAP_SAME(what, &g_snap_b, &g_snap_a);
	/* the .tkc with blocks */
	tkc_header(p);
	tja_add(p->block);
	snprintf(what, sizeof what, "pair %.40s: the .tkc with blocks", p->name);
	TKC_SNAP(what, &g_snap_b);
	against_ref(p, &g_snap_b, "blocks");
	snprintf(what, sizeof what, "pair %.40s: blocks against .tja", p->name);
	SNAP_SAME(what, &g_snap_b, &g_snap_a);
}

int	main(void)
{
	unsigned	i;

	for (i = 0; i < COUNT(g_pairs); i++)
		one(&g_pairs[i]);
	return (0);
}
