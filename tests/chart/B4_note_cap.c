/* B4: a course over NOTE_CAP notes: "chart.tja: course 'Oni' has more than
   20480 notes"; exactly NOTE_CAP is fine */
#include "chart_test.h"

int	main(void)
{
	t_chart			chart;
	t_core_error	err;

	tja_add("BPM:120\nCOURSE:Oni\n#START\n");
	tja_repeat("1", NOTE_CAP);
	tja_add(",\n#END\n");
	CHECK(run_text(&chart, &err), "exactly NOTE_CAP notes must be accepted");
	CHECK_U(chart.course_count, 1, "course_count");
	CHECK_U(chart.courses[0].note_count, NOTE_CAP, "note_count at the cap");
	CHECK_U(chart.note_count, NOTE_CAP, "chart.note_count at the cap");

	tja_reset();
	tja_add("BPM:120\nCOURSE:Oni\n#START\n");
	tja_repeat("1", NOTE_CAP + 1);
	tja_add(",\n#END\n");
	CHECK(!run_text(&chart, &err), "NOTE_CAP + 1 notes must fail");
	CHECK_S(err.text, "chart.tja: course 'Oni' has more than 20480 notes",
		"err->text");

	/* the second course is the one named; zeros are not notes */
	tja_reset();
	tja_add("BPM:120\nCOURSE:Easy\n#START\n1010,\n#END\n");
	tja_add("COURSE:Edit\n#START\n");
	tja_repeat("0", 30000);
	tja_repeat("2", NOTE_CAP + 1);
	tja_add(",\n#END\n");
	CHECK(!run_text(&chart, &err), "the Edit course is over the cap");
	CHECK_S(err.text, "chart.tja: course 'Edit' has more than 20480 notes",
		"err->text, second course");

	/* the same notes spread over four measures count the same */
	tja_reset();
	tja_add("BPM:120\nCOURSE:Oni\n#START\n");
	tja_repeat("1", NOTE_CAP / 4);
	tja_add(",\n");
	tja_repeat("1", NOTE_CAP / 4);
	tja_add(",\n");
	tja_repeat("1", NOTE_CAP / 4);
	tja_add(",\n");
	tja_repeat("1", NOTE_CAP / 4 + 1);
	tja_add(",\n#END\n");
	CHECK(!run_text(&chart, &err), "NOTE_CAP + 1 notes over measures must fail");
	CHECK_S(err.text, "chart.tja: course 'Oni' has more than 20480 notes",
		"err->text, over measures");
	return (0);
}
