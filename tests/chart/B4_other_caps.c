/* B4: the other caps. A course over MEASURE_CAP (a measure number of
   MEASURE_CAP or more) or GROUP_CAP, and the whole file over CHART_COURSE_CAP,
   CHART_NOTE_CAP, CHART_MEASURE_CAP or CHART_GROUP_CAP: init returns false.
   Exactly at a cap is accepted. Only the note text is pinned by the contract,
   the others are checked for their prefix. */
#include "chart_test.h"

#define COURSE_PREFIX "chart.tja: course 'Oni' has more than "
#define FILE_PREFIX "chart.tja: "

static void	measures(unsigned n)
{
	tja_repeat("1,\n", n);
}

static void	groups(unsigned n)
{
	tja_repeat("#BRANCHSTART p,70,90\n#N\n1,\n#BRANCHEND\n", n);
}

static void	one_course(const char *what, bool ok, unsigned m, unsigned g)
{
	t_chart			chart;
	t_core_error	err;

	tja_reset();
	tja_add("BPM:120\n");
	tja_add("COURSE:Oni\n#START\n");
	measures(m);
	groups(g);
	tja_add("#END\n");
	if (ok)
	{
		if (!run_text(&chart, &err))
			fail_fmt(__FILE__, __LINE__, what, err.text, "accepted");
		return ;
	}
	if (run_text(&chart, &err))
		fail_fmt(__FILE__, __LINE__, what, "accepted", "false");
	if (!starts_with(err.text, COURSE_PREFIX))
		fail_fmt(__FILE__, __LINE__, what, err.text, COURSE_PREFIX "...");
}

static void	many_courses(const char *what, bool ok, unsigned n)
{
	t_chart			chart;
	t_core_error	err;
	unsigned		i;
	char			name[16];

	tja_reset();
	tja_add("BPM:120\n");
	for (i = 0; i < n; i++)
	{
		snprintf(name, sizeof name, "A%u", i);
		tja_course(name, "1,\n");
	}
	if (ok != run_text(&chart, &err))
		fail_fmt(__FILE__, __LINE__, what, ok ? err.text : "accepted",
			ok ? "accepted" : "false");
	if (ok)
		CHECK_U(chart.course_count, n, "course_count");
	else if (!starts_with(err.text, FILE_PREFIX))
		fail_fmt(__FILE__, __LINE__, what, err.text, FILE_PREFIX "...");
}

/* two courses, the first of n1 notes in one measure, the second of n2 */
static void	note_totals(const char *what, bool ok, unsigned n1, unsigned n2)
{
	t_chart			chart;
	t_core_error	err;

	tja_reset();
	tja_add("BPM:120\nCOURSE:Easy\n#START\n");
	tja_repeat("1", n1);
	tja_add(",\n#END\nCOURSE:Hard\n#START\n");
	tja_repeat("2", n2);
	tja_add(",\n#END\n");
	if (ok != run_text(&chart, &err))
		fail_fmt(__FILE__, __LINE__, what, ok ? err.text : "accepted",
			ok ? "accepted" : "false");
	if (ok)
		CHECK_U(chart.note_count, n1 + n2, "note_count");
	else if (!starts_with(err.text, FILE_PREFIX))
		fail_fmt(__FILE__, __LINE__, what, err.text, FILE_PREFIX "...");
}

/* courses of cm measures (and cg groups each); the last has lm and lg */
static void	totals(const char *what, bool ok, unsigned courses, unsigned cm,
				unsigned cg, unsigned lm, unsigned lg)
{
	t_chart			chart;
	t_core_error	err;
	unsigned		i;
	char			name[16];

	tja_reset();
	tja_add("BPM:120\n");
	for (i = 0; i < courses; i++)
	{
		snprintf(name, sizeof name, "A%u", i);
		tja_add("COURSE:");
		tja_add(name);
		tja_add("\n#START\n");
		measures(i + 1 == courses ? lm : cm);
		groups(i + 1 == courses ? lg : cg);
		tja_add("#END\n");
	}
	if (ok != run_text(&chart, &err))
		fail_fmt(__FILE__, __LINE__, what, ok ? err.text : "accepted",
			ok ? "accepted" : "false");
	if (!ok && !starts_with(err.text, FILE_PREFIX))
		fail_fmt(__FILE__, __LINE__, what, err.text, FILE_PREFIX "...");
}

int	main(void)
{
	/* a course: measure numbers run 1..MEASURE_CAP-1 */
	one_course("1023 measures", true, MEASURE_CAP - 1, 0);
	one_course("1024 measures", false, MEASURE_CAP, 0);
	one_course("2000 measures", false, 2000, 0);
	one_course("128 groups", true, 0, GROUP_CAP);
	one_course("129 groups", false, 0, GROUP_CAP + 1);
	/* the whole file */
	many_courses("16 courses", true, CHART_COURSE_CAP);
	many_courses("17 courses", false, CHART_COURSE_CAP + 1);
	note_totals("32768 notes", true, NOTE_CAP, CHART_NOTE_CAP - NOTE_CAP);
	note_totals("32769 notes", false, NOTE_CAP, CHART_NOTE_CAP - NOTE_CAP + 1);
	/* 4 courses of 1023 measures and one of 4: 4096 measures */
	totals("4096 measures", true, 5, MEASURE_CAP - 1, 0, 4, 0);
	totals("4097 measures", false, 5, MEASURE_CAP - 1, 0, 5, 0);
	/* each group is one measure: 2 courses of 128 groups, then one more */
	totals("256 groups", true, 2, 0, GROUP_CAP, 0, GROUP_CAP);
	totals("257 groups", false, 3, 0, GROUP_CAP, 0, 1);
	return (0);
}
