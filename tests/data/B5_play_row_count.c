/* B5: play.csv must have exactly one row after the header. */
#include "data_test.h"

#define ROW "2.0,1.0,0.5,1.5,80,1000000,100,0.08,0.07\n"

int	main(void)
{
	t_dt	dt;

	if (dt_expect_error(__FILE__, DT_JUDGE, DT_COURSE, DT_PLAY_HEAD "\n",
			"play.csv: needs exactly one row"))
		return (1);
	if (dt_expect_error(__FILE__, DT_JUDGE, DT_COURSE, DT_PLAY_HEAD,
			"play.csv: needs exactly one row"))
		return (1);
	if (dt_expect_error(__FILE__, DT_JUDGE, DT_COURSE,
			DT_PLAY_HEAD "\n" ROW ROW, "play.csv: needs exactly one row"))
		return (1);
	if (dt_expect_error(__FILE__, DT_JUDGE, DT_COURSE,
			DT_PLAY_HEAD "\n" ROW "1,1,1,1,1,1,1,1,1\n",
			"play.csv: needs exactly one row"))
		return (1);
	dt_run(&dt, DT_JUDGE, DT_COURSE, DT_PLAY_HEAD "\n" ROW "\n  \n");
	CHECK(dt.ok, "one row and blank lines: data_init returned false");
	CHECK(dt.data.play, "play NULL");
	CHECK_D(dt.data.play->lead_s, 2.0, "lead_s");
	return (0);
}
