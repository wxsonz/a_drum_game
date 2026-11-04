/* tests/judge/B4_windows_from_data.c: B4 and B5 take the windows from
   data.judge, found by row (row_good, row_ok, row_bad), not from 0.025,
   0.075, 0.108 and not by row position. Here good 0.05, ok 0.1, bad 0.2,
   rows in the order bad, good, ok. */
#include "judge_test.h"

/* back to note 0 unjudged, cursor 0, no ghosts */
static void	jt_reset(t_jt *jt)
{
	t_state	*s;

	s = jt->state;
	s->judge.grade[0] = JUDGE_NONE;
	s->judge.ghost[0] = 0;
	s->judge.cursor = 0;
}

int	main(void)
{
	t_jt	jt;
	t_state	*s;

	if (!jt_start(&jt, 0.05, 0.1, 0.2))
		return (1);
	s = jt.state;
	jt_hit(&jt, 0.04, INPUT_DON);
	jt_run(&jt);
	CHECK_U(s->judge.judged_count, 1, "0.04 judged count");
	CHECK_U(s->judge.judged[0].grade, JUDGE_GOOD, "0.04 is GOOD (window 0.05)");
	jt_reset(&jt);
	jt_hit(&jt, 0.06, INPUT_DON);
	jt_run(&jt);
	CHECK_U(s->judge.judged[0].grade, JUDGE_OK, "0.06 is OK (good 0.05)");
	jt_reset(&jt);
	jt_hit(&jt, 0.09, INPUT_DON);
	jt_run(&jt);
	CHECK_U(s->judge.judged[0].grade, JUDGE_OK, "0.09 is OK (ok 0.1)");
	jt_reset(&jt);
	jt_hit(&jt, 0.11, INPUT_DON);
	jt_run(&jt);
	CHECK_U(s->judge.judged[0].grade, JUDGE_BAD, "0.11 is BAD (ok 0.1)");
	jt_reset(&jt);
	jt_hit(&jt, -0.15, INPUT_DON);
	jt_run(&jt);
	CHECK_U(s->judge.judged_count, 1, "-0.15 is no ghost (bad 0.2): judged");
	CHECK_U(s->judge.judged[0].grade, JUDGE_BAD, "-0.15 is BAD");
	CHECK_U(s->judge.ghost[0], 0, "-0.15 no ghost");
	jt_reset(&jt);
	jt_hit(&jt, -0.25, INPUT_DON);
	jt_run(&jt);
	CHECK_U(s->judge.judged_count, 0, "-0.25 is a ghost: nothing judged");
	CHECK_U(s->judge.ghost[0], 1, "-0.25 ghost count");
	jt_reset(&jt);
	s->input.hits_count = 0;
	s->run.now_s = 0.15;
	jt_run(&jt);
	CHECK_U(s->judge.judged_count, 0, "now 0.15: not a miss (bad 0.2)");
	s->run.now_s = 0.21;
	jt_run(&jt);
	CHECK_U(s->judge.judged_count, 1, "now 0.21: a miss");
	CHECK_U(s->judge.judged[0].note, 0, "the miss is note 0");
	free(s);
	printf("B4_windows_from_data: pass\n");
	return (0);
}
