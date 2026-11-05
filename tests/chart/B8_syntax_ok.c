/* Spec section 1-2 (accepted forms): LF or CRLF line ends; `#` comments to
   the end of the line; blank lines; runs of spaces and tabs as one
   separator; no newline at the end of the file; optional keys (artist,
   preview, creator) and `x-` keys; header keys in any order; UTF-8 text;
   trailing blanks. Each form gives the same chart as the plain file. */
#include "tkc_test.h"

/* the plain file, by lines: line 0 is the magic, the next ten the header */
static const char *const	g_lines[] = {
	"taiko-chart 1",
	"id: " TKC_ID,
	"title: Test song",
	"audio: song.ogg",
	"audio-sha256: " TKC_SHA,
	"rate: 48000",
	"offset: 5184",
	"name: my Oni",
	"kind: oni",
	"level: 7",
	"source: made",
	"tempo 1:0 150",
	"meter 2 6/8",
	"scroll 3:0 1.5",
	"gogo 3:0 - 4:0",
	"pattern A 1/4 d k",
	"use A 1:0",
	"notes",
	"1:2 D",
	"2:3+1/2 roll to 3:1",
	"3:3 balloon 7 to 4:0+1/2",
	"4:3 k",
};

#define LINE_COUNT (sizeof g_lines / sizeof g_lines[0])

typedef struct s_form
{
	const char	*what;
	const char	*eol;		/* line end */
	const char	*sep;		/* between the words of a command line */
	const char	*tail;		/* after each line but the first */
	const char	*between;	/* a line after each line but the first */
	bool		final_eol;
}	t_form;

/* the header lines (1..10) keep their blanks; command lines are written
   with `sep` between their words */
static void	add_line(unsigned i, const char *sep)
{
	const char	*p;
	char		one[2];

	one[1] = '\0';
	for (p = g_lines[i]; *p != '\0'; p++)
	{
		if (*p == ' ' && i > 10)
		{
			tja_add(sep);
			continue ;
		}
		one[0] = *p;
		tja_add(one);
	}
}

static void	build(const t_form *f)
{
	unsigned	i;

	tja_reset();
	for (i = 0; i < LINE_COUNT; i++)
	{
		if (i == 0)
			tja_add(g_lines[0]);
		else
		{
			add_line(i, f->sep);
			tja_add(f->tail);
		}
		if (i + 1 < LINE_COUNT || f->final_eol)
			tja_add(f->eol);
		if (i > 0 && i + 1 < LINE_COUNT)
			tja_add(f->between);
	}
}

int	main(void)
{
	static const t_form	forms[] = {
		{"plain", "\n", " ", "", "", true},
		{"CRLF", "\r\n", " ", "", "", true},
		{"no final newline", "\n", " ", "", "", false},
		{"CRLF, no final newline", "\r\n", " ", "", "", false},
		{"tabs between words", "\n", "\t", "", "", true},
		{"runs of blanks", "\n", " \t  \t ", "", "", true},
		{"trailing blanks", "\n", " ", "   \t", "", true},
		{"trailing comment", "\n", " ", "   # a comment, 1:0 d", "", true},
		{"comment, no gap", "\n", " ", " #x", "", true},
		{"comment lines between", "\n", " ", "", "# a whole comment line\n", true},
		{"blank lines between", "\n", " ", "", "\n", true},
		{"blank and comment lines, CRLF", "\r\n", "  ", " # c", "\r\n# note\r\n \t \r\n", true},
	};
	unsigned	i;
	t_chart		chart;

	build(&forms[0]);
	TKC_SNAP("plain", &g_snap_a);
	CHECK_U(g_snap_a.course.note_count, 6, "plain: 2 from the use, 4 written");
	CHECK_U(g_snap_a.course.measure_count, 4, "plain: 4 bars");
	CHECK_D(g_snap_a.course.bpm, 150, "plain: bpm");
	CHECK_D(g_snap_a.offset_s, -5184.0 / 48000.0, "plain: offset_s");
	for (i = 1; i < sizeof forms / sizeof forms[0]; i++)
	{
		build(&forms[i]);
		TKC_SNAP(forms[i].what, &g_snap_b);
		SNAP_SAME(forms[i].what, &g_snap_a, &g_snap_b);
	}

	/* optional header keys, x- keys, any order, UTF-8 */
	tja_reset();
	tja_add("taiko-chart 1\n"
		"source: tja converted from the maker's file\n"
		"level: 7\n"
		"kind: oni\n"
		"name: ゆうやけ Oni\n"
		"offset: 5184\n"
		"rate: 48000\n"
		"audio-sha256: " TKC_SHA "\n"
		"audio: 1・2・3.ogg\n"
		"title: 1・2・3\n"
		"artist: After the Rain\n"
		"creator: wxz\n"
		"preview: 1823616\n"
		"x-maker-version: 0.3 (made on a Tuesday)\n"
		"x-: nothing\n"
		"id: " TKC_ID "\n"
		TKC_T120 "notes\n1:0 d\n");
	TKC_ACCEPT("optional keys, any order, UTF-8, x- keys", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 1, "note_count");
	CHECK_S(tkc_course(&chart)->name, "Oni", "kind oni");
	CHECK_D(chart.offset_s, -5184.0 / 48000.0, "offset_s");

	/* `source` may be followed by free text for each of its three words */
	tkc_begin("source", "osu from a file called a.osu");
	tja_add(TKC_T120 "notes\n1:0 d\n");
	TKC_ACCEPT("source osu text", &chart);
	tkc_begin("source", "tja");
	tja_add(TKC_T120 "notes\n1:0 d\n");
	TKC_ACCEPT("source tja", &chart);

	/* a header value may hold a # inside quotes? no: text runs to the end of
	   the line, and a comment may follow it */
	tkc_begin("title", "Song # with a comment after");
	tja_add(TKC_T120 "notes\n1:0 d\n");
	TKC_ACCEPT("comment after a header value", &chart);

	/* a comment after the last line, with no newline */
	tkc_make(TKC_T120 "notes\n1:0 d # the end");
	TKC_ACCEPT("comment on the last line", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 1, "note_count");

	/* the magic line is the first line, and a comment follows it only on
	   later lines: a file may end with blank lines and comments */
	tkc_make(TKC_T120 "notes\n1:0 d\n\n\n# end\n\n");
	TKC_ACCEPT("trailing blank lines", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 1, "note_count");
	return (0);
}
