/* B9: the first broken rule refuses init (`chart.tkc: line N: <what>`), N
   counted in lines of the file as written: LF or CRLF, blank and comment
   lines and the last line without a newline all count. */
#include "tkc_test.h"

int	main(void)
{
	t_chart	chart;
	int		i;
	char	line[64];

	/* two errors: the first, in file order, is the one named */
	TKC_REFUSE_BODY("two bad notes", TKC_T120 "notes\n1:9 d # @@\n2:9 d\n");
	TKC_REFUSE_BODY("bad tempo, then a bad note", "tempo 1:0 0 # @@\nnotes\n1:9 d\n");
	TKC_REFUSE_BODY("bad meter, then a bad scroll", TKC_T120 "meter 2 0/4 # @@\nscroll 1:0 0\nnotes\n1:0 d\n");
	TKC_REFUSE_BODY("bad note, then two notes at a place",
		TKC_T120 "notes\n1:0 d\n1:1 x # @@\n2:0 d\n2:0 k\n");
	tkc_begin("id", "nope");
	tja_add(TKC_T120 "notes\n1:9 d\n");
	TKC_REFUSE("a bad id in the header and a bad note after it", 2);
	tkc_begin("level", "99");
	tja_add("colour: red\n" TKC_T120 "notes\n");
	TKC_REFUSE("two header errors", 10);

	/* one error far down a long, valid file: the whole file is refused */
	tkc_make(TKC_T120 "notes\n");
	for (i = 1; i <= 300; i++)
	{
		snprintf(line, sizeof line, "%d:0 d\n", i);
		tja_add(line);
	}
	TKC_ACCEPT("300 notes", &chart);
	tja_add("301:0 d\n301:0 k\n");
	TKC_REFUSE_PINNED("one error after 300 good notes", 11 + 1 + 1 + 300 + 2, "two notes at 301:0");

	/* the line number counts blank lines and comments */
	tkc_make("\n\n# a comment\n\n" TKC_T120 "\n# more\nnotes\n\n1:0 d\n\n1:0 k\n");
	TKC_REFUSE_PINNED("blank and comment lines count", 23, "two notes at 1:0");

	/* CRLF: the same lines, the same number */
	tkc_make(TKC_T120 "notes\n1:0 d\n1:0 k\n");
	TKC_REFUSE_PINNED("LF", 15, "two notes at 1:0");
	tja_reset();
	tja_add("taiko-chart 1\r\nid: " TKC_ID "\r\ntitle: t\r\naudio: a.ogg\r\n"
		"audio-sha256: " TKC_SHA "\r\nrate: 48000\r\noffset: 0\r\nname: n\r\n"
		"kind: oni\r\nlevel: 7\r\nsource: made\r\ntempo 1:0 120\r\nnotes\r\n"
		"1:0 d\r\n1:0 k\r\n");
	TKC_REFUSE_PINNED("CRLF", 15, "two notes at 1:0");

	/* the last line has no newline */
	tkc_make(TKC_T120 "notes\n1:0 d\n1:0 k");
	TKC_REFUSE_PINNED("error on the last line, no newline", 15, "two notes at 1:0");
	tkc_make(TKC_T120 "notes\n1:0 d\n1:9 k");
	TKC_REFUSE("bad position on the last line, no newline", 15);
	return (0);
}
