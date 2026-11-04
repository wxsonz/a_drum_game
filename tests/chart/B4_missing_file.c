/* B4: no chart.tja: "chart.tja: missing", init returns false */
#include "chart_test.h"

int	main(void)
{
	t_chart			chart;
	t_core_error	err;
	t_core_file		other[2];

	CHECK(!run_files(NULL, 0, &chart, &err), "no files: init must return false");
	CHECK_S(err.text, "chart.tja: missing", "no files: err->text");
	other[0].name = "judge.csv";
	other[0].bytes = "a,b\n";
	other[0].len = 4;
	CHECK(!run_files(other, 1, &chart, &err), "judge.csv only: must be false");
	CHECK_S(err.text, "chart.tja: missing", "judge.csv only: err->text");
	other[1].name = "xchart.tja";
	other[1].bytes = "COURSE:Oni\n#START\n1,\n#END\n";
	other[1].len = strlen(other[1].bytes);
	CHECK(!run_files(other, 2, &chart, &err), "xchart.tja is not chart.tja");
	CHECK_S(err.text, "chart.tja: missing", "xchart.tja: err->text");
	other[1].name = "chart.tj";
	CHECK(!run_files(other, 2, &chart, &err), "chart.tj is not chart.tja");
	CHECK_S(err.text, "chart.tja: missing", "chart.tj: err->text");
	/* the file is found by name, wherever it is in the list */
	other[1].name = "chart.tja";
	CHECK(run_files(other, 2, &chart, &err), "chart.tja second in the list");
	CHECK_U(chart.course_count, 1, "course_count");
	other[0].name = "chart.tja";
	other[0].bytes = other[1].bytes;
	other[0].len = other[1].len;
	other[1].name = "play.csv";
	CHECK(run_files(other, 2, &chart, &err), "chart.tja first in the list");
	return (0);
}
