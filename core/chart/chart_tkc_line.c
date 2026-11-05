/* core/chart/chart_tkc_line.c: the lines of a chart.tkc after its header:
   the timing map, the notes and the structure (game/CHART_FORMAT.md
   sections 4 to 6). See core/chart/CONTRACT.md B9 */
#include <string.h>
#include "chart/chart_internal.h"

/* 1. the next word of the line, or `missing <what>` */
static bool	tkc_need(t_tkc *t, t_chart_scan *scan, t_tkc_word *word,
				const char *what)
{
	if (tkc_word(scan, word))
		return (true);
	tkc_fail(t, t->line, what, NULL);
	return (false);
}

/* the line has nothing more in it */
static bool	tkc_last(t_tkc *t, t_chart_scan *scan)
{
	t_tkc_word	word;

	if (!tkc_word(scan, &word))
		return (true);
	tkc_fail(t, t->line, "unexpected", &word.span);
	return (false);
}

/* the word is exactly `text` (`to`, `-`) */
static bool	tkc_need_is(t_tkc *t, t_chart_scan *scan, const char *text)
{
	t_tkc_word	word;
	char		what[16];

	what[0] = '\0';
	chart_text_append(what, sizeof what, "missing ");
	chart_text_append(what, sizeof what, text);
	if (!tkc_need(t, scan, &word, what))
		return (false);
	if (tkc_is(word.span, text))
		return (true);
	tkc_fail(t, t->line, what, NULL);
	return (false);
}

/* a decimal above 0: a tempo's BPM or a scroll's X */
static bool	tkc_value(t_tkc *t, t_chart_span word, const char *what,
				double *out)
{
	if (!tkc_decimal(word, out))
	{
		tkc_fail(t, t->line, what, &word);
		return (false);
	}
	if (*out <= 0.0 || *out < 1e-6 || *out > 1e6)
	{
		tkc_fail(t, t->line, "out of range (above 0, from 1e-6 to 1e6)",
			&word);
		return (false);
	}
	return (true);
}

/* a bar number: BAR of `meter` and `barline` (a bar start only) */
static bool	tkc_bar(t_tkc *t, t_chart_span word, uint32_t *bar)
{
	uint64_t	number;

	if (!tkc_uint(word, 9, &number) || number == 0)
	{
		tkc_fail(t, t->line, "not a bar number", &word);
		return (false);
	}
	if (number >= MEASURE_CAP)
	{
		tkc_fail_cap(t, t->line, "measures", MEASURE_CAP - 1);
		return (false);
	}
	*bar = (uint32_t)number;
	return (true);
}

/* a speed curve's X1, Y1, X2 or Y2: a plain decimal from 0 to 1 */
static bool	tkc_unit(t_tkc *t, t_chart_scan *scan, double *out)
{
	t_tkc_word	word;

	if (!tkc_need(t, scan, &word, "missing a curve number (ease takes four)"))
		return (false);
	if (!tkc_decimal(word.span, out))
	{
		tkc_fail(t, t->line, "curve number is not a decimal", &word.span);
		return (false);
	}
	if (*out > 1.0)
	{
		tkc_fail(t, t->line, "curve number is out of range (0 to 1)",
			&word.span);
		return (false);
	}
	return (true);
}

/* what follows a scroll's X: nothing (a step), `linear`, or `ease X1 Y1
   X2 Y2` (section 4b); then the line ends */
static bool	tkc_curve(t_tkc *t, t_chart_scan *scan, t_tkc_event *e)
{
	t_tkc_word	word;
	uint32_t	i;

	if (!tkc_word(scan, &word))
		return (true);
	if (tkc_is(word.span, "linear"))
	{
		e->ease = 1;
		e->bez[2] = 1.0;
		e->bez[3] = 1.0;
		return (tkc_last(t, scan));
	}
	if (!tkc_is(word.span, "ease"))
	{
		tkc_fail(t, t->line, "scroll takes ease or linear, not", &word.span);
		return (false);
	}
	for (i = 0; i < 4; i++)
		if (!tkc_unit(t, scan, &e->bez[i]))
			return (false);
	e->ease = 1;
	return (tkc_last(t, scan));
}

/* 2. `tempo POS BPM`, `scroll POS X [ease X1 Y1 X2 Y2 | linear]`,
   `barline BAR off|on` */
static void	tkc_event(t_tkc *t, t_chart_scan *scan, t_tkc_event *list,
				uint32_t *count)
{
	t_tkc_word	word;
	t_tkc_event	*e = &list[*count];

	memset(e, 0, sizeof *e);
	e->line = t->line;
	if (!tkc_need(t, scan, &word, list == t->barlines
			? "missing bar" : "missing position"))
		return ;
	if (list == t->barlines)
	{
		if (!tkc_bar(t, word.span, &e->pos.bar))
			return ;
		e->pos.den = 1;
		if (!tkc_need(t, scan, &word, "missing off or on"))
			return ;
		if (!tkc_is(word.span, "off") && !tkc_is(word.span, "on"))
		{
			tkc_fail(t, t->line, "barline takes off or on, not", &word.span);
			return ;
		}
		e->on = tkc_is(word.span, "on");
	}
	else if (!tkc_pos(t, word.span, &e->pos)
		|| !tkc_need(t, scan, &word, "missing value")
		|| !tkc_value(t, word.span, list == t->tempos
			? "BPM is not a decimal" : "scroll is not a decimal", &e->value))
		return ;
	if (list == t->scrolls ? tkc_curve(t, scan, e) : tkc_last(t, scan))
		(*count)++;
}

static void	tkc_event_line(t_tkc *t, t_chart_scan *scan, t_chart_span name)
{
	if (tkc_is(name, "tempo"))
	{
		if (t->tempo_count >= TKC_TEMPO_CAP)
			tkc_fail_cap(t, t->line, "tempo lines", TKC_TEMPO_CAP);
		else
			tkc_event(t, scan, t->tempos, &t->tempo_count);
	}
	else if (tkc_is(name, "scroll"))
	{
		if (t->scroll_count >= TKC_SCROLL_CAP)
			tkc_fail_cap(t, t->line, "scroll lines", TKC_SCROLL_CAP);
		else
			tkc_event(t, scan, t->scrolls, &t->scroll_count);
	}
	else
	{
		if (t->barline_count >= TKC_BARLINE_CAP)
			tkc_fail_cap(t, t->line, "barline lines", TKC_BARLINE_CAP);
		else
			tkc_event(t, scan, t->barlines, &t->barline_count);
	}
}

/* `end BAR`: the chart's last bar, at most one (outside a pattern block,
   where `end` closes the block) */
static void	tkc_end(t_tkc *t, t_chart_scan *scan)
{
	t_tkc_word	word;
	uint32_t	bar;

	if (!tkc_need(t, scan, &word, "missing bar")
		|| !tkc_bar(t, word.span, &bar) || !tkc_last(t, scan))
		return ;
	if (t->end_bar != 0)
	{
		tkc_fail(t, t->line, "two end lines", NULL);
		return ;
	}
	t->end_bar = bar;
}

/* 3. `meter BAR NUM/DEN` */
static void	tkc_meter(t_tkc *t, t_chart_scan *scan)
{
	t_tkc_word	word;
	t_tkc_meter	*m = &t->meters[t->meter_count];
	size_t		slash = 0;
	uint32_t	bar;
	uint64_t	num;
	uint64_t	den;

	if (t->meter_count >= MEASURE_CAP - 1)
	{
		tkc_fail_cap(t, t->line, "measures", MEASURE_CAP - 1);
		return ;
	}
	if (!tkc_need(t, scan, &word, "missing bar")
		|| !tkc_bar(t, word.span, &bar))
		return ;
	if (!tkc_need(t, scan, &word, "missing NUM/DEN"))
		return ;
	while (slash < word.span.len && word.span.ptr[slash] != '/')
		slash++;
	if (slash == word.span.len
		|| !tkc_uint((t_chart_span){word.span.ptr, slash}, 4, &num)
		|| !tkc_uint((t_chart_span){word.span.ptr + slash + 1,
			word.span.len - slash - 1}, 4, &den)
		|| num < 1 || den < 1 || num > TKC_METER_MAX || den > TKC_METER_MAX)
	{
		tkc_fail(t, t->line, "not a meter NUM/DEN (1 to 1000)",
					&word.span);
		return ;
	}
	if (!tkc_last(t, scan))
		return ;
	m->bar = bar;
	m->num = (uint32_t)num;
	m->den = (uint32_t)den;
	m->line = t->line;
	t->meter_count++;
}

/* 4. `gogo POS - POS` */
static void	tkc_gogo(t_tkc *t, t_chart_scan *scan)
{
	t_tkc_word	word;
	t_tkc_range	*r = &t->gogos[t->gogo_count];
	uint32_t	i;

	if (t->gogo_count >= TKC_GOGO_CAP)
	{
		tkc_fail_cap(t, t->line, "gogo lines", TKC_GOGO_CAP);
		return ;
	}
	if (!tkc_need(t, scan, &word, "missing position")
		|| !tkc_pos(t, word.span, &r->from)
		|| !tkc_need_is(t, scan, "-")
		|| !tkc_need(t, scan, &word, "missing position")
		|| !tkc_pos(t, word.span, &r->to) || !tkc_last(t, scan))
		return ;
	if (tkc_pos_cmp(&r->to, &r->from) <= 0)
	{
		tkc_fail(t, t->line, "gogo ends at or before it starts",
					NULL);
		return ;
	}
	for (i = 0; i < t->gogo_count; i++)
		if (tkc_pos_cmp(&r->from, &t->gogos[i].to) < 0
			&& tkc_pos_cmp(&t->gogos[i].from, &r->to) < 0)
		{
			tkc_fail(t, t->line, "gogo overlaps another gogo", NULL);
			return ;
		}
	r->line = t->line;
	t->gogo_count++;
}

/* 5. `section LABEL BAR-BAR`: the bars must not overlap another section */
static void	tkc_section(t_tkc *t, t_chart_scan *scan)
{
	t_tkc_word		word;
	t_tkc_section	*s = &t->sections[t->section_count];
	size_t			dash = 0;
	uint64_t		from;
	uint64_t		to;
	uint32_t		i;

	if (t->section_count >= TKC_SECTION_CAP)
	{
		tkc_fail_cap(t, t->line, "sections", TKC_SECTION_CAP);
		return ;
	}
	if (!tkc_need(t, scan, &word, "missing label"))
		return ;
	if (word.span.len == 0)
	{
		tkc_fail(t, t->line, "the section's label is empty", NULL);
		return ;
	}
	if (!tkc_need(t, scan, &word, "missing BAR-BAR"))
		return ;
	while (dash < word.span.len && word.span.ptr[dash] != '-')
		dash++;
	if (dash == word.span.len
		|| !tkc_uint((t_chart_span){word.span.ptr, dash}, 9, &from)
		|| !tkc_uint((t_chart_span){word.span.ptr + dash + 1,
			word.span.len - dash - 1}, 9, &to) || from < 1 || to < from)
	{
		tkc_fail(t, t->line, "not a bar range BAR-BAR", &word.span);
		return ;
	}
	if (to >= MEASURE_CAP)
	{
		tkc_fail_cap(t, t->line, "measures", MEASURE_CAP - 1);
		return ;
	}
	if (!tkc_last(t, scan))
		return ;
	for (i = 0; i < t->section_count; i++)
		if (from <= t->sections[i].to && to >= t->sections[i].from)
		{
			tkc_fail(t, t->line, "sections overlap", NULL);
			return ;
		}
	s->from = (uint32_t)from;
	s->to = (uint32_t)to;
	s->line = t->line;
	t->section_count++;
}

/* 6. `pattern NAME GRID CELLS...`: GRID is 1/N, the cells are d k D K . and
   | between them means nothing. `pattern NAME` alone opens a block: the
   note lines that follow, up to `end`, are the pattern (tkc_block_line) */
static bool	tkc_grid(t_chart_span word, uint32_t *grid)
{
	static const uint32_t	ok[] = {1, 2, 3, 4, 6, 8, 12, 16};
	uint64_t				n;
	size_t					i;

	if (word.len < 3 || word.ptr[0] != '1' || word.ptr[1] != '/'
		|| !tkc_uint((t_chart_span){word.ptr + 2, word.len - 2}, 2, &n))
		return (false);
	for (i = 0; i < sizeof ok / sizeof ok[0]; i++)
	{
		if (ok[i] != n)
			continue ;
		*grid = (uint32_t)n;
		return (true);
	}
	return (false);
}

static bool	tkc_cells(t_tkc *t, t_chart_scan *scan, t_tkc_pattern *p)
{
	t_tkc_word	word;
	char		c;

	while (tkc_word(scan, &word))
	{
		c = word.span.len == 1 ? word.span.ptr[0] : '?';
		if (c == '|')
			continue ;
		if (c != 'd' && c != 'k' && c != 'D' && c != 'K' && c != '.')
			return (tkc_fail(t, t->line, "not a cell (d k D K . or |, each"
					" its own word)", &word.span), false);
		if (t->cell_count >= TKC_CELL_CAP)
			return (tkc_fail_cap(t, t->line, "pattern cells",
					TKC_CELL_CAP), false);
		t->cells[t->cell_count] = c;
		t->cell_count++;
		p->cell_count++;
	}
	return (true);
}

static void	tkc_pattern(t_tkc *t, t_chart_scan *scan)
{
	t_tkc_word		word;
	t_tkc_pattern	*p = &t->patterns[t->pattern_count];
	uint32_t		i;

	if (t->pattern_count >= TKC_PATTERN_CAP)
	{
		tkc_fail_cap(t, t->line, "patterns", TKC_PATTERN_CAP);
		return ;
	}
	memset(p, 0, sizeof *p);
	if (!tkc_need(t, scan, &word, "missing pattern name"))
		return ;
	p->name = word.span;
	if (word.span.len == 0)
	{
		tkc_fail(t, t->line, "the pattern's name is empty", NULL);
		return ;
	}
	for (i = 0; i < t->pattern_count; i++)
		if (t->patterns[i].name.len == p->name.len && memcmp(
				t->patterns[i].name.ptr, p->name.ptr, p->name.len) == 0)
		{
			tkc_fail(t, t->line, "the pattern is defined twice",
						&p->name);
			return ;
		}
	p->line = t->line;
	if (!tkc_word(scan, &word))
	{
		p->note_first = t->pnote_count;
		t->block_open = true;
		return ;
	}
	if (!tkc_grid(word.span, &p->grid))
	{
		tkc_fail(t, t->line, "grid is 1/N, N one of 1 2 3 4 6 8 12"
					" 16, not", &word.span);
		return ;
	}
	p->cell_first = t->cell_count;
	if (!tkc_cells(t, scan, p))
		return ;
	if (p->cell_count == 0)
	{
		tkc_fail(t, t->line, "the pattern has no cells", NULL);
		return ;
	}
	t->pattern_count++;
}

/* 7. `use NAME POS [POS...]`: one entry per position, expanded later */
static void	tkc_use(t_tkc *t, t_chart_scan *scan)
{
	t_tkc_word	word;
	t_tkc_use	*u;
	t_chart_span	name;
	uint32_t	first = t->use_count;

	if (!tkc_need(t, scan, &word, "missing pattern name"))
		return ;
	name = word.span;
	while (tkc_word(scan, &word))
	{
		if (t->use_count >= TKC_USE_CAP)
		{
			tkc_fail_cap(t, t->line, "uses", TKC_USE_CAP);
			return ;
		}
		u = &t->uses[t->use_count];
		u->name = name;
		u->line = t->line;
		if (!tkc_pos(t, word.span, &u->pos))
			return ;
		t->use_count++;
	}
	if (t->use_count == first)
		tkc_fail(t, t->line, "missing position", NULL);
}

/* 8. a note: `POS TYPE [ARGS]` */
static uint8_t	tkc_note_kind(t_chart_span type)
{
	if (tkc_is(type, "d"))
		return (CHART_DON);
	if (tkc_is(type, "k"))
		return (CHART_KA);
	if (tkc_is(type, "D"))
		return (CHART_DON_BIG);
	if (tkc_is(type, "K"))
		return (CHART_KA_BIG);
	if (tkc_is(type, "roll"))
		return (CHART_ROLL);
	if (tkc_is(type, "ROLL"))
		return (CHART_ROLL_BIG);
	if (tkc_is(type, "balloon"))
		return (CHART_BALLOON);
	return (CHART_KIND_COUNT);
}

/* the hits of a balloon: an integer from 1 to UINT32_MAX */
static bool	tkc_hits(t_tkc *t, t_chart_scan *scan, t_tkc_note *n)
{
	t_tkc_word	word;
	uint64_t	hits;

	if (!tkc_need(t, scan, &word, "missing the hits of the balloon"))
		return (false);
	if (!tkc_uint(word.span, 15, &hits) || hits < 1 || hits > UINT32_MAX)
	{
		tkc_fail(t, t->line,
			"hits is an integer from 1 to 4294967295, not", &word.span);
		return (false);
	}
	n->count = (uint32_t)hits;
	return (true);
}

/* a position, or inside a pattern block an offset in beats from the use */
static bool	tkc_place(t_tkc *t, t_chart_span word, t_tkc_pos *out)
{
	if (t->block_open)
		return (tkc_offset(t, word, out));
	return (tkc_pos(t, word, out));
}

/* `to POS`: where a roll or balloon ends, after its start */
static bool	tkc_to(t_tkc *t, t_chart_scan *scan, t_tkc_note *n)
{
	t_tkc_word	word;

	if (!tkc_need_is(t, scan, "to"))
		return (false);
	if (!tkc_need(t, scan, &word, t->block_open
			? "missing offset" : "missing position")
		|| !tkc_place(t, word.span, &n->end))
		return (false);
	if (tkc_pos_cmp(&n->end, &n->pos) <= 0)
	{
		tkc_fail(t, t->line, "a roll or balloon ends at or before it starts",
			NULL);
		return (false);
	}
	n->has_end = 1;
	return (true);
}

/* where a note goes once read: the file's notes, or the open block's */
static void	tkc_note_keep(t_tkc *t, const t_tkc_note *n)
{
	if (t->block_open)
	{
		if (t->pnote_count >= TKC_PNOTE_CAP)
		{
			tkc_fail_cap(t, t->line, "pattern notes", TKC_PNOTE_CAP);
			return ;
		}
		t->pnotes[t->pnote_count] = *n;
		t->pnote_count++;
		t->patterns[t->pattern_count].note_count++;
		return ;
	}
	if (t->note_count >= NOTE_CAP)
	{
		tkc_fail_cap(t, t->line, "notes", NOTE_CAP);
		return ;
	}
	t->notes[t->note_count] = *n;
	t->note_count++;
}

static void	tkc_note(t_tkc *t, t_chart_span first, t_chart_scan *scan)
{
	t_tkc_word	type;
	t_tkc_note	n;

	memset(&n, 0, sizeof n);
	n.line = t->line;
	if (!tkc_place(t, first, &n.pos)
		|| !tkc_need(t, scan, &type, "missing the note type"))
		return ;
	n.kind = tkc_note_kind(type.span);
	if (n.kind == CHART_KIND_COUNT)
	{
		tkc_fail(t, t->line, "unknown note type", &type.span);
		return ;
	}
	if (n.kind == CHART_BALLOON && !tkc_hits(t, scan, &n))
		return ;
	if (n.kind >= CHART_ROLL && !tkc_to(t, scan, &n))
		return ;
	if (!tkc_last(t, scan))
		return ;
	tkc_note_keep(t, &n);
}

/* a line inside a pattern block: a note line, or `end`, which closes it
   (a block with no notes is an error, named at its `end`) */
static void	tkc_block_line(t_tkc *t, t_chart_scan *scan, t_chart_span first)
{
	t_tkc_pattern	*p = &t->patterns[t->pattern_count];

	if (tkc_is(first, "end"))
	{
		tkc_last(t, scan);
		t->block_open = false;
		if (p->note_count == 0)
			tkc_fail(t, t->line, "the pattern has no notes", NULL);
		t->pattern_count++;
	}
	else if (first.len > 0 && first.ptr[0] >= '0' && first.ptr[0] <= '9')
		tkc_note(t, first, scan);
	else
		tkc_fail(t, t->line, "only note lines and 'end' may be inside a"
			" pattern block, not", &first);
}

/* 9. one line after the header: its first word says what it is. After the
   `notes` line only note lines may follow */
static void	tkc_command(t_tkc *t, t_chart_scan *scan, t_chart_span line,
				t_chart_span first)
{
	if (tkc_is(first, "notes") && tkc_last(t, scan))
		t->notes_open = true;
	else if (tkc_is(first, "tempo") || tkc_is(first, "scroll")
		|| tkc_is(first, "barline"))
		tkc_event_line(t, scan, first);
	else if (tkc_is(first, "end"))
		tkc_end(t, scan);
	else if (tkc_is(first, "meter"))
		tkc_meter(t, scan);
	else if (tkc_is(first, "gogo"))
		tkc_gogo(t, scan);
	else if (tkc_is(first, "section"))
		tkc_section(t, scan);
	else if (tkc_is(first, "pattern"))
		tkc_pattern(t, scan);
	else if (tkc_is(first, "use"))
		tkc_use(t, scan);
	else if (first.ptr[0] >= '0' && first.ptr[0] <= '9')
		tkc_fail(t, t->line, "a note before the 'notes' line", NULL);
	else if (tkc_header_shaped(line))
		tkc_fail(t, t->line, "a header key after the header", &first);
	else
		tkc_fail(t, t->line, "unknown line", &first);
}

void	tkc_line(t_tkc *t, t_chart_span line)
{
	t_chart_scan	scan;
	t_tkc_word		first;

	scan.ptr = line.ptr;
	scan.len = line.len;
	scan.at = 0;
	scan.done = false;
	tkc_word(&scan, &first);
	if (t->block_open)
	{
		tkc_block_line(t, &scan, first.span);
		return ;
	}
	if (t->notes_open)
	{
		if (first.span.len > 0 && first.span.ptr[0] >= '0'
			&& first.span.ptr[0] <= '9')
			tkc_note(t, first.span, &scan);
		else
			tkc_fail(t, t->line, "only note lines may follow 'notes'",
				&first.span);
		return ;
	}
	tkc_command(t, &scan, line, first.span);
}
