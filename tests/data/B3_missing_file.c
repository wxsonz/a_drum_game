/* B3: each missing file stops init with "<file>: missing". */
#include "data_test.h"

int	main(void)
{
	if (dt_expect_error(__FILE__, NULL, DT_COURSE, DT_PLAY,
			"judge.csv: missing"))
		return (1);
	if (dt_expect_error(__FILE__, DT_JUDGE, NULL, DT_PLAY,
			"course.csv: missing"))
		return (1);
	if (dt_expect_error(__FILE__, DT_JUDGE, DT_COURSE, NULL,
			"play.csv: missing"))
		return (1);
	return (0);
}
