/* B8: `offset_s` is -offset / rate: bar 1 beat 0 is at sample `offset` of
   the audio, and the core's OFFSET convention (audio time = chart time -
   offset_s) places bar 1 there. Note times never include the offset.
   Spec: CHART_FORMAT.md section 2 (rate, offset), section 4 (the time). */
#include "tkc_test.h"

static void	one(const char *offset, const char *rate, long o, long r)
{
	t_chart	chart;
	char	what[64];

	/* the header written out, so offset and rate both change */
	tja_reset();
	tja_add("taiko-chart 1\nid: " TKC_ID "\ntitle: t\naudio: a.ogg\n"
		"audio-sha256: " TKC_SHA "\nrate: ");
	tja_add(rate);
	tja_add("\noffset: ");
	tja_add(offset);
	tja_add("\nname: n\nkind: oni\nlevel: 3\nsource: made\n" TKC_T120
		"notes\n1:0 d\n1:1 k\n");
	TKC_ACCEPT(offset, &chart);
	snprintf(what, sizeof what, "offset %s rate %s", offset, rate);
	CHECK_D(chart.offset_s, -(double)o / (double)r, what);
	CHECK_D(tkc_note(&chart, 0)->t_s, 0.0, "bar 1 beat 0 is chart time 0");
	CHECK_NEAR(tkc_note(&chart, 1)->t_s, 0.5, "1:1 does not include the offset");
}

int	main(void)
{
	t_chart	chart;

	one("5184", "48000", 5184, 48000);		/* 0.108 s: the spec's example */
	one("-5184", "48000", -5184, 48000);	/* a negative offset: +0.108 */
	one("0", "48000", 0, 48000);
	one("44100", "44100", 44100, 44100);	/* -1 s */
	one("-22050", "44100", -22050, 44100);	/* +0.5 s */
	one("1823616", "48000", 1823616, 48000);
	one("1", "44100", 1, 44100);
	one("-1", "48000", -1, 48000);
	one("123456789", "44100", 123456789, 44100);

	/* the same chart at both rates: same note times, only offset_s differs */
	tkc_make(TKC_T120 "notes\n1:0 d\n5:1+1/3 k\n");
	TKC_SNAP("48000", &g_snap_a);
	tkc_begin("rate", "44100");
	tja_add(TKC_T120 "notes\n1:0 d\n5:1+1/3 k\n");
	TKC_SNAP("44100", &g_snap_b);
	CHECK_D(g_snap_a.notes[1].t_s, g_snap_b.notes[1].t_s, "same times at both rates");
	CHECK_D(g_snap_a.notes[0].t_s, g_snap_b.notes[0].t_s, "same bar 1 time at both rates");

	/* preview is the song list's: it does not move the chart */
	tkc_make("preview: 1823616\n" TKC_T120 "notes\n1:0 d\n");
	TKC_ACCEPT("preview", &chart);
	CHECK_D(chart.offset_s, 0.0, "preview does not change offset_s");
	return (0);
}
