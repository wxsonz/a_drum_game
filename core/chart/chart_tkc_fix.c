/* core/chart/chart_tkc_fix.c: what a chart.tkc needs once every line is read:
   the bars' meters, every position's beat, the timing lines in order, the
   patterns expanded, the notes in time order and apart (game/
   CHART_FORMAT.md sections 3 to 6). See core/chart/CONTRACT.md B8, B9 */
#include <string.h>
#include "chart/chart_internal.h"

/* 1. the meters, in bar order, make the per-bar table: beats in the bar
   and where the bar starts in quarter notes. q is worked out from the
   start of the meter's own run of bars, so it never adds up bar after
   bar */
static void	tkc_meters_sort(t_tkc *t)
{
	t_tkc_meter	m;
	uint32_t	i;
	uint32_t	j;

	for (i = 1; i < t->meter_count; i++)
	{
		m = t->meters[i];
		for (j = i; j > 0 && t->meters[j - 1].bar > m.bar; j--)
			t->meters[j] = t->meters[j - 1];
		t->meters[j] = m;
	}
}

static void	tkc_bars_build(t_tkc *t)
{
	uint32_t	bar;
	uint32_t	next = 0;
	uint32_t	run_bar = 1;
	double		run_q = 0.0;
	double		len = 4.0;
	t_tkc_bar	cur = {4, 4, 0.0};

	tkc_meters_sort(t);
	for (bar = 1; bar <= MEASURE_CAP; bar++)
	{
		if (next < t->meter_count && t->meters[next].bar == bar)
		{
			run_q = run_q + (double)(bar - run_bar) * len;
			run_bar = bar;
			cur.num = t->meters[next].num;
			cur.den = t->meters[next].den;
			len = (double)cur.num * 4.0 / (double)cur.den;
			next++;
		}
		while (next < t->meter_count && t->meters[next].bar == bar)
		{
			tkc_fail(t, t->meters[next].line, "two meters for one bar", NULL);
			next++;
		}
		cur.q = run_q + (double)(bar - run_bar) * len;
		t->bars[bar] = cur;
	}
}

/* 2. every position's beat must be inside its bar */
static void	tkc_beat(t_tkc *t, const t_tkc_pos *pos, uint32_t line)
{
	if (pos->beat >= t->bars[pos->bar].num)
		tkc_fail_pos(t, line, "beat past the end of its bar:", pos);
}

static void	tkc_beats_check(t_tkc *t)
{
	uint32_t	i;

	for (i = 0; i < t->note_count; i++)
	{
		tkc_beat(t, &t->notes[i].pos, t->notes[i].line);
		if (t->notes[i].has_end)
			tkc_beat(t, &t->notes[i].end, t->notes[i].line);
	}
	for (i = 0; i < t->tempo_count; i++)
		tkc_beat(t, &t->tempos[i].pos, t->tempos[i].line);
	for (i = 0; i < t->scroll_count; i++)
		tkc_beat(t, &t->scrolls[i].pos, t->scrolls[i].line);
	for (i = 0; i < t->barline_count; i++)
		tkc_beat(t, &t->barlines[i].pos, t->barlines[i].line);
	for (i = 0; i < t->gogo_count; i++)
	{
		tkc_beat(t, &t->gogos[i].from, t->gogos[i].line);
		tkc_beat(t, &t->gogos[i].to, t->gogos[i].line);
	}
	for (i = 0; i < t->use_count; i++)
		tkc_beat(t, &t->uses[i].pos, t->uses[i].line);
}

/* 3. tempo, scroll and barline lines in position order; two at one
   position are an error, and a tempo is needed at 1:0 */
static void	tkc_events_sort(t_tkc *t, t_tkc_event *list, uint32_t count,
				const char *what)
{
	t_tkc_event	e;
	uint32_t	i;
	uint32_t	j;

	for (i = 1; i < count; i++)
	{
		e = list[i];
		for (j = i; j > 0 && tkc_pos_cmp(&list[j - 1].pos, &e.pos) > 0; j--)
			list[j] = list[j - 1];
		list[j] = e;
	}
	for (i = 1; i < count; i++)
		if (tkc_pos_cmp(&list[i - 1].pos, &list[i].pos) == 0)
			tkc_fail_pos(t, list[i].line, what, &list[i].pos);
}

static void	tkc_events_check(t_tkc *t)
{
	const t_tkc_pos		start = {1, 0, 0, 1};
	const t_tkc_event	*last = &t->scrolls[0];

	tkc_events_sort(t, t->tempos, t->tempo_count, "two tempo lines at");
	tkc_events_sort(t, t->scrolls, t->scroll_count, "two scroll lines at");
	tkc_events_sort(t, t->barlines, t->barline_count,
		"two barline lines at");
	if (t->scroll_count > 0)
		last = &t->scrolls[t->scroll_count - 1];
	if (t->scroll_count > 0 && last->ease)
		tkc_fail(t, last->line, "an eased scroll needs a later scroll line",
			NULL);
	if (t->tempo_count == 0 || tkc_pos_cmp(&t->tempos[0].pos, &start) != 0)
		tkc_fail(t, t->last_line, "no tempo at 1:0", NULL);
	if (t->block_open)
		tkc_fail(t, t->patterns[t->pattern_count].line,
			"the pattern block has no 'end'", NULL);
	if (!t->notes_open)
		tkc_fail(t, t->last_line, "no 'notes' line", NULL);
}

/* 4. the patterns' uses become notes: cell i of a use at POS sits i/GRID of
   a beat on, over the bars' own beats */
static const t_tkc_pattern	*tkc_pattern_of(const t_tkc *t,
								const t_tkc_use *use)
{
	uint32_t	i;

	for (i = 0; i < t->pattern_count; i++)
		if (t->patterns[i].name.len == use->name.len && memcmp(
				t->patterns[i].name.ptr, use->name.ptr, use->name.len) == 0)
			return (&t->patterns[i]);
	return (NULL);
}

static uint8_t	tkc_cell_kind(char cell)
{
	if (cell == 'd')
		return (CHART_DON);
	if (cell == 'k')
		return (CHART_KA);
	if (cell == 'D')
		return (CHART_DON_BIG);
	return (CHART_KA_BIG);
}

/* a short pattern's cell i sits i/GRID of a beat from the use */
static bool	tkc_expand_cells(t_tkc *t, const t_tkc_use *use,
				const t_tkc_pattern *p)
{
	t_tkc_note	*n;
	t_tkc_pos	off;
	uint32_t	i;
	char		cell;

	off.bar = 0;
	for (i = 0; i < p->cell_count; i++)
	{
		cell = t->cells[p->cell_first + i];
		if (cell == '.')
			continue ;
		if (t->note_count >= NOTE_CAP)
		{
			tkc_fail_cap(t, use->line, "notes", NOTE_CAP);
			return (false);
		}
		n = &t->notes[t->note_count];
		memset(n, 0, sizeof *n);
		off.beat = i / p->grid;
		off.num = i % p->grid;
		off.den = p->grid;
		if (!tkc_pos_add(t, &use->pos, &off, &n->pos))
		{
			tkc_fail_cap(t, use->line, "measures", MEASURE_CAP - 1);
			return (false);
		}
		n->line = use->line;
		n->kind = tkc_cell_kind(cell);
		t->note_count++;
	}
	return (true);
}

/* a block pattern's note sits its offsets (in beats, through the bars'
   own beats) from the use; a roll or balloon is one note */
static bool	tkc_expand_block(t_tkc *t, const t_tkc_use *use,
				const t_tkc_pattern *p)
{
	const t_tkc_note	*rel;
	t_tkc_note			*n;
	uint32_t			i;

	for (i = 0; i < p->note_count; i++)
	{
		rel = &t->pnotes[p->note_first + i];
		if (t->note_count >= NOTE_CAP)
		{
			tkc_fail_cap(t, use->line, "notes", NOTE_CAP);
			return (false);
		}
		n = &t->notes[t->note_count];
		*n = *rel;
		n->line = use->line;
		if (!tkc_pos_add(t, &use->pos, &rel->pos, &n->pos)
			|| (rel->has_end && !tkc_pos_add(t, &use->pos, &rel->end,
					&n->end)))
		{
			tkc_fail_cap(t, use->line, "measures", MEASURE_CAP - 1);
			return (false);
		}
		t->note_count++;
	}
	return (true);
}

/* a use of a pattern that is not there is an error, unless a line failed
   to read already: that line may have been the pattern */
static void	tkc_expand(t_tkc *t)
{
	const t_tkc_pattern	*p;
	uint32_t			i;

	for (i = 0; i < t->use_count; i++)
	{
		p = tkc_pattern_of(t, &t->uses[i]);
		if (p == NULL)
		{
			if (!t->failed)
				tkc_fail(t, t->uses[i].line, "no pattern is named",
					&t->uses[i].name);
			continue ;
		}
		if (p->grid == 0 ? !tkc_expand_block(t, &t->uses[i], p)
			: !tkc_expand_cells(t, &t->uses[i], p))
			return ;
	}
}

/* 5. the notes in time order (a heap sort, in place: no extra memory),
   then each against the ones before it */
static int	tkc_note_cmp(const t_tkc_note *a, const t_tkc_note *b)
{
	int	order = tkc_pos_cmp(&a->pos, &b->pos);

	if (order != 0)
		return (order);
	if (a->line != b->line)
		return (a->line < b->line ? -1 : 1);
	return (0);
}

static void	tkc_sift(t_tkc_note *list, uint32_t root, uint32_t count)
{
	t_tkc_note	swap;
	uint32_t	child;

	while (2 * root + 1 < count)
	{
		child = 2 * root + 1;
		if (child + 1 < count && tkc_note_cmp(&list[child],
				&list[child + 1]) < 0)
			child++;
		if (tkc_note_cmp(&list[root], &list[child]) >= 0)
			return ;
		swap = list[root];
		list[root] = list[child];
		list[child] = swap;
		root = child;
	}
}

static void	tkc_notes_sort(t_tkc_note *list, uint32_t count)
{
	t_tkc_note	swap;
	uint32_t	i;

	for (i = count / 2; i > 0; i--)
		tkc_sift(list, i - 1, count);
	for (i = count; i > 1; i--)
	{
		swap = list[0];
		list[0] = list[i - 1];
		list[i - 1] = swap;
		tkc_sift(list, 0, i - 1);
	}
}

/* two notes at one position, or a note inside a roll or balloon: after
   its start and before its end (a note may stand at the end itself). The
   error names the line written later of the two */
static void	tkc_notes_check(t_tkc *t)
{
	const t_tkc_note	*n;
	const t_tkc_note	*reach = NULL;
	uint32_t			i;
	uint32_t			late;

	for (i = 0; i < t->note_count; i++)
	{
		n = &t->notes[i];
		if (i > 0 && tkc_pos_cmp(&t->notes[i - 1].pos, &n->pos) == 0)
		{
			late = n->line > t->notes[i - 1].line
				? n->line : t->notes[i - 1].line;
			tkc_fail_pos(t, late, "two notes at", &n->pos);
		}
		else if (reach != NULL && tkc_pos_cmp(&n->pos, &reach->end) < 0)
		{
			late = n->line > reach->line ? n->line : reach->line;
			tkc_fail_pos(t, late, "a note inside a roll or balloon at",
				&n->pos);
		}
		if (n->has_end && (reach == NULL || tkc_pos_cmp(&n->end,
					&reach->end) > 0))
			reach = n;
	}
}

/* everything, in the order the rules ask. False when a rule was broken
   (the error says which, at the lowest line). The checks go on after a
   broken line, over what was read well */
bool	tkc_fix(t_tkc *t)
{
	tkc_bars_build(t);
	tkc_beats_check(t);
	tkc_events_check(t);
	tkc_expand(t);
	tkc_notes_sort(t->notes, t->note_count);
	tkc_notes_check(t);
	return (!t->failed);
}
