/* B2, B4, B5: a full tick. judge.judged holds its 512 items (and
   judge.drums its 128): every one is counted and pushed, none lost, nothing
   written past a cap. 512 GOOD, then 512 BAD (marks fill to 512), then a
   third tick with nothing judged empties score.judged.
   Expected: counts 512; combo 512 then combo_lost 512 on the first BAD
   and 0 after; gauge 0 -> 100 (clamped) -> 0; judged[511] is the last item.
   Chart: 512 notes, note i in measure i/16 + 1. */
#include "score_test.h"

static t_chart_note		g_notes[JUDGE_JUDGED_CAP];
static t_chart_course	g_course;
static const t_data_judge	g_rows[3] = {
	{"good", 0.025, 1.0, 1.0, 2.0},
	{"ok", 0.075, 0.5, 0.5, 1.0},
	{"bad", 0.108, -1.0, 0.0, 0.0},
};
static const t_data_play	g_play = {2.0, 1.0, 0.5, 1.5, 80.0, 1000000.0,
	100.0, 0.08, 0.07};

int	main(void)
{
	uint32_t	i;

	for (i = 0; i < JUDGE_JUDGED_CAP; i++)
	{
		g_notes[i].measure = i / 16 + 1;
		g_notes[i].t_s = (double)i * 0.25;
	}
	g_course.note_count = JUDGE_JUDGED_CAP;
	g_state.chart.courses = &g_course;
	g_state.chart.course_count = 1;
	g_state.chart.notes = g_notes;
	g_state.chart.note_count = JUDGE_JUDGED_CAP;
	g_state.data.judge = g_rows;
	g_state.data.judge_count = 3;
	g_state.data.row_good = 0;
	g_state.data.row_ok = 1;
	g_state.data.row_bad = 2;
	g_state.data.play = &g_play;
	g_state.route.hit_count = JUDGE_JUDGED_CAP;
	for (i = 0; i < JUDGE_JUDGED_CAP; i++)
	{
		g_state.judge.judged[i].note = i;
		g_state.judge.judged[i].grade = JUDGE_GOOD;
		g_state.judge.judged[i].pressed = 1;
		g_state.judge.judged[i].dt_s = 0.001 * (double)(i % 7);
	}
	g_state.judge.judged_count = JUDGE_JUDGED_CAP;
	for (i = 0; i < JUDGE_DRUM_CAP; i++)
		g_state.judge.drums[i].note = 5;
	g_state.judge.drums_count = JUDGE_DRUM_CAP;
	st_update();
	CHECK_U(g_state.score.good, 512, "good");
	CHECK_U(g_state.score.combo, 512, "combo");
	CHECK_U(g_state.score.max_combo, 512, "max_combo");
	CHECK_U(g_state.score.judged_count, 512, "judged_count");
	CHECK_U(g_state.score.judged[0].combo, 1, "judged[0].combo");
	CHECK_U(g_state.score.judged[511].note, 511, "judged[511].note");
	CHECK_U(g_state.score.judged[511].combo, 512, "judged[511].combo");
	CHECK_U(g_state.score.errs_count, 512, "errs_count");
	CHECK_U(g_state.score.drum, 128, "drum");
	CHECK_U(g_state.score.marks_count, 0, "marks_count: no BAD");
	CHECK_U(g_state.score.m_good[32], 16, "m_good[32]");
	CHECK_D(g_state.score.gauge, 100.0, "gauge at the top");
	CHECK_U(g_state.score.points, 1000000 + 12800, "points + 128 drum hits");
	for (i = 0; i < JUDGE_JUDGED_CAP; i++)
		g_state.judge.judged[i].grade = JUDGE_BAD;
	g_state.judge.drums_count = 0;
	st_update();
	CHECK_U(g_state.score.bad, 512, "bad");
	CHECK_U(g_state.score.combo, 0, "combo after BADs");
	CHECK_U(g_state.score.max_combo, 512, "max_combo kept");
	CHECK_U(g_state.score.judged[0].combo_lost, 512, "judged[0].combo_lost");
	CHECK_U(g_state.score.judged[1].combo_lost, 0, "judged[1].combo_lost");
	CHECK_U(g_state.score.marks_count, 512, "marks_count");
	CHECK_D(g_state.score.marks[511].t_s, 511 * 0.25, "marks[511].t_s");
	CHECK_U(g_state.score.marks[511].slip, 0, "marks[511].slip");
	CHECK_U(g_state.score.errs_count, 512, "errs_count: BADs add none");
	CHECK_D(g_state.score.gauge, 0.0, "gauge at the bottom");
	CHECK_U(g_state.score.m_bad[32], 16, "m_bad[32]");
	g_state.judge.judged_count = 0;
	st_update();
	CHECK_U(g_state.score.judged_count, 0, "judged emptied");
	CHECK_U(g_state.score.marks_count, 512, "marks stay");
	return (0);
}
