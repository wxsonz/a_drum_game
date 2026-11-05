/* B7: exactly one of chart.tja and chart.tkc is passed. Both:
   `chart: both chart.tja and chart.tkc`, init returns false (the contract
   pins this text), whatever either holds and wherever they stand. */
#include "tkc_test.h"

#define BOTH "chart: both chart.tja and chart.tkc"

static const char	g_tja[] = "BPM:120\nCOURSE:Oni\n#START\n1,\n#END\n";

static void	both(const char *what, const t_core_file *files, uint32_t count)
{
	t_chart			chart;
	t_core_error	err;

	if (run_files(files, count, &chart, &err))
		fail_fmt(__FILE__, __LINE__, what, "accepted", "refused");
	CHECK_S(err.text, BOTH, what);
}

int	main(void)
{
	t_core_file	f[3];

	tkc_make(TKC_T120 "notes\n1:0 d\n");
	f[0].name = "chart.tja";
	f[0].bytes = g_tja;
	f[0].len = strlen(g_tja);
	f[1].name = "chart.tkc";
	f[1].bytes = g_text;
	f[1].len = g_len;
	both("tja then tkc", f, 2);

	f[0].name = "chart.tkc";
	f[0].bytes = g_text;
	f[0].len = g_len;
	f[1].name = "chart.tja";
	f[1].bytes = g_tja;
	f[1].len = strlen(g_tja);
	both("tkc then tja", f, 2);

	/* other files around them change nothing */
	f[2].name = "play.csv";
	f[2].bytes = "a\n";
	f[2].len = 2;
	both("three files, tkc first", f, 3);
	f[0].name = "judge.csv";
	f[0].bytes = "a\n";
	f[0].len = 2;
	f[1].name = "chart.tja";
	f[1].bytes = g_tja;
	f[1].len = strlen(g_tja);
	f[2].name = "chart.tkc";
	f[2].bytes = g_text;
	f[2].len = g_len;
	both("other file first", f, 3);

	/* the refusal comes before reading either: a broken tkc, an empty tja */
	f[1].bytes = "";
	f[1].len = 0;
	f[2].bytes = "not a chart\n";
	f[2].len = strlen(f[2].bytes);
	both("empty tja, broken tkc", f + 1, 2);
	return (0);
}
