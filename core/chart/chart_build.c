/* core/chart/chart_build.c: one course's lines, the state machine of
   scripts/tja.gd `_build` (CONVERT-8). See core/chart/CONTRACT.md */
#include <math.h>
#include <string.h>
#include "chart/chart_internal.h"

/* 1. the caps B4 names: one course's, then the whole file's */
static void	chart_fail_course(t_chart_build *b, const char *what,
				uint32_t cap)
{
	if (b->failed)
		return ;
	b->failed = true;
	chart_err_clear(b->err);
	chart_err_text(b->err, "chart.tja: course '");
	chart_err_text(b->err, b->course->name);
	chart_err_text(b->err, "' has more than ");
	chart_err_uint(b->err, cap);
	chart_err_text(b->err, " ");
	chart_err_text(b->err, what);
}

static void	chart_fail_file(t_chart_build *b, const char *what,
				uint32_t cap)
{
	if (b->failed)
		return ;
	b->failed = true;
	chart_err_clear(b->err);
	chart_err_text(b->err, "chart.tja: more than ");
	chart_err_uint(b->err, cap);
	chart_err_text(b->err, " ");
	chart_err_text(b->err, what);
}

/* 2. the measure, note and group arrays */
static void	chart_add_measure(t_chart_build *b, double t)
{
	t_chart_measure	*m;

	if (b->failed)
		return ;
	if (b->measure_count >= MEASURE_CAP - 1)
	{
		chart_fail_course(b, "measures", MEASURE_CAP - 1);
		return ;
	}
	if (b->measure_base + b->measure_count >= CHART_MEASURE_CAP)
	{
		chart_fail_file(b, "measures", CHART_MEASURE_CAP);
		return ;
	}
	m = &b->measures[b->measure_base + b->measure_count];
	m->t_s = t;
	m->bpm = b->bpm;
	m->scroll = b->scroll;
	m->m = b->m;
	m->gogo = b->gogo;
	b->measure_count++;
}

/* the note a character makes, or CHART_KIND_COUNT when it makes none
   ('0' and '8') */
static uint8_t	chart_kind(char ch)
{
	if (ch == '1')
		return (CHART_DON);
	if (ch == '2')
		return (CHART_KA);
	if (ch == '3')
		return (CHART_DON_BIG);
	if (ch == '4')
		return (CHART_KA_BIG);
	if (ch == '5')
		return (CHART_ROLL);
	if (ch == '6')
		return (CHART_ROLL_BIG);
	if (ch == '7' || ch == '9')
		return (CHART_BALLOON);
	return (CHART_KIND_COUNT);
}

static void	chart_emit(t_chart_build *b, char ch)
{
	t_chart_note	*n;
	uint32_t		index;
	uint8_t			kind;
	int64_t			count = 5;

	if (b->failed)
		return ;
	/* 1. "8" ends the roll that is open; it makes no note of its own */
	if (ch == '8')
	{
		if (b->roll >= 0)
		{
			b->notes[b->roll].end_s = b->t;
			b->notes[b->roll].has_end = 1;
			b->roll = -1;
		}
		return ;
	}
	kind = chart_kind(ch);
	if (kind == CHART_KIND_COUNT)
		return ;
	/* 2. the caps, the course's first */
	if (b->note_count >= NOTE_CAP)
	{
		chart_fail_course(b, "notes", NOTE_CAP);
		return ;
	}
	if (b->note_base + b->note_count >= CHART_NOTE_CAP)
	{
		chart_fail_file(b, "notes", CHART_NOTE_CAP);
		return ;
	}
	/* 3. the note */
	index = b->note_base + b->note_count;
	n = &b->notes[index];
	memset(n, 0, sizeof *n);
	n->kind = kind;
	n->t_s = b->t;
	n->bpm = b->bpm;
	n->scroll = b->scroll;
	n->measure = b->m;
	n->gogo = b->gogo;
	n->group = -1;
	n->branch = CHART_BRANCH_NONE;
	if (b->grp >= 0 && b->branch != CHART_BRANCH_NONE)
	{
		n->group = b->grp;
		n->branch = b->branch;
	}
	b->note_count++;
	/* 4. a roll or a balloon stays open for the next "8" */
	if (kind == CHART_ROLL || kind == CHART_ROLL_BIG)
		b->roll = (int32_t)index;
	if (kind != CHART_BALLOON)
		return ;
	if (b->balloon < b->balloon_count && b->balloons[b->balloon] > 0)
		count = b->balloons[b->balloon];
	b->balloon++;
	n->count = (uint32_t)count;
	b->roll = (int32_t)index;
}

/* 3. the commands, applied where they stand (tja.gd `apply`) */
static void	chart_apply(t_chart_build *b, const char *cmd, uint32_t len)
{
	t_chart_scan	scan;
	t_chart_span	name;
	t_chart_span	arg;
	size_t			i;
	size_t			slash = 0;
	uint32_t		slashes = 0;
	double			value;

	scan.ptr = cmd;
	scan.len = len;
	scan.at = 1;
	scan.done = false;
	arg.ptr = cmd + len;
	arg.len = 0;
	/* 1. the name and the one argument a split at single spaces gives */
	if (!chart_scan_next(&scan, &name))
		return ;
	if (!chart_scan_next(&scan, &arg))
	{
		arg.ptr = cmd + len;
		arg.len = 0;
	}
	/* 2. what each command changes */
	if (chart_text_span_is(name, "BPMCHANGE"))
	{
		b->bpm = chart_text_num(arg, b->bpm);
		return ;
	}
	if (chart_text_span_is(name, "SCROLL"))
	{
		value = chart_text_num(arg, 1.0);
		b->scroll = (value != 0.0) ? value : 1.0;
		return ;
	}
	if (chart_text_span_is(name, "GOGOSTART"))
	{
		b->gogo = 1;
		return ;
	}
	if (chart_text_span_is(name, "GOGOEND"))
	{
		b->gogo = 0;
		return ;
	}
	if (chart_text_span_is(name, "DELAY"))
	{
		b->t += chart_text_num(arg, 0.0);
		return ;
	}
	if (!chart_text_span_is(name, "MEASURE"))
		return ;
	/* MEASURE: the argument splits at "/" into exactly two numbers */
	for (i = 0; i < arg.len; i++)
	{
		if (arg.ptr[i] != '/')
			continue ;
		slash = i;
		slashes++;
	}
	if (slashes != 1)
		return ;
	{
		t_chart_span	part;

		part.ptr = arg.ptr;
		part.len = slash;
		b->num = chart_text_num(part, 4.0);
		part.ptr = arg.ptr + slash + 1;
		part.len = arg.len - slash - 1;
		b->den = chart_text_num(part, 4.0);
	}
}

static void	chart_token_cmd(t_chart_build *b, const char *cmd, uint32_t len)
{
	if (b->failed || b->token_count >= CHART_TOKEN_CAP)
	{
		if (!b->failed)
			chart_fail_course(b, "tokens in a measure",
				CHART_TOKEN_CAP);
		return ;
	}
	b->tokens[b->token_count].cmd = cmd;
	b->tokens[b->token_count].len = len;
	b->tokens[b->token_count].ch = 0;
	b->token_count++;
}

static void	chart_token_ch(t_chart_build *b, char ch)
{
	if (b->failed || b->token_count >= CHART_TOKEN_CAP)
	{
		if (!b->failed)
			chart_fail_course(b, "tokens in a measure",
				CHART_TOKEN_CAP);
		return ;
	}
	b->tokens[b->token_count].cmd = NULL;
	b->tokens[b->token_count].len = 0;
	b->tokens[b->token_count].ch = ch;
	b->token_count++;
}

/* 4. the branch groups (tja.gd `grp`) */
static void	chart_note_end(t_chart_build *b)
{
	t_chart_group	*g;

	if (b->grp < 0 || b->branch == CHART_BRANCH_NONE)
		return ;
	g = &b->groups[b->group_base + b->grp];
	/* 1. the group ends where its last note stands, as maxf sums it:
	   maxf(a, b) is a > b ? a : b, so a NaN never wins */
	if (!(g->end_s > b->t))
		g->end_s = b->t;
	if (b->m > g->end_m)
		g->end_m = b->m;
}

static void	chart_close_group(t_chart_build *b)
{
	t_chart_group	*g;

	if (b->grp < 0)
		return ;
	chart_note_end(b);
	g = &b->groups[b->group_base + b->grp];
	b->t = g->end_s;
	b->m = g->end_m;
	b->grp = -1;
	b->branch = CHART_BRANCH_NONE;
}

static bool	chart_has_notes(const t_chart_build *b)
{
	uint32_t	i;

	for (i = 0; i < b->token_count; i++)
		if (b->tokens[i].cmd == NULL)
			return (true);
	return (false);
}

/* commands queued between measures take effect before a branch jump */
static void	chart_settle(t_chart_build *b)
{
	uint32_t	i;

	if (chart_has_notes(b))
		return ;
	for (i = 0; i < b->token_count; i++)
		chart_apply(b, b->tokens[i].cmd, b->tokens[i].len);
	b->token_count = 0;
}

/* 5. one measure (tja.gd `flush`) */
static void	chart_flush(t_chart_build *b)
{
	double			start = b->t;
	double			step;
	uint32_t		n = 0;
	uint32_t		i;
	bool			bar;
	bool			first = true;

	/* 1. measure numbers run 1..MEASURE_CAP-1 (B4) */
	if (b->m >= MEASURE_CAP)
	{
		chart_fail_course(b, "measures", MEASURE_CAP - 1);
		return ;
	}
	for (i = 0; i < b->token_count; i++)
		if (b->tokens[i].cmd == NULL)
			n++;
	/* 2. barlines come from the branch written first (or from no group) */
	bar = b->grp < 0;
	if (b->grp >= 0 && b->branch == b->groups[b->group_base + b->grp].first)
		bar = true;
	/* 3. walk the measure: commands act, notes sound at their own time */
	for (i = 0; i < b->token_count; i++)
	{
		if (b->failed)
			return ;
		if (b->tokens[i].cmd != NULL)
		{
			chart_apply(b, b->tokens[i].cmd, b->tokens[i].len);
			continue ;
		}
		if (first && bar)
			chart_add_measure(b, start);
		first = false;
		chart_emit(b, b->tokens[i].ch);
		step = 60.0 / b->bpm * 4.0 * b->num / b->den / (double)n;
		b->t += step;
	}
	/* 4. an empty measure still counts its time */
	if (n == 0)
	{
		if (bar)
			chart_add_measure(b, start);
		step = 60.0 / b->bpm * 4.0 * b->num / b->den;
		b->t += step;
	}
	b->token_count = 0;
	b->m += 1;
}

/* 6. #BRANCHSTART: a new group, laid out from where the chart stands */
static void	chart_branch_start(t_chart_build *b, t_chart_scan *rest)
{
	t_chart_group	*g;
	t_chart_span	type;
	t_chart_span	x;
	t_chart_span	y;
	char			buf[CHART_PIECE_CAP];
	bool			has_type;
	bool			has_x;
	bool			has_y;

	/* 1. the commands queued before the jump act, the open group closes */
	chart_settle(b);
	chart_close_group(b);
	if (b->failed)
		return ;
	/* 2. the caps, the course's first */
	if (b->group_count >= GROUP_CAP)
	{
		chart_fail_course(b, "groups", GROUP_CAP);
		return ;
	}
	if (b->group_base + b->group_count >= CHART_GROUP_CAP)
	{
		chart_fail_file(b, "groups", CHART_GROUP_CAP);
		return ;
	}
	/* 3. the type and the two thresholds, read whole, spaces dropped */
	has_type = chart_scan_span(rest, &type);
	has_x = chart_scan_span(rest, &x);
	has_y = chart_scan_span(rest, &y);
	g = &b->groups[b->group_base + b->group_count];
	memset(g, 0, sizeof *g);
	g->t_s = b->t;
	g->m = b->m;
	g->end_s = b->t;
	g->end_m = b->m;
	g->decide_s = b->t;
	if (b->measure_count > 0)
		g->decide_s = b->measures[b->measure_base
			+ b->measure_count - 1].t_s;
	g->section_s = b->prev_section_t;
	if (b->section_t < g->decide_s)
		g->section_s = b->section_t;
	/* 4. the type: by_rolls when the lowercased type is "r" */
	g->first = CHART_BRANCH_NONE;
	if (has_type)
		g->by_rolls = (uint8_t)(type.len == 1
				&& (type.ptr[0] == 'r' || type.ptr[0] == 'R'));
	if (has_x)
		g->x = chart_text_piece_num(x, buf, sizeof buf);
	if (has_y)
		g->y = chart_text_piece_num(y, buf, sizeof buf);
	/* 5. the state a branch starts from, and the group opens */
	b->save.bpm = b->bpm;
	b->save.scroll = b->scroll;
	b->save.num = b->num;
	b->save.den = b->den;
	b->save.gogo = b->gogo;
	b->grp = (int32_t)b->group_count;
	b->group_count++;
}

/* 7. #N, #E, #M: one branch of the open group, from the group's own start */
static void	chart_branch(t_chart_build *b, uint8_t branch)
{
	t_chart_group	*g;
	uint8_t			i;

	if (b->grp < 0)
		return ;
	chart_settle(b);
	chart_note_end(b);
	if (b->failed)
		return ;
	b->bpm = b->save.bpm;
	b->scroll = b->save.scroll;
	b->num = b->save.num;
	b->den = b->save.den;
	b->gogo = b->save.gogo;
	g = &b->groups[b->group_base + b->grp];
	b->t = g->t_s;
	b->m = g->m;
	b->branch = branch;
	if (g->first == CHART_BRANCH_NONE)
		g->first = branch;
	/* has[] keeps each branch once, in first-written order: a branch
	   written again in the same group isn't added (B2) */
	for (i = 0; i < g->has_count; i++)
	{
		if (g->has[i] == branch)
			return ;
	}
	if (g->has_count < sizeof g->has)
	{
		g->has[g->has_count] = branch;
		g->has_count++;
	}
}

/* 8. a line that starts with '#': a branch keyword or a queued command */
static uint8_t	chart_word_branch(t_chart_span name)
{
	if (chart_text_span_is(name, "N"))
		return (CHART_BRANCH_N);
	if (chart_text_span_is(name, "E"))
		return (CHART_BRANCH_E);
	if (chart_text_span_is(name, "M"))
		return (CHART_BRANCH_M);
	return (CHART_BRANCH_NONE);
}

static void	chart_command(t_chart_build *b, t_chart_span line)
{
	t_chart_scan	rest;
	t_chart_span	name;
	uint8_t			branch;

	rest.ptr = line.ptr;
	rest.len = line.len;
	rest.at = 1;
	rest.done = false;
	if (!chart_scan_next(&rest, &name))
		return ;
	if (chart_text_span_is(name, "BRANCHSTART"))
	{
		chart_branch_start(b, &rest);
		return ;
	}
	branch = chart_word_branch(name);
	if (branch != CHART_BRANCH_NONE)
	{
		chart_branch(b, branch);
		return ;
	}
	if (chart_text_span_is(name, "BRANCHEND"))
	{
		chart_settle(b);
		chart_close_group(b);
		return ;
	}
	if (chart_text_span_is(name, "SECTION"))
	{
		chart_settle(b);
		b->prev_section_t = b->section_t;
		b->section_t = b->t;
		return ;
	}
	chart_token_cmd(b, line.ptr, (uint32_t)line.len);
}

/* 9. the course's start: the state tja.gd sets before its line loop */
void	chart_build_start(t_chart_build *b)
{
	b->bpm = b->course->bpm;
	b->scroll = 1.0;
	b->num = 4.0;
	b->den = 4.0;
	b->gogo = 0;
	b->t = 0.0;
	b->m = 1;
	b->balloon = 0;
	b->roll = -1;
	b->grp = -1;
	b->branch = CHART_BRANCH_NONE;
	b->section_t = -INFINITY;
	b->prev_section_t = -INFINITY;
	b->token_count = 0;
	b->note_count = 0;
	b->measure_count = 0;
	b->group_count = 0;
	b->failed = false;
}

void	chart_build_line(t_chart_build *b, t_chart_span line)
{
	size_t	i;
	char	ch;

	if (b->failed || line.len == 0)
		return ;
	if (line.ptr[0] == '#')
	{
		chart_command(b, line);
		return ;
	}
	for (i = 0; i < line.len; i++)
	{
		ch = line.ptr[i];
		if (ch == ',')
		{
			chart_flush(b);
			if (b->failed)
				return ;
			continue ;
		}
		ch = chart_text_note(ch);
		if (ch != 0)
			chart_token_ch(b, ch);
	}
}

/* 10. #END: the last measure, the open roll, and the course's end */
void	chart_build_finish(t_chart_build *b)
{
	t_chart_note	*n;
	double			end;
	uint32_t		i;

	if (b->failed)
		return ;
	/* 1. the last measure left unterminated, then the open group */
	if (chart_has_notes(b))
		chart_flush(b);
	chart_close_group(b);
	if (b->failed)
		return ;
	/* 2. a roll or a balloon still open ends where the course stands */
	if (b->roll >= 0)
	{
		b->notes[b->roll].end_s = b->t;
		b->notes[b->roll].has_end = 1;
		b->roll = -1;
	}
	/* 3. the course ends at its last note, as maxf sums it: maxf(a, b)
	   is a > b ? a : b, so a NaN end never survives a note's time */
	end = b->t;
	for (i = 0; i < b->note_count; i++)
	{
		n = &b->notes[b->note_base + i];
		if (n->has_end && !(end > n->end_s))
			end = n->end_s;
		if (!n->has_end && !(end > n->t_s))
			end = n->t_s;
	}
	/* 4. the course's own counts */
	b->course->end_s = end;
	b->course->note_count = b->note_count;
	b->course->measure_count = b->measure_count;
	b->course->group_count = b->group_count;
}
