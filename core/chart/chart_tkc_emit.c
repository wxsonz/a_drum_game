/* core/chart/chart_tkc_emit.c: a chart.tkc's positions turned into seconds,
   once per note, and the chart.* arrays filled (game/CHART_FORMAT.md
   section 4). See core/chart/CONTRACT.md B8 */
#include <string.h>
#include "chart/chart_internal.h"

/* 1. the last event at or before a position, or NULL when none is. The
   lists are in position order (tkc_fix) */
static const t_tkc_event	*tkc_at(const t_tkc_event *list, uint32_t count,
								const t_tkc_pos *pos)
{
	uint32_t	low = 0;
	uint32_t	high = count;
	uint32_t	mid;

	while (low < high)
	{
		mid = (low + high) / 2;
		if (tkc_pos_cmp(&list[mid].pos, pos) <= 0)
			low = mid + 1;
		else
			high = mid;
	}
	if (low == 0)
		return (NULL);
	return (&list[low - 1]);
}

/* 2. a position in quarter notes from bar 1: its bar's start, then its
   beats of 4/DEN quarter notes each */
double	tkc_quarters(const t_tkc *t, const t_tkc_pos *pos)
{
	const t_tkc_bar	*bar = &t->bars[pos->bar];
	double			beats;

	beats = (double)pos->beat + (double)pos->num / (double)pos->den;
	return (bar->q + beats * (4.0 / (double)bar->den));
}

/* the seconds of a position: its tempo's start in seconds, plus the
   quarter notes since at 60 / BPM seconds each. BPM counts quarter notes */
double	tkc_time(const t_tkc *t, const t_tkc_pos *pos)
{
	const t_tkc_event	*tempo = tkc_at(t->tempos, t->tempo_count, pos);

	return (tempo->t + (tkc_quarters(t, pos) - tempo->q) * 60.0
		/ tempo->value);
}

/* each tempo line's own place, from the one before it */
static void	tkc_tempo_times(t_tkc *t)
{
	t_tkc_event	*e;
	uint32_t	i;

	for (i = 0; i < t->tempo_count; i++)
	{
		e = &t->tempos[i];
		e->q = tkc_quarters(t, &e->pos);
		e->t = 0.0;
		if (i > 0)
			e->t = e[-1].t + (e->q - e[-1].q) * 60.0 / e[-1].value;
	}
}

/* 3. go-go: on from a gogo line's first position up to its second */
static uint8_t	tkc_gogo_at(const t_tkc *t, const t_tkc_pos *pos)
{
	uint32_t	i;

	for (i = 0; i < t->gogo_count; i++)
		if (tkc_pos_cmp(&t->gogos[i].from, pos) <= 0
			&& tkc_pos_cmp(pos, &t->gogos[i].to) < 0)
			return (1);
	return (0);
}

static double	tkc_scroll_at(const t_tkc *t, const t_tkc_pos *pos)
{
	const t_tkc_event	*scroll = tkc_at(t->scrolls, t->scroll_count, pos);

	if (scroll == NULL)
		return (1.0);
	if (scroll->ease)
		return (tkc_curve_speed(t, scroll, pos));
	return (scroll->value);
}

/* 4. one note, from its place in the sorted list */
static void	tkc_note_out(const t_tkc *t, const t_tkc_note *src,
				t_chart_note *dst)
{
	memset(dst, 0, sizeof *dst);
	dst->kind = src->kind;
	dst->t_s = tkc_time(t, &src->pos);
	if (src->has_end)
	{
		dst->end_s = tkc_time(t, &src->end);
		dst->has_end = 1;
	}
	dst->bpm = tkc_at(t->tempos, t->tempo_count, &src->pos)->value;
	dst->scroll = tkc_scroll_at(t, &src->pos);
	dst->measure = src->pos.bar;
	dst->group = -1;
	dst->count = src->count;
	dst->branch = CHART_BRANCH_NONE;
	dst->gogo = tkc_gogo_at(t, &src->pos);
}

/* 5. one measure per bar, from bar 1 to `last`. The `barline` lines change
   nothing here (the TJA reader ignores #BARLINEOFF the same way) */
static uint32_t	tkc_measures_out(const t_tkc *t, uint32_t last,
					t_chart_measure *out)
{
	t_tkc_pos	pos;
	uint32_t	bar;

	pos.beat = 0;
	pos.num = 0;
	pos.den = 1;
	for (bar = 1; bar <= last; bar++)
	{
		pos.bar = bar;
		out[bar - 1].t_s = tkc_time(t, &pos);
		out[bar - 1].bpm = tkc_at(t->tempos, t->tempo_count, &pos)->value;
		out[bar - 1].scroll = tkc_scroll_at(t, &pos);
		out[bar - 1].m = bar;
		out[bar - 1].gogo = tkc_gogo_at(t, &pos);
	}
	return (last);
}

void	tkc_emit(t_tkc *t, const t_tkc_out *out)
{
	t_chart_course	*course = out->course;
	t_chart_note	*notes = out->notes;
	t_tkc_pos	after;
	uint32_t	last = 1;
	uint32_t	i;

	/* 1. the tempo map's own times, then each note's, once; the last bar
	   is the last that holds a note's start or a roll's or balloon's end,
	   or the `end` line's bar when that is later (bar 1 with neither) */
	tkc_tempo_times(t);
	for (i = 0; i < t->note_count; i++)
	{
		tkc_note_out(t, &t->notes[i], &notes[i]);
		if (t->notes[i].pos.bar > last)
			last = t->notes[i].pos.bar;
		if (t->notes[i].has_end && t->notes[i].end.bar > last)
			last = t->notes[i].end.bar;
	}
	if (t->end_bar > last)
		last = t->end_bar;
	/* 2. the measures, and the course's end: the time after the last one */
	memset(course, 0, sizeof *course);
	course->measure_count = tkc_measures_out(t, last, out->measures);
	after.bar = last + 1;
	after.beat = 0;
	after.num = 0;
	after.den = 1;
	course->end_s = tkc_time(t, &after);
	/* 3. the course: named by its kind */
	chart_text_copy(course->name, CHART_TEXT_CAP,
		tkc_lit(tkc_kind_name(t->kind)));
	chart_text_copy(course->base, CHART_TEXT_CAP,
		tkc_lit(tkc_kind_name(t->kind)));
	chart_text_copy(course->level, CHART_TEXT_CAP, t->level);
	course->bpm = t->tempos[0].value;
	course->note_count = t->note_count;
}
