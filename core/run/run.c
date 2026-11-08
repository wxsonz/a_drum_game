/* core/run/run.c: starts the run, keeps its song time, and ends it.
   See core/run/CONTRACT.md */
#include "run/run_internal.h"
#include "chart/chart_read.h"
#include "data/data_read.h"
#include <assert.h>
#include <string.h>

/* B2: the course to play: the last one whose name equals start.course,
   with Ura finding the course named Edit; 0 when none matches. */
static uint32_t	run_course(const t_state *state)
{
	const t_chart_course	*course;
	uint32_t				found;
	uint32_t				i;

	found = 0;
	i = 0;
	while (i < state->chart.course_count)
	{
		course = chart_course(&state->chart, i);
		if (strcmp(course->name, state->input.start.course) == 0
			|| (strcmp(state->input.start.course, "Ura") == 0
				&& strcmp(course->name, "Edit") == 0))
			found = i;
		i++;
	}
	return (found);
}

/* B3: the first measure of the course with m >= from; the course's
   first measure when none matches. NULL when the course has none. */
static const t_chart_measure	*run_start_measure(const t_state *state,
	const t_chart_course *course, uint32_t from)
{
	const t_chart_measure	*measure;
	uint32_t				i;

	if (course->measure_count == 0)
		return (NULL);
	i = 0;
	while (i < course->measure_count)
	{
		measure = chart_measure(&state->chart, course, i);
		if (measure->m >= from)
			return (measure);
		i++;
	}
	return (chart_measure(&state->chart, course, 0));
}

/* B3: the run's end: the course's end plus end_pad_s, or, when to > 0,
   the t of the first measure with m > to (when there is one). */
static double	run_end_s(const t_state *state, const t_chart_course *course,
	uint32_t to)
{
	const t_chart_measure	*measure;
	uint32_t				i;

	if (to > 0)
	{
		i = 0;
		while (i < course->measure_count)
		{
			measure = chart_measure(&state->chart, course, i);
			if (measure->m > to)
				return (measure->t_s);
			i++;
		}
	}
	return (course->end_s + state->data.play->end_pad_s);
}

/* B3: the clear line: the course.csv row of the base name, or of the
   name when the base is empty. */
static double	run_clear_pct(const t_state *state,
	const t_chart_course *course)
{
	if (course->base[0] != '\0')
		return (data_clear_pct(&state->data, course->base));
	return (data_clear_pct(&state->data, course->name));
}

/* B2 + B3: copy the start's options, find the course and the span, and
   start the run. has_now on this tick is ignored: now_s is start_s. */
void	run_start(const t_state *state, t_run *run)
{
	const t_input_start		*start;
	const t_chart_course	*course;
	const t_chart_measure	*measure;
	double					t;

	start = &state->input.start;
	run->course = run_course(state);
	course = chart_course(&state->chart, run->course);
	run->from = start->from;
	if (run->from < 1)
		run->from = 1;
	run->to = start->to;
	run->from_s = 0.0;
	run->to_s = 0.0;
	if (start->to_s > start->from_s)
	{
		run->from_s = start->from_s;
		run->to_s = start->to_s;
	}
	run->speed = start->speed;
	run->alternate = start->alternate;
	run->autoplay = start->autoplay;
	run->offset_s = (double)start->offset_ms / 1000.0;
	measure = run_start_measure(state, course, run->from);
	t = 0.0;
	if (measure)
		t = measure->t_s;
	if (run->to_s > run->from_s)
		t = run->from_s;
	run->start_s = t - (state->data.play->lead_s + start->extra_lead_s);
	run->end_s = run_end_s(state, course, run->to);
	if (run->to_s > run->from_s)
		run->end_s = run->to_s;
	run->start_audio_s = run->start_s - state->chart.offset_s;
	run->now_s = run->start_s;
	run->clear_pct = run_clear_pct(state, course);
	run->phase = RUN_PLAYING;
	run->started_now = 1;
	run->forfeit = 0;
}

/* B4: in PLAYING, on later ticks with has_now, the song time follows
   the audio time. */
void	run_track(const t_state *state, t_run *run)
{
	if (run->phase != RUN_PLAYING || !state->input.has_now)
		return ;
	run->now_s = state->input.now_audio_s + state->chart.offset_s;
}

/* B5: in PLAYING (the start tick included) the run ends: a stop
   forfeits, otherwise it ends past end_s + over_pad_s. */
void	run_end(const t_state *state, t_run *run)
{
	if (run->phase != RUN_PLAYING)
		return ;
	if (state->input.stop)
	{
		run->phase = RUN_OVER;
		run->forfeit = 1;
		run->ended_now = 1;
		return ;
	}
	if (run->now_s > run->end_s + state->data.play->over_pad_s)
	{
		run->phase = RUN_OVER;
		run->ended_now = 1;
	}
}

void	run_update(t_run *run, const t_state *state, t_arena *scratch)
{
	(void)scratch;
	/* 1. B1: every tick starts with the flags clear */
	run->started_now = 0;
	run->ended_now = 0;
	/* 2. B2 + B3: a start in WAITING starts the run, then B5 checks
	   the end on the start tick too */
	if (run->phase == RUN_WAITING && state->input.has_start)
	{
		run_start(state, run);
		run_end(state, run);
	}
	/* 3. B4 then B5: on later PLAYING ticks the song time follows the
	   audio time, then the end is checked. has_start here is ignored. */
	else if (run->phase == RUN_PLAYING)
	{
		run_track(state, run);
		run_end(state, run);
	}
	/* 4. B6: in OVER nothing changes but B1 */
	assert(run->course < state->chart.course_count
		&& "run: course out of range");
	assert(run->phase < RUN_PHASE_COUNT && "run: phase out of range");
}
