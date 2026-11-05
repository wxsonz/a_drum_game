/* core/chart/chart_tkc_head.c: the header of a chart.tkc, `key: value`
   lines (game/CHART_FORMAT.md section 2). See core/chart/CONTRACT.md B9 */
#include <string.h>
#include "chart/chart_internal.h"

typedef enum e_tkc_key
{
	TKC_KEY_ID,
	TKC_KEY_TITLE,
	TKC_KEY_ARTIST,
	TKC_KEY_AUDIO,
	TKC_KEY_SHA,
	TKC_KEY_RATE,
	TKC_KEY_OFFSET,
	TKC_KEY_PREVIEW,
	TKC_KEY_NAME,
	TKC_KEY_KIND,
	TKC_KEY_LEVEL,
	TKC_KEY_CREATOR,
	TKC_KEY_SOURCE,
	TKC_KEY_COUNT
}	e_tkc_key;

typedef struct s_tkc_keydef
{
	const char	*name;
	bool		required;
}	t_tkc_keydef;

static const t_tkc_keydef	g_tkc_keys[TKC_KEY_COUNT] = {
{"id", true}, {"title", true}, {"artist", false}, {"audio", true},
{"audio-sha256", true}, {"rate", true}, {"offset", true},
{"preview", false}, {"name", true}, {"kind", true}, {"level", true},
{"creator", false}, {"source", true}};

/* 1. a line is a header line when it starts `key:` (a letter, then
   letters, digits and dashes, then the colon) */
bool	tkc_header_shaped(t_chart_span line)
{
	size_t	i = 1;
	char	c;

	if (line.len == 0)
		return (false);
	c = line.ptr[0];
	if (!((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')))
		return (false);
	while (i < line.len)
	{
		c = line.ptr[i];
		if (!((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
				|| (c >= '0' && c <= '9') || c == '-'))
			break ;
		i++;
	}
	return (i < line.len && line.ptr[i] == ':');
}

/* 2. the value checks, one per key */
static bool	tkc_hex(t_chart_span value, size_t len)
{
	size_t	i;

	if (value.len != len)
		return (false);
	for (i = 0; i < len; i++)
		if (!((value.ptr[i] >= '0' && value.ptr[i] <= '9')
				|| (value.ptr[i] >= 'a' && value.ptr[i] <= 'f')))
			return (false);
	return (true);
}

/* a text value may be written "quoted": the quotes are not part of it */
static t_chart_span	tkc_text(t_chart_span value)
{
	if (value.len >= 2 && value.ptr[0] == '"'
		&& value.ptr[value.len - 1] == '"')
	{
		value.ptr++;
		value.len -= 2;
	}
	return (value);
}

static void	tkc_key_kind(t_tkc *t, t_chart_span value)
{
	static const char *const	words[] = {"easy", "normal", "hard", "oni",
		"ura"};
	uint8_t						i;

	for (i = 0; i < 5; i++)
	{
		if (!tkc_is(value, words[i]))
			continue ;
		t->kind = i;
		return ;
	}
	tkc_fail(t, t->line, "kind is easy, normal, hard, oni or ura, not",
		&value);
}

static void	tkc_key_level(t_tkc *t, t_chart_span value)
{
	uint64_t	level;

	if (!tkc_uint(value, 4, &level) || level < 1 || level > 20)
	{
		tkc_fail(t, t->line, "level is an integer from 1 to 20, not",
			&value);
		return ;
	}
	t->level = value;
}

static void	tkc_key_source(t_tkc *t, t_chart_span value)
{
	size_t	word = 0;

	while (word < value.len && value.ptr[word] != ' '
		&& value.ptr[word] != '\t')
		word++;
	value.len = word;
	if (tkc_is(value, "made") || tkc_is(value, "tja") || tkc_is(value, "osu"))
		return ;
	tkc_fail(t, t->line, "source starts with made, tja or osu, not", &value);
}

static void	tkc_key_number(t_tkc *t, e_tkc_key key, t_chart_span value)
{
	int64_t	number;

	if (!tkc_int(value, &number))
	{
		tkc_fail(t, t->line, "not an integer", &value);
		return ;
	}
	if (key == TKC_KEY_RATE && number < 1)
	{
		tkc_fail(t, t->line, "rate is a sample rate above 0, not", &value);
		return ;
	}
	if (key == TKC_KEY_RATE)
		t->rate = number;
	if (key == TKC_KEY_OFFSET)
		t->offset = number;
}

static void	tkc_key_value(t_tkc *t, e_tkc_key key, t_chart_span value)
{
	switch (key)
	{
	case TKC_KEY_ID:
		if (!tkc_hex(value, 32))
			tkc_fail(t, t->line, "id is 32 lowercase hex digits, not", &value);
		return ;
	case TKC_KEY_SHA:
		if (!tkc_hex(value, 64))
			tkc_fail(t, t->line, "audio-sha256 is 64 lowercase hex digits",
				NULL);
		return ;
	case TKC_KEY_TITLE:
	case TKC_KEY_AUDIO:
	case TKC_KEY_NAME:
		if (tkc_text(value).len == 0)
			tkc_fail(t, t->line, "the value is empty", NULL);
		return ;
	case TKC_KEY_ARTIST:
	case TKC_KEY_CREATOR:
		return ;
	case TKC_KEY_RATE:
	case TKC_KEY_OFFSET:
	case TKC_KEY_PREVIEW:
		tkc_key_number(t, key, value);
		return ;
	case TKC_KEY_KIND:
		tkc_key_kind(t, value);
		return ;
	case TKC_KEY_LEVEL:
		tkc_key_level(t, value);
		return ;
	case TKC_KEY_SOURCE:
		tkc_key_source(t, tkc_text(value));
		return ;
	case TKC_KEY_COUNT:
		return ;
	}
}

/* 3. a header line: a known key once, an x- key (kept by tools, ignored
   here), or an error */
void	tkc_header_line(t_tkc *t, t_chart_span line)
{
	t_chart_span	key;
	t_chart_span	value;
	size_t			colon = 0;
	uint32_t		i;

	while (line.ptr[colon] != ':')
		colon++;
	key.ptr = line.ptr;
	key.len = colon;
	value.ptr = line.ptr + colon + 1;
	value.len = line.len - colon - 1;
	while (value.len > 0 && (value.ptr[0] == ' ' || value.ptr[0] == '\t'))
	{
		value.ptr++;
		value.len--;
	}
	t->head_line = t->line;
	if (key.len >= 2 && key.ptr[0] == 'x' && key.ptr[1] == '-')
		return ;
	for (i = 0; i < TKC_KEY_COUNT; i++)
	{
		if (!tkc_is(key, g_tkc_keys[i].name))
			continue ;
		if ((t->seen & (1u << i)) != 0)
		{
			tkc_fail(t, t->line, "the header key is there twice:", &key);
			return ;
		}
		t->seen |= 1u << i;
		tkc_key_value(t, (e_tkc_key)i, value);
		return ;
	}
	tkc_fail(t, t->line, "unknown header key", &key);
}

/* 4. the first line that isn't a header line (or the file's end) closes
   the header: every required key must be there. A missing one is named at
   the header's last line */
void	tkc_header_close(t_tkc *t)
{
	uint32_t	i;

	t->header_open = false;
	for (i = 0; i < TKC_KEY_COUNT; i++)
	{
		if (!g_tkc_keys[i].required || (t->seen & (1u << i)) != 0)
			continue ;
		tkc_fail(t, t->head_line, "missing header key",
			&(t_chart_span){g_tkc_keys[i].name, strlen(g_tkc_keys[i].name)});
		return ;
	}
}
