/* B8: a position's time is its beats summed through the tempo map, in
   seconds from bar 1 beat 0 (t_s 0). Fractions of a beat, far bars, the
   first and last grid steps. 4/4 at 120 and at 182.5 BPM.
   Spec: CHART_FORMAT.md section 3 (positions), section 4 (the time). */
#include "tkc_test.h"

typedef struct s_pos
{
	unsigned	bar;
	unsigned	beat;
	unsigned	fn;
	unsigned	fd;
	const char	*text;
}	t_pos;

/* in time order */
static const t_pos	g_pos[] = {
	{1, 0, 0, 0, "1:0"},
	{1, 0, 1, 192, "1:0+1/192"},
	{1, 0, 1, 16, "1:0+1/16"},
	{1, 0, 1, 6, "1:0+1/6"},
	{1, 0, 1, 3, "1:0+1/3"},
	{1, 0, 95, 192, "1:0+95/192"},
	{1, 0, 1, 2, "1:0+1/2"},
	{1, 0, 2, 3, "1:0+2/3"},
	{1, 1, 0, 0, "1:1"},
	{1, 2, 3, 4, "1:2+3/4"},
	{1, 3, 191, 192, "1:3+191/192"},
	{2, 0, 0, 0, "2:0"},
	{2, 1, 1, 5, "2:1+1/5"},
	{12, 2, 1, 3, "12:2+1/3"},
	{40, 3, 3, 4, "40:3+3/4"},
	{99, 1, 7, 12, "99:1+7/12"},
	{1023, 3, 1, 2, "1023:3+1/2"},
};

#define POS_COUNT (sizeof g_pos / sizeof g_pos[0])

static void	check_at(double bpm, const char *bpm_text)
{
	t_chart		chart;
	unsigned	i;
	char		what[64];
	char		line[64];

	ref_reset();
	ref_tempo(1, 0, 0, 0, bpm);
	tkc_begin(NULL, NULL);
	tja_add("tempo 1:0 ");
	tja_add(bpm_text);
	tja_add("\nnotes\n");
	for (i = 0; i < POS_COUNT; i++)
	{
		snprintf(line, sizeof line, "%s d\n", g_pos[i].text);
		tja_add(line);
	}
	TKC_ACCEPT(bpm_text, &chart);
	CHECK_U(chart.course_count, 1, "course_count");
	CHECK_U(tkc_course(&chart)->note_count, POS_COUNT, "note_count");
	for (i = 0; i < POS_COUNT; i++)
	{
		snprintf(what, sizeof what, "%s BPM, note %s", bpm_text, g_pos[i].text);
		CHECK_NOTE(&chart, i, CHART_DON,
			ref_time(g_pos[i].bar, g_pos[i].beat, g_pos[i].fn, g_pos[i].fd),
			g_pos[i].bar);
		CHECK_NEAR(tkc_note(&chart, i)->bpm, bpm, what);
	}
}

int	main(void)
{
	t_chart	chart;

	/* the numbers by hand, 120 BPM: a beat is 0.5 s, a bar 2 s */
	tkc_make(TKC_T120 "notes\n1:0 d\n1:1 k\n1:0+1/2 D\n2:0 K\n1:2+3/4 d\n");
	TKC_ACCEPT("by hand", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 5, "note_count");
	CHECK_D(tkc_note(&chart, 0)->t_s, 0.0, "1:0 is time 0");
	CHECK_NEAR(tkc_note(&chart, 1)->t_s, 0.25, "1:0+1/2");
	CHECK_NEAR(tkc_note(&chart, 2)->t_s, 0.5, "1:1");
	CHECK_NEAR(tkc_note(&chart, 3)->t_s, 1.375, "1:2+3/4");
	CHECK_NEAR(tkc_note(&chart, 4)->t_s, 2.0, "2:0");
	CHECK_U(tkc_note(&chart, 1)->kind, CHART_DON_BIG, "kind of 1:0+1/2");
	CHECK_U(tkc_note(&chart, 2)->kind, CHART_KA, "kind of 1:1");
	CHECK_U(tkc_note(&chart, 4)->kind, CHART_KA_BIG, "kind of 2:0");

	check_at(120, "120");
	check_at(182.5, "182.5");
	check_at(173.33, "173.33");
	check_at(60, "60");
	check_at(0.5, "0.5");
	check_at(999, "999");
	return (0);
}
