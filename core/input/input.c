/* core/input/input.c: turns inbox commands into tick intents.
   See core/input/CONTRACT.md */
#include "input/input.h"
#include <assert.h>
#include <string.h>

void	input_push(t_input *input, const t_cmd *cmd)
{
	/* 1. assert invariant */
	assert(input->cmds_count <= INPUT_CMD_CAP && "cmds_count cap");

	/* 2. push command to queue or count as dropped */
	if (input->cmds_count < INPUT_CMD_CAP)
	{
		input->cmds[input->cmds_count] = *cmd;
		input->cmds_count++;
	}
	else
	{
		input->cmds_dropped++;
	}

	/* 3. assert invariant */
	assert(input->cmds_count <= INPUT_CMD_CAP && "cmds_count cap");
}

void	input_update(t_input *input, const t_state *state, t_arena *scratch)
{
	(void)state;
	(void)scratch;

	/* 1. assert invariants before tick */
	assert(input->cmds_count <= INPUT_CMD_CAP && "cmds_count cap");
	assert(input->hits_count <= INPUT_HIT_CAP && "hits_count cap");

	/* 2. clear per-tick fields */
	input->hits_count = 0;
	input->has_start = 0;
	input->stop = 0;
	input->has_now = 0;

	/* 3. process inbox commands in order and empty queue */
	uint32_t		count;
	uint32_t		i;

	count = input->cmds_count;
	input->cmds_count = 0;
	for (i = 0; i < count; i++)
	{
		const t_cmd	*cmd;

		cmd = &input->cmds[i];
		if (cmd->type == CMD_START)
		{
			if (!input->has_start)
			{
				memset(&input->start, 0, sizeof(input->start));
				strncpy(input->start.course, cmd->course,
					sizeof(input->start.course) - 1);
				input->start.course[sizeof(input->start.course) - 1] = '\0';
				input->start.from = cmd->from;
				input->start.to = cmd->to;
				input->start.speed = cmd->speed;
				input->start.offset_ms = cmd->offset_ms;
				input->start.extra_lead_s = cmd->extra_lead_s;
				input->start.from_s = cmd->from_s;
				input->start.to_s = cmd->to_s;
				input->start.alternate = cmd->alternate;
				input->start.autoplay = cmd->autoplay;
				input->has_start = 1;
			}
		}
		else if (cmd->type == CMD_TIME)
		{
			input->now_audio_s = cmd->audio_s;
			input->has_now = 1;
		}
		else if (cmd->type == CMD_STOP)
		{
			input->stop = 1;
		}
		else if (cmd->type == CMD_HIT)
		{
			if (!input->stop && (cmd->color == INPUT_DON
					|| cmd->color == INPUT_KA))
			{
				if (input->hits_count < INPUT_HIT_CAP)
				{
					input->hits[input->hits_count].audio_s = cmd->audio_s;
					input->hits[input->hits_count].color = cmd->color;
					input->hits[input->hits_count].hand = cmd->hand;
					input->hits_count++;
				}
				else
				{
					input->hits_dropped++;
				}
			}
		}
	}
	memset(input->cmds, 0, sizeof(input->cmds));

	/* 4. assert invariants after tick */
	assert(input->cmds_count <= INPUT_CMD_CAP && "cmds_count cap");
	assert(input->hits_count <= INPUT_HIT_CAP && "hits_count cap");
}
