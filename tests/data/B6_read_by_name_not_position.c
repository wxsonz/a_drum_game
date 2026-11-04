/* B6: data_judge finds the row by grade whatever the file order, and
   data_clear_pct falls back to this file's clear_default_pct. */
#include "data_test.h"

int	main(void)
{
	t_dt				dt;
	const t_data_judge	*j;

	dt_run(&dt,
		"name,window_s,gauge,accuracy,points\n"
		"bad,0.108,-1.0,0.0,0\nextra,0.2,0,0,0\nok,0.075,0.5,0.5,1\n"
		"good,0.025,1.0,1.0,2\n",
		"name,clear_pct\nOni,90\n",
		"lead_s,end_pad_s,over_pad_s,break_reset_s,clear_default_pct,"
		"score_max,drum_points,hist_range_s,auto_balloon_s\n"
		"2,1,0.5,1.5,55,1000000,100,0.08,0.07\n");
	CHECK(dt.ok, "data_init returned false");
	j = data_judge(&dt.data, JUDGE_GOOD);
	CHECK(j != NULL, "data_judge(GOOD) NULL");
	CHECK_S(j->name, "good", "GOOD name");
	CHECK_D(j->window_s, 0.025, "GOOD window_s");
	j = data_judge(&dt.data, JUDGE_OK);
	CHECK(j != NULL, "data_judge(OK) NULL");
	CHECK_S(j->name, "ok", "OK name");
	j = data_judge(&dt.data, JUDGE_BAD);
	CHECK(j != NULL, "data_judge(BAD) NULL");
	CHECK_S(j->name, "bad", "BAD name");
	CHECK_D(data_clear_pct(&dt.data, "Oni"), 90, "Oni");
	CHECK_D(data_clear_pct(&dt.data, "Hard"), 55, "Hard falls back");
	return (0);
}
