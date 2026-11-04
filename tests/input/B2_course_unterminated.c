/* B2: a CMD_START course of 16+ bytes with no NUL comes out 0-terminated. */
#include "input/input.h"
#include <stdio.h>
#include <string.h>

int	main(void)
{
	static t_input	input;
	t_cmd			cmd;
	int				i;

	memset(&cmd, 0, sizeof(cmd));
	cmd.type = CMD_START;
	for (i = 0; i < INPUT_COURSE_CAP; i++)
		cmd.course[i] = 'a' + i;
	input_push(&input, &cmd);
	input_update(&input, NULL, NULL);
	if (!input.has_start)
	{
		fprintf(stderr, "B2_course_unterminated: has_start 0\n");
		return (1);
	}
	if (input.start.course[INPUT_COURSE_CAP - 1] != '\0'
		|| strlen(input.start.course) != INPUT_COURSE_CAP - 1
		|| memcmp(input.start.course, cmd.course, INPUT_COURSE_CAP - 1))
	{
		fprintf(stderr, "B2_course_unterminated: course not 0-terminated\n");
		return (1);
	}
	return (0);
}
