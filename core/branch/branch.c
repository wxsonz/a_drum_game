/* core/branch/branch.c: decides which branch each branch group plays.
   See core/branch/CONTRACT.md */
#include "branch/branch.h"
#include "chart/chart_read.h"
#include "data/data_read.h"
#include <assert.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

void	branch_update(t_branch *branch, const t_state *state, t_arena *scratch)
{
	const t_chart_course	*course;
	const t_data_judge		*dj_bad;
	double					bad_window;

	(void)scratch;
	/* 1. empty decisions queue and check run phase */
	assert(branch != NULL && "branch != NULL");
	assert(state != NULL && "state != NULL");
	assert(branch->next <= GROUP_CAP && "branch.next <= GROUP_CAP");
	branch->decisions_count = 0;
	if (state->run.phase != RUN_PLAYING &&
		(!state->run.ended_now || state->run.forfeit))
	{
		return ;
	}

	/* 2. resolve active course and bad window */
	course = chart_course(&state->chart, state->run.course);
	if (course == NULL)
	{
		return ;
	}
	dj_bad = data_judge(&state->data, JUDGE_BAD);
	bad_window = (dj_bad != NULL) ? dj_bad->window_s : 0.0;

	/* 3. decide groups whose time has come */
	while (branch->next < course->group_count)
	{
		const t_chart_group	*group;
		uint32_t			g;
		double				v;
		uint32_t			i;
		uint8_t				b;
		uint8_t				old_b;

		g = branch->next;
		group = chart_group(&state->chart, course, g);
		if (group == NULL)
		{
			break ;
		}
		if (state->run.now_s < group->decide_s + bad_window)
		{
			break ;
		}
		v = 0.0;
		if (group->by_rolls)
		{
			i = 0;
			while (i < state->route.count)
			{
				uint32_t			note_idx;
				const t_chart_note	*note;

				note_idx = state->route.order[i];
				note = chart_note(&state->chart, course, note_idx);
				if (note != NULL && note->has_end != 0 &&
					note->t_s >= group->section_s &&
					note->t_s < group->decide_s)
				{
					v += (double)state->judge.roll_hits[note_idx];
				}
				i++;
			}
		}
		else
		{
			double		acc_sum;
			uint32_t	hit_count;

			acc_sum = 0.0;
			hit_count = 0;
			i = 0;
			while (i < state->route.count)
			{
				uint32_t			note_idx;
				const t_chart_note	*note;

				note_idx = state->route.order[i];
				note = chart_note(&state->chart, course, note_idx);
				if (note != NULL && chart_is_hit(note->kind) &&
					note->t_s >= group->section_s &&
					note->t_s < group->decide_s)
				{
					uint8_t				grade;
					const t_data_judge	*dj;

					hit_count++;
					grade = state->judge.grade[note_idx];
					if (grade != JUDGE_NONE)
					{
						dj = data_judge(&state->data, grade);
						if (dj != NULL)
						{
							acc_sum += dj->accuracy;
						}
					}
				}
				i++;
			}
			if (hit_count > 0)
			{
				v = (acc_sum / (double)hit_count) * 100.0;
			}
		}
		if (v >= group->y)
		{
			b = CHART_BRANCH_M;
		}
		else if (v >= group->x)
		{
			b = CHART_BRANCH_E;
		}
		else
		{
			b = CHART_BRANCH_N;
		}
		assert(branch->decisions_count < GROUP_CAP &&
			"branch.decisions overflow");
		branch->decisions[branch->decisions_count].group = g;
		branch->decisions[branch->decisions_count].want = b;
		branch->decisions[branch->decisions_count].value = v;
		branch->decisions_count++;
		old_b = branch->want[g];
		if (old_b == CHART_BRANCH_NONE)
		{
			old_b = CHART_BRANCH_N;
		}
		if (b != old_b)
		{
			branch->want[g] = b;
			branch->version++;
		}
		branch->next++;
		assert(branch->next <= GROUP_CAP && "branch.next <= GROUP_CAP");
	}
}
