/* B4: a name of 16 bytes is too long ("<file>:<line>: name too long");
   15 bytes is the longest and is kept whole. */
#include "data_test.h"

int	main(void)
{
	t_dt	dt;

	if (dt_expect_error(__FILE__, DT_JUDGE,
			"name,clear_pct\nEasy,60\nNormal,70\n0123456789abcdef,70\nOni,80\n",
			DT_PLAY, "course.csv:4: name too long"))
		return (1);
	if (dt_expect_error(__FILE__,
			"name,window_s,gauge,accuracy,points\n"
			"good,0.025,1.0,1.0,2\n0123456789abcdef,0.5,0,0,0\n"
			"ok,0.075,0.5,0.5,1\nbad,0.108,-1.0,0.0,0\n",
			DT_COURSE, DT_PLAY, "judge.csv:3: name too long"))
		return (1);
	dt_run(&dt, DT_JUDGE, "name,clear_pct\n0123456789abcde,65\nOni,80\n",
		DT_PLAY);
	CHECK(dt.ok, "15-char name: data_init returned false");
	CHECK(dt.data.course, "course NULL");
	CHECK_U(dt.data.course_count, 2, "course_count");
	CHECK_S(dt.data.course[0].name, "0123456789abcde", "15-char name");
	CHECK_D(dt.data.course[0].clear_pct, 65, "clear_pct");
	return (0);
}
