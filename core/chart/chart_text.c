/* core/chart/chart_text.c: the byte-level helpers the port needs, and
   Godot's text rules as the contract measured them (CONVERT-8).
   See core/chart/CONTRACT.md */
#include <string.h>
#include "chart/chart_internal.h"
#include "lib/lib_num.h"

/* 1. strip_edges: bytes 1..32 go from both ends */
void	chart_text_strip(t_chart_span in, t_chart_span *out)
{
	size_t	from = 0;
	size_t	to = in.len;

	while (from < to && (unsigned char)in.ptr[from] >= 1
			&& (unsigned char)in.ptr[from] <= 32)
		from++;
	while (to > from && (unsigned char)in.ptr[to - 1] >= 1
			&& (unsigned char)in.ptr[to - 1] <= 32)
		to--;
	out->ptr = in.ptr + from;
	out->len = to - from;
}

/* 2. begins_with */
bool	chart_text_starts(t_chart_span text, const char *prefix)
{
	size_t	len = strlen(prefix);
	size_t	i;

	if (text.len < len)
		return (false);
	for (i = 0; i < len; i++)
		if (text.ptr[i] != prefix[i])
			return (false);
	return (true);
}

/* 3. to_upper, then equals: ASCII letters only */
bool	chart_text_span_is(t_chart_span span, const char *upper)
{
	size_t	len = strlen(upper);
	size_t	i;
	char	c;

	if (span.len != len)
		return (false);
	for (i = 0; i < len; i++)
	{
		c = span.ptr[i];
		if (c >= 'a' && c <= 'z')
			c = (char)(c - 'a' + 'A');
		if (c != upper[i])
			return (false);
	}
	return (true);
}

/* 4. the RegEx "^([A-Z0-9]+):(.*)$": where its key ends, or false */
bool	chart_text_key(t_chart_span text, size_t *colon)
{
	size_t	i = 0;

	while (i < text.len)
	{
		if (text.ptr[i] >= 'A' && text.ptr[i] <= 'Z')
			i++;
		else if (text.ptr[i] >= '0' && text.ptr[i] <= '9')
			i++;
		else
			break ;
	}
	if (i == 0 || i >= text.len || text.ptr[i] != ':')
		return (false);
	*colon = i;
	return (true);
}

/* 5. _num: strip, drop one trailing ',', then Godot's float or fallback */
double	chart_text_num(t_chart_span text, double fallback)
{
	t_chart_span	value;
	double			out;

	chart_text_strip(text, &value);
	if (value.len > 0 && value.ptr[value.len - 1] == ',')
		value.len--;
	if (!lib_num_parse_float(value.ptr, value.len, &out))
		return (fallback);
	return (out);
}

/* 6. _valid_utf8: which header strips the byte order mark */
bool	chart_text_utf8_ok(const char *bytes, size_t len)
{
	size_t			i = 0;
	size_t			k;
	unsigned char	c;
	int				more;

	while (i < len)
	{
		c = (unsigned char)bytes[i];
		if (c < 0x80)
			more = 0;
		else if (c >= 0xC2 && c < 0xE0)
			more = 1;
		else if (c >= 0xE0 && c < 0xF0)
			more = 2;
		else if (c >= 0xF0 && c < 0xF5)
			more = 3;
		else
			more = -1;
		if (more < 0 || i + (size_t)more >= len)
			return (false);
		for (k = 0; k < (size_t)more; k++)
			if (((unsigned char)bytes[i + 1 + k] & 0xC0) != 0x80)
				return (false);
		i += 1 + (size_t)more;
	}
	return (true);
}

/* 7. the next part of a line at single spaces, empty parts dropped */
bool	chart_scan_next(t_chart_scan *scan, t_chart_span *out)
{
	size_t	from;

	while (scan->at < scan->len && scan->ptr[scan->at] == ' ')
		scan->at++;
	if (scan->at >= scan->len)
		return (false);
	from = scan->at;
	while (scan->at < scan->len && scan->ptr[scan->at] != ' ')
		scan->at++;
	out->ptr = scan->ptr + from;
	out->len = scan->at - from;
	return (true);
}

/* 8. the next comma-separated piece of a text whose spaces a space split
   dropped, read whole: no cut at a buffer. The last piece exists even when
   it is empty; after it, false */
bool	chart_scan_span(t_chart_scan *scan, t_chart_span *out)
{
	size_t	from;
	size_t	to;

	if (scan->done)
		return (false);
	while (scan->at < scan->len && scan->ptr[scan->at] == ' ')
		scan->at++;
	from = scan->at;
	to = from;
	while (scan->at < scan->len && scan->ptr[scan->at] != ',')
	{
		if (scan->ptr[scan->at] != ' ')
			to = scan->at + 1;
		scan->at++;
	}
	out->ptr = scan->ptr + from;
	out->len = to - from;
	if (scan->at < scan->len)
		scan->at++;
	else
		scan->done = true;
	return (true);
}

/* 9. a #BRANCHSTART number: the old parser joins its space-split parts
   back together, so a piece's spaces are gone before the read; a piece
   without spaces, however long, reads as it stands (F5). A spaced piece
   longer than the buffer is cut, where the old parser reads it whole */
double	chart_text_piece_num(t_chart_span piece, char *buf, size_t cap)
{
	t_chart_span	value;
	size_t			i;
	size_t			n;
	bool			spaced;

	spaced = false;
	for (i = 0; i < piece.len; i++)
	{
		if (piece.ptr[i] != ' ')
			continue ;
		spaced = true;
		break ;
	}
	if (!spaced)
		return (chart_text_num(piece, 0.0));
	n = 0;
	for (i = 0; i < piece.len && n + 1 < cap; i++)
	{
		if (piece.ptr[i] == ' ')
			continue ;
		buf[n] = piece.ptr[i];
		n++;
	}
	buf[n] = '\0';
	value.ptr = buf;
	value.len = n;
	return (chart_text_num(value, 0.0));
}

/* 10. one character of a chart line: its note character, 0 when it is not
   one (the ALIAS hand-hit notes and the "0" the old code maps the rest to) */
char	chart_text_note(char ch)
{
	if (ch >= '0' && ch <= '9')
		return (ch);
	if (ch < 'A' || ch > 'Z')
		return (0);
	if (ch == 'A')
		return ('3');
	if (ch == 'B')
		return ('4');
	return ('0');
}

/* 11. a fixed-size copy, cut to cap - 1 bytes (B5) */
void	chart_text_copy(char *dst, size_t cap, t_chart_span src)
{
	size_t	n = src.len;

	if (n > cap - 1)
		n = cap - 1;
	memcpy(dst, src.ptr, n);
	dst[n] = '\0';
}

/* 12. append to a 0-terminated text, cut to cap - 1 bytes */
void	chart_text_append(char *dst, size_t cap, const char *text)
{
	size_t	len = strlen(dst);
	size_t	n = strlen(text);

	if (n > cap - 1 - len)
		n = cap - 1 - len;
	memcpy(dst + len, text, n);
	dst[len + n] = '\0';
}

/* 13. to_upper in place, ASCII letters only */
void	chart_text_upper(char *text)
{
	size_t	i;

	for (i = 0; text[i] != '\0'; i++)
		if (text[i] >= 'a' && text[i] <= 'z')
			text[i] = (char)(text[i] - 'a' + 'A');
}

/* 14. the error text: built by hand, because core writes no formatted
   text and includes no stdio */
void	chart_err_clear(t_core_error *err)
{
	err->text[0] = '\0';
}

void	chart_err_text(t_core_error *err, const char *text)
{
	chart_text_append(err->text, sizeof err->text, text);
}

void	chart_err_uint(t_core_error *err, uint32_t value)
{
	char	buf[11];
	size_t	at = sizeof buf - 1;

	buf[at] = '\0';
	do
	{
		at--;
		buf[at] = (char)('0' + value % 10u);
		value /= 10u;
	} while (value != 0);
	chart_err_text(err, buf + at);
}
