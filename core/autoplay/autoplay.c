/* core/autoplay/autoplay.c: hits every note on time when autoplay is on.
   See core/autoplay/CONTRACT.md */

#include <stdint.h>
#include "autoplay/autoplay.h"
#include "chart/chart_read.h"

/* Append one hit; a full queue drops it and counts it (B5). */
static void	autoplay_push(t_autoplay *autoplay, double t_s, uint8_t color,
				uint8_t hand)
{
	t_autoplay_hit	*hit;

	/* 1. a full queue drops the hit and counts it */
	if (autoplay->hits_count >= AUTOPLAY_HIT_CAP)
	{
		autoplay->hits_dropped++;
		return;
	}

	/* 2. append it after the hits already queued */
	hit = &autoplay->hits[autoplay->hits_count];
	hit->t_s = t_s;
	hit->color = color;
	hit->hand = hand;
	autoplay->hits_count++;
}

/* B2: mash the first balloon in route order that is on screen. */
static void	autoplay_balloon(t_autoplay *autoplay, const t_state *state)
{
	const t_chart_course	*course;
	const t_chart_note		*note;
	uint32_t				pos;
	uint32_t				found;
	uint8_t					has_found;
	uint32_t				i;

	/* 1. find the first balloon on screen, in route order */
	course = chart_course(&state->chart, state->run.course);
	found = 0;
	has_found = 0;
	for (pos = 0; pos < state->route.count; pos++)
	{
		i = state->route.order[pos];
		note = chart_note(&state->chart, course, i);
		if (note->kind != CHART_BALLOON || !note->has_end)
			continue;
		if (note->t_s > state->run.now_s)
			continue;
		if (state->run.now_s > note->end_s)
			continue;
		found = i;
		has_found = 1;
		break;
	}

	/* 2. no balloon on screen: stop mashing */
	if (!has_found)
	{
		autoplay->mashing = 0;
		return;
	}

	/* 3. one mash a tick, no faster than auto_balloon_s of song */
	if (autoplay->mashing != 0 && autoplay->mash_note == found
		&& (state->run.now_s - autoplay->mash_s) / state->run.speed
		<= state->data.play->auto_balloon_s)
		return;

	/* 4. mash it: a DON with the right hand, at now_s */
	autoplay_push(autoplay, state->run.now_s, INPUT_DON, INPUT_RIGHT);
	autoplay->mash_note = found;
	autoplay->mash_s = state->run.now_s;
	autoplay->mashing = 1;
}

/* B3: queue every ungraded hit note in route order up to now_s. */
static void	autoplay_notes(t_autoplay *autoplay, const t_state *state)
{
	const t_chart_course	*course;
	const t_chart_note		*note;
	uint32_t				pos;
	uint32_t				i;

	/* 1. a re-laid route: walk it from the start */
	if (state->route.version != autoplay->route_seen)
	{
		autoplay->next = 0;
		autoplay->route_seen = state->route.version;
	}

	/* 2. walk from next, pushing the hit notes due by now */
	course = chart_course(&state->chart, state->run.course);
	pos = autoplay->next;
	while (pos < state->route.count)
	{
		i = state->route.order[pos];
		note = chart_note(&state->chart, course, i);
		if (chart_is_hit(note->kind))
		{
			if (note->t_s > state->run.now_s)
				break;
			if (state->judge.grade[i] == JUDGE_NONE)
				autoplay_push(autoplay, note->t_s,
					chart_kind_color(note->kind),
					state->route.hand[i]);
		}
		pos++;
	}

	/* 3. next is where the walk stopped */
	autoplay->next = pos;
}

void	autoplay_update(t_autoplay *autoplay, const t_state *state,
			t_arena *scratch)
{
	(void)scratch;

	/* 1. this tick's queue starts empty */
	autoplay->hits_count = 0;

	/* 2. nothing else unless autoplay is on and the run is playing */
	if (!state->run.autoplay || state->run.phase != RUN_PLAYING)
		return;

	/* 3. balloon hits first, then the note hits (B4) */
	autoplay_balloon(autoplay, state);
	autoplay_notes(autoplay, state);
}
