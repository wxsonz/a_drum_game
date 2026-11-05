/* B9 + B4 (caps): over a cap, init refuses as B4 does with chart.tkc as the
   file, and no line: `chart.tkc: course 'Oni' has more than 20480 notes`.
   Exactly at a cap is fine. Notes from
   `use` count; a measure number of MEASURE_CAP (1024) or more is over. */
#include "tkc_test.h"

/* the cap refusals have no line (CHART_FORMAT.md 6b): `chart.tkc: <text>` */
static const char	*cap_text(const char *text)
{
	if (!starts_with(text, "chart.tkc: ") || starts_with(text, "chart.tkc: line "))
		return (NULL);
	return (text + strlen("chart.tkc: "));
}

static void	over(const char *what, const char *want_tail)
{
	t_chart			chart;
	t_core_error	err;
	const char		*tail;

	if (run_tkc(&chart, &err))
		fail_fmt(__FILE__, __LINE__, what, "accepted", "refused");
	tail = cap_text(err.text);
	if (tail == NULL || strncmp(tail, want_tail, strlen(want_tail)) != 0)
		fail_fmt(__FILE__, __LINE__, what, err.text, want_tail);
}

static void	slot_notes(unsigned count)
{
	unsigned	i;

	for (i = 0; i < count; i++)
		tkc_add_slot_note(i, (i % 2) ? 'k' : 'd');
}

int	main(void)
{
	t_chart		chart;
	unsigned	i;
	char		line[64];

	/* exactly NOTE_CAP notes, then one over */
	tkc_make(TKC_T120 "notes\n");
	slot_notes(NOTE_CAP);
	TKC_ACCEPT("exactly NOTE_CAP notes", &chart);
	CHECK_U(tkc_course(&chart)->note_count, NOTE_CAP, "note_count at the cap");
	CHECK_U(chart.note_count, NOTE_CAP, "chart.note_count at the cap");
	tkc_make(TKC_T120 "notes\n");
	slot_notes(NOTE_CAP + 1);
	over("NOTE_CAP + 1 notes", "course 'Oni' has more than 20480 notes");

	/* the course is named by its kind */
	tkc_begin("kind", "ura");
	tja_add(TKC_T120 "notes\n");
	slot_notes(NOTE_CAP + 1);
	over("the ura course", "course 'Edit' has more than 20480 notes");
	tkc_begin("kind", "easy");
	tja_add(TKC_T120 "notes\n");
	slot_notes(NOTE_CAP + 1);
	over("the easy course", "course 'Easy' has more than 20480 notes");

	/* notes from uses count: 2560 uses of 8 cells fit, and one more note does not */
	tkc_make(TKC_T120 "pattern P 1/8 d d d d d d d d\n");
	for (i = 0; i < NOTE_CAP / 8; i++)
	{
		snprintf(line, sizeof line, "use P %u:%u\n", i / 4 + 1, i % 4);
		tja_add(line);
	}
	tja_add("notes\n");
	TKC_ACCEPT("NOTE_CAP notes from uses", &chart);
	CHECK_U(tkc_course(&chart)->note_count, NOTE_CAP, "note_count from uses");
	tja_add("700:0 k\n");
	over("NOTE_CAP notes from uses and one written", "course 'Oni' has more than 20480 notes");

	/* measure numbers run 1..1023: a note, a roll start, a use in bar 1024 */
	tkc_make(TKC_T120 "notes\n1023:3+191/192 d\n");
	TKC_ACCEPT("bar 1023", &chart);
	tkc_make(TKC_T120 "notes\n1024:0 d\n");
	over("a note in bar 1024", "course 'Oni' has more than ");
	tkc_make(TKC_T120 "notes\n1:0 d\n2000:0 k\n");
	over("a note in bar 2000", "course 'Oni' has more than ");
	tkc_make(TKC_T120 "pattern A 1/4 d\nuse A 1024:0\nnotes\n");
	over("a use in bar 1024", "course 'Oni' has more than ");
	tkc_make(TKC_T120 "notes\n1:0 d\n");
	tja_add("4294967296:0 d\n");
	{
		t_core_error	err;

		CHECK(!run_tkc(&chart, &err), "a bar number that does not fit 32 bits");
		CHECK(starts_with(err.text, "chart.tkc: "), "...is refused as chart.tkc: ...");
	}
	return (0);
}
