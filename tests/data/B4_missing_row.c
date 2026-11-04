/* B4: judge.csv without a row good, ok or bad: "judge.csv: no row '<n>'". */
#include "data_test.h"

#define H "name,window_s,gauge,accuracy,points\n"
#define G "good,0.025,1.0,1.0,2\n"
#define O "ok,0.075,0.5,0.5,1\n"
#define B "bad,0.108,-1.0,0.0,0\n"

int	main(void)
{
	if (dt_expect_error(__FILE__, H O B, DT_COURSE, DT_PLAY,
			"judge.csv: no row 'good'"))
		return (1);
	if (dt_expect_error(__FILE__, H G B, DT_COURSE, DT_PLAY,
			"judge.csv: no row 'ok'"))
		return (1);
	if (dt_expect_error(__FILE__, H G O, DT_COURSE, DT_PLAY,
			"judge.csv: no row 'bad'"))
		return (1);
	if (dt_expect_error(__FILE__, H G O "meh,0.2,0,0,0\n", DT_COURSE,
			DT_PLAY, "judge.csv: no row 'bad'"))
		return (1);
	if (dt_expect_error(__FILE__, H, DT_COURSE, DT_PLAY,
			"judge.csv: no row 'good'"))
		return (1);
	return (0);
}
