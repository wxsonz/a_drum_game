/* B2: group and the chart_* indexes are course-local, on two courses, the
   first with a branch group so the second one starts at group_first 1.
   120 BPM, 4/4: a measure lasts 2 s, a note of "1010" is 1 s from the last. */
#include "chart_test.h"

static void	check_note(const t_chart *c, const t_chart_course *co, uint32_t i,
				uint8_t kind, double t, uint32_t m, int32_t g, uint8_t br)
{
	const t_chart_note	*n;
	char				what[64];

	n = chart_note(c, co, i);
	CHECK(n == &c->notes[co->note_first + i], "chart_note is course-local");
	snprintf(what, sizeof what, "%s note %u kind", co->name, i);
	CHECK_U(n->kind, kind, what);
	snprintf(what, sizeof what, "%s note %u t_s", co->name, i);
	CHECK_D(n->t_s, t, what);
	snprintf(what, sizeof what, "%s note %u measure", co->name, i);
	CHECK_U(n->measure, m, what);
	snprintf(what, sizeof what, "%s note %u group", co->name, i);
	CHECK_U((int64_t)n->group + 1, (int64_t)g + 1, what);
	snprintf(what, sizeof what, "%s note %u branch", co->name, i);
	CHECK_U(n->branch, br, what);
	snprintf(what, sizeof what, "%s note %u bpm", co->name, i);
	CHECK_D(n->bpm, 120.0, what);
}

int	main(void)
{
	t_chart					chart;
	t_core_error			err;
	const t_chart_course	*easy;
	const t_chart_course	*oni;
	const t_chart_group		*g;

	tja_add("BPM:120\n");
	tja_course("Easy", "1020,\n1,\n#BRANCHSTART p,70,90\n#N\n1010,\n"
		"#E\n2020,\n#BRANCHEND\n");
	tja_course("Oni", "1,\n#BRANCHSTART r,10,25\n#N\n1010,\n#M\n2020,\n"
		"#BRANCHEND\n1111,\n");
	CHECK(run_text(&chart, &err), err.text);
	CHECK_U(chart.course_count, 2, "course_count");
	easy = chart_course(&chart, 0);
	oni = chart_course(&chart, 1);
	CHECK(easy == &chart.courses[0], "chart_course(0)");
	CHECK(oni == &chart.courses[1], "chart_course(1)");
	CHECK_S(easy->name, "Easy", "course 0 name");
	CHECK_S(oni->name, "Oni", "course 1 name");

	/* counts: Easy has 2+1+2+2 notes, 3 measures, 1 group; Oni 1+2+2+4, 3, 1 */
	CHECK_U(easy->note_first, 0, "Easy note_first");
	CHECK_U(easy->note_count, 7, "Easy note_count");
	CHECK_U(oni->note_first, 7, "Oni note_first");
	CHECK_U(oni->note_count, 9, "Oni note_count");
	CHECK_U(chart.note_count, 16, "chart.note_count");
	CHECK_U(easy->measure_first, 0, "Easy measure_first");
	CHECK_U(easy->measure_count, 3, "Easy measure_count");
	CHECK_U(oni->measure_first, 3, "Oni measure_first");
	CHECK_U(oni->measure_count, 3, "Oni measure_count");
	CHECK_U(chart.measure_count, 6, "chart.measure_count");
	CHECK_U(easy->group_first, 0, "Easy group_first");
	CHECK_U(easy->group_count, 1, "Easy group_count");
	CHECK_U(oni->group_first, 1, "Oni group_first");
	CHECK_U(oni->group_count, 1, "Oni group_count");
	CHECK_U(chart.group_count, 2, "chart.group_count");

	/* Easy: m1 DON 0, KA 1; m2 DON 2; N m3 DON 4, 5; E m3 KA 4, 5 */
	check_note(&chart, easy, 0, CHART_DON, 0.0, 1, -1, CHART_BRANCH_NONE);
	check_note(&chart, easy, 1, CHART_KA, 1.0, 1, -1, CHART_BRANCH_NONE);
	check_note(&chart, easy, 2, CHART_DON, 2.0, 2, -1, CHART_BRANCH_NONE);
	check_note(&chart, easy, 3, CHART_DON, 4.0, 3, 0, CHART_BRANCH_N);
	check_note(&chart, easy, 4, CHART_DON, 5.0, 3, 0, CHART_BRANCH_N);
	check_note(&chart, easy, 5, CHART_KA, 4.0, 3, 0, CHART_BRANCH_E);
	check_note(&chart, easy, 6, CHART_KA, 5.0, 3, 0, CHART_BRANCH_E);
	/* Oni: times and measures start again; its group is 0, not 1 */
	check_note(&chart, oni, 0, CHART_DON, 0.0, 1, -1, CHART_BRANCH_NONE);
	check_note(&chart, oni, 1, CHART_DON, 2.0, 2, 0, CHART_BRANCH_N);
	check_note(&chart, oni, 2, CHART_DON, 3.0, 2, 0, CHART_BRANCH_N);
	check_note(&chart, oni, 3, CHART_KA, 2.0, 2, 0, CHART_BRANCH_M);
	check_note(&chart, oni, 4, CHART_KA, 3.0, 2, 0, CHART_BRANCH_M);
	check_note(&chart, oni, 5, CHART_DON, 4.0, 3, -1, CHART_BRANCH_NONE);
	check_note(&chart, oni, 8, CHART_DON, 5.5, 3, -1, CHART_BRANCH_NONE);

	/* measures: m is local, 1..3 in both; t_s restarts */
	CHECK(chart_measure(&chart, easy, 2) == &chart.measures[2], "Easy measure 2");
	CHECK(chart_measure(&chart, oni, 0) == &chart.measures[3], "Oni measure 0");
	CHECK(chart_measure(&chart, oni, 2) == &chart.measures[5], "Oni measure 2");
	CHECK_U(chart_measure(&chart, easy, 0)->m, 1, "Easy measure 0 m");
	CHECK_U(chart_measure(&chart, easy, 2)->m, 3, "Easy measure 2 m");
	CHECK_U(chart_measure(&chart, oni, 0)->m, 1, "Oni measure 0 m");
	CHECK_U(chart_measure(&chart, oni, 2)->m, 3, "Oni measure 2 m");
	CHECK_D(chart_measure(&chart, easy, 2)->t_s, 4.0, "Easy measure 2 t_s");
	CHECK_D(chart_measure(&chart, oni, 0)->t_s, 0.0, "Oni measure 0 t_s");
	CHECK_D(chart_measure(&chart, oni, 2)->t_s, 4.0, "Oni measure 2 t_s");
	CHECK_D(chart_measure(&chart, oni, 1)->bpm, 120.0, "Oni measure 1 bpm");
	CHECK_D(chart_measure(&chart, oni, 1)->scroll, 1.0, "Oni measure 1 scroll");
	CHECK_U(chart_measure(&chart, oni, 1)->gogo, 0, "Oni measure 1 gogo");

	/* groups: Easy's is p, N and E; Oni's is r, N and M */
	g = chart_group(&chart, easy, 0);
	CHECK(g == &chart.groups[0], "Easy group 0");
	CHECK_D(g->x, 70.0, "Easy group x");
	CHECK_D(g->y, 90.0, "Easy group y");
	CHECK_U(g->by_rolls, 0, "Easy group by_rolls");
	CHECK_U(g->m, 3, "Easy group m");
	CHECK_U(g->end_m, 4, "Easy group end_m");
	CHECK_D(g->t_s, 4.0, "Easy group t_s");
	CHECK_D(g->end_s, 6.0, "Easy group end_s");
	CHECK_D(g->decide_s, 2.0, "Easy group decide_s");
	CHECK_U(g->has_count, 2, "Easy group has_count");
	CHECK_U(g->has[0], CHART_BRANCH_N, "Easy group has[0]");
	CHECK_U(g->has[1], CHART_BRANCH_E, "Easy group has[1]");
	g = chart_group(&chart, oni, 0);
	CHECK(g == &chart.groups[1], "Oni group 0 is groups[1]");
	CHECK_D(g->x, 10.0, "Oni group x");
	CHECK_D(g->y, 25.0, "Oni group y");
	CHECK_U(g->by_rolls, 1, "Oni group by_rolls");
	CHECK_U(g->m, 2, "Oni group m, course-local");
	CHECK_U(g->end_m, 3, "Oni group end_m, course-local");
	CHECK_D(g->t_s, 2.0, "Oni group t_s, course-local");
	CHECK_D(g->end_s, 4.0, "Oni group end_s");
	CHECK_D(g->decide_s, 0.0, "Oni group decide_s");
	CHECK_U(g->has_count, 2, "Oni group has_count");
	CHECK_U(g->has[0], CHART_BRANCH_N, "Oni group has[0]");
	CHECK_U(g->has[1], CHART_BRANCH_M, "Oni group has[1]");
	CHECK(isinf(g->section_s) && g->section_s < 0, "no #SECTION: section_s -inf");
	return (0);
}
