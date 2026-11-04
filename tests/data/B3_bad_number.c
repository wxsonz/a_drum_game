/* B3: a cell that is not a valid number (lib_num_is_float) stops init
   with "<file>:<line>:" + " bad number '<cell>' in <column>". */
#include "data_test.h"

int	main(void)
{
	if (dt_expect_error(__FILE__,
			"name,window_s,gauge,accuracy,points\n"
			"good,0.025,1.0,1.0,2\nok,x,0.5,0.5,1\nbad,0.108,-1.0,0.0,0\n",
			DT_COURSE, DT_PLAY, "judge.csv:3: bad number 'x' in window_s"))
		return (1);
	if (dt_expect_error(__FILE__,
			"name,window_s,gauge,accuracy,points\n"
			"good,0.025,1.0,1.0,2\nok,0.075,0.5,0.5,1\nbad,0.108,-1.0,0.0,1.2.3\n",
			DT_COURSE, DT_PLAY, "judge.csv:4: bad number '1.2.3' in points"))
		return (1);
	if (dt_expect_error(__FILE__,
			"name,window_s,gauge,accuracy,points\n"
			"good,0.025,,1.0,2\nok,0.075,0.5,0.5,1\nbad,0.108,-1.0,0.0,0\n",
			DT_COURSE, DT_PLAY, "judge.csv:2: bad number '' in gauge"))
		return (1);
	if (dt_expect_error(__FILE__, DT_JUDGE,
			"name,clear_pct\nEasy,60\nNormal,7o\nHard,70\n", DT_PLAY,
			"course.csv:3: bad number '7o' in clear_pct"))
		return (1);
	if (dt_expect_error(__FILE__, DT_JUDGE, DT_COURSE,
			DT_PLAY_HEAD "\n2.0,1.0,0.5,1.5,80,1000000,100,0.08,inf\n",
			"play.csv:2: bad number 'inf' in auto_balloon_s"))
		return (1);
	if (dt_expect_error(__FILE__, DT_JUDGE, DT_COURSE,
			DT_PLAY_HEAD "\r\n0x10,1.0,0.5,1.5,80,1000000,100,0.08,0.07\r\n",
			"play.csv:2: bad number '0x10' in lead_s"))
		return (1);
	return (0);
}
