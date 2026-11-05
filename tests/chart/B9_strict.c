/* B9 (CHART_FORMAT.md 6b, decided 2026-11-05): the strict rules. Each is an
   error at its line: a header key twice; two patterns of one name; two
   timing lines of one kind at one position; gogo with its end at or before
   its start, or two overlapping gogo ranges; a section with a reversed
   range or an empty label; HITS above 4294967295; rate 0 or below; numbers
   in exponent form; any line after `notes` that is not a note; a `source`
   whose first word is not exactly made, tja or osu; pattern cells not
   one-character words (`d|k`); invalid UTF-8 (overlong forms, surrogates,
   beyond U+10FFFF). The accepted side is in B9_lenient. */
#include "tkc_test.h"

#define END "notes\n1:0 d\n"
#define T120 TKC_T120

typedef struct s_case
{
	const char	*what;
	const char	*body;
}	t_case;

static const t_case	g_bad[] = {
	/* a pattern name twice */
	{"pattern name twice", T120 "pattern A 1/4 d k\npattern A 1/2 k d # @@\n" END},
	{"pattern name twice, same rhythm", T120 "pattern A 1/4 d k\npattern A 1/4 d k # @@\n" END},
	{"pattern name twice, one between", T120 "pattern A 1/4 d\npattern B 1/4 k\npattern A 1/4 D # @@\n" END},
	/* two timing lines of one kind at one position */
	{"two tempos at 1:0", "tempo 1:0 120\ntempo 1:0 130 # @@\n" END},
	{"two tempos at 1:0, same BPM", "tempo 1:0 120\ntempo 1:0 120 # @@\n" END},
	{"two tempos at 3:0", T120 "tempo 3:0 100\ntempo 3:0 110 # @@\n" END},
	{"two tempos at 3:1+1/2", T120 "tempo 3:1+1/2 100\ntempo 3:1+1/2 110 # @@\n" END},
	{"two tempos at one place, others between",
		T120 "tempo 3:0 100\ntempo 4:0 90\ntempo 3:0 110 # @@\n" END},
	{"two scrolls at 2:0", T120 "scroll 2:0 2\nscroll 2:0 3 # @@\n" END},
	{"two scrolls at 1:0", T120 "scroll 1:0 2\nscroll 1:0 2 # @@\n" END},
	{"two meters at bar 3", T120 "meter 3 6/8\nmeter 3 3/4 # @@\n" END},
	{"two meters at bar 3, same meter", T120 "meter 3 6/8\nmeter 3 6/8 # @@\n" END},
	{"two barlines at bar 3", T120 "barline 3 off\nbarline 3 on # @@\n" END},
	/* gogo */
	{"gogo end = start", T120 "gogo 3:0 - 3:0 # @@\n" END},
	{"gogo end before start, bars", T120 "gogo 3:0 - 2:0 # @@\n" END},
	{"gogo end before start, beats", T120 "gogo 3:1 - 3:0 # @@\n" END},
	{"gogo end a sliver before start", T120 "gogo 3:1 - 3:0+191/192 # @@\n" END},
	{"gogo ranges overlap", T120 "gogo 1:0 - 3:0\ngogo 2:0 - 4:0 # @@\n" END},
	{"gogo ranges overlap by a sliver", T120 "gogo 1:0 - 3:0+1/192\ngogo 3:0 - 4:0 # @@\n" END},
	{"gogo range nested", T120 "gogo 1:0 - 5:0\ngogo 2:0 - 3:0 # @@\n" END},
	{"gogo ranges overlap, later one written first", T120 "gogo 2:0 - 4:0\ngogo 1:0 - 3:0 # @@\n" END},
	{"gogo ranges, same start", T120 "gogo 2:0 - 3:0\ngogo 2:0 - 5:0 # @@\n" END},
	{"gogo ranges, identical", T120 "gogo 2:0 - 3:0\ngogo 2:0 - 3:0 # @@\n" END},
	/* section */
	{"section reversed", T120 "section a 8-1 # @@\n" END},
	{"section reversed by one", T120 "section a 5-4 # @@\n" END},
	{"section empty label", T120 "section \"\" 1-2 # @@\n" END},
	/* balloon hits */
	{"HITS 4294967296", "tempo 1:0 120\nnotes\n1:0 balloon 4294967296 to 1:2 # @@\n"},
	{"HITS 99999999999", "tempo 1:0 120\nnotes\n1:0 balloon 99999999999 to 1:2 # @@\n"},
	{"HITS 18446744073709551616", "tempo 1:0 120\nnotes\n1:0 balloon 18446744073709551616 to 1:2 # @@\n"},
	/* exponent numbers */
	{"tempo 1e2", "tempo 1:0 1e2 # @@\n" END},
	{"tempo 1E2", "tempo 1:0 1E2 # @@\n" END},
	{"tempo 1.5e1", "tempo 1:0 1.5e1 # @@\n" END},
	{"tempo 12e-1", "tempo 1:0 12e-1 # @@\n" END},
	{"later tempo 1e2", T120 "tempo 2:0 1e2 # @@\n" END},
	{"scroll 1e0", T120 "scroll 2:0 1e0 # @@\n" END},
	{"scroll 2E0", T120 "scroll 2:0 2E0 # @@\n" END},
	/* after `notes` only notes */
	{"tempo after notes", T120 END "tempo 2:0 100 # @@\n"},
	{"meter after notes", T120 END "meter 2 6/8 # @@\n"},
	{"scroll after notes", T120 END "scroll 2:0 2 # @@\n"},
	{"gogo after notes", T120 END "gogo 2:0 - 3:0 # @@\n"},
	{"barline after notes", T120 END "barline 2 off # @@\n"},
	{"pattern after notes", T120 END "pattern A 1/4 d k # @@\n"},
	{"use after notes", T120 "pattern A 1/4 d k\n" END "use A 2:0 # @@\n"},
	{"section after notes", T120 END "section a 1-2 # @@\n"},
	{"a second notes line", T120 END "notes # @@\n"},
	{"a header key after notes", T120 END "title: late # @@\n"},
	{"an x- key after notes", T120 END "x-late: v # @@\n"},
	{"a TJA line after notes", T120 END "COURSE:Oni # @@\n"},
	{"junk after notes, among notes", T120 "notes\n1:0 d\n2:0 k\nhello # @@\n3:0 d\n"},
	/* pattern cells are one-character words */
	{"cells d|k glued", T120 "pattern A 1/4 d|k # @@\n" END},
	{"cells d| k", T120 "pattern A 1/4 d| k # @@\n" END},
	{"cells d |k", T120 "pattern A 1/4 d |k # @@\n" END},
	{"cells |d", T120 "pattern A 1/4 |d k # @@\n" END},
	{"cells dk", T120 "pattern A 1/4 dk # @@\n" END},
	{"cells d.", T120 "pattern A 1/4 d. k # @@\n" END},
	{"cells ||", T120 "pattern A 1/4 d || k # @@\n" END},
};

static const char *const	g_utf8[] = {
	"overlong NUL C0 80", "\xC0\x80",
	"overlong slash C0 AF", "\xC0\xAF",
	"overlong 3 bytes E0 80 80", "\xE0\x80\x80",
	"overlong 4 bytes F0 80 80 80", "\xF0\x80\x80\x80",
	"surrogate D800", "\xED\xA0\x80",
	"surrogate DFFF", "\xED\xBF\xBF",
	"beyond U+10FFFF", "\xF4\x90\x80\x80",
	"five bytes", "\xF8\x88\x80\x80\x80",
	"stray continuation", "\x80",
	"0xFF", "\xFF",
	"cut 2-byte", "\xC3",
};

int	main(void)
{
	unsigned	i;
	char		what[96];
	char		value[64];

	for (i = 0; i < sizeof g_bad / sizeof g_bad[0]; i++)
		TKC_REFUSE_BODY(g_bad[i].what, g_bad[i].body);

	/* a header key written twice: the second one is the error */
	for (i = 0; i < 10; i++)
	{
		snprintf(what, sizeof what, "%s twice", g_tkc_keys[i]);
		tkc_begin(NULL, NULL);
		tja_add(g_tkc_keys[i]);
		tja_add(": ");
		tja_add(g_tkc_vals[i]);
		tja_add("\n" T120 END);
		TKC_REFUSE(what, TKC_HEAD_LINES + 1);
	}
	tkc_begin(NULL, NULL);
	tja_add("artist: a\nartist: b\n" T120 END);
	TKC_REFUSE("artist twice", 13);
	tkc_begin(NULL, NULL);
	tja_add("preview: 1\ncreator: c\npreview: 2\n" T120 END);
	TKC_REFUSE("preview twice, one key between", 14);
	tkc_begin(NULL, NULL);
	tja_add("title: Other\n" T120 END);
	TKC_REFUSE("title twice, another text", 12);

	/* rate 0 or below, at its line */
	TKC_REFUSE_KEY("rate 0", "rate", "0");
	TKC_REFUSE_KEY("rate -1", "rate", "-1");
	TKC_REFUSE_KEY("rate -44100", "rate", "-44100");
	TKC_REFUSE_KEY("rate -0", "rate", "-0");
	/* exponent forms in the header too */
	TKC_REFUSE_KEY("rate 4.8e4", "rate", "4.8e4");
	TKC_REFUSE_KEY("offset 1e3", "offset", "1e3");
	TKC_REFUSE_KEY("level 1e1", "level", "1e1");

	/* the first word of source is exactly made, tja or osu */
	TKC_REFUSE_KEY("source madeX", "source", "madeX");
	TKC_REFUSE_KEY("source made-by-hand", "source", "made-by-hand");
	TKC_REFUSE_KEY("source Made", "source", "Made");
	TKC_REFUSE_KEY("source MADE", "source", "MADE");
	TKC_REFUSE_KEY("source tjafile", "source", "tjafile x");
	TKC_REFUSE_KEY("source osu!", "source", "osu! map");
	TKC_REFUSE_KEY("source tja,", "source", "tja, then edited");
	TKC_REFUSE_KEY("source osus", "source", "osus");
	TKC_REFUSE_KEY("source from made", "source", "from made");

	/* invalid UTF-8 in the title (line 3), in an optional key, in a
	   comment of the header and of the body */
	for (i = 0; i + 1 < sizeof g_utf8 / sizeof g_utf8[0]; i += 2)
	{
		snprintf(what, sizeof what, "UTF-8: %s in the title", g_utf8[i]);
		snprintf(value, sizeof value, "a%sb", g_utf8[i + 1]);
		TKC_REFUSE_KEY(what, "title", value);
		snprintf(what, sizeof what, "UTF-8: %s in a comment", g_utf8[i]);
		tkc_make(T120 "# a comment with ");
		tja_add(g_utf8[i + 1]);
		tja_add(" in it\nnotes\n1:0 d\n");
		TKC_REFUSE(what, TKC_HEAD_LINES + 2);
		snprintf(what, sizeof what, "UTF-8: %s in a note line's comment", g_utf8[i]);
		tkc_make(T120 "notes\n1:0 d # ");
		tja_add(g_utf8[i + 1]);
		tja_add("\n");
		TKC_REFUSE(what, TKC_HEAD_LINES + 3);
	}
	return (0);
}
