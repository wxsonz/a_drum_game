/* B6: a file with no course left after B1: "chart.tja: no playable course",
   init returns false. A course with #START and no notes is playable (B1). */
#include "chart_test.h"

static void	refused(const char *what)
{
	t_chart			chart;
	t_core_error	err;

	if (run_text(&chart, &err))
		fail_fmt(__FILE__, __LINE__, what, "accepted", "false");
	if (strcmp(err.text, "chart.tja: no playable course") != 0)
		fail_fmt(__FILE__, __LINE__, what, err.text,
			"chart.tja: no playable course");
}

int	main(void)
{
	t_chart			chart;
	t_core_error	err;

	refused("empty file");
	tja_add("TITLE:nothing\nBPM:120\n");
	refused("headers only");
	tja_reset();
	tja_add("TITLE:nothing\nBPM:120\nCOURSE:Oni\nLEVEL:8\n1010,\n#END\n");
	refused("a course with no #START");
	tja_reset();
	tja_add("COURSE:Oni\nLEVEL:8\nCOURSE:Edit\nLEVEL:9\n");
	refused("two courses with no #START");
	tja_reset();
	tja_add("\n\n// a comment\n   \n");
	refused("blank lines and a comment");
	tja_reset();
	tja_add("TITLE:x\nCOURSE:Oni\n#START\n#END\n");
	CHECK(run_text(&chart, &err), "#START and no notes is a playable course");
	CHECK_U(chart.course_count, 1, "course_count");
	CHECK_S(chart.courses[0].name, "Oni", "name");
	CHECK_U(chart.courses[0].note_count, 0, "note_count");
	CHECK_U(chart.note_count, 0, "chart.note_count");
	tja_reset();
	tja_add("COURSE:Oni\nLEVEL:8\nCOURSE:Edit\n#START\n1,\n#END\n");
	CHECK(run_text(&chart, &err), "one course with #START is enough");
	CHECK_U(chart.course_count, 1, "course_count, one dropped");
	CHECK_S(chart.courses[0].name, "Edit", "the course left");
	return (0);
}
