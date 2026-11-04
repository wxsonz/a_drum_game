/* tools/test_system.c: runs the system tests of CHECK-9 (B5, B6). Each file
   is one core_init, then cmd, set, run and expect lines in order. */
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "autoplay/autoplay.h"
#include "branch/branch.h"
#include "input/input.h"
#include "judge/judge.h"
#include "lib/lib_arena.h"
#include "route/route.h"
#include "run/run.h"
#include "score/score.h"
#include "state/state.h"
#include "tool_internal.h"
#include "view/view.h"

# define TEST_DATA_DIR "data"
# define TEST_CHART_DEFAULT "tests/charts/basic.tja"

typedef struct s_update
{
	const char	*system;
	void		(*call)(t_state *state, t_arena *scratch);
}	t_update;

typedef struct s_test_file
{
	const char	*path;
	t_state		*state;
	uint32_t	failures;
}	t_test_file;

static void	update_input(t_state *state, t_arena *scratch);
static void	update_run(t_state *state, t_arena *scratch);
static void	update_route(t_state *state, t_arena *scratch);
static void	update_autoplay(t_state *state, t_arena *scratch);
static void	update_judge(t_state *state, t_arena *scratch);
static void	update_branch(t_state *state, t_arena *scratch);
static void	update_score(t_state *state, t_arena *scratch);
static void	update_view(t_state *state, t_arena *scratch);

static const t_update	update_table[] =
{
	{ "input", update_input },
	{ "run", update_run },
	{ "route", update_route },
	{ "autoplay", update_autoplay },
	{ "judge", update_judge },
	{ "branch", update_branch },
	{ "score", update_score },
	{ "view", update_view }
};

static const uint32_t	update_table_count =
	(uint32_t)(sizeof(update_table) / sizeof(update_table[0]));

static bool	test_file(const char *path);
static bool	test_line(t_test_file *test, char *line, uint32_t number);
static bool	test_run(t_state *state, char *name, uint32_t times,
			t_tool_error *err);
static bool	chart_line(const char *path, const char *bytes, char **chart);
static void	report_line(const char *path, uint32_t number,
			const char *what);
static char	*line_next(char **at);
static char	*skip_space(char *at);
static char	*take_word(char **at);
static void	trim_right(char *at);

int	main(int argc, char **argv)
{
	int	i;
	int	failed;

	if (argc < 2)
	{
		fprintf(stderr, "error: usage: tools/test_system FILE...\n");
		return (1);
	}
	failed = 0;
	for (i = 1; i < argc; i++)
	{
		if (!test_file(argv[i]))
			failed++;
	}
	return (failed == 0 ? 0 : 1);
}

static bool	test_file(const char *path)
{
	t_tool_error	err;
	t_tool_state	tool;
	t_tool_setup	setup;
	t_test_file	test;
	char		*bytes;
	char		*chart;
	char		*at;
	char		*line;
	size_t		len;
	uint32_t	number;
	bool		ok;

	chart = NULL;
	if (!tool_read_file(path, &bytes, &len, &err))
	{
		fprintf(stderr, "error: %s\n", err.text);
		return (false);
	}
	(void)len;
	if (!chart_line(path, bytes, &chart))
	{
		free(bytes);
		return (false);
	}
	setup.data_dir = TEST_DATA_DIR;
	setup.chart_path = chart;
	setup.seed = 0;
	if (!tool_state_start(&tool, &setup, &err))
	{
		fprintf(stderr, "error: %s\n", err.text);
		free(chart);
		free(bytes);
		return (false);
	}
	free(chart);
	test.path = path;
	test.state = tool.state;
	test.failures = 0;
	ok = true;
	number = 0;
	at = bytes;
	while ((line = line_next(&at)) != NULL)
	{
		number++;
		trim_right(line);
		if (!test_line(&test, line, number))
			ok = false;
	}
	tool_state_stop(&tool);
	free(bytes);
	if (test.failures != 0)
		ok = false;
	return (ok);
}

static bool	test_line(t_test_file *test, char *line, uint32_t number)
{
	t_tool_error	err;
	t_field_check	check;
	t_cmd		cmd;
	char		*p;
	char		*word;
	char		*name;
	char		*value;
	char		*count_text;
	uint32_t	count;

	p = line;
	if (*skip_space(p) == '\0' || *skip_space(p) == '#')
		return (true);
	word = take_word(&p);
	if (strcmp(word, "chart") == 0)
	{
		if (*skip_space(p) == '\0')
		{
			report_line(test->path, number, "chart needs a path");
			test->failures++;
			return (false);
		}
		return (true);
	}
	if (strcmp(word, "cmd") == 0)
	{
		if (!tool_cmd_parse(skip_space(p), &cmd, &err))
		{
			report_line(test->path, number, err.text);
			test->failures++;
			return (false);
		}
		core_cmd(test->state, &cmd);
		return (true);
	}
	if (strcmp(word, "set") == 0)
	{
		name = take_word(&p);
		if (name[0] == '\0' || !field_set(test->state, name,
				skip_space(p), &err))
		{
			report_line(test->path, number,
				name[0] == '\0' ? "set needs a field" : err.text);
			test->failures++;
			return (false);
		}
		return (true);
	}
	if (strcmp(word, "expect") == 0)
	{
		name = take_word(&p);
		value = skip_space(p);
		if (name[0] == '\0')
		{
			report_line(test->path, number, "expect needs a field");
			test->failures++;
			return (false);
		}
		if (value[0] == '\0')
		{
			report_line(test->path, number, "expect needs a value");
			test->failures++;
			return (false);
		}
		if (!field_expect(test->state, name, value, &check))
		{
			report_line(test->path, number, check.err.text);
			test->failures++;
			return (false);
		}
		if (!check.ok)
		{
			printf("FAIL %s %s: got %s, want %s\n", test->path,
				name, check.got, value);
			test->failures++;
			return (false);
		}
		return (true);
	}
	if (strcmp(word, "run") == 0)
	{
		name = take_word(&p);
		count_text = take_word(&p);
		if (!tool_parse_u32(count_text, &count))
		{
			report_line(test->path, number,
				"run needs <system>_update N");
			test->failures++;
			return (false);
		}
		if (!test_run(test->state, name, count, &err))
		{
			report_line(test->path, number, err.text);
			test->failures++;
			return (false);
		}
		return (true);
	}
	report_line(test->path, number, "unknown line");
	test->failures++;
	return (false);
}

static bool	test_run(t_state *state, char *name, uint32_t times,
			t_tool_error *err)
{
	size_t		len;
	uint32_t	i;
	uint32_t	k;

	len = strlen(name);
	if (len <= 7 || strcmp(name + len - 7, "_update") != 0)
	{
		snprintf(err->text, sizeof(err->text), "unknown update %s", name);
		return (false);
	}
	name[len - 7] = '\0';
	for (i = 0; i < update_table_count; i++)
	{
		if (strcmp(update_table[i].system, name) != 0)
			continue;
		for (k = 0; k < times; k++)
		{
			lib_arena_reset(&state->core.arena_tick);
			update_table[i].call(state, &state->core.arena_tick);
		}
		return (true);
	}
	snprintf(err->text, sizeof(err->text), "no update for %s", name);
	return (false);
}

/* the chart line, else tests/charts/basic.tja (B5) */
static bool	chart_line(const char *path, const char *bytes, char **chart)
{
	char		*copy;
	char		*at;
	char		*line;
	char		*p;
	char		*word;
	const char	*chart_path;
	uint32_t	number;

	copy = tool_text_copy(bytes);
	if (copy == NULL)
	{
		fprintf(stderr, "error: out of memory\n");
		return (false);
	}
	at = copy;
	number = 0;
	while ((line = line_next(&at)) != NULL)
	{
		number++;
		trim_right(line);
		p = line;
		if (*skip_space(p) == '\0' || *skip_space(p) == '#')
			continue;
		word = take_word(&p);
		if (strcmp(word, "chart") != 0)
			continue;
		chart_path = skip_space(p);
		if (*chart_path == '\0')
		{
			report_line(path, number, "chart needs a path");
			free(copy);
			return (false);
		}
		*chart = tool_text_copy(chart_path);
		free(copy);
		if (*chart == NULL)
		{
			fprintf(stderr, "error: out of memory\n");
			return (false);
		}
		return (true);
	}
	free(copy);
	*chart = tool_text_copy(TEST_CHART_DEFAULT);
	if (*chart == NULL)
	{
		fprintf(stderr, "error: out of memory\n");
		return (false);
	}
	return (true);
}

static void	report_line(const char *path, uint32_t number, const char *what)
{
	fprintf(stderr, "%s:%u: %s\n", path, number, what);
}

static void	update_input(t_state *state, t_arena *scratch)
{
	input_update(&state->input, state, scratch);
}

static void	update_run(t_state *state, t_arena *scratch)
{
	run_update(&state->run, state, scratch);
}

static void	update_route(t_state *state, t_arena *scratch)
{
	route_update(&state->route, state, scratch);
}

static void	update_autoplay(t_state *state, t_arena *scratch)
{
	autoplay_update(&state->autoplay, state, scratch);
}

static void	update_judge(t_state *state, t_arena *scratch)
{
	judge_update(&state->judge, state, scratch);
}

static void	update_branch(t_state *state, t_arena *scratch)
{
	branch_update(&state->branch, state, scratch);
}

static void	update_score(t_state *state, t_arena *scratch)
{
	score_update(&state->score, state, scratch);
}

static void	update_view(t_state *state, t_arena *scratch)
{
	view_update(&state->view, state, scratch);
}

/* lines and words */

static char	*line_next(char **at)
{
	char	*line;
	char	*end;

	if (**at == '\0')
		return (NULL);
	line = *at;
	end = strchr(*at, '\n');
	if (end == NULL)
		*at += strlen(*at);
	else
	{
		*end = '\0';
		*at = end + 1;
	}
	return (line);
}

static char	*skip_space(char *at)
{
	while (*at == ' ' || *at == '\t')
		at++;
	return (at);
}

static char	*take_word(char **at)
{
	char	*start;
	char	*p;

	*at = skip_space(*at);
	start = *at;
	p = *at;
	while (*p != '\0' && *p != ' ' && *p != '\t')
		p++;
	if (*p == '\0')
		*at = p;
	else
	{
		*p = '\0';
		*at = p + 1;
	}
	return (start);
}

static void	trim_right(char *at)
{
	size_t	len;

	len = strlen(at);
	while (len > 0 && (at[len - 1] == ' ' || at[len - 1] == '\t'
			|| at[len - 1] == '\r'))
		at[--len] = '\0';
}
