/* core/chart/chart_tkc.c: chart_tkc_init, the chart.tkc reader (G-006,
   game/CHART_FORMAT.md sections 1 to 6). Parses the file strictly into the
   one course the TJA reader's chart.* state holds. See
   core/chart/CONTRACT.md B7-B10 */
#include <string.h>
#include "chart/chart_internal.h"

/* 1. the arrays: the chart's own (what a reader sees), then the scratch
   the lines fill. All in the arena (MEM-1: no malloc) */
static bool	tkc_alloc_out(t_tkc_out *out, t_arena *arena)
{
	out->course = lib_arena_take(arena, sizeof *out->course, 8);
	out->notes = lib_arena_take(arena, NOTE_CAP * sizeof *out->notes, 8);
	out->measures = lib_arena_take(arena,
			MEASURE_CAP * sizeof *out->measures, 8);
	out->groups = lib_arena_take(arena, sizeof *out->groups, 8);
	if (out->course == NULL || out->notes == NULL || out->measures == NULL
		|| out->groups == NULL)
		return (false);
	memset(out->groups, 0, sizeof *out->groups);
	return (true);
}

static bool	tkc_alloc(t_tkc *t, t_arena *arena)
{
	t->notes = lib_arena_take(arena, NOTE_CAP * sizeof *t->notes, 8);
	t->tempos = lib_arena_take(arena, TKC_TEMPO_CAP * sizeof *t->tempos, 8);
	t->scrolls = lib_arena_take(arena,
			TKC_SCROLL_CAP * sizeof *t->scrolls, 8);
	t->barlines = lib_arena_take(arena,
			TKC_BARLINE_CAP * sizeof *t->barlines, 8);
	t->gogos = lib_arena_take(arena, TKC_GOGO_CAP * sizeof *t->gogos, 8);
	t->meters = lib_arena_take(arena, MEASURE_CAP * sizeof *t->meters, 8);
	t->sections = lib_arena_take(arena,
			TKC_SECTION_CAP * sizeof *t->sections, 8);
	t->patterns = lib_arena_take(arena,
			TKC_PATTERN_CAP * sizeof *t->patterns, 8);
	t->uses = lib_arena_take(arena, TKC_USE_CAP * sizeof *t->uses, 8);
	t->pnotes = lib_arena_take(arena, TKC_PNOTE_CAP * sizeof *t->pnotes, 8);
	t->cells = lib_arena_take(arena, TKC_CELL_CAP, 1);
	t->bars = lib_arena_take(arena, (MEASURE_CAP + 1) * sizeof *t->bars, 8);
	return (t->notes != NULL && t->tempos != NULL && t->scrolls != NULL
		&& t->barlines != NULL && t->gogos != NULL && t->meters != NULL
		&& t->sections != NULL && t->patterns != NULL && t->uses != NULL
		&& t->pnotes != NULL && t->cells != NULL && t->bars != NULL);
}

/* 2. line 1 must be exactly `taiko-chart 1`; the rest of the file is what
   is left after it (empty when there is none) */
static bool	tkc_magic(t_tkc *t, t_chart_span text, t_chart_span *rest)
{
	t_chart_span	line;
	t_chart_span	name = tkc_lit("taiko-chart ");
	size_t			at = 0;

	while (at < text.len && text.ptr[at] != '\n')
		at++;
	line.ptr = text.ptr;
	line.len = at;
	if (line.len > 0 && line.ptr[line.len - 1] == '\r')
		line.len--;
	rest->ptr = text.ptr + (at < text.len ? at + 1 : at);
	rest->len = text.len - (size_t)(rest->ptr - text.ptr);
	if (tkc_is(line, "taiko-chart 1"))
		return (true);
	if (line.len > name.len && memcmp(line.ptr, name.ptr, name.len) == 0
		&& line.ptr[name.len] >= '0' && line.ptr[name.len] <= '9')
		tkc_fail(t, 1, "the chart's version is not one the game reads (1)",
			NULL);
	else
		tkc_fail(t, 1, "not a taiko chart: the first line must be"
			" 'taiko-chart 1'", NULL);
	return (false);
}

/* 3. every line after the first, in order: the header's `key: value`
   lines first, then the rest. A broken line doesn't stop the reading: a
   check made after the file (a rule of an earlier line) may name a lower
   line, and the lowest line's error is the one kept (tkc_fail) */
static void	tkc_lines(t_tkc *t, t_chart_span text)
{
	t_chart_span	raw;
	t_chart_span	line;
	size_t			from = 0;
	size_t			at;

	while (from < text.len)
	{
		at = from;
		while (at < text.len && text.ptr[at] != '\n')
			at++;
		raw.ptr = text.ptr + from;
		raw.len = at - from;
		from = at + 1;
		t->line++;
		t->last_line = t->line;
		if (!tkc_clean(t, raw, &line) || line.len == 0)
			continue ;
		if (t->header_open && tkc_header_shaped(line))
			tkc_header_line(t, line);
		else
		{
			if (t->header_open)
				tkc_header_close(t);
			tkc_line(t, line);
		}
	}
}

bool	chart_tkc_init(t_chart *chart, const t_core_file *file,
			t_arena *arena, t_core_error *err)
{
	t_tkc		t;
	t_tkc_out	out;
	t_chart_span	text;

	memset(&t, 0, sizeof t);
	t.err = err;
	t.header_open = true;
	t.line = 1;
	t.last_line = 1;
	t.head_line = 1;
	t.kind = 3;
	t.level = tkc_lit("?");
	/* 1. the memory, then the magic line */
	if (!tkc_alloc_out(&out, arena) || !tkc_alloc(&t, arena))
	{
		chart_err_clear(err);
		chart_err_text(err, "chart.tkc: out of memory");
		return (false);
	}
	text.ptr = file->bytes;
	text.len = file->len;
	if (!tkc_magic(&t, text, &text))
		return (false);
	/* 2. the lines, then the header if no other line closed it */
	tkc_lines(&t, text);
	if (t.header_open)
		tkc_header_close(&t);
	/* 3. what needs the whole file, then the times (B8) */
	if (!tkc_fix(&t) || t.failed)
		return (false);
	tkc_emit(&t, &out);
	/* 4. what a reader of the chart sees */
	chart->courses = out.course;
	chart->course_count = 1;
	chart->notes = out.notes;
	chart->note_count = t.note_count;
	chart->measures = out.measures;
	chart->measure_count = out.course->measure_count;
	chart->groups = out.groups;
	chart->group_count = 0;
	chart->offset_s = 0.0 - (double)t.offset / (double)t.rate;
	return (true);
}
