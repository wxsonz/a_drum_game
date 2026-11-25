/* core/judge/judge.c: grades each hit note and counts the hits on rolls and
   balloons. See core/judge/CONTRACT.md */
#include <assert.h>
#include <math.h>
#include <stdbool.h>
#include <stdint.h>
#include "chart/chart_read.h"
#include "data/data_read.h"
#include "judge/judge.h"

/* the windows of data.judge: good, ok and bad, in seconds real */
typedef struct s_judge_win
{
	double	good;
	double	ok;
	double	bad;
}	t_judge_win;

/* one press: when it happened in chart time, and which key made it */
typedef struct s_judge_key
{
	double	t_s;
	uint8_t	color;
	uint8_t	hand;
}	t_judge_key;

/* one judgement on its way into this tick's queue */
typedef struct s_judge_press
{
	uint32_t	note;
	double		dt_s;
	uint8_t		grade;
	uint8_t		pressed;
	uint8_t		color;
	uint8_t		hand;
}	t_judge_press;

static t_judge_win			judge_windows(const t_state *state);
static const t_chart_note	*judge_note(const t_state *state, uint32_t pos);
static uint32_t				judge_advance(const t_state *state, uint32_t pos);
static bool					judge_push(t_judge *judge,
								const t_judge_press *press);
static bool					judge_drum(t_judge *judge, uint32_t note,
								uint32_t hits, uint8_t popped);
static bool					judge_roll(t_judge *judge, const t_state *state,
								double t, uint8_t color);
static uint32_t				judge_pass_on(const t_judge *judge,
								const t_state *state, const t_judge_key *key,
								const t_judge_win *win);
static void					judge_key(t_judge *judge, const t_state *state,
								const t_judge_key *key,
								const t_judge_win *win);
static void					judge_hits(t_judge *judge, const t_state *state,
								const t_judge_win *win);
static bool					judge_miss(t_judge *judge, const t_state *state);
static void					judge_misses(t_judge *judge, const t_state *state,
								const t_judge_win *win);

void	judge_update(t_judge *judge, const t_state *state, t_arena *scratch)
{
	t_judge_win	win;

	(void)scratch;
	/* 1. empty this tick's queues */
	judge->judged_count = 0;
	judge->drums_count = 0;
	/* 2. a relaid route: the cursor goes back to its first unjudged note */
	if (judge->route_seen != state->route.version)
	{
		judge->cursor = judge_advance(state, 0);
		judge->route_seen = state->route.version;
	}
	win = judge_windows(state);
	/* 3. this tick's hits, before the misses they made late */
	if (state->run.phase == RUN_PLAYING || state->run.ended_now)
		judge_hits(judge, state, &win);
	/* 4. the notes the clock has gone past */
	if (state->run.phase == RUN_PLAYING
		|| (state->run.ended_now && !state->run.forfeit))
		judge_misses(judge, state, &win);
	/* 5. what must always hold */
	assert(judge->judged_count <= JUDGE_JUDGED_CAP);
	assert(judge->cursor <= state->route.count);
}

/* data.judge is in file order; row_good and friends say which row is which */
static t_judge_win	judge_windows(const t_state *state)
{
	t_judge_win			win;
	const t_data_judge	*row;

	win.good = 0.0;
	win.ok = 0.0;
	win.bad = 0.0;
	row = data_judge(&state->data, JUDGE_GOOD);
	if (row != NULL)
		win.good = row->window_s;
	row = data_judge(&state->data, JUDGE_OK);
	if (row != NULL)
		win.ok = row->window_s;
	row = data_judge(&state->data, JUDGE_BAD);
	if (row != NULL)
		win.bad = row->window_s;
	return (win);
}

/* the chart note at position pos of route.order, NULL when there is none */
static const t_chart_note	*judge_note(const t_state *state, uint32_t pos)
{
	const t_chart_course	*course;
	uint32_t				index;

	if (pos >= state->route.count || state->chart.courses == NULL)
		return (NULL);
	if (state->run.course >= state->chart.course_count)
		return (NULL);
	course = chart_course(&state->chart, state->run.course);
	index = state->route.order[pos];
	if (index >= course->note_count)
		return (NULL);
	return (chart_note(&state->chart, course, index));
}

/* the first position from pos on that holds an unjudged hit note; stops at
   the end of the route, or where there is no note to read */
static uint32_t	judge_advance(const t_state *state, uint32_t pos)
{
	const t_chart_note	*note;

	while (pos < state->route.count)
	{
		note = judge_note(state, pos);
		if (note == NULL)
			break ;
		if (chart_is_hit(note->kind)
			&& state->judge.grade[state->route.order[pos]] == JUDGE_NONE)
			break ;
		pos += 1;
	}
	return (pos);
}

/* false when the queue is full: the item is dropped, uncounted */
static bool	judge_push(t_judge *judge, const t_judge_press *press)
{
	t_judge_judged	*item;

	if (judge->judged_count >= JUDGE_JUDGED_CAP)
		return (false);
	item = &judge->judged[judge->judged_count];
	item->note = press->note;
	item->grade = press->grade;
	item->pressed = press->pressed;
	item->color = press->color;
	item->hand = press->hand;
	item->dt_s = press->dt_s;
	judge->judged_count += 1;
	return (true);
}

/* false when the queue is full: the item is dropped and counted */
static bool	judge_drum(t_judge *judge, uint32_t note, uint32_t hits,
	uint8_t popped)
{
	t_judge_drum	*drum;

	if (judge->drums_count >= JUDGE_DRUM_CAP)
	{
		judge->drums_dropped += 1;
		return (false);
	}
	drum = &judge->drums[judge->drums_count];
	drum->note = note;
	drum->hits = hits;
	drum->popped = popped;
	judge->drums_count += 1;
	return (true);
}

/* 1 when a roll or balloon in play holds t: the first one takes the hit,
   counting it unless it is a balloon that is popped or was hit with KA */
static bool	judge_roll(t_judge *judge, const t_state *state, double t,
	uint8_t color)
{
	const t_chart_note	*note;
	uint32_t			pos;
	uint32_t			index;
	uint32_t			hits;
	uint8_t				popped;

	pos = 0;
	while (pos < state->route.count)
	{
		note = judge_note(state, pos);
		index = state->route.order[pos];
		pos += 1;
		if (note == NULL || !note->has_end)
			continue ;
		if (t < note->t_s || t > note->end_s)
			continue ;
		if (note->kind == CHART_BALLOON
			&& (color != INPUT_DON
				|| judge->roll_hits[index] >= note->count))
			return (true);
		hits = judge->roll_hits[index] + 1;
		judge->roll_hits[index] = hits;
		popped = 0;
		if (note->kind == CHART_BALLOON && hits >= note->count)
			popped = 1;
		judge_drum(judge, index, hits, popped);
		return (true);
	}
	return (false);
}

/* the route position after the cursor's that takes this press instead: the
   cursor's note is past its OK window, and the next hit note has the key's
   colour and holds the press in its OK window. The cursor itself when there
   is none */
static uint32_t	judge_pass_on(const t_judge *judge, const t_state *state,
	const t_judge_key *key, const t_judge_win *win)
{
	const t_chart_note	*note;
	uint32_t			next;

	note = judge_note(state, judge->cursor);
	if ((key->t_s - note->t_s) / state->run.speed <= win->ok)
		return (judge->cursor);
	next = judge_advance(state, judge->cursor + 1);
	note = judge_note(state, next);
	if (note == NULL || !chart_is_hit(note->kind)
		|| key->color != chart_kind_color(note->kind))
		return (judge->cursor);
	if (fabs((key->t_s - note->t_s) / state->run.speed) > win->ok)
		return (judge->cursor);
	return (next);
}

/* one press: a roll hit, a ghost, or a graded hit note */
static void	judge_key(t_judge *judge, const t_state *state,
	const t_judge_key *key, const t_judge_win *win)
{
	t_judge_press		press;
	const t_chart_note	*note;
	uint32_t			pos;
	double				dt;

	/* 1. a hit inside a roll or balloon ends there */
	if (judge_roll(judge, state, key->t_s, key->color))
		return ;
	/* 2. no hit note at the cursor: the press is ignored */
	pos = judge->cursor;
	note = judge_note(state, pos);
	if (note == NULL || !chart_is_hit(note->kind))
		return ;
	/* 3. too late for this note, in time for the next: this one is missed */
	if (judge_pass_on(judge, state, key, win) != pos
		&& judge_miss(judge, state))
	{
		pos = judge->cursor;
		note = judge_note(state, pos);
	}
	press.note = state->route.order[pos];
	dt = (key->t_s - note->t_s) / state->run.speed;
	/* 4. too early for any grade: a ghost on that note, nothing else */
	if (dt < -win->bad)
	{
		judge->ghost[press.note] += 1;
		return ;
	}
	/* 5. grade it and take the note */
	if (key->color != chart_kind_color(note->kind))
		press.grade = JUDGE_BAD;
	else if (fabs(dt) <= win->good)
		press.grade = JUDGE_GOOD;
	else if (fabs(dt) <= win->ok)
		press.grade = JUDGE_OK;
	else
		press.grade = JUDGE_BAD;
	press.pressed = 1;
	press.color = key->color;
	press.hand = key->hand;
	press.dt_s = dt;
	judge->grade[press.note] = press.grade;
	judge->dt_s[press.note] = dt;
	judge->key_color[press.note] = key->color;
	judge->key_hand[press.note] = key->hand;
	judge_push(judge, &press);
	judge->cursor = judge_advance(state, pos + 1);
}

/* the player's keys first, in order, then autoplay's */
static void	judge_hits(t_judge *judge, const t_state *state,
	const t_judge_win *win)
{
	t_judge_key	key;
	uint32_t	i;

	/* 1. input.hits: audio time to chart time */
	for (i = 0; i < state->input.hits_count; i += 1)
	{
		key.t_s = state->input.hits[i].audio_s + state->chart.offset_s
			- state->run.offset_s * state->run.speed;
		key.color = state->input.hits[i].color;
		key.hand = state->input.hits[i].hand;
		judge_key(judge, state, &key, win);
	}
	/* 2. autoplay.hits: chart time already, no offset applied */
	for (i = 0; i < state->autoplay.hits_count; i += 1)
	{
		key.t_s = state->autoplay.hits[i].t_s;
		key.color = state->autoplay.hits[i].color;
		key.hand = state->autoplay.hits[i].hand;
		judge_key(judge, state, &key, win);
	}
}

/* the cursor's note is missed: BAD with no press, and the cursor moves on.
   false when the queue is full: nothing changes */
static bool	judge_miss(t_judge *judge, const t_state *state)
{
	t_judge_press	press;

	if (judge->judged_count >= JUDGE_JUDGED_CAP)
		return (false);
	press.note = state->route.order[judge->cursor];
	press.grade = JUDGE_BAD;
	press.pressed = 0;
	press.color = INPUT_COLOR_NONE;
	press.hand = INPUT_HAND_NONE;
	press.dt_s = 0.0;
	judge->grade[press.note] = JUDGE_BAD;
	judge_push(judge, &press);
	judge->cursor = judge_advance(state, judge->cursor + 1);
	return (true);
}

/* every note the clock has gone past by more than the bad window; a full
   queue stops it, and the rest wait for the next tick */
static void	judge_misses(t_judge *judge, const t_state *state,
	const t_judge_win *win)
{
	const t_chart_note	*note;

	while (judge->cursor < state->route.count)
	{
		note = judge_note(state, judge->cursor);
		if (note == NULL || !chart_is_hit(note->kind))
			break ;
		if ((state->run.now_s - note->t_s) / state->run.speed <= win->bad)
			break ;
		if (!judge_miss(judge, state))
			break ;
	}
}
