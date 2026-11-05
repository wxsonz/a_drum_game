/* B10: the same chart written by hand as chart.tkc and as chart.tja (the
   TJA the maker's export, CHART_FORMAT.md section 8, would write) gives the
   same notes and measures: every time within 1e-9 s, every other field
   equal, the course's end_s too. Seven pairs: plain kinds and rolls; tempo changes at a bar start,
   mid-bar and mid-beat; a 6/8 bar between 4/4 bars; triplets and sixths;
   a balloon over a bar line with gogo and scroll; 3/4 and 7/8 bars, empty
   bars, a tempo of 182; a roll and a balloon whose ends are in bars after the last
   note.
   Each pair is also checked on its own against the reference times in
   tkc_test.h (the TJA side first, so a mistake in a pair shows as such). */
#include "tkc_test.h"

typedef struct s_pos
{
	unsigned	bar;
	unsigned	beat;
	unsigned	fn;
	unsigned	fd;
}	t_pos;

typedef struct s_pair
{
	const char	*name;
	const char	*bpm;			/* TJA BPM: */
	const char	*tja_offset;	/* TJA OFFSET: seconds */
	const char	*rate;			/* tkc rate: */
	const char	*offset;		/* tkc offset: samples */
	const char	*balloon;		/* TJA BALLOON: or NULL */
	const char	*tja;			/* between #START and #END */
	const char	*tkc;			/* after the header */
	void		(*ref)(void);
	const t_pos	*pos;			/* each note's start, in time order */
	unsigned	pos_count;
	unsigned	bars;			/* measures */
}	t_pair;

/* ---- 1. kinds, a roll, a big roll, a balloon, 4/4 at 120 ---- */

static void	ref_1(void)
{
	ref_reset();
	ref_tempo(1, 0, 0, 0, 120);
}

static const t_pos	g_pos_1[] = {
	{1, 0, 0, 0}, {1, 1, 0, 0}, {1, 2, 0, 0}, {1, 3, 0, 0}, {2, 0, 0, 0},
	{2, 1, 0, 0}, {3, 0, 0, 0}, {3, 3, 0, 0}, {4, 0, 0, 0}, {4, 3, 0, 0},
	{5, 0, 0, 0},
};

/* ---- 2. tempo changes: bar start, mid-bar, mid-beat, a decimal ---- */

static void	ref_2(void)
{
	ref_reset();
	ref_tempo(1, 0, 0, 0, 120);
	ref_tempo(2, 0, 0, 0, 150);
	ref_tempo(3, 2, 0, 0, 90);
	ref_tempo(4, 1, 1, 2, 200);
	ref_tempo(5, 0, 0, 0, 60.5);
}

static const t_pos	g_pos_2[] = {
	{1, 0, 0, 0}, {1, 2, 0, 0}, {2, 0, 0, 0}, {2, 2, 0, 0}, {3, 0, 0, 0},
	{3, 2, 0, 0}, {4, 0, 0, 0}, {4, 1, 1, 2}, {4, 3, 0, 0}, {5, 0, 0, 0},
	{6, 0, 0, 0},
};

/* ---- 3. a 6/8 bar pair between 4/4 bars ---- */

static void	ref_3(void)
{
	ref_reset();
	ref_tempo(1, 0, 0, 0, 150);
	ref_meter(2, 6, 8);
	ref_meter(4, 4, 4);
}

static const t_pos	g_pos_3[] = {
	{1, 0, 0, 0}, {1, 2, 0, 0}, {2, 0, 0, 0}, {2, 3, 0, 0}, {3, 0, 0, 0},
	{3, 2, 1, 2}, {3, 5, 1, 2}, {4, 0, 0, 0}, {4, 2, 0, 0}, {5, 0, 0, 0},
};

/* ---- 4. triplets and sixths of a beat ---- */

static void	ref_4(void)
{
	ref_reset();
	ref_tempo(1, 0, 0, 0, 120);
}

static const t_pos	g_pos_4[] = {
	{1, 0, 0, 0}, {1, 0, 1, 3}, {1, 1, 0, 0}, {1, 1, 1, 3}, {1, 2, 0, 0},
	{1, 2, 1, 3}, {1, 3, 0, 0}, {1, 3, 1, 3},
	{2, 0, 0, 0}, {2, 1, 0, 0}, {2, 3, 0, 0},
	{3, 0, 0, 0}, {3, 0, 1, 6}, {3, 0, 5, 6}, {3, 1, 1, 3}, {3, 2, 0, 0},
	{3, 3, 5, 6},
};

/* ---- 5. a balloon over a bar line, gogo, scroll, a roll over a bar ---- */

static void	ref_5(void)
{
	ref_reset();
	ref_tempo(1, 0, 0, 0, 120);
}

static const t_pos	g_pos_5[] = {
	{1, 0, 0, 0}, {1, 2, 0, 0}, {2, 0, 0, 0}, {3, 3, 0, 0}, {4, 0, 0, 0},
	{4, 2, 0, 0}, {5, 0, 0, 0}, {7, 0, 0, 0},
};

/* ---- 6. 3/4 and 7/8 bars, empty bars, tempo 182 ---- */

static void	ref_6(void)
{
	ref_reset();
	ref_tempo(1, 0, 0, 0, 182);
	ref_meter(3, 3, 4);
	ref_meter(5, 7, 8);
	ref_meter(7, 4, 4);
}

static const t_pos	g_pos_6[] = {
	{1, 0, 0, 0}, {4, 0, 0, 0}, {4, 2, 1, 4}, {5, 0, 0, 0}, {6, 6, 0, 0},
	{8, 0, 0, 0},
};

/* ---- 7. a roll and a balloon ending in later bars than any note ---- */

static void	ref_7(void)
{
	ref_reset();
	ref_tempo(1, 0, 0, 0, 120);
}

static const t_pos	g_pos_7[] = {
	{1, 0, 0, 0}, {2, 0, 0, 0}, {4, 0, 0, 0},
};

#define COUNT(a) ((unsigned)(sizeof (a) / sizeof (a)[0]))

static const t_pair	g_pairs[] = {
	{"1: kinds, rolls, a balloon", "120", "-0.108", "48000", "5184", "12",
		/* bar 1: d d k D; bar 2: K, a roll 2:1 to 2:3; bar 3: a big roll
		   3:0 to 3:2, d; bar 4: a balloon 4:0 to 4:2+1/2, d; bar 5: k */
		"1000" "1000" "2000" "3000" ",\n"
		"4000" "5000" "0000" "8000" ",\n"
		"6000" "0000" "8000" "1000" ",\n"
		"7000" "0000" "0080" "1000" ",\n"
		"2,\n",
		"tempo 1:0 120\nnotes\n"
		"1:0 d\n1:1 d\n1:2 k\n1:3 D\n"
		"2:0 K\n2:1 roll to 2:3\n"
		"3:0 ROLL to 3:2\n3:3 d\n"
		"4:0 balloon 12 to 4:2+1/2\n4:3 d\n"
		"5:0 k\n",
		ref_1, g_pos_1, COUNT(g_pos_1), 5},
	{"2: tempo changes", "120", "0", "44100", "0", NULL,
		"1010,\n"
		"#BPMCHANGE 150\n1020,\n"
		"1000\n#BPMCHANGE 90\n1000,\n"
		"100000\n#BPMCHANGE 200\n2000001000,\n"
		"#BPMCHANGE 60.5\n1000,\n"
		"1,\n",
		"tempo 1:0 120\ntempo 2:0 150\ntempo 3:2 90\ntempo 4:1+1/2 200\n"
		"tempo 5:0 60.5\nnotes\n"
		"1:0 d\n1:2 d\n2:0 d\n2:2 k\n3:0 d\n3:2 d\n"
		"4:0 d\n4:1+1/2 k\n4:3 d\n5:0 d\n6:0 d\n",
		ref_2, g_pos_2, COUNT(g_pos_2), 6},
	{"3: a 6/8 bar pair", "150", "-0.5", "48000", "24000", NULL,
		"1010,\n"
		"#MEASURE 6/8\n100100,\n"
		"200001" "000003" ",\n"
		"#MEASURE 4/4\n1010,\n"
		"2,\n",
		"tempo 1:0 150\nmeter 2 6/8\nmeter 4 4/4\nnotes\n"
		"1:0 d\n1:2 d\n2:0 d\n2:3 d\n3:0 k\n3:2+1/2 d\n3:5+1/2 D\n"
		"4:0 d\n4:2 d\n5:0 k\n",
		ref_3, g_pos_3, COUNT(g_pos_3), 5},
	{"4: triplets and sixths", "120", "0.5", "44100", "-22050", NULL,
		"120120340120,\n"
		"100200000100,\n"
		"12" "000" "1" "00" "2" "000" "3" "0000000000" "4" ",\n",
		"tempo 1:0 120\nnotes\n"
		"1:0 d\n1:0+1/3 k\n1:1 d\n1:1+1/3 k\n1:2 D\n1:2+1/3 K\n"
		"1:3 d\n1:3+1/3 k\n"
		"2:0 d\n2:1 k\n2:3 d\n"
		"3:0 d\n3:0+1/6 k\n3:0+5/6 d\n3:1+1/3 k\n3:2 D\n3:3+5/6 K\n",
		ref_4, g_pos_4, COUNT(g_pos_4), 3},
	{"5: a balloon over a bar, gogo, scroll", "120", "-0.108", "48000", "5184", "7",
		"1020,\n"
		"#GOGOSTART\n7000,\n"
		"0801,\n"
		"#SCROLL 2\n1000\n#GOGOEND\n2000,\n"
		"#SCROLL 0.5\n5000,\n"
		"0080,\n"
		"#SCROLL 1\n1,\n",
		"tempo 1:0 120\ngogo 2:0 - 4:2\nscroll 4:0 2\nscroll 5:0 0.5\n"
		"scroll 7:0 1\nnotes\n"
		"1:0 d\n1:2 k\n2:0 balloon 7 to 3:1\n3:3 d\n4:0 d\n4:2 k\n"
		"5:0 roll to 6:2\n7:0 d\n",
		ref_5, g_pos_5, COUNT(g_pos_5), 7},
	{"6: 3/4, 7/8, empty bars, 182", "182", "-0.25", "48000", "12000", NULL,
		"1,\n"
		",\n"
		"#MEASURE 3/4\n,\n"
		"1002,\n"
		"#MEASURE 7/8\n1000000,\n"
		"0000002,\n"
		"#MEASURE 4/4\n,\n"
		"1,\n",
		"tempo 1:0 182\nmeter 3 3/4\nmeter 5 7/8\nmeter 7 4/4\nnotes\n"
		"1:0 d\n4:0 d\n4:2+1/4 k\n5:0 d\n6:6 k\n8:0 d\n",
		ref_6, g_pos_6, COUNT(g_pos_6), 8},
	{"7: ends in later bars", "120", "0", "48000", "0", "3",
		/* d; a roll 2:0 to 3:0 (its end alone in bar 3); a balloon 4:0
		   to 5:3 (its end alone in bar 5) */
		"1000,\n" "5000,\n" "8,\n" "7000,\n" "0008,\n",
		"tempo 1:0 120\nnotes\n1:0 d\n2:0 roll to 3:0\n4:0 balloon 3 to 5:3\n",
		ref_7, g_pos_7, COUNT(g_pos_7), 5},
};

static void	one(const t_pair *p)
{
	t_chart		chart;
	unsigned	i;
	char		what[128];
	char		tkc[64];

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
	snprintf(what, sizeof what, "pair %.40s: TEST BUG, TJA note count", p->name);
	CHECK_U(g_snap_a.course.note_count, p->pos_count, what);
	snprintf(what, sizeof what, "pair %.40s: TEST BUG, TJA measure count", p->name);
	CHECK_U(g_snap_a.course.measure_count, p->bars, what);
	for (i = 0; i < p->pos_count; i++)
	{
		snprintf(what, sizeof what, "pair %.40s: TEST BUG, TJA note %u time", p->name, i);
		near_at(__FILE__, __LINE__, what, g_snap_a.notes[i].t_s,
			ref_time(p->pos[i].bar, p->pos[i].beat, p->pos[i].fn, p->pos[i].fd),
			TKC_TOL);
	}
	for (i = 0; i < p->bars; i++)
	{
		snprintf(what, sizeof what, "pair %.40s: TEST BUG, TJA bar %u time", p->name, i + 1);
		near_at(__FILE__, __LINE__, what, g_snap_a.measures[i].t_s,
			ref_time(i + 1, 0, 0, 0), TKC_TOL);
	}
	/* the .tkc side */
	tja_reset();
	tja_add("taiko-chart 1\nid: " TKC_ID "\ntitle: pair\naudio: a.ogg\n"
		"audio-sha256: " TKC_SHA "\nrate: ");
	tja_add(p->rate);
	tja_add("\noffset: ");
	tja_add(p->offset);
	tja_add("\nname: n\nkind: oni\nlevel: 7\nsource: made\n");
	tja_add(p->tkc);
	snprintf(what, sizeof what, "pair %.40s: the .tkc", p->name);
	TKC_SNAP(what, &g_snap_b);
	snprintf(tkc, sizeof tkc, "pair %.40s", p->name);
	CHECK_U(g_snap_b.course.note_count, p->pos_count, tkc);
	CHECK_U(g_snap_b.course.measure_count, p->bars, tkc);
	for (i = 0; i < p->pos_count; i++)
	{
		snprintf(what, sizeof what, "pair %.40s: .tkc note %u time", p->name, i);
		near_at(__FILE__, __LINE__, what, g_snap_b.notes[i].t_s,
			ref_time(p->pos[i].bar, p->pos[i].beat, p->pos[i].fn, p->pos[i].fd),
			TKC_TOL);
	}
	/* and the two give the same chart */
	snprintf(what, sizeof what, "pair %.40s: .tkc against .tja", p->name);
	SNAP_SAME(what, &g_snap_b, &g_snap_a);
}

int	main(void)
{
	unsigned	i;

	for (i = 0; i < COUNT(g_pairs); i++)
		one(&g_pairs[i]);
	return (0);
}
