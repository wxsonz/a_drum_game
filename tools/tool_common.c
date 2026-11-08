/* tools/tool_common.c: files, numbers, replay commands and the one call of
   core_init, shared by tools/run and tools/test_system. */
#include <errno.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "lib/lib_arena.h"
#include "state/state_input.h"
#include "tool_internal.h"

static bool	text_whole(const char *text, const char *end);
static double	text_double(const char *text, char **end);
static bool	word_text(const char **at, char *word, size_t cap);
static bool	word_u32(const char **at, uint32_t *out);
static bool	word_i32(const char **at, int32_t *out);
static bool	word_double(const char **at, double *out);
static bool	word_flag(const char **at, uint8_t *out);
static bool	at_end(const char *at);
static bool	bad(t_tool_error *err, const char *text);
static bool	parse_start(const char **at, t_cmd *cmd, t_tool_error *err);
static bool	parse_time(const char **at, t_cmd *cmd, t_tool_error *err);
static bool	parse_hit(const char **at, t_cmd *cmd, t_tool_error *err);
static bool	is_tkc(const char *bytes, size_t len);

/* 1. files */

bool	tool_read_file(const char *path, char **bytes, size_t *len,
			t_tool_error *err)
{
	FILE	*file;
	long	size;
	char	*buf;

	file = fopen(path, "rb");
	if (file == NULL)
	{
		snprintf(err->text, sizeof(err->text), "cannot open %s", path);
		return (false);
	}
	if (fseek(file, 0, SEEK_END) != 0 || (size = ftell(file)) < 0
		|| fseek(file, 0, SEEK_SET) != 0)
	{
		fclose(file);
		snprintf(err->text, sizeof(err->text), "cannot read %s", path);
		return (false);
	}
	buf = malloc((size_t)size + 1);
	if (buf == NULL)
	{
		fclose(file);
		snprintf(err->text, sizeof(err->text), "out of memory");
		return (false);
	}
	if (fread(buf, 1, (size_t)size, file) != (size_t)size)
	{
		fclose(file);
		free(buf);
		snprintf(err->text, sizeof(err->text), "cannot read %s", path);
		return (false);
	}
	fclose(file);
	buf[size] = '\0';
	*bytes = buf;
	*len = (size_t)size;
	return (true);
}

char	*tool_path_join(const char *dir, const char *name)
{
	size_t	dir_len;
	size_t	name_len;
	char	*out;

	dir_len = strlen(dir);
	name_len = strlen(name);
	out = malloc(dir_len + name_len + 2);
	if (out == NULL)
		return (NULL);
	memcpy(out, dir, dir_len);
	if (dir_len > 0 && dir[dir_len - 1] != '/')
		out[dir_len++] = '/';
	memcpy(out + dir_len, name, name_len + 1);
	return (out);
}

char	*tool_text_copy(const char *text)
{
	size_t	len;
	char	*out;

	len = strlen(text);
	out = malloc(len + 1);
	if (out == NULL)
		return (NULL);
	memcpy(out, text, len + 1);
	return (out);
}

void	tool_error_set(t_tool_error *err, const char *text)
{
	size_t	len;

	len = strlen(text);
	if (len >= sizeof(err->text))
		len = sizeof(err->text) - 1;
	memcpy(err->text, text, len);
	err->text[len] = '\0';
}

void	tool_error_join(t_tool_error *err, const char *first,
			const char *second)
{
	size_t	len;

	tool_error_set(err, first);
	len = strlen(err->text);
	if (len + 2 >= sizeof(err->text))
		return;
	err->text[len] = ':';
	err->text[len + 1] = ' ';
	err->text[len + 2] = '\0';
	len += 2;
	strncat(err->text + len, second, sizeof(err->text) - len - 1);
}

/* 2. numbers: the whole text must be one number */

static bool	text_whole(const char *text, const char *end)
{
	return (end != text && *end == '\0');
}

bool	tool_parse_u64(const char *text, uint64_t *out)
{
	char			*end;
	unsigned long long	value;

	errno = 0;
	value = strtoull(text, &end, 10);
	if (!text_whole(text, end) || errno != 0 || text[0] == '-')
		return (false);
	*out = (uint64_t)value;
	return (true);
}

bool	tool_parse_u32(const char *text, uint32_t *out)
{
	uint64_t	value;

	if (!tool_parse_u64(text, &value) || value > UINT32_MAX)
		return (false);
	*out = (uint32_t)value;
	return (true);
}

bool	tool_parse_i32(const char *text, int32_t *out)
{
	char	*end;
	long	value;

	errno = 0;
	value = strtol(text, &end, 10);
	if (!text_whole(text, end) || errno != 0
		|| value < INT32_MIN || value > INT32_MAX)
		return (false);
	*out = (int32_t)value;
	return (true);
}

bool	tool_parse_double(const char *text, double *out)
{
	char	*end;
	double	value;

	errno = 0;
	value = strtod(text, &end);
	if (!text_whole(text, end))
		return (false);
	*out = value;
	return (true);
}

/* Godot writes negative infinity as inf_neg (B7) */
static double	text_double(const char *text, char **end)
{
	if (strcmp(text, "inf_neg") == 0)
	{
		*end = (char *)text + 7;
		return (-INFINITY);
	}
	return (strtod(text, end));
}

bool	tool_value_equal(const char *a, const char *b)
{
	char	*end_a;
	char	*end_b;
	double	value_a;
	double	value_b;

	if (strcmp(a, b) == 0)
		return (true);
	value_a = text_double(a, &end_a);
	value_b = text_double(b, &end_b);
	if (!text_whole(a, end_a) || !text_whole(b, end_b))
		return (false);
	return (value_a == value_b);
}

/* 3. replay commands: CMD_START, CMD_STOP, CMD_TIME, CMD_HIT */

static bool	bad(t_tool_error *err, const char *text)
{
	snprintf(err->text, sizeof(err->text), "%s", text);
	return (false);
}

static bool	word_text(const char **at, char *word, size_t cap)
{
	const char	*p;
	size_t		len;

	p = *at;
	while (*p == ' ' || *p == '\t')
		p++;
	if (*p == '\0')
		return (false);
	len = 0;
	while (p[len] != '\0' && p[len] != ' ' && p[len] != '\t')
		len++;
	if (len >= cap)
		return (false);
	memcpy(word, p, len);
	word[len] = '\0';
	*at = p + len;
	return (true);
}

static bool	word_u32(const char **at, uint32_t *out)
{
	char	word[32];

	if (!word_text(at, word, sizeof(word)))
		return (false);
	return (tool_parse_u32(word, out));
}

static bool	word_i32(const char **at, int32_t *out)
{
	char	word[32];

	if (!word_text(at, word, sizeof(word)))
		return (false);
	return (tool_parse_i32(word, out));
}

static bool	word_double(const char **at, double *out)
{
	char	word[64];

	if (!word_text(at, word, sizeof(word)))
		return (false);
	return (tool_parse_double(word, out));
}

static bool	word_flag(const char **at, uint8_t *out)
{
	uint32_t	value;

	if (!word_u32(at, &value) || value > 1)
		return (false);
	*out = (uint8_t)value;
	return (true);
}

static bool	at_end(const char *at)
{
	while (*at == ' ' || *at == '\t')
		at++;
	return (*at == '\0');
}

static bool	parse_start(const char **at, t_cmd *cmd, t_tool_error *err)
{
	char	course[INPUT_COURSE_CAP];

	if (!word_text(at, course, sizeof(course)))
		return (bad(err, "CMD_START: missing course"));
	if (!word_u32(at, &cmd->from) || !word_u32(at, &cmd->to)
		|| !word_double(at, &cmd->speed)
		|| !word_i32(at, &cmd->offset_ms)
		|| !word_double(at, &cmd->extra_lead_s)
		|| !word_flag(at, &cmd->alternate)
		|| !word_flag(at, &cmd->autoplay))
		return (bad(err, "CMD_START: bad or missing arguments"));
	if (!at_end(*at) && (!word_double(at, &cmd->from_s)
			|| !word_double(at, &cmd->to_s)))  /* optional: a time span */
		return (bad(err, "CMD_START: bad time span"));
	if (!at_end(*at))
		return (bad(err, "CMD_START: extra arguments"));
	memcpy(cmd->course, course, strlen(course) + 1);
	cmd->type = CMD_START;
	return (true);
}

static bool	parse_time(const char **at, t_cmd *cmd, t_tool_error *err)
{
	if (!word_double(at, &cmd->audio_s))
		return (bad(err, "CMD_TIME: bad or missing seconds"));
	if (!at_end(*at))
		return (bad(err, "CMD_TIME: extra arguments"));
	cmd->type = CMD_TIME;
	return (true);
}

static bool	parse_hit(const char **at, t_cmd *cmd, t_tool_error *err)
{
	char	color[8];
	char	hand[8];

	if (!word_text(at, color, sizeof(color)))
		return (bad(err, "CMD_HIT: missing colour"));
	if (strcmp(color, "don") == 0)
		cmd->color = INPUT_DON;
	else if (strcmp(color, "ka") == 0)
		cmd->color = INPUT_KA;
	else
		return (bad(err, "CMD_HIT: colour is don or ka"));
	if (!word_text(at, hand, sizeof(hand)))
		return (bad(err, "CMD_HIT: missing hand"));
	if (strcmp(hand, "L") == 0)
		cmd->hand = INPUT_LEFT;
	else if (strcmp(hand, "R") == 0)
		cmd->hand = INPUT_RIGHT;
	else if (strcmp(hand, "-") == 0)
		cmd->hand = INPUT_HAND_NONE;
	else
		return (bad(err, "CMD_HIT: hand is L, R or -"));
	if (!word_double(at, &cmd->audio_s))
		return (bad(err, "CMD_HIT: bad or missing seconds"));
	if (!at_end(*at))
		return (bad(err, "CMD_HIT: extra arguments"));
	cmd->type = CMD_HIT;
	return (true);
}

bool	tool_cmd_parse(const char *text, t_cmd *cmd, t_tool_error *err)
{
	char	word[32];

	memset(cmd, 0, sizeof(*cmd));
	if (!word_text(&text, word, sizeof(word)))
		return (bad(err, "empty command"));
	if (strcmp(word, "CMD_START") == 0)
		return (parse_start(&text, cmd, err));
	if (strcmp(word, "CMD_STOP") == 0)
	{
		if (!at_end(text))
			return (bad(err, "CMD_STOP: extra arguments"));
		cmd->type = CMD_STOP;
		return (true);
	}
	if (strcmp(word, "CMD_TIME") == 0)
		return (parse_time(&text, cmd, err));
	if (strcmp(word, "CMD_HIT") == 0)
		return (parse_hit(&text, cmd, err));
	snprintf(err->text, sizeof(err->text), "unknown command %s", word);
	return (false);
}

/* 4. one run: the four files, then core_init */

static bool	is_tkc(const char *bytes, size_t len)
{
	static const char	magic[] = "taiko-chart 1";
	size_t				magic_len;

	magic_len = sizeof(magic) - 1;
	if (len < magic_len)
		return (false);
	if (memcmp(bytes, magic, magic_len) != 0)
		return (false);
	if (len == magic_len)
		return (true);
	return (bytes[magic_len] == '\n' || bytes[magic_len] == '\r');
}

bool	tool_state_start(t_tool_state *tool, const t_tool_setup *setup,
			t_tool_error *err)
{
	static const char	*names[3] = { "judge.csv", "course.csv", "play.csv" };
	t_core_file		files[4];
	t_core_config		cfg;
	t_core_error		core_err;
	unsigned char		*memory;
	t_state			*state;
	char			*texts[4];
	size_t			lens[4];
	uint32_t		i;
	char			*path;

	tool->state = NULL;
	tool->memory = NULL;
	for (i = 0; i < 3; i++)
	{
		path = tool_path_join(setup->data_dir, names[i]);
		if (path == NULL)
			return (bad(err, "out of memory"));
		if (!tool_read_file(path, &texts[i], &lens[i], err))
		{
			free(path);
			while (i > 0)
				free(texts[--i]);
			return (false);
		}
		files[i].name = names[i];
		files[i].bytes = texts[i];
		files[i].len = lens[i];
		free(path);
	}
	if (!tool_read_file(setup->chart_path, &texts[3], &lens[3], err))
	{
		while (i > 0)
			free(texts[--i]);
		return (false);
	}
	if (is_tkc(texts[3], lens[3]))
		files[3].name = "chart.tkc";
	else
		files[3].name = "chart.tja";
	files[3].bytes = texts[3];
	files[3].len = lens[3];
	memset(&cfg, 0, sizeof(cfg));
	cfg.seed = setup->seed;
	cfg.ups = 1000;
	cfg.files = files;
	cfg.file_count = 4;
	memory = malloc(core_memory_size());
	if (memory == NULL)
		bad(err, "out of memory");
	else
	{
		state = core_init(memory, &cfg, &core_err);
		if (state == NULL)
		{
			snprintf(err->text, sizeof(err->text), "%s", core_err.text);
			free(memory);
		}
		else
		{
			tool->state = state;
			tool->memory = memory;
		}
	}
	for (i = 0; i < 4; i++)
		free(texts[i]);
	return (tool->state != NULL);
}

void	tool_state_stop(t_tool_state *tool)
{
	free(tool->memory);
	tool->memory = NULL;
	tool->state = NULL;
}
