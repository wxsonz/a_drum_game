/* core/route/route.c: lays the notes in play and gives each hit note its
   hand. See core/route/CONTRACT.md */
#include "route/route.h"
#include "chart/chart_read.h"

#include <assert.h>

/* the branch a group plays: the wanted one when the chart writes it, else
   the nearest written fallback (M: M E N; E: E N; N: N), else the first
   written, else M */
static uint8_t	route_path(const t_chart_group *group, uint8_t want)
{
	uint8_t		fallbacks[3];
	uint32_t	n;
	uint32_t	h;
	uint32_t	f;

	n = 0;
	if (want == CHART_BRANCH_NONE)
		want = CHART_BRANCH_N;
	if (group->has_count == 0)
		return (CHART_BRANCH_M);
	h = 0;
	while (h < group->has_count && h < 3)
	{
		if (group->has[h] == want)
			return (want);
		h++;
	}
	switch (want)
	{
	case CHART_BRANCH_M:
		fallbacks[0] = CHART_BRANCH_M;
		fallbacks[1] = CHART_BRANCH_E;
		fallbacks[2] = CHART_BRANCH_N;
		n = 3;
		break ;
	case CHART_BRANCH_E:
		fallbacks[0] = CHART_BRANCH_E;
		fallbacks[1] = CHART_BRANCH_N;
		n = 2;
		break ;
	case CHART_BRANCH_N:
	case CHART_BRANCH_NONE:
		fallbacks[0] = CHART_BRANCH_N;
		n = 1;
		break ;
	case CHART_BRANCH_COUNT:
		n = 0;
		break ;
	}
	f = 0;
	while (f < n)
	{
		h = 0;
		while (h < group->has_count && h < 3)
		{
			if (group->has[h] == fallbacks[f])
				return (fallbacks[f]);
			h++;
		}
		f++;
	}
	return (group->has[0]);
}

/* the chart time of a course note in the order */
static double	route_note_t(const t_state *state,
				const t_chart_course *course, uint32_t i)
{
	const t_chart_note	*note;

	note = chart_note(&state->chart, course, i);
	return (note->t_s);
}

/* the order is by time; ties keep course order (stable bottom-up merge) */
static void	route_sort_order(t_route *route, uint32_t *tmp,
				const t_state *state, const t_chart_course *course)
{
	uint32_t	width;
	uint32_t	lo;
	uint32_t	mid;
	uint32_t	hi;
	uint32_t	a;
	uint32_t	b;
	uint32_t	k;

	width = 1;
	while (width < route->count)
	{
		lo = 0;
		while (lo < route->count)
		{
			mid = lo + width;
			if (mid > route->count)
				mid = route->count;
			hi = mid + width;
			if (hi > route->count)
				hi = route->count;
			a = lo;
			b = mid;
			k = lo;
			while (k < hi)
			{
				if (a < mid && (b >= hi ||
					route_note_t(state, course,
						route->order[a]) <=
					route_note_t(state, course,
						route->order[b])))
				{
					tmp[k] = route->order[a];
					a++;
				}
				else
				{
					tmp[k] = route->order[b];
					b++;
				}
				k++;
			}
			lo += 2 * width;
		}
		k = 0;
		while (k < route->count)
		{
			route->order[k] = tmp[k];
			k++;
		}
		width *= 2;
	}
}

/* the hand each hit note in the order takes: alternate R L R L in
   stretches; a stretch starts at a free note (the first, the first after
   a roll or balloon in the order strictly between two hits, or the first
   after a break of break_reset_s of real time) */
static void	route_hands(t_route *route, const t_state *state,
				const t_chart_course *course)
{
	const t_chart_note	*note;
	uint32_t			k;
	uint32_t			in_seg;
	uint32_t			segs;
	uint8_t				have_prev;
	uint8_t				have_roll;
	uint8_t				is_free;
	double				prev_t;
	double				roll_t;

	segs = 0;
	in_seg = 0;
	have_prev = 0;
	have_roll = 0;
	prev_t = 0.0;
	roll_t = 0.0;
	k = 0;
	while (k < route->count)
	{
		note = chart_note(&state->chart, course, route->order[k]);
		if (!chart_is_hit(note->kind))
		{
			if (note->has_end && have_prev && note->t_s > prev_t
				&& (!have_roll || note->t_s < roll_t))
			{
				have_roll = 1;
				roll_t = note->t_s;
			}
			k++;
			continue ;
		}
		is_free = have_prev == 0
			|| (have_roll && roll_t < note->t_s)
			|| (note->t_s - prev_t) / state->run.speed
			>= state->data.play->break_reset_s;
		if (is_free)
		{
			in_seg = 0;
			segs++;
		}
		route->free[route->order[k]] = is_free;
		route->hand[route->order[k]] =
			(in_seg % 2 == 0) ? INPUT_RIGHT : INPUT_LEFT;
		route->seg[route->order[k]] = segs - 1;
		in_seg++;
		prev_t = note->t_s;
		have_prev = 1;
		have_roll = 0;
		k++;
	}
}

/* B4: a note is in the run's range: inside the time span when the run has
   one (from_s <= t_s < to_s), else inside the measures (from..to, to 0 =
   to the end) */
static int	route_in_range(const t_state *state, const t_chart_note *note)
{
	if (state->run.to_s > state->run.from_s)
		return (note->t_s >= state->run.from_s - 1e-9
			&& note->t_s < state->run.to_s - 1e-9);
	return (note->measure >= state->run.from
		&& (state->run.to == 0 || note->measure <= state->run.to));
}

void	route_update(t_route *route, const t_state *state, t_arena *scratch)
{
	const t_chart_course	*course;
	const t_chart_note		*note;
	const t_judge_judged	*item;
	uint32_t				*tmp;
	uint32_t				i;
	uint32_t				g;
	uint32_t				keep;

	/* 1. flip the segs of last tick's judged notes played with the
	   other hand; the same hand clears it */
	i = 0;
	while (i < state->judge.judged_count && i < JUDGE_JUDGED_CAP)
	{
		item = &state->judge.judged[i];
		if (item->hand != INPUT_HAND_NONE && item->note < NOTE_CAP)
			route->flip[route->seg[item->note]] =
				(item->hand != route->hand[item->note]);
		i++;
	}
	/* 2. lay only on a start tick, or on a new branch version while
	   the run is not waiting */
	if (state->run.started_now == 0 &&
		(state->run.phase == RUN_WAITING ||
			state->branch.version == route->branch_seen))
		return ;
	if (state->run.course >= state->chart.course_count)
		return ;
	course = chart_course(&state->chart, state->run.course);
	/* 3. the branch each course group plays */
	g = 0;
	while (g < course->group_count && g < GROUP_CAP)
	{
		route->path[g] = route_path(chart_group(&state->chart, course, g),
			state->branch.want[g]);
		g++;
	}
	/* 4. the notes in play: the group -1 notes and the path's branch
	   notes, inside the range (the time span, or the measures), then by
	   time */
	route->count = 0;
	route->hit_count = 0;
	i = 0;
	while (i < course->note_count)
	{
		note = chart_note(&state->chart, course, i);
		keep = note->group < 0 ||
			((uint32_t)note->group < course->group_count &&
				(uint32_t)note->group < GROUP_CAP &&
				note->branch == route->path[note->group]);
		if (keep && route_in_range(state, note) && route->count < NOTE_CAP)
		{
			route->order[route->count] = i;
			route->count++;
			if (chart_is_hit(note->kind))
				route->hit_count++;
		}
		i++;
	}
	assert(route->count <= NOTE_CAP);
	assert(route->hit_count <= route->count);
	/* 5. the order is sorted by time, ties keep course order */
	if (route->count > 1)
	{
		tmp = lib_arena_take(scratch, route->count * sizeof(*tmp),
			sizeof(uint32_t));
		assert(tmp != NULL);
		route_sort_order(route, tmp, state, course);
	}
	/* 6. the hands of the hit notes in the order */
	route_hands(route, state, course);
	/* 7. the lay is done; flip is never cleared */
	route->version++;
	route->branch_seen = state->branch.version;
}
