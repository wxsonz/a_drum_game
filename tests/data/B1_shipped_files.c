/* B1: the three shipped files parse; every field holds the file's value,
   rows in file order. */
#include "data_test.h"

int	main(void)
{
	t_dt	dt;

	dt_run(&dt, DT_JUDGE, DT_COURSE, DT_PLAY);
	if (dt_check_shipped(__FILE__, &dt))
		return (1);
	CHECK_U(dt.data.row_good, 0, "row_good");
	CHECK_U(dt.data.row_ok, 1, "row_ok");
	CHECK_U(dt.data.row_bad, 2, "row_bad");
	CHECK(dt.err.text[0] == '\0' || dt.ok, "err");
	return (0);
}
