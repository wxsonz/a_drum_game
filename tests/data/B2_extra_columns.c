/* B2: extra columns are ignored (first, between, last; even non-numeric). */
#include "data_test.h"

int	main(void)
{
	t_dt	dt;

	dt_run(&dt,
		"note,name,window_s,extra,gauge,accuracy,points,more\n"
		"a,good,0.025,x,1.0,1.0,2,y\nb,ok,0.075,x,0.5,0.5,1,y\n"
		"c,bad,0.108,x,-1.0,0.0,0,y\n",
		"name,clear_pct,color\nEasy,60,green\nNormal,70,blue\n"
		"Hard,70,red\nOni,80,pink\n",
		"id,lead_s,end_pad_s,over_pad_s,break_reset_s,clear_default_pct,"
		"score_max,drum_points,hist_range_s,auto_balloon_s,comment\n"
		"p,2.0,1.0,0.5,1.5,80,1000000,100,0.08,0.07,hello\n");
	return (dt_check_shipped(__FILE__, &dt));
}
