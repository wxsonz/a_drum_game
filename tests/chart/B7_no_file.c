/* B7: neither chart.tja nor chart.tkc: the old text `chart.tja: missing`.
   A file is found by its exact name; the core picks the reader by that
   name, not by what the file holds. The TJA reader still works. */
#include "tkc_test.h"

static void	missing(const char *what, const char *name)
{
	t_chart			chart;
	t_core_error	err;
	t_core_file		f[2];

	f[0].name = "judge.csv";
	f[0].bytes = "a\n";
	f[0].len = 2;
	f[1].name = name;
	f[1].bytes = g_text;
	f[1].len = g_len;
	if (run_files(f, 2, &chart, &err))
		fail_fmt(__FILE__, __LINE__, what, "accepted", "refused");
	CHECK_S(err.text, "chart.tja: missing", what);
}

int	main(void)
{
	t_chart			chart;
	t_core_error	err;
	t_core_file		f[2];

	tkc_make(TKC_T120 "notes\n1:0 d\n");
	missing("xchart.tkc", "xchart.tkc");
	missing("Chart.tkc", "Chart.tkc");
	missing("chart.TKC", "chart.TKC");
	missing("chart.tk", "chart.tk");
	missing("chart.tkc.bak", "chart.tkc.bak");
	missing("song.tkc", "song.tkc");

	/* chart.tkc is found wherever it stands in the list */
	f[0].name = "judge.csv";
	f[0].bytes = "a\n";
	f[0].len = 2;
	f[1].name = "chart.tkc";
	f[1].bytes = g_text;
	f[1].len = g_len;
	CHECK(run_files(f, 2, &chart, &err), "chart.tkc second in the list");
	CHECK_U(chart.course_count, 1, "course_count, tkc second");
	f[0].name = "chart.tkc";
	f[0].bytes = g_text;
	f[0].len = g_len;
	f[1].name = "play.csv";
	f[1].bytes = "a\n";
	f[1].len = 2;
	CHECK(run_files(f, 2, &chart, &err), "chart.tkc first in the list");
	CHECK_U(chart.course_count, 1, "course_count, tkc first");

	/* the reader follows the name: tkc text under chart.tja is read as TJA,
	   which has no course in it (B6) */
	f[0].name = "chart.tja";
	CHECK(!run_files(f, 1, &chart, &err), "tkc text named chart.tja");
	CHECK_S(err.text, "chart.tja: no playable course", "tkc text as TJA");

	/* and TJA text under chart.tkc is not a chart: line 1 is not the magic */
	tja_reset();
	tja_add("BPM:120\nCOURSE:Oni\n#START\n1,\n#END\n");
	TKC_REFUSE("tja text named chart.tkc", 1);

	/* chart.tja alone still works as before (B1-B6 unchanged) */
	f[0].name = "chart.tja";
	f[0].bytes = "BPM:120\nCOURSE:Oni\nLEVEL:5\n#START\n1010,\n#END\n";
	f[0].len = strlen(f[0].bytes);
	CHECK(run_files(f, 1, &chart, &err), "chart.tja alone");
	CHECK_U(chart.course_count, 1, "tja course_count");
	CHECK_S(chart.courses[0].name, "Oni", "tja course name");
	CHECK_U(chart.note_count, 2, "tja note_count");
	return (0);
}
