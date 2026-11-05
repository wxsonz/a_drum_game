/* B7: chart.tkc is read into one course. Its name and base are the kind
   written as Easy, Normal, Hard, Oni, Edit (ura); level is the level as
   written; bpm is the tempo at 1:0. No branches, no groups.
   Spec: CHART_FORMAT.md section 2 (kind, level, name), section 4 (tempo). */
#include "tkc_test.h"

static void	one_kind(const char *kind, const char *name)
{
	t_chart				chart;
	const t_chart_course	*co;
	char				what[64];

	tkc_begin("kind", kind);
	tja_add("tempo 1:0 182.5\nnotes\n1:0 d\n");
	TKC_ACCEPT(kind, &chart);
	snprintf(what, sizeof what, "kind %s: course_count", kind);
	CHECK_U(chart.course_count, 1, what);
	co = tkc_course(&chart);
	snprintf(what, sizeof what, "kind %s: name", kind);
	CHECK_S(co->name, name, what);
	snprintf(what, sizeof what, "kind %s: base", kind);
	CHECK_S(co->base, name, what);
	snprintf(what, sizeof what, "kind %s: level", kind);
	CHECK_S(co->level, "7", what);
	snprintf(what, sizeof what, "kind %s: bpm", kind);
	CHECK_D(co->bpm, 182.5, what);
	CHECK_U(co->note_first, 0, "note_first");
	CHECK_U(co->note_count, 1, "note_count");
	CHECK_U(co->measure_first, 0, "measure_first");
	CHECK_U(co->group_first, 0, "group_first");
	CHECK_U(co->group_count, 0, "group_count: no branches in version 1");
	CHECK_U(chart.note_count, 1, "chart.note_count");
	CHECK_U(chart.group_count, 0, "chart.group_count");
}

static void	one_level(const char *level)
{
	t_chart	chart;

	tkc_begin("level", level);
	tja_add(TKC_T120 "notes\n1:0 d\n");
	TKC_ACCEPT(level, &chart);
	CHECK_S(tkc_course(&chart)->level, level, "level as written");
}

int	main(void)
{
	t_chart	chart;

	one_kind("easy", "Easy");
	one_kind("normal", "Normal");
	one_kind("hard", "Hard");
	one_kind("oni", "Oni");
	one_kind("ura", "Edit");
	one_level("1");
	one_level("10");
	one_level("20");

	/* the course's name is the kind, never the difficulty's own name */
	tkc_begin("name", "my very own difficulty name");
	tja_add(TKC_T120 "notes\n1:0 d\n");
	TKC_ACCEPT("name text", &chart);
	CHECK_S(tkc_course(&chart)->name, "Oni", "name from kind, not from name:");
	tkc_begin("name", "Easy");
	tja_add(TKC_T120 "notes\n1:0 d\n");
	TKC_ACCEPT("name Easy, kind oni", &chart);
	CHECK_S(tkc_course(&chart)->name, "Oni", "kind wins over name:");

	/* bpm is the tempo at 1:0, not a later one */
	tkc_make("tempo 1:0 90\ntempo 2:0 240\nnotes\n1:0 d\n");
	TKC_ACCEPT("two tempos", &chart);
	CHECK_D(tkc_course(&chart)->bpm, 90, "bpm is the tempo at 1:0");

	/* a tempo line written after the others is still the one at 1:0 */
	tkc_make("tempo 3:0 240\ntempo 1:0 90\nnotes\n1:0 d\n");
	TKC_ACCEPT("tempo at 1:0 written second", &chart);
	CHECK_D(tkc_course(&chart)->bpm, 90, "bpm: the one at 1:0 wherever written");

	/* a header level with a tab and spaces around it is trimmed */
	tkc_begin("level", "\t 7 \t");
	tja_add(TKC_T120 "notes\n1:0 d\n");
	TKC_ACCEPT("level with blanks", &chart);
	CHECK_S(tkc_course(&chart)->level, "7", "level trimmed");
	return (0);
}
