/* B5: names and levels longer than 15 bytes are cut to 15 (CHART_TEXT_CAP 16
   holds the 0); 15 bytes or less are kept whole */
#include "chart_test.h"

int	main(void)
{
	t_chart			chart;
	t_core_error	err;

	tja_add("BPM:120\n");
	tja_add("COURSE:Abcdefghijklmnopqrs\nLEVEL:1234567890123456789\n"
		"#START\n1,\n#END\n");
	tja_add("COURSE:Abcdefghijklmn\nLEVEL:12345678901234\n"
		"#START\n1,\n#END\n");
	tja_add("COURSE:Abcdefghijklmno\nLEVEL:123456789012345\n"
		"#START\n1,\n#END\n");
	tja_add("COURSE:Abcdefghijklmnop\nLEVEL:1234567890123456\n"
		"#START\n1,\n#END\n");
	CHECK(run_text(&chart, &err), "a long name is not an error");
	CHECK_U(chart.course_count, 4, "course_count");
	CHECK_S(chart.courses[0].name, "Abcdefghijklmno", "19 bytes name cut");
	CHECK_S(chart.courses[0].level, "123456789012345", "19 bytes level cut");
	CHECK_S(chart.courses[1].name, "Abcdefghijklmn", "14 bytes name kept");
	CHECK_S(chart.courses[1].level, "12345678901234", "14 bytes level kept");
	CHECK_S(chart.courses[2].name, "Abcdefghijklmno", "15 bytes name kept");
	CHECK_S(chart.courses[2].level, "123456789012345", "15 bytes level kept");
	CHECK_S(chart.courses[3].name, "Abcdefghijklmno", "16 bytes name cut");
	CHECK_S(chart.courses[3].level, "123456789012345", "16 bytes level cut");
	CHECK_S(chart.courses[0].base, "Abcdefghijklmno", "base is cut too");
	CHECK_U(chart.courses[3].name[15], 0, "name is 0-terminated");
	CHECK_U(chart.courses[3].level[15], 0, "level is 0-terminated");
	CHECK_U(chart.courses[3].base[15], 0, "base is 0-terminated");
	return (0);
}
