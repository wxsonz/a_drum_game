/* tests/judge/B6_nothing_changes.c: when neither B2 nor B5 applies, every
   byte of t_judge stays but the two queue counts. Whole-struct compare,
   which a .txt test can't do. Cases: WAITING; OVER not ended_now. A hit,
   an autoplay hit and a late clock are there to tempt the code. */
#include "judge_test.h"

static int	idle(t_jt *jt, int phase, const char *what)
{
	t_state	*s;
	t_judge	before;
	t_judge	after;

	s = jt->state;
	memset(&s->judge, 0, sizeof(s->judge));
	s->judge.route_seen = 1;
	s->judge.cursor = 1;
	s->judge.grade[0] = JUDGE_OK;
	s->judge.dt_s[0] = 0.5;
	s->judge.key_color[0] = INPUT_KA;
	s->judge.key_hand[0] = INPUT_RIGHT;
	s->judge.ghost[1] = 4;
	s->judge.roll_hits[1] = 5;
	s->judge.judged_count = 9;
	s->judge.drums_count = 6;
	s->judge.drums_dropped = 3;
	s->run.phase = (uint8_t)phase;
	s->run.ended_now = 0;
	s->run.now_s = 100.0;
	jt_hit(jt, 1.0, INPUT_DON);
	s->autoplay.hits[0].t_s = 1.0;
	s->autoplay.hits[0].color = INPUT_DON;
	s->autoplay.hits_count = 1;
	before = s->judge;
	before.judged_count = 0;
	before.drums_count = 0;
	jt_run(jt);
	after = s->judge;
	if (memcmp(&before, &after, sizeof(t_judge)) != 0)
	{
		printf("FAIL %s: %s: t_judge changed (judged_count %u, drums_count"
			" %u, cursor %u)\n", __FILE__, what, after.judged_count,
			after.drums_count, after.cursor);
		return (1);
	}
	return (0);
}

int	main(void)
{
	t_jt	jt;

	if (!jt_start(&jt, 0.025, 0.075, 0.108))
		return (1);
	if (idle(&jt, RUN_WAITING, "WAITING"))
		return (1);
	if (idle(&jt, RUN_OVER, "OVER, not ended_now"))
		return (1);
	free(jt.state);
	printf("B6_nothing_changes: pass\n");
	return (0);
}
