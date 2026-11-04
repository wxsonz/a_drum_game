/* B2: CRLF line endings, a blank line, and a last line with no newline. */
#include "data_test.h"

int	main(void)
{
	t_dt	dt;

	dt_run(&dt,
		"name,window_s,gauge,accuracy,points\r\n"
		"good,0.025,1.0,1.0,2\r\nok,0.075,0.5,0.5,1\r\n\r\n"
		"bad,0.108,-1.0,0.0,0\r\n",
		"name,clear_pct\r\nEasy,60\r\nNormal,70\r\nHard,70\r\nOni,80",
		DT_PLAY_HEAD "\r\n2.0,1.0,0.5,1.5,80,1000000,100,0.08,0.07\r\n");
	return (dt_check_shipped(__FILE__, &dt));
}
