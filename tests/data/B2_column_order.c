/* B2: columns are found by header name, in any order. */
#include "data_test.h"

int	main(void)
{
	t_dt	dt;

	dt_run(&dt,
		"points,accuracy,gauge,window_s,name\n"
		"2,1.0,1.0,0.025,good\n1,0.5,0.5,0.075,ok\n0,0.0,-1.0,0.108,bad\n",
		"clear_pct,name\n60,Easy\n70,Normal\n70,Hard\n80,Oni\n",
		"auto_balloon_s,hist_range_s,drum_points,score_max,"
		"clear_default_pct,break_reset_s,over_pad_s,end_pad_s,lead_s\n"
		"0.07,0.08,100,1000000,80,1.5,0.5,1.0,2.0\n");
	if (dt_check_shipped(__FILE__, &dt))
		return (1);
	CHECK_U(dt.data.row_good, 0, "row_good");
	CHECK_U(dt.data.row_ok, 1, "row_ok");
	CHECK_U(dt.data.row_bad, 2, "row_bad");
	return (0);
}
