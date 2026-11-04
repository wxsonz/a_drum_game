/* B3, what must not fail: forms lib_num_is_float accepts ("+0.5", ".5",
   "5.", "1e", "1e3") are valid numbers; cells are trimmed of spaces. */
#include "data_test.h"

int	main(void)
{
	t_dt	dt;

	dt_run(&dt,
		"name,window_s,gauge,accuracy,points\n"
		"good, +0.5 ,.5,5.,1e\nok,1e3,1E-1,-0.25,0\nbad,1,1,1,1\n",
		DT_COURSE, DT_PLAY);
	CHECK(dt.ok, "data_init returned false");
	CHECK(dt.data.judge, "judge NULL");
	CHECK_D(dt.data.judge[0].window_s, 0.5, "+0.5");
	CHECK_D(dt.data.judge[0].gauge, 0.5, ".5");
	CHECK_D(dt.data.judge[0].accuracy, 5.0, "5.");
	CHECK_D(dt.data.judge[0].points, 1.0, "1e");
	CHECK_D(dt.data.judge[1].window_s, 1000.0, "1e3");
	CHECK_D(dt.data.judge[1].gauge, 0.1, "1E-1");
	CHECK_D(dt.data.judge[1].accuracy, -0.25, "-0.25");
	return (0);
}
