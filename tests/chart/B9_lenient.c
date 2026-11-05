/* B9 (CHART_FORMAT.md 6b, decided 2026-11-05): what is OK. Lines may start
   with blanks; timing, pattern, use and section lines may come in any
   order before `notes`; a `use` may come before its `pattern`; cells may
   run across a bar line; `notes` may have no lines; a note exactly at a
   roll's or balloon's end; "quoted" text values, and a `#` in an unquoted
   value starts a comment; valid UTF-8 up to U+10FFFF (and the ends of the
   forms); two timing lines of different kinds at one position; touching
   gogo ranges; a one-bar section; HITS 4294967295. */
#include "tkc_test.h"

#define END "notes\n1:0 d\n"
#define T120 TKC_T120

int	main(void)
{
	t_chart		chart;
	unsigned	i;
	char		what[96];
	char		value[64];
	static const char *const	valid[] = {
		"\xC2\x80", "\xDF\xBF", "\xE0\xA0\x80", "\xED\x9F\xBF", "\xEE\x80\x80",
		"\xEF\xBF\xBF", "\xF0\x90\x80\x80", "\xF4\x8F\xBF\xBF",
	};

	/* leading blanks on every kind of line but the first */
	tja_reset();
	tja_add("taiko-chart 1\n"
		"  id: " TKC_ID "\n\ttitle: t\n \t audio: a.ogg\n"
		"   audio-sha256: " TKC_SHA "\n rate: 48000\n offset: 0\n name: n\n"
		" kind: oni\n level: 7\n source: made\n"
		"  tempo 1:0 120\n\tmeter 2 6/8\n   scroll 3:0 2\n  gogo 3:0 - 4:0\n"
		" barline 3 off\n  pattern A 1/4 d k\n  use A 1:0\n  section a 1-2\n"
		"  notes\n   2:0 d\n\t3:5 k\n");
	TKC_SNAP("leading blanks", &g_snap_a);
	tkc_make("tempo 1:0 120\nmeter 2 6/8\nscroll 3:0 2\ngogo 3:0 - 4:0\n"
		"barline 3 off\npattern A 1/4 d k\nuse A 1:0\nsection a 1-2\n"
		"notes\n2:0 d\n3:5 k\n");
	TKC_SNAP("no leading blanks", &g_snap_b);
	SNAP_SAME("leading blanks change nothing", &g_snap_a, &g_snap_b);
	CHECK_U(g_snap_a.course.note_count, 4, "2 from the use, 2 written");

	/* any order before `notes`; a use before its pattern */
	tkc_make("use A 1:0 2:2\nsection a 1-4\nscroll 2:0 2\npattern A 1/2 d k\n"
		"gogo 1:0 - 2:0\nmeter 2 3/4\ntempo 1:0 90\nnotes\n3:0 D\n");
	TKC_SNAP("everything in a mixed order", &g_snap_a);
	tkc_make("tempo 1:0 90\nmeter 2 3/4\ngogo 1:0 - 2:0\npattern A 1/2 d k\n"
		"scroll 2:0 2\nsection a 1-4\nuse A 1:0 2:2\nnotes\n3:0 D\n");
	TKC_SNAP("everything in the other order", &g_snap_b);
	SNAP_SAME("a use before its pattern, any order", &g_snap_a, &g_snap_b);
	CHECK_U(g_snap_a.course.note_count, 5, "2 uses of 2, one written");

	/* cells across a bar line, an empty `notes` */
	tkc_make(T120 "pattern P 1/1 d k D K\nuse P 1:2\nnotes\n");
	TKC_ACCEPT("cells across a bar line", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 4, "4 notes");
	CHECK_NOTE(&chart, 2, CHART_DON_BIG, 2.0, 2);
	CHECK_NOTE(&chart, 3, CHART_KA_BIG, 2.5, 2);
	tkc_make(T120 "notes\n");
	TKC_ACCEPT("notes with no lines", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 0, "no notes");
	CHECK_U(tkc_course(&chart)->measure_count, 1, "bar 1 only");
	tkc_make(T120 "notes");
	TKC_ACCEPT("notes with no lines, no final newline", &chart);

	/* a note exactly at a roll's or balloon's end */
	tkc_make(T120 "notes\n2:0 roll to 2:2\n2:2 d\n3:0 balloon 4 to 3:3\n3:3 k\n"
		"4:0 ROLL to 5:0\n5:0 D\n");
	TKC_ACCEPT("a note at a roll's end", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 6, "6 notes");
	CHECK_NOTE(&chart, 0, CHART_ROLL, 2.0, 2);
	CHECK_NOTE(&chart, 1, CHART_DON, 3.0, 2);
	CHECK_NEAR(tkc_note(&chart, 0)->end_s, 3.0, "roll end at the note");
	CHECK_NOTE(&chart, 3, CHART_KA, 5.5, 3);
	CHECK_NOTE(&chart, 5, CHART_DON_BIG, 8.0, 5);
	/* ... written before the roll, and by a use */
	tkc_make(T120 "notes\n2:2 d\n2:0 roll to 2:2\n");
	TKC_ACCEPT("note at a roll's end, written first", &chart);
	tkc_make(T120 "pattern A 1/1 d\nuse A 2:2\nnotes\n2:0 roll to 2:2\n");
	TKC_ACCEPT("a use at a roll's end", &chart);
	/* a note at its start is still two notes at a place */
	TKC_REFUSE_BODY_PINNED("a note at a roll's start is still an error",
		T120 "notes\n2:0 roll to 2:2\n2:0 d # @@\n", "two notes at 2:0");

	/* quoted text values; a # in an unquoted value is a comment */
	tkc_begin("title", "\"My # song\"");
	tja_add(T120 END);
	TKC_ACCEPT("quoted title with #", &chart);
	tkc_begin("name", "\"my Oni\"");
	tja_add(T120 END);
	TKC_ACCEPT("quoted name", &chart);
	CHECK_S(tkc_course(&chart)->name, "Oni", "kind decides the name");
	tkc_begin("title", "My # song");
	tja_add(T120 END);
	TKC_ACCEPT("# in an unquoted title starts a comment", &chart);
	tkc_begin("title", "My song # with a comment");
	tja_add(T120 END);
	TKC_ACCEPT("comment after a title", &chart);
	tkc_begin("audio", "\"song one.ogg\"");
	tja_add("artist: \"Some # Band\"\ncreator: \"wxz\"\n" T120 END);
	TKC_ACCEPT("quoted audio, artist, creator", &chart);
	/* a comment hides what would be wrong after it */
	tkc_begin("name", "fine # level: 99 is only a comment");
	tja_add(T120 END);
	TKC_ACCEPT("what follows # is not read", &chart);

	/* different kinds at one position are fine */
	tkc_make("tempo 1:0 120\ntempo 3:0 100\nscroll 3:0 2\nmeter 3 6/8\n"
		"barline 3 off\ngogo 3:0 - 4:0\nscroll 1:0 1\nmeter 1 4/4\nbarline 1 on\n"
		"notes\n3:0 d\n");
	TKC_ACCEPT("every kind at bar 3 and bar 1", &chart);
	CHECK_D(tkc_note(&chart, 0)->bpm, 100, "bpm at 3:0");
	CHECK_D(tkc_note(&chart, 0)->scroll, 2, "scroll at 3:0");
	CHECK_U(tkc_note(&chart, 0)->gogo, 1, "gogo at 3:0");

	/* touching gogo ranges, a one-bar section */
	tkc_make(T120 "gogo 1:0 - 2:0\ngogo 2:0 - 3:0\ngogo 4:1 - 4:3\nsection a 5-5\n"
		"notes\n1:0 d\n2:0 d\n3:0 d\n4:1 d\n4:3 d\n");
	TKC_ACCEPT("touching gogo ranges", &chart);
	CHECK_U(tkc_note(&chart, 0)->gogo, 1, "1:0");
	CHECK_U(tkc_note(&chart, 1)->gogo, 1, "2:0, second range");
	CHECK_U(tkc_note(&chart, 2)->gogo, 0, "3:0");
	CHECK_U(tkc_note(&chart, 3)->gogo, 1, "4:1");
	CHECK_U(tkc_note(&chart, 4)->gogo, 0, "4:3");

	/* the largest balloon */
	tkc_make(T120 "notes\n1:0 balloon 4294967295 to 1:2\n2:0 balloon 1 to 2:1\n");
	TKC_ACCEPT("HITS 4294967295", &chart);
	CHECK_U(tkc_note(&chart, 0)->count, 4294967295u, "count 4294967295");

	/* a source of each kind, and a rate of 1 */
	for (i = 0; i < 3; i++)
	{
		static const char *const src[] = {"made", "tja", "osu  with   text # and a comment"};

		tkc_begin("source", src[i]);
		tja_add(T120 END);
		snprintf(what, sizeof what, "source %s", src[i]);
		TKC_ACCEPT(what, &chart);
	}
	tkc_begin("rate", "1");
	tja_add(T120 END);
	TKC_ACCEPT("rate 1", &chart);
	CHECK_D(chart.offset_s, 0.0, "offset 0 at rate 1");

	/* valid UTF-8, each form at its edges, in a title and a comment */
	for (i = 0; i < sizeof valid / sizeof valid[0]; i++)
	{
		snprintf(what, sizeof what, "valid UTF-8 form %u", i);
		snprintf(value, sizeof value, "a%sb", valid[i]);
		tkc_begin("title", value);
		tja_add(T120 "# ");
		tja_add(valid[i]);
		tja_add("\n" END);
		TKC_ACCEPT(what, &chart);
	}

	/* a `|` of its own between cells, at both ends */
	tkc_make(T120 "pattern A 1/4 | d | k |\nuse A 1:0\nnotes\n");
	TKC_ACCEPT("| as its own word", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 2, "2 notes");

	/* a comment or blank line after the last note */
	tkc_make(T120 END "\n# the end\n   \n");
	TKC_ACCEPT("comment and blanks after the notes", &chart);
	return (0);
}
