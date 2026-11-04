/* B6: data_judge by grade, data_clear_pct by base name (Hard 70; an
   unknown name gives clear_default_pct, 80 with the shipped files). */
#include "data_test.h"

int	main(void)
{
	t_dt				dt;
	const t_data_judge	*j;

	dt_run(&dt, DT_JUDGE, DT_COURSE, DT_PLAY);
	CHECK(dt.ok, "data_init returned false");
	j = data_judge(&dt.data, JUDGE_GOOD);
	CHECK(j != NULL, "data_judge(GOOD) NULL");
	CHECK_S(j->name, "good", "GOOD name");
	CHECK_D(j->window_s, 0.025, "GOOD window_s");
	CHECK_D(j->points, 2, "GOOD points");
	j = data_judge(&dt.data, JUDGE_OK);
	CHECK(j != NULL, "data_judge(OK) NULL");
	CHECK_S(j->name, "ok", "OK name");
	CHECK_D(j->window_s, 0.075, "OK window_s");
	CHECK_D(j->accuracy, 0.5, "OK accuracy");
	j = data_judge(&dt.data, JUDGE_BAD);
	CHECK(j != NULL, "data_judge(BAD) NULL");
	CHECK_S(j->name, "bad", "BAD name");
	CHECK_D(j->window_s, 0.108, "BAD window_s");
	CHECK_D(j->gauge, -1.0, "BAD gauge");
	CHECK_D(data_clear_pct(&dt.data, "Easy"), 60, "Easy");
	CHECK_D(data_clear_pct(&dt.data, "Normal"), 70, "Normal");
	CHECK_D(data_clear_pct(&dt.data, "Hard"), 70, "Hard");
	CHECK_D(data_clear_pct(&dt.data, "Oni"), 80, "Oni");
	CHECK_D(data_clear_pct(&dt.data, "Edit"), 80, "unknown name Edit");
	CHECK_D(data_clear_pct(&dt.data, ""), 80, "empty name");
	CHECK_D(data_clear_pct(&dt.data, "hard"), 80, "name is case-sensitive");
	CHECK_D(data_clear_pct(&dt.data, "Har"), 80, "prefix is not a match");
	CHECK_D(data_clear_pct(&dt.data, "Hardd"), 80, "longer is not a match");
	return (0);
}
