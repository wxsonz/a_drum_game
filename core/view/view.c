/* core/view/view.c: builds everything the engine reads: the run's numbers,
   the notes and bars near now, this tick's events, and the record.
   See core/view/CONTRACT.md */
#include <assert.h>
#include <stdint.h>
#include <string.h>
#include "view/view.h"
#include "chart/chart_read.h"
#include "route/route_read.h"
#include "state/state.h"

static void		view_run_fields(t_view *view, const t_state *state);
static void		view_score_numbers(t_view *view, const t_state *state);
static void		view_course_text(t_view *view,
				const t_chart_course *course);
static void		view_measure(t_view *view, const t_state *state,
				const t_chart_course *course);
static void		view_branch_now(t_view *view, const t_state *state,
				const t_chart_course *course);
static void		view_notes(t_view *view, const t_state *state,
				const t_chart_course *course);
static void		view_bars(t_view *view, const t_state *state,
				const t_chart_course *course);
static t_view_event	*view_event_add(t_view *view, uint8_t type);
static void		view_events(t_view *view, const t_state *state,
				const t_chart_course *course);
static void		view_marks(t_view *view, const t_state *state);
static void		view_density(t_view *view, const t_state *state,
				const t_chart_course *course);
static void		view_result(t_view *view, const t_state *state,
				const t_chart_course *course);

/* 1. the run's numbers, every tick */
static void	view_run_fields(t_view *view, const t_state *state)
{
	view->phase = state->run.phase;
	view->forfeit = state->run.forfeit;
	view->alternate = state->run.alternate;
	view->autoplay = state->run.autoplay;
	view->from = state->run.from;
	view->to = state->run.to;
	view->speed = state->run.speed;
	view->now_s = state->run.now_s;
	view->start_audio_s = state->run.start_audio_s;
	view->chart_offset_s = state->chart.offset_s;
}

/* 2. the score's numbers, every tick */
static void	view_score_numbers(t_view *view, const t_state *state)
{
	view->good = state->score.good;
	view->ok = state->score.ok;
	view->bad = state->score.bad;
	view->combo = state->score.combo;
	view->max_combo = state->score.max_combo;
	view->points = state->score.points;
	view->gauge = state->score.gauge;
	view->gauge_shown = state->score.gauge_shown;
	view->slips = state->score.slips;
	view->drum = state->score.drum;
	view->total = state->score.total;
	view->clear_pct = state->run.clear_pct;
}

/* 3. the course's name and level, while the run is not WAITING */
static void	view_course_text(t_view *view, const t_chart_course *course)
{
	memcpy(view->course_name, course->name, VIEW_TEXT_CAP);
	memcpy(view->course_level, course->level, VIEW_TEXT_CAP);
}

/* 4. the current measure: the last one to have started */
static void	view_measure(t_view *view, const t_state *state,
			const t_chart_course *course)
{
	const t_chart_measure	*measure;
	const t_chart_measure	*current;
	uint32_t		i;

	measure = NULL;
	current = NULL;
	i = 0;
	while (i < course->measure_count)
	{
		measure = chart_measure(&state->chart, course, i);
		if (measure->t_s <= state->run.now_s)
			current = measure;
		i++;
	}
	if (current == NULL)
	{
		view->has_measure = 0;
		view->gogo = 0;
		view->measure_t_s = 0.0;
		view->measure_bpm = 0.0;
		return;
	}
	view->has_measure = 1;
	view->gogo = current->gogo;
	view->measure_t_s = current->t_s;
	view->measure_bpm = current->bpm;
}

/* 5. the branch being played: the first group that holds now */
static void	view_branch_now(t_view *view, const t_state *state,
			const t_chart_course *course)
{
	const t_chart_group	*group;
	uint8_t			want;
	uint32_t		i;

	view->branch_now = CHART_BRANCH_NONE;
	i = 0;
	while (i < course->group_count)
	{
		group = chart_group(&state->chart, course, i);
		if (group->t_s <= state->run.now_s
			&& state->run.now_s < group->end_s)
		{
			want = state->branch.want[i];
			if (want == CHART_BRANCH_NONE)
				want = CHART_BRANCH_N;
			view->branch_now = want;
			return;
		}
		i++;
	}
}

/* 6. the route's notes in the window: 12 s ahead, 3 s behind
   (an ended roll or balloon stays while its end is 1 s behind) */
static void	view_notes(t_view *view, const t_state *state,
			const t_chart_course *course)
{
	const t_chart_note	*note;
	t_view_note		*out;
	uint32_t		pos;
	uint32_t		id;
	double			now;

	now = state->run.now_s;
	pos = 0;
	while (pos < state->route.count)
	{
		id = state->route.order[pos];
		pos++;
		if (id >= course->note_count)
			continue;
		note = chart_note(&state->chart, course, id);
		if (note->t_s > now + 12.0)
			continue;
		if (note->t_s < now - 3.0
			&& !(note->has_end && note->end_s >= now - 1.0))
			continue;
		if (view->notes_count >= VIEW_NOTE_CAP)
		{
			view->notes_dropped++;
			continue;
		}
		out = &view->notes[view->notes_count];
		out->t_s = note->t_s;
		out->end_s = note->end_s;
		out->bpm = note->bpm;
		out->scroll = note->scroll;
		out->id = id;
		out->roll_hits = state->judge.roll_hits[id];
		out->count = note->count;
		out->kind = note->kind;
		out->has_end = note->has_end;
		out->grade = state->judge.grade[id];
		out->free = state->route.free[id];
		out->hand = INPUT_HAND_NONE;
		if (chart_is_hit(note->kind))
			out->hand = route_hand_shown(&state->route, id);
		view->notes_count++;
	}
}

/* 7. the course's barlines in the window: 12 s ahead, 3 s behind */
static void	view_bars(t_view *view, const t_state *state,
			const t_chart_course *course)
{
	const t_chart_measure	*measure;
	t_view_bar		*out;
	uint32_t		i;
	double			now;

	now = state->run.now_s;
	i = 0;
	while (i < course->measure_count)
	{
		measure = chart_measure(&state->chart, course, i);
		i++;
		if (measure->t_s < now - 3.0 || measure->t_s > now + 12.0)
			continue;
		if (view->bars_count >= VIEW_BAR_CAP)
		{
			view->bars_dropped++;
			continue;
		}
		out = &view->bars[view->bars_count];
		out->t_s = measure->t_s;
		out->bpm = measure->bpm;
		out->scroll = measure->scroll;
		view->bars_count++;
	}
}

/* a zeroed event of this type, or NULL (and counted) when the queue is
   full */
static t_view_event	*view_event_add(t_view *view, uint8_t type)
{
	t_view_event	*event;

	if (view->events_count >= VIEW_EVENT_CAP)
	{
		view->events_dropped++;
		return (NULL);
	}
	event = &view->events[view->events_count];
	memset(event, 0, sizeof *event);
	event->type = type;
	view->events_count++;
	return (event);
}

/* 8. this tick's events: JUDGE, DRUM, BRANCH, then OVER */
static void	view_events(t_view *view, const t_state *state,
			const t_chart_course *course)
{
	const t_score_judged	*judged;
	const t_judge_drum	*drum;
	const t_branch_decision	*decision;
	const t_chart_note	*note;
	const t_chart_group	*group;
	t_view_event		*event;
	uint32_t		i;

	view->events_count = 0;
	i = 0;
	while (i < state->score.judged_count)
	{
		judged = &state->score.judged[i];
		i++;
		event = view_event_add(view, VIEW_EV_JUDGE);
		if (event == NULL)
			continue;
		event->grade = judged->grade;
		event->pressed = judged->pressed;
		event->color = judged->color;
		event->hand = judged->hand;
		event->slip = judged->slip;
		event->note = judged->note;
		event->combo = judged->combo;
		event->combo_lost = judged->combo_lost;
		event->dt_s = judged->dt_s;
		if (course != NULL && judged->note < course->note_count)
		{
			note = chart_note(&state->chart, course, judged->note);
			event->kind = note->kind;
			event->t_s = note->t_s;
		}
	}
	i = 0;
	while (i < state->judge.drums_count)
	{
		drum = &state->judge.drums[i];
		i++;
		event = view_event_add(view, VIEW_EV_DRUM);
		if (event == NULL)
			continue;
		event->note = drum->note;
		event->hits = drum->hits;
		event->popped = drum->popped;
		if (course != NULL && drum->note < course->note_count)
		{
			note = chart_note(&state->chart, course, drum->note);
			event->kind = note->kind;
			event->t_s = note->t_s;
		}
	}
	i = 0;
	while (i < state->branch.decisions_count)
	{
		decision = &state->branch.decisions[i];
		i++;
		event = view_event_add(view, VIEW_EV_BRANCH);
		if (event == NULL)
			continue;
		event->group = decision->group;
		event->branch = decision->want;
		event->value = decision->value;
		if (course != NULL && decision->group < course->group_count)
		{
			group = chart_group(&state->chart, course,
					decision->group);
			event->by_rolls = group->by_rolls;
			event->x = group->x;
			event->y = group->y;
			event->t_s = group->decide_s;
		}
	}
	if (!state->run.ended_now)
		return;
	event = view_event_add(view, VIEW_EV_OVER);
	if (event == NULL)
		return;
	event->forfeit = state->run.forfeit;
}

/* 9. the song bar's marks: append the ones the view does not have yet */
static void	view_marks(t_view *view, const t_state *state)
{
	uint32_t	count;

	count = state->score.marks_count;
	if (count > NOTE_CAP)
		count = NOTE_CAP;
	while (view->marks_count < count)
	{
		view->marks[view->marks_count] =
			state->score.marks[view->marks_count];
		view->marks_count++;
	}
}

/* 10. the song bar's density, once, on the tick the run starts */
static void	view_density(t_view *view, const t_state *state,
			const t_chart_course *course)
{
	const t_chart_note	*note;
	const t_chart_measure	*measure;
	uint32_t		counts[VIEW_DENSITY_BINS];
	uint32_t		low;
	uint32_t		high;
	uint32_t		pos;
	uint32_t		id;
	uint32_t		i;
	int32_t			bin;
	double			t0;
	double			t1;
	double			binlen;

	memset(counts, 0, sizeof counts);
	t0 = 0.0;
	i = 0;
	while (i < course->measure_count)
	{
		measure = chart_measure(&state->chart, course, i);
		i++;
		if (measure->m >= state->run.from)
		{
			t0 = measure->t_s;
			break;
		}
	}
	if (state->run.to_s > state->run.from_s)
		t0 = state->run.from_s;
	t1 = state->run.end_s;
	if (t1 < t0 + 1.0)
		t1 = t0 + 1.0;
	view->span0_s = t0;
	view->span1_s = t1;
	pos = 0;
	while (pos < state->route.count)
	{
		id = state->route.order[pos];
		pos++;
		if (id >= course->note_count)
			continue;
		note = chart_note(&state->chart, course, id);
		if (!chart_is_hit(note->kind))
			continue;
		bin = (int32_t)((note->t_s - t0) / (t1 - t0)
				* VIEW_DENSITY_BINS);
		if (bin < 0 || bin >= VIEW_DENSITY_BINS)
			continue;
		counts[bin]++;
	}
	binlen = (t1 - t0) / VIEW_DENSITY_BINS;
	i = 0;
	while (i < VIEW_DENSITY_BINS)
	{
		low = i;
		if (i > 0)
			low = i - 1;
		high = i;
		if (i + 1 < VIEW_DENSITY_BINS)
			high = i + 1;
		view->density[i] = (counts[low] + counts[i] * 2.0
				+ counts[high]) / 4.0 / binlen;
		i++;
	}
}

/* 11. the run's record, once, on the tick the run ends */
static void	view_result(t_view *view, const t_state *state,
			const t_chart_course *course)
{
	const t_chart_measure	*measure;
	const t_chart_note	*note;
	t_view_result		*result;
	t_view_row		*row;
	uint32_t		pos;
	uint32_t		id;
	uint32_t		i;

	result = &view->result;
	result->good = state->score.good;
	result->ok = state->score.ok;
	result->bad = state->score.bad;
	result->total = state->score.total;
	result->points = state->score.points;
	result->gauge_shown = state->score.gauge_shown;
	result->max_combo = state->score.max_combo;
	result->drum = state->score.drum;
	result->slips = state->score.slips;
	result->checked = state->score.checked;
	result->hits = state->score.errs_count;
	result->mean_s = state->score.mean_s;
	result->sd_s = state->score.sd_s;
	i = 0;
	while (i < SCORE_HIST_BINS)
	{
		result->hist[i] = state->score.hist[i];
		i++;
	}
	result->cleared = state->score.cleared;
	result->forfeit = state->run.forfeit;
	result->clear_pct = state->run.clear_pct;
	result->partial = 0;
	if (state->run.from > 1 || state->run.to > 0
		|| state->run.to_s > state->run.from_s || state->run.speed != 1.0)
		result->partial = 1;
	result->m_total = 0;
	if (course->measure_count > 0)
	{
		measure = chart_measure(&state->chart, course,
				course->measure_count - 1);
		result->m_total = measure->m;
	}
	i = 1;
	while (i <= result->m_total && i < MEASURE_CAP)
	{
		result->m_good[i] = state->score.m_good[i];
		result->m_ok[i] = state->score.m_ok[i];
		result->m_bad[i] = state->score.m_bad[i];
		result->m_slip[i] = state->score.m_slip[i];
		i++;
	}
	result->group_count = course->group_count;
	i = 0;
	while (i < course->group_count && i < GROUP_CAP)
	{
		result->route[i] = state->branch.want[i];
		if (result->route[i] == CHART_BRANCH_NONE)
			result->route[i] = CHART_BRANCH_N;
		i++;
	}
	result->row_count = 0;
	pos = 0;
	while (pos < state->route.count)
	{
		id = state->route.order[pos];
		pos++;
		if (id >= course->note_count)
			continue;
		if (state->judge.grade[id] == JUDGE_NONE)
			continue;
		note = chart_note(&state->chart, course, id);
		if (!chart_is_hit(note->kind))
			continue;
		if (result->row_count >= NOTE_CAP)
			continue;
		row = &result->rows[result->row_count];
		row->t_s = note->t_s;
		row->dt_s = state->judge.dt_s[id];
		row->bpm = note->bpm;
		row->measure = note->measure;
		row->ghost = state->judge.ghost[id];
		row->kind = note->kind;
		row->free = state->route.free[id];
		row->pressed = 0;
		if (state->judge.key_color[id] != INPUT_COLOR_NONE)
			row->pressed = 1;
		row->color = state->judge.key_color[id];
		row->hand = state->judge.key_hand[id];
		row->grade = state->judge.grade[id];
		result->row_count++;
	}
	view->has_result = 1;
}

void	view_update(t_view *view, const t_state *state, t_arena *scratch)
{
	const t_chart_course	*course;
	int32_t			playing;

	(void)scratch;
	assert(view != NULL && "view_update: view is NULL");
	assert(state != NULL && "view_update: state is NULL");
	course = chart_course(&state->chart, state->run.course);
	assert(course != NULL && "view_update: run.course is no course");
	playing = (state->run.phase != RUN_WAITING);
	/* 1. the lists this tick rebuilds */
	view->notes_count = 0;
	view->notes_dropped = 0;
	view->bars_count = 0;
	view->bars_dropped = 0;
	/* 2. the run's and the score's numbers, WAITING or not */
	view_run_fields(view, state);
	view_score_numbers(view, state);
	/* 3. what the lane shows, while the run is not WAITING */
	if (playing)
	{
		view_course_text(view, course);
		view_measure(view, state, course);
		view_branch_now(view, state, course);
		view_notes(view, state, course);
		view_bars(view, state, course);
	}
	/* 4. this tick's events */
	view_events(view, state, course);
	/* 5. the song bar's marks */
	view_marks(view, state);
	/* 6. the song bar's density, on the tick the run starts */
	if (state->run.started_now)
		view_density(view, state, course);
	/* 7. the run's record, on the tick the run ends */
	if (state->run.ended_now && !view->has_result)
		view_result(view, state, course);
}
