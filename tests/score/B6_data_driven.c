/* B1, B2, B6, B7: score reads what data/ says, not the shipped numbers, and
   finds the rows by data.row_good/ok/bad, not by position. Rows here are in
   the order bad, ok, good with other numbers: gauge good +2, ok +0.25, bad
   -3; points good 5, ok 3, bad 1; score_max 500, drum_points 7,
   hist_range_s 0.5. Worked out with a scratch program in the contract's
   order of operations (IEEE doubles):
     total 4, gauge 50: good +50 -> 100 (clamp), ok +6.25 -> 100 (clamp),
       bad -75 -> 25, good +50 -> 75
     points = round((5*2 + 3*1 + 1*1) / (5*4) * 500) + 2*7 = 350 + 14 = 364
     errors 0.25, -0.5, 0.5 (a BAD press has none): bins 30, 0, 40 (out);
       mean 0.08333333333333333, sd 0.42491829279939874
     gauge_shown 75 = clear_pct 75: cleared */
#include "score_test.h"

static const t_data_judge	g_rows[3] = {
	{"bad", 0.108, -3.0, 0.0, 1.0},
	{"ok", 0.075, 0.25, 0.5, 3.0},
	{"good", 0.025, 2.0, 1.0, 5.0},
};
static const t_data_play	g_play = {2.0, 1.0, 0.5, 1.5, 80.0, 500.0, 7.0,
	0.5, 0.07};
static t_chart_note			g_notes[4];
static t_chart_course		g_course;

static void	judged(uint32_t i, uint32_t note, uint8_t grade, uint8_t pressed,
				double dt)
{
	g_state.judge.judged[i].note = note;
	g_state.judge.judged[i].grade = grade;
	g_state.judge.judged[i].pressed = pressed;
	g_state.judge.judged[i].dt_s = dt;
}

int	main(void)
{
	g_state.data.judge = g_rows;
	g_state.data.judge_count = 3;
	g_state.data.row_bad = 0;
	g_state.data.row_ok = 1;
	g_state.data.row_good = 2;
	g_state.data.play = &g_play;
	g_notes[0].measure = 1;
	g_notes[1].measure = 2;
	g_notes[2].measure = 2;
	g_notes[3].measure = 3;
	g_course.note_count = 4;
	g_state.chart.courses = &g_course;
	g_state.chart.course_count = 1;
	g_state.chart.notes = g_notes;
	g_state.chart.note_count = 4;
	g_state.run.clear_pct = 75.0;
	g_state.route.hit_count = 4;
	g_state.score.gauge = 50.0;
	judged(0, 0, JUDGE_GOOD, 1, 0.25);
	judged(1, 1, JUDGE_OK, 1, -0.5);
	judged(2, 2, JUDGE_BAD, 1, 0.3);
	judged(3, 3, JUDGE_GOOD, 1, 0.5);
	g_state.judge.judged_count = 4;
	g_state.judge.drums_count = 2;
	g_state.run.ended_now = 1;
	st_update();
	CHECK_U(g_state.score.total, 4, "total");
	CHECK_U(g_state.score.good, 2, "good");
	CHECK_U(g_state.score.ok, 1, "ok");
	CHECK_U(g_state.score.bad, 1, "bad");
	CHECK_D(g_state.score.gauge, 75.0, "gauge, clamped per item");
	CHECK_D(g_state.score.gauge_shown, 75.0, "gauge_shown");
	CHECK_U(g_state.score.drum, 2, "drum");
	CHECK_U(g_state.score.points, 364, "points from the table's rows");
	CHECK_U(g_state.score.m_good[1], 1, "m_good[1]");
	CHECK_U(g_state.score.m_ok[2], 1, "m_ok[2]");
	CHECK_U(g_state.score.m_bad[2], 1, "m_bad[2]");
	CHECK_U(g_state.score.m_good[3], 1, "m_good[3]");
	CHECK_U(g_state.score.errs_count, 3, "errs_count");
	CHECK_U(g_state.score.final, 1, "final");
	CHECK_D(g_state.score.mean_s, 0.08333333333333333, "mean_s");
	CHECK_D(g_state.score.sd_s, 0.42491829279939874, "sd_s");
	CHECK_U(g_state.score.hist[30], 1, "hist[30]: hist_range_s from play.csv");
	CHECK_U(g_state.score.hist[0], 1, "hist[0]");
	CHECK_U(g_state.score.hist[39], 0, "hist[39]: +R is out");
	CHECK_U(g_state.score.cleared, 1, "cleared at exactly clear_pct 75");
	return (0);
}
