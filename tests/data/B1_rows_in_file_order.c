/* B1: rows keep file order; row_good/row_ok/row_bad point at the rows
   named good/ok/bad wherever they are. */
#include "data_test.h"

int	main(void)
{
	t_dt	dt;

	dt_run(&dt, "name,window_s,gauge,accuracy,points\n"
		"bad,0.108,-1.0,0.0,0\ngood,0.025,1.0,1.0,2\nok,0.075,0.5,0.5,1\n",
		"name,clear_pct\nOni,80\nEasy,60\n",
		DT_PLAY);
	CHECK(dt.ok, "data_init returned false");
	CHECK(dt.data.judge && dt.data.course && dt.data.play, "NULL table");
	CHECK_U(dt.data.judge_count, 3, "judge_count");
	CHECK_U(dt.data.course_count, 2, "course_count");
	CHECK_U(dt.data.row_bad, 0, "row_bad");
	CHECK_U(dt.data.row_good, 1, "row_good");
	CHECK_U(dt.data.row_ok, 2, "row_ok");
	CHECK_S(dt.data.judge[0].name, "bad", "judge[0].name");
	CHECK_D(dt.data.judge[1].window_s, 0.025, "judge[1].window_s");
	CHECK_D(dt.data.judge[2].points, 1, "judge[2].points");
	CHECK_S(dt.data.course[0].name, "Oni", "course[0].name");
	CHECK_D(dt.data.course[0].clear_pct, 80, "course[0].clear_pct");
	CHECK_S(dt.data.course[1].name, "Easy", "course[1].name");
	CHECK_D(dt.data.course[1].clear_pct, 60, "course[1].clear_pct");
	return (0);
}
