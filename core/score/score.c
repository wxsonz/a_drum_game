/* core/score/score.c: turns this tick's judgements into the run's numbers:
   counts, combo, gauge, points, slips, per measure, timing and the end.
   See core/score/CONTRACT.md */
#include <assert.h>
#include <math.h>
#include <stdint.h>
#include "chart/chart_read.h"
#include "data/data_read.h"
#include "score/score.h"
#include "state/state.h"

static void	count_grade(t_score *score, uint8_t grade);
static void	count_measure(t_score *score, uint8_t grade, uint32_t m,
				uint8_t slip);
static void	push_mark(t_score *score, double t_s, uint8_t slip);
static void	judge_one(t_score *score, const t_state *state,
				const t_judge_judged *item);
static void	update_points(t_score *score, const t_state *state);
static void	finish_stats(t_score *score, const t_data_play *play);

void	score_update(t_score *score, const t_state *state, t_arena *scratch)
{
	uint32_t	i;

	(void)scratch;
	/* 1. the run's size; this tick's queue starts empty */
	score->total = state->route.hit_count;
	if (score->total == 0)
		score->total = 1;
	score->judged_count = 0;
	/* 2. every judgement, in order */
	i = 0;
	while (i < state->judge.judged_count)
	{
		judge_one(score, state, &state->judge.judged[i]);
		i++;
	}
	/* 3. this tick's roll and balloon hits */
	score->drum += state->judge.drums_count;
	/* 4. the score and the shown gauge, from this tick's counts */
	update_points(score, state);
	score->gauge_shown = floor(score->gauge / 0.1 + 0.5) * 0.1;
	/* 5. the run's end: the final figures */
	if (state->run.ended_now)
	{
		score->final = 1;
		finish_stats(score, state->data.play);
		if (state->run.forfeit)
			score->cleared = 0;
		else if (score->gauge_shown >= state->run.clear_pct)
			score->cleared = 1;
		else
			score->cleared = 0;
	}
	assert(score->gauge >= 0.0 && score->gauge <= 100.0
		&& "score: gauge outside 0..100");
	assert(score->marks_count <= NOTE_CAP && "score: marks past NOTE_CAP");
}

static void	count_grade(t_score *score, uint8_t grade)
{
	switch (grade)
	{
	case JUDGE_GOOD:
		score->good++;
		break;
	case JUDGE_OK:
		score->ok++;
		break;
	case JUDGE_BAD:
		score->bad++;
		break;
	case JUDGE_NONE:
	case JUDGE_GRADE_COUNT:
		break;
	}
}

static void	count_measure(t_score *score, uint8_t grade, uint32_t m,
				uint8_t slip)
{
	switch (grade)
	{
	case JUDGE_GOOD:
		score->m_good[m]++;
		break;
	case JUDGE_OK:
		score->m_ok[m]++;
		break;
	case JUDGE_BAD:
		score->m_bad[m]++;
		break;
	case JUDGE_NONE:
	case JUDGE_GRADE_COUNT:
		break;
	}
	if (slip)
		score->m_slip[m]++;
}

static void	push_mark(t_score *score, double t_s, uint8_t slip)
{
	if (score->marks_count >= NOTE_CAP)
		return;
	score->marks[score->marks_count].t_s = t_s;
	score->marks[score->marks_count].slip = slip;
	score->marks_count++;
}

static void	judge_one(t_score *score, const t_state *state,
				const t_judge_judged *item)
{
	const t_chart_course	*course;
	const t_chart_note		*note;
	const t_data_judge		*row;
	t_score_judged			*out;
	uint32_t				combo_lost;
	uint8_t					slip;

	course = &state->chart.courses[state->run.course];
	note = chart_note(&state->chart, course, item->note);
	/* 1. the grade's count */
	count_grade(score, item->grade);
	/* 2. the combo, and the combo a BAD broke */
	combo_lost = 0;
	if (item->grade == JUDGE_BAD)
	{
		combo_lost = score->combo;
		score->combo = 0;
	}
	else
	{
		score->combo++;
		if (score->combo > score->max_combo)
			score->max_combo = score->combo;
	}
	/* 3. the gauge, clamped after every item */
	row = data_judge(&state->data, item->grade);
	if (row != NULL)
	{
		score->gauge += row->gauge * 100.0 / (double)score->total;
		if (score->gauge < 0.0)
			score->gauge = 0.0;
		else if (score->gauge > 100.0)
			score->gauge = 100.0;
	}
	/* 4. a slip: the same hand twice, not on a free note */
	slip = 0;
	if (state->run.alternate
		&& item->hand != INPUT_HAND_NONE
		&& score->last_hand != INPUT_HAND_NONE
		&& state->route.free[item->note] == 0)
	{
		score->checked++;
		if (item->hand == score->last_hand)
		{
			score->slips++;
			slip = 1;
		}
	}
	score->last_hand = item->hand;
	/* 5. where it went wrong, and the measure's counts */
	if (item->grade == JUDGE_BAD)
		push_mark(score, note->t_s, 0);
	else if (slip)
		push_mark(score, note->t_s, 1);
	count_measure(score, item->grade, note->measure, slip);
	/* 6. the hit's timing: a GOOD or OK press, never a BAD */
	if (item->pressed && item->grade != JUDGE_BAD
		&& score->errs_count < NOTE_CAP)
	{
		score->errs_s[score->errs_count] = item->dt_s;
		score->errs_count++;
	}
	/* 7. the judgement, for the view */
	if (score->judged_count >= JUDGE_JUDGED_CAP)
		return;
	out = &score->judged[score->judged_count];
	out->note = item->note;
	out->grade = item->grade;
	out->pressed = item->pressed;
	out->color = item->color;
	out->hand = item->hand;
	out->slip = slip;
	out->combo = score->combo;
	out->combo_lost = combo_lost;
	out->dt_s = item->dt_s;
	score->judged_count++;
}

static void	update_points(t_score *score, const t_state *state)
{
	const t_data_judge	*good;
	const t_data_judge	*ok;
	const t_data_judge	*bad;
	const t_data_play	*play;
	double				num;
	double				value;

	good = data_judge(&state->data, JUDGE_GOOD);
	ok = data_judge(&state->data, JUDGE_OK);
	bad = data_judge(&state->data, JUDGE_BAD);
	play = state->data.play;
	if (good == NULL || ok == NULL || bad == NULL || play == NULL)
		return;
	num = good->points * (double)score->good
		+ ok->points * (double)score->ok
		+ bad->points * (double)score->bad;
	value = num / (good->points * (double)score->total) * play->score_max;
	value = round(value) + (double)score->drum * play->drum_points;
	score->points = (uint32_t)value;
}

static void	finish_stats(t_score *score, const t_data_play *play)
{
	uint32_t	i;
	int32_t		b;
	double		mean;
	double		sum;
	double		range;
	double		bin;

	/* 1. mean and spread of the hits, 0 with none */
	mean = 0.0;
	if (score->errs_count == 0)
	{
		score->mean_s = 0.0;
		score->sd_s = 0.0;
	}
	else
	{
		i = 0;
		while (i < score->errs_count)
		{
			mean += score->errs_s[i];
			i++;
		}
		mean /= (double)score->errs_count;
		sum = 0.0;
		i = 0;
		while (i < score->errs_count)
		{
			sum += pow(score->errs_s[i] - mean, 2.0);
			i++;
		}
		score->mean_s = mean;
		score->sd_s = sqrt(sum / (double)score->errs_count);
	}
	/* 2. the timing histogram: 40 bins over -range..+range */
	i = 0;
	while (i < SCORE_HIST_BINS)
	{
		score->hist[i] = 0;
		i++;
	}
	if (play == NULL)
		return;
	range = play->hist_range_s;
	i = 0;
	while (i < score->errs_count)
	{
		bin = (score->errs_s[i] + range) / (2.0 * range)
			* (double)SCORE_HIST_BINS;
		i++;
		if (bin < -1.0 || bin >= (double)SCORE_HIST_BINS)
			continue;
		b = (int32_t)bin;
		if (b >= 0)
			score->hist[b]++;
	}
}
