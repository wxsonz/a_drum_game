/* core/chart/chart_tkc_text.c: the .tkc reader's errors, words, numbers and
   positions (game/CHART_FORMAT.md sections 1 and 3). See
   core/chart/CONTRACT.md B7-B9 */
#include <string.h>
#include "chart/chart_internal.h"
#include "lib/lib_num.h"

/* the names of the five kinds, in the order of the file's `kind` words */
static const char	*const g_tkc_kinds[] = {"Easy", "Normal", "Hard", "Oni",
	"Edit"};

const char	*tkc_kind_name(uint8_t kind)
{
	return (g_tkc_kinds[kind]);
}

t_chart_span	tkc_lit(const char *text)
{
	t_chart_span	span;

	span.ptr = text;
	span.len = strlen(text);
	return (span);
}

/* a word equals a text, byte for byte (the file's words are lowercase) */
bool	tkc_is(t_chart_span span, const char *text)
{
	size_t	len = strlen(text);

	return (span.len == len && memcmp(span.ptr, text, len) == 0);
}

/* 1. errors: `chart.tkc: line N: <what>`. Only the error of the lowest line
   is kept, so a check made after the whole file is read still names the
   first line that broke a rule */
static bool	tkc_begin(t_tkc *t, uint32_t line)
{
	if (t->failed && line >= t->err_line)
		return (false);
	t->failed = true;
	t->err_line = line;
	chart_err_clear(t->err);
	chart_err_text(t->err, "chart.tkc: ");
	return (true);
}

static void	tkc_begin_line(t_tkc *t, uint32_t line, bool *kept)
{
	*kept = tkc_begin(t, line);
	if (!*kept)
		return ;
	chart_err_text(t->err, "line ");
	chart_err_uint(t->err, line);
	chart_err_text(t->err, ": ");
}

void	tkc_fail(t_tkc *t, uint32_t line, const char *what,
			const t_chart_span *word)
{
	char	buf[CHART_PIECE_CAP];
	bool	kept;

	tkc_begin_line(t, line, &kept);
	if (!kept)
		return ;
	chart_err_text(t->err, what);
	if (word == NULL)
		return ;
	chart_text_copy(buf, sizeof buf, *word);
	chart_err_text(t->err, " '");
	chart_err_text(t->err, buf);
	chart_err_text(t->err, "'");
}

void	tkc_fail_pos(t_tkc *t, uint32_t line, const char *what,
			const t_tkc_pos *pos)
{
	bool	kept;

	tkc_begin_line(t, line, &kept);
	if (!kept)
		return ;
	chart_err_text(t->err, what);
	chart_err_text(t->err, " ");
	chart_err_uint(t->err, pos->bar);
	chart_err_text(t->err, ":");
	chart_err_uint(t->err, pos->beat);
	if (pos->num == 0)
		return ;
	chart_err_text(t->err, "+");
	chart_err_uint(t->err, pos->num);
	chart_err_text(t->err, "/");
	chart_err_uint(t->err, pos->den);
}

/* a cap, named as B4 names the TJA ones: no line number */
void	tkc_fail_cap(t_tkc *t, uint32_t line, const char *what,
			uint32_t cap)
{
	if (!tkc_begin(t, line))
		return ;
	chart_err_text(t->err, "course '");
	chart_err_text(t->err, tkc_kind_name(t->kind));
	chart_err_text(t->err, "' has more than ");
	chart_err_uint(t->err, cap);
	chart_err_text(t->err, " ");
	chart_err_text(t->err, what);
}

/* UTF-8 as strict as it gets: no overlong forms, no surrogates, nothing
   past U+10FFFF (the TJA reader's own check is looser, and stays so) */
static bool	tkc_utf8_ok(const char *bytes, size_t len)
{
	size_t			i = 0;
	size_t			k;
	unsigned char	c;
	unsigned char	c1;
	size_t			more;

	while (i < len)
	{
		c = (unsigned char)bytes[i];
		if (c < 0x80)
			more = 0;
		else if (c >= 0xC2 && c <= 0xDF)
			more = 1;
		else if (c >= 0xE0 && c <= 0xEF)
			more = 2;
		else if (c >= 0xF0 && c <= 0xF4)
			more = 3;
		else
			return (false);
		if (i + more >= len)
			return (false);
		for (k = 1; k <= more; k++)
			if (((unsigned char)bytes[i + k] & 0xC0) != 0x80)
				return (false);
		c1 = (unsigned char)bytes[i + (more > 0 ? 1 : 0)];
		if ((c == 0xE0 && c1 < 0xA0) || (c == 0xED && c1 > 0x9F)
			|| (c == 0xF0 && c1 < 0x90) || (c == 0xF4 && c1 > 0x8F))
			return (false);
		i += 1 + more;
	}
	return (true);
}

/* 2. one line made ready: its CR, comment and edges gone. A line holds no
   control character but the tab, and is UTF-8 */
bool	tkc_clean(t_tkc *t, t_chart_span raw, t_chart_span *out)
{
	size_t			i;
	size_t			cut;
	bool			quote = false;
	unsigned char	c;

	/* 1. the CR of a CRLF line end */
	if (raw.len > 0 && raw.ptr[raw.len - 1] == '\r')
		raw.len--;
	/* 2. the bytes */
	for (i = 0; i < raw.len; i++)
	{
		c = (unsigned char)raw.ptr[i];
		if ((c < 32 && c != '\t') || c == 127)
		{
			tkc_fail(t, t->line, "control character in the line", NULL);
			return (false);
		}
	}
	if (!tkc_utf8_ok(raw.ptr, raw.len))
	{
		tkc_fail(t, t->line, "the line is not valid UTF-8", NULL);
		return (false);
	}
	/* 3. a # outside "..." starts a comment */
	cut = raw.len;
	for (i = 0; i < raw.len; i++)
	{
		if (raw.ptr[i] == '"')
			quote = !quote;
		else if (raw.ptr[i] == '#' && !quote)
		{
			cut = i;
			break ;
		}
	}
	if (cut == raw.len && quote)
	{
		tkc_fail(t, t->line, "unclosed quote", NULL);
		return (false);
	}
	/* 4. spaces and tabs at both ends */
	i = 0;
	while (i < cut && (raw.ptr[i] == ' ' || raw.ptr[i] == '\t'))
		i++;
	while (cut > i && (raw.ptr[cut - 1] == ' ' || raw.ptr[cut - 1] == '\t'))
		cut--;
	out->ptr = raw.ptr + i;
	out->len = cut - i;
	return (true);
}

/* 3. the next word of a line: runs of spaces and tabs split, "..." keeps
   its spaces */
bool	tkc_word(t_chart_scan *scan, t_tkc_word *word)
{
	size_t	from;

	while (scan->at < scan->len
		&& (scan->ptr[scan->at] == ' ' || scan->ptr[scan->at] == '\t'))
		scan->at++;
	if (scan->at >= scan->len)
		return (false);
	word->quoted = scan->ptr[scan->at] == '"';
	if (word->quoted)
		scan->at++;
	from = scan->at;
	while (scan->at < scan->len)
	{
		if (word->quoted && scan->ptr[scan->at] == '"')
			break ;
		if (!word->quoted && (scan->ptr[scan->at] == ' '
				|| scan->ptr[scan->at] == '\t'))
			break ;
		scan->at++;
	}
	word->span.ptr = scan->ptr + from;
	word->span.len = scan->at - from;
	if (word->quoted && scan->at < scan->len)
		scan->at++;
	return (true);
}

/* 4. numbers */
bool	tkc_uint(t_chart_span span, size_t digits, uint64_t *out)
{
	size_t	i;

	if (span.len == 0 || span.len > digits)
		return (false);
	*out = 0;
	for (i = 0; i < span.len; i++)
	{
		if (span.ptr[i] < '0' || span.ptr[i] > '9')
			return (false);
		*out = *out * 10 + (uint64_t)(span.ptr[i] - '0');
	}
	return (true);
}

/* an integer: digits, with a - before them when negative */
bool	tkc_int(t_chart_span span, int64_t *out)
{
	uint64_t	value;
	bool		neg = span.len > 0 && span.ptr[0] == '-';

	if (neg)
	{
		span.ptr++;
		span.len--;
	}
	if (!tkc_uint(span, 15, &value))
		return (false);
	*out = (int64_t)value;
	if (neg)
		*out = -*out;
	return (true);
}

/* a decimal: digits, then optionally a . and digits. No sign, no
   exponent. The value is read as the TJA reader reads its numbers */
bool	tkc_decimal(t_chart_span span, double *out)
{
	size_t	i = 0;
	size_t	whole;
	size_t	frac = 0;

	while (i < span.len && span.ptr[i] >= '0' && span.ptr[i] <= '9')
		i++;
	whole = i;
	if (i < span.len && span.ptr[i] == '.')
	{
		i++;
		while (i < span.len && span.ptr[i] >= '0' && span.ptr[i] <= '9')
		{
			i++;
			frac++;
		}
		if (frac == 0)
			return (false);
	}
	if (whole == 0 || i != span.len)
		return (false);
	return (lib_num_parse_float(span.ptr, span.len, out));
}

/* 5. positions: BAR:BEAT or BAR:BEAT+NUM/DEN */
static uint32_t	tkc_gcd(uint32_t a, uint32_t b)
{
	uint32_t	rest;

	while (b != 0)
	{
		rest = a % b;
		a = b;
		b = rest;
	}
	return (a);
}

static e_tkc_posr	tkc_pos_fraction(t_chart_span frac, t_tkc_pos *out)
{
	size_t		slash = 0;
	uint64_t	num;
	uint64_t	den;

	while (slash < frac.len && frac.ptr[slash] != '/')
		slash++;
	if (slash == frac.len)
		return (TKC_POS_FORMAT);
	if (!tkc_uint((t_chart_span){frac.ptr, slash}, 4, &num)
		|| !tkc_uint((t_chart_span){frac.ptr + slash + 1,
			frac.len - slash - 1}, 4, &den))
		return (TKC_POS_FORMAT);
	if (num == 0 || num >= den || den > 192)
		return (TKC_POS_FRACTION);
	if (tkc_gcd((uint32_t)num, (uint32_t)den) != 1)
		return (TKC_POS_LOWEST);
	out->num = (uint32_t)num;
	out->den = (uint32_t)den;
	return (TKC_POS_OK);
}

static e_tkc_posr	tkc_pos_read(t_chart_span word, t_tkc_pos *out)
{
	size_t		colon = 0;
	size_t		plus;
	uint64_t	bar;
	uint64_t	beat;

	while (colon < word.len && word.ptr[colon] != ':')
		colon++;
	if (colon == word.len)
		return (TKC_POS_FORMAT);
	plus = colon + 1;
	while (plus < word.len && word.ptr[plus] != '+')
		plus++;
	if (!tkc_uint((t_chart_span){word.ptr, colon}, 9, &bar)
		|| !tkc_uint((t_chart_span){word.ptr + colon + 1,
			plus - colon - 1}, 5, &beat))
		return (TKC_POS_FORMAT);
	if (bar == 0)
		return (TKC_POS_BAR_ZERO);
	if (bar >= MEASURE_CAP)
		return (TKC_POS_BAR_CAP);
	out->bar = (uint32_t)bar;
	out->beat = (uint32_t)beat;
	out->num = 0;
	out->den = 1;
	if (plus == word.len)
		return (TKC_POS_OK);
	return (tkc_pos_fraction((t_chart_span){word.ptr + plus + 1,
			word.len - plus - 1}, out));
}

/* a position word of the line being read, or an error with its line */
bool	tkc_pos(t_tkc *t, t_chart_span word, t_tkc_pos *out)
{
	e_tkc_posr	why = tkc_pos_read(word, out);

	switch (why)
	{
	case TKC_POS_OK:
		return (true);
	case TKC_POS_FORMAT:
		tkc_fail(t, t->line, "not a position (BAR:BEAT or BAR:BEAT+NUM/DEN)",
			&word);
		return (false);
	case TKC_POS_BAR_ZERO:
		tkc_fail(t, t->line, "bars count from 1, in the position", &word);
		return (false);
	case TKC_POS_BAR_CAP:
		tkc_fail_cap(t, t->line, "measures", MEASURE_CAP - 1);
		return (false);
	case TKC_POS_FRACTION:
		tkc_fail(t, t->line, "the fraction must be 0 < NUM < DEN <= 192, in",
			&word);
		return (false);
	case TKC_POS_LOWEST:
		tkc_fail(t, t->line, "the fraction is not in lowest terms, in",
			&word);
		return (false);
	}
	return (false);
}

/* before, equal (0) or after: bar, beat, then the fractions across */
int	tkc_pos_cmp(const t_tkc_pos *a, const t_tkc_pos *b)
{
	uint64_t	left;
	uint64_t	right;

	if (a->bar != b->bar)
		return (a->bar < b->bar ? -1 : 1);
	if (a->beat != b->beat)
		return (a->beat < b->beat ? -1 : 1);
	left = (uint64_t)a->num * b->den;
	right = (uint64_t)b->num * a->den;
	if (left != right)
		return (left < right ? -1 : 1);
	return (0);
}

/* an offset in beats from a use: BEATS or BEATS+NUM/DEN, kept as a
   position with bar 0 (a block pattern's note lines) */
bool	tkc_offset(t_tkc *t, t_chart_span word, t_tkc_pos *out)
{
	size_t		plus = 0;
	uint64_t	beats = 0;
	e_tkc_posr	why = TKC_POS_OK;

	while (plus < word.len && word.ptr[plus] != '+')
		plus++;
	if (!tkc_uint((t_chart_span){word.ptr, plus}, 9, &beats))
		why = TKC_POS_FORMAT;
	out->bar = 0;
	out->beat = (uint32_t)beats;
	out->num = 0;
	out->den = 1;
	if (why == TKC_POS_OK && plus < word.len)
		why = tkc_pos_fraction((t_chart_span){word.ptr + plus + 1,
				word.len - plus - 1}, out);
	if (why == TKC_POS_OK)
		return (true);
	if (why == TKC_POS_FORMAT)
		tkc_fail(t, t->line, "not an offset in beats (BEATS or"
			" BEATS+NUM/DEN)", &word);
	else if (why == TKC_POS_FRACTION)
		tkc_fail(t, t->line, "the fraction must be 0 < NUM < DEN <= 192, in",
			&word);
	else
		tkc_fail(t, t->line, "the fraction is not in lowest terms, in",
			&word);
	return (false);
}

/* `from` moved on by `off` (its beat and fraction; its bar is not used),
   over the bars' own beat counts (the meters are known). The fraction of
   `off` need not be in lowest terms. False when it leaves bar
   MEASURE_CAP - 1 */
bool	tkc_pos_add(const t_tkc *t, const t_tkc_pos *from,
			const t_tkc_pos *off, t_tkc_pos *out)
{
	uint32_t	common;
	uint32_t	num;
	uint32_t	same;

	*out = *from;
	out->beat += off->beat;
	if (off->num != 0)
	{
		common = from->den / tkc_gcd(from->den, off->den) * off->den;
		num = from->num * (common / from->den)
			+ off->num * (common / off->den);
		if (num >= common)
		{
			num -= common;
			out->beat++;
		}
		same = tkc_gcd(num, common);
		out->num = num / same;
		out->den = common / same;
		if (num == 0)
			out->den = 1;
	}
	while (out->bar < MEASURE_CAP && out->beat >= t->bars[out->bar].num)
	{
		out->beat -= t->bars[out->bar].num;
		out->bar++;
	}
	return (out->bar < MEASURE_CAP);
}
