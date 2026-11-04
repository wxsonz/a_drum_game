/* tests/judge/judge_test.h: a hand-made t_state for the judge C tests (a
   .txt test can't change data.judge). Header only: each test is one
   program. Two dons, at 0 s and 1 s, one course, a route of both. */
#ifndef JUDGE_TEST_H
# define JUDGE_TEST_H
# include <stdio.h>
# include <stdlib.h>
# include <string.h>
# include "state/state.h"
# include "judge/judge.h"
# include "lib/lib_arena.h"

# define CHECK(cond, what) \
	do { if (!(cond)) { printf("FAIL %s: %s\n", __FILE__, what); \
		return (1); } } while (0)
# define CHECK_U(got, want, what) \
	do { unsigned long g_ = (got); unsigned long w_ = (want); if (g_ != w_) { \
		printf("FAIL %s: %s: got %lu, want %lu\n", __FILE__, what, \
			g_, w_); return (1); } } while (0)

typedef struct s_jt
{
	t_state			*state;
	t_chart_course	course;
	t_chart_note	notes[2];
	t_data_judge	rows[3];
	unsigned char	scratch_mem[256];
	t_arena			scratch;
}	t_jt;

/* rows in the order bad, good, ok, with windows a, b, c = good, ok, bad */
static int	jt_start(t_jt *jt, double good, double ok, double bad)
{
	t_state	*s;

	jt->state = calloc(1, sizeof(t_state));
	if (jt->state == NULL)
		return (0);
	s = jt->state;
	memset(jt->notes, 0, sizeof(jt->notes));
	jt->notes[0].kind = CHART_DON;
	jt->notes[1].kind = CHART_DON;
	jt->notes[1].t_s = 1.0;
	memset(&jt->course, 0, sizeof(jt->course));
	jt->course.note_count = 2;
	memset(jt->rows, 0, sizeof(jt->rows));
	snprintf(jt->rows[0].name, DATA_NAME_CAP, "bad");
	jt->rows[0].window_s = bad;
	snprintf(jt->rows[1].name, DATA_NAME_CAP, "good");
	jt->rows[1].window_s = good;
	snprintf(jt->rows[2].name, DATA_NAME_CAP, "ok");
	jt->rows[2].window_s = ok;
	s->data.judge = jt->rows;
	s->data.judge_count = 3;
	s->data.row_bad = 0;
	s->data.row_good = 1;
	s->data.row_ok = 2;
	s->chart.courses = &jt->course;
	s->chart.course_count = 1;
	s->chart.notes = jt->notes;
	s->chart.note_count = 2;
	s->run.phase = RUN_PLAYING;
	s->run.speed = 1.0;
	s->route.order[1] = 1;
	s->route.count = 2;
	s->route.version = 1;
	s->judge.route_seen = 1;
	lib_arena_init(&jt->scratch, jt->scratch_mem, sizeof(jt->scratch_mem));
	return (1);
}

static void	jt_hit(t_jt *jt, double audio_s, int color)
{
	jt->state->input.hits[0].audio_s = audio_s;
	jt->state->input.hits[0].color = (uint8_t)color;
	jt->state->input.hits_count = 1;
}

static void	jt_run(t_jt *jt)
{
	judge_update(&jt->state->judge, jt->state, &jt->scratch);
}

#endif
