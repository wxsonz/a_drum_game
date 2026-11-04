/* tools/run.c: a headless run of the core, with dumps (CHECK-1, B1-B4).
   Text in, text out. */
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "state/state.h"
#include "tool_internal.h"

# define RUN_USAGE \
	"usage: tools/run --data DIR [--chart FILE] [--seed N] --ticks N " \
	"[--replay FILE] [--dump-at T]... [--dump-every N] " \
	"[--dump-fields PREFIX...]"

typedef struct s_replay_cmd
{
	uint64_t	tick;
	t_cmd		cmd;
}	t_replay_cmd;

typedef struct s_replay
{
	bool		has_seed;
	uint64_t	seed;
	char		*chart;
	const char	*path;
	t_replay_cmd	*cmds;
	uint32_t	count;
	uint32_t	cap;
}	t_replay;

typedef struct s_args
{
	const char	*data;
	const char	*chart;
	const char	*replay;
	bool		has_seed;
	uint64_t	seed;
	bool		has_ticks;
	uint64_t	ticks;
	uint32_t	dump_every;
	uint64_t	*dump_at;
	uint32_t	dump_at_count;
	uint32_t	dump_at_cap;
	const char	**prefixes;
	uint32_t	prefix_count;
	uint32_t	prefix_cap;
}	t_args;

static int	fail(const t_tool_error *err);
static bool	usage(t_tool_error *err);
static bool	args_parse(t_args *args, int argc, char **argv,
			t_tool_error *err);
static bool	args_add_dump(t_args *args, uint64_t tick, t_tool_error *err);
static bool	args_add_prefix(t_args *args, const char *prefix,
			t_tool_error *err);
static bool	replay_read(t_replay *rep, const char *path, t_tool_error *err);
static bool	replay_bad(t_tool_error *err, const char *path,
			uint32_t line_no, const char *reason);

static bool	replay_add(t_replay *rep, uint64_t tick, const char *text,
			uint32_t line_no, t_tool_error *err);
static void	replay_sort(t_replay *rep);
static char	*replay_chart_path(const char *replay, const char *chart);
static bool	dump_wanted(const t_args *args, uint64_t tick);
static char	*skip_space(char *at);
static char	*take_word(char **at);
static void	trim_right(char *at);

int	main(int argc, char **argv)
{
	t_args		args;
	t_tool_error	err;
	t_replay	rep;
	t_tool_state	state;
	t_tool_setup	setup;
	char		*chart;
	uint64_t	seed;
	uint64_t	tick;
	uint32_t	at;

	memset(&args, 0, sizeof(args));
	memset(&rep, 0, sizeof(rep));
	memset(&state, 0, sizeof(state));
	err.text[0] = '\0';
	if (!args_parse(&args, argc, argv, &err))
		return (fail(&err));
	if (args.data == NULL || !args.has_ticks)
	{
		usage(&err);
		return (fail(&err));
	}
	if (args.replay != NULL && !replay_read(&rep, args.replay, &err))
		return (fail(&err));
	chart = NULL;
	if (args.chart != NULL)
		chart = tool_text_copy(args.chart);
	else if (rep.chart != NULL)
		chart = replay_chart_path(args.replay, rep.chart);
	else
	{
		snprintf(err.text, sizeof(err.text),
			"no chart: pass --chart or a chart line in the replay");
		return (fail(&err));
	}
	if (chart == NULL)
	{
		snprintf(err.text, sizeof(err.text), "out of memory");
		return (fail(&err));
	}
	if (rep.has_seed)
		seed = rep.seed;
	else if (args.has_seed)
		seed = args.seed;
	else
		seed = 0;
	setup.data_dir = args.data;
	setup.chart_path = chart;
	setup.seed = seed;
	if (!tool_state_start(&state, &setup, &err))
	{
		free(chart);
		return (fail(&err));
	}
	free(chart);
	at = 0;
	for (tick = 0; ; tick++)
	{
		if (dump_wanted(&args, tick))
			field_dump(state.state, stdout, args.prefixes,
				args.prefix_count);
		if (tick == args.ticks)
			break;
		while (at < rep.count && rep.cmds[at].tick <= tick)
		{
			core_cmd(state.state, &rep.cmds[at].cmd);
			at++;
		}
		core_tick(state.state);
	}
	tool_state_stop(&state);
	free(rep.cmds);
	free(rep.chart);
	free(args.dump_at);
	free(args.prefixes);
	return (0);
}

static int	fail(const t_tool_error *err)
{
	fprintf(stderr, "error: %s\n", err->text);
	return (1);
}

static bool	usage(t_tool_error *err)
{
	snprintf(err->text, sizeof(err->text), "%s", RUN_USAGE);
	return (false);
}

/* 1. the command line */

static bool	args_parse(t_args *args, int argc, char **argv,
			t_tool_error *err)
{
	uint64_t	tick;
	uint32_t	every;
	int		i;

	for (i = 1; i < argc; i++)
	{
		if (strcmp(argv[i], "--data") == 0)
		{
			if (i + 1 >= argc)
				return (usage(err));
			args->data = argv[++i];
		}
		else if (strcmp(argv[i], "--chart") == 0)
		{
			if (i + 1 >= argc)
				return (usage(err));
			args->chart = argv[++i];
		}
		else if (strcmp(argv[i], "--replay") == 0)
		{
			if (i + 1 >= argc)
				return (usage(err));
			args->replay = argv[++i];
		}
		else if (strcmp(argv[i], "--seed") == 0)
		{
			if (i + 1 >= argc || !tool_parse_u64(argv[i + 1],
						&args->seed))
				return (usage(err));
			args->has_seed = true;
			i++;
		}
		else if (strcmp(argv[i], "--ticks") == 0)
		{
			if (i + 1 >= argc || !tool_parse_u64(argv[i + 1],
						&args->ticks))
				return (usage(err));
			args->has_ticks = true;
			i++;
		}
		else if (strcmp(argv[i], "--dump-at") == 0)
		{
			if (i + 1 >= argc || !tool_parse_u64(argv[i + 1], &tick))
				return (usage(err));
			if (!args_add_dump(args, tick, err))
				return (false);
			i++;
		}
		else if (strcmp(argv[i], "--dump-every") == 0)
		{
			if (i + 1 >= argc || !tool_parse_u32(argv[i + 1], &every))
				return (usage(err));
			args->dump_every = every;
			i++;
		}
		else if (strcmp(argv[i], "--dump-fields") == 0)
		{
			while (i + 1 < argc && argv[i + 1][0] != '-')
			{
				if (!args_add_prefix(args, argv[i + 1], err))
					return (false);
				i++;
			}
		}
		else
			return (usage(err));
	}
	return (true);
}

static bool	args_add_dump(t_args *args, uint64_t tick, t_tool_error *err)
{
	uint64_t	*list;
	uint32_t	cap;

	if (args->dump_at_count == args->dump_at_cap)
	{
		cap = args->dump_at_cap == 0 ? 8 : args->dump_at_cap * 2;
		list = realloc(args->dump_at, (size_t)cap * sizeof(*list));
		if (list == NULL)
		{
			tool_error_set(err, "out of memory");
			return (false);
		}
		args->dump_at = list;
		args->dump_at_cap = cap;
	}
	args->dump_at[args->dump_at_count++] = tick;
	return (true);
}

static bool	args_add_prefix(t_args *args, const char *prefix,
			t_tool_error *err)
{
	const char	**list;
	uint32_t	cap;

	if (args->prefix_count == args->prefix_cap)
	{
		cap = args->prefix_cap == 0 ? 8 : args->prefix_cap * 2;
		list = realloc(args->prefixes, (size_t)cap * sizeof(*list));
		if (list == NULL)
		{
			tool_error_set(err, "out of memory");
			return (false);
		}
		args->prefixes = list;
		args->prefix_cap = cap;
	}
	args->prefixes[args->prefix_count++] = prefix;
	return (true);
}

/* 2. the replay file (B2) */

static bool	replay_read(t_replay *rep, const char *path, t_tool_error *err)
{
	char		*bytes;
	size_t		len;
	char		*at;
	char		*line;
	char		*end;
	char		*p;
	char		*word;
	uint64_t	tick;
	uint32_t	line_no;

	if (!tool_read_file(path, &bytes, &len, err))
		return (false);
	(void)len;
	rep->path = path;
	at = bytes;
	line_no = 0;
	while (*at != '\0')
	{
		line_no++;
		line = at;
		end = strchr(at, '\n');
		if (end == NULL)
			at += strlen(at);
		else
		{
			*end = '\0';
			at = end + 1;
		}
		trim_right(line);
		p = line;
		if (*skip_space(p) == '\0' || *skip_space(p) == '#')
			continue;
		word = take_word(&p);
		if (strcmp(word, "build") == 0)
			continue;
		if (strcmp(word, "seed") == 0)
		{
			if (*skip_space(p) == '\0'
				|| !tool_parse_u64(skip_space(p), &rep->seed))
			{
				replay_bad(err, path, line_no, "bad seed");
				free(bytes);
				return (false);
			}
			rep->has_seed = true;
			continue;
		}
		if (strcmp(word, "chart") == 0)
		{
			if (*skip_space(p) == '\0')
			{
				replay_bad(err, path, line_no, "chart needs a path");
				free(bytes);
				return (false);
			}
			free(rep->chart);
			rep->chart = tool_text_copy(skip_space(p));
			if (rep->chart == NULL)
			{
				tool_error_set(err, "out of memory");
				free(bytes);
				return (false);
			}
			continue;
		}
		if (!tool_parse_u64(word, &tick))
		{
			replay_bad(err, path, line_no, "bad tick");
			free(bytes);
			return (false);
		}
		if (!replay_add(rep, tick, skip_space(p), line_no, err))
		{
			free(bytes);
			return (false);
		}
	}
	free(bytes);
	replay_sort(rep);
	return (true);
}

static bool	replay_bad(t_tool_error *err, const char *path,
			uint32_t line_no, const char *reason)
{
	snprintf(err->text, sizeof(err->text), "%.128s:%u: %.96s", path,
		line_no, reason);
	return (false);
}

static bool	replay_add(t_replay *rep, uint64_t tick, const char *text,
			uint32_t line_no, t_tool_error *err)
{
	t_replay_cmd	*cmds;
	t_tool_error	why;
	uint32_t	cap;

	if (rep->count == rep->cap)
	{
		cap = rep->cap == 0 ? 16 : rep->cap * 2;
		cmds = realloc(rep->cmds, (size_t)cap * sizeof(*cmds));
		if (cmds == NULL)
		{
			tool_error_set(err, "out of memory");
			return (false);
		}
		rep->cmds = cmds;
		rep->cap = cap;
	}
	if (!tool_cmd_parse(text, &rep->cmds[rep->count].cmd, &why))
		return (replay_bad(err, rep->path, line_no, why.text));
	rep->cmds[rep->count].tick = tick;
	rep->count++;
	return (true);
}

static void	replay_sort(t_replay *rep)
{
	t_replay_cmd	cmd;
	uint32_t	i;
	uint32_t	k;

	for (i = 1; i < rep->count; i++)
	{
		cmd = rep->cmds[i];
		k = i;
		while (k > 0 && rep->cmds[k - 1].tick > cmd.tick)
		{
			rep->cmds[k] = rep->cmds[k - 1];
			k--;
		}
		rep->cmds[k] = cmd;
	}
}

static char	*replay_chart_path(const char *replay, const char *chart)
{
	const char	*slash;
	char		*dir;
	char		*out;
	size_t		len;

	if (chart[0] == '/')
		return (tool_text_copy(chart));
	slash = strrchr(replay, '/');
	if (slash == NULL)
		return (tool_text_copy(chart));
	len = (size_t)(slash - replay);
	dir = malloc(len + 1);
	if (dir == NULL)
		return (NULL);
	memcpy(dir, replay, len);
	dir[len] = '\0';
	out = tool_path_join(dir, chart);
	free(dir);
	return (out);
}

/* 3. when a dump is printed */

static bool	dump_wanted(const t_args *args, uint64_t tick)
{
	uint32_t	i;

	for (i = 0; i < args->dump_at_count; i++)
	{
		if (args->dump_at[i] == tick)
			return (true);
	}
	if (args->dump_every != 0 && tick % args->dump_every == 0)
		return (true);
	return (false);
}

/* 4. lines and words */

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
