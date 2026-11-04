/* B5: more rows than DATA_COURSE_CAP / DATA_JUDGE_CAP:
   "<file>:<line>: too many rows" (the line of the first row over).
   Exactly the cap is fine. */
#include "data_test.h"

static void	course_rows(char *out, size_t cap, int n)
{
	size_t	len;
	int		i;

	len = (size_t)snprintf(out, cap, "name,clear_pct\n");
	i = 0;
	while (i < n)
	{
		len += (size_t)snprintf(out + len, cap - len, "c%d,%d\n", i, 50 + i);
		i++;
	}
}

/* good, ok, bad, then extra rows up to n rows */
static void	judge_rows(char *out, size_t cap, int n)
{
	size_t	len;
	int		i;

	len = (size_t)snprintf(out, cap, "name,window_s,gauge,accuracy,points\n"
			"good,0.025,1.0,1.0,2\nok,0.075,0.5,0.5,1\nbad,0.108,-1.0,0.0,0\n");
	i = 3;
	while (i < n)
	{
		len += (size_t)snprintf(out + len, cap - len, "x%d,0.2,0,0,0\n", i);
		i++;
	}
}

int	main(void)
{
	t_dt	dt;
	char	text[1024];

	CHECK(DATA_COURSE_CAP == 16 && DATA_JUDGE_CAP == 8, "caps changed");
	course_rows(text, sizeof(text), DATA_COURSE_CAP + 1);
	if (dt_expect_error(__FILE__, DT_JUDGE, text, DT_PLAY,
			"course.csv:18: too many rows"))
		return (1);
	judge_rows(text, sizeof(text), DATA_JUDGE_CAP + 1);
	if (dt_expect_error(__FILE__, text, DT_COURSE, DT_PLAY,
			"judge.csv:10: too many rows"))
		return (1);
	course_rows(text, sizeof(text), DATA_COURSE_CAP);
	dt_run(&dt, DT_JUDGE, text, DT_PLAY);
	CHECK(dt.ok, "16 course rows: data_init returned false");
	CHECK(dt.data.course, "course NULL");
	CHECK_U(dt.data.course_count, 16, "course_count");
	CHECK_S(dt.data.course[15].name, "c15", "course[15].name");
	CHECK_D(dt.data.course[15].clear_pct, 65, "course[15].clear_pct");
	judge_rows(text, sizeof(text), DATA_JUDGE_CAP);
	dt_run(&dt, text, DT_COURSE, DT_PLAY);
	CHECK(dt.ok, "8 judge rows: data_init returned false");
	CHECK(dt.data.judge, "judge NULL");
	CHECK_U(dt.data.judge_count, 8, "judge_count");
	CHECK_S(dt.data.judge[7].name, "x7", "judge[7].name");
	return (0);
}
