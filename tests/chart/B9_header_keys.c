/* B9 (spec section 2): the header's keys. Every required key must be there
   (id, title, audio, audio-sha256, rate, offset, name, kind, level,
   source); unknown keys are errors, `x-` keys are kept and ignored;
   the header comes before the first other line. Optional keys (artist,
   preview, creator) may be left out.
   A missing key names the last header line (CHART_FORMAT.md 6b). */
#include "tkc_test.h"

int	main(void)
{
	t_chart		chart;
	unsigned	i;
	char		what[64];

	for (i = 0; i < 10; i++)
	{
		snprintf(what, sizeof what, "missing %s", g_tkc_keys[i]);
		TKC_REFUSE_MISSING(what, g_tkc_keys[i]);
	}

	/* with optional keys, a blank and a comment line after the last key, the
	   last header line is the last `key: value` line (line 11 here) */
	tkc_begin("id", NULL);
	tja_add("artist: someone\n\n# a comment\n" TKC_T120 "notes\n1:0 d\n");
	TKC_REFUSE("missing id, optional key last", 11);
	tkc_begin("level", NULL);
	tja_add("x-tool: maker 1\ncreator: wxz\n\n\n" TKC_T120 "notes\n1:0 d\n");
	TKC_REFUSE("missing level, two optional keys last", 12);

	/* the optional keys may all be left out (the ten above are all there is) */
	tkc_make(TKC_T120 "notes\n1:0 d\n");
	TKC_ACCEPT("no optional keys", &chart);

	/* unknown keys: refused at their line (12, after the ten keys) */
	tkc_begin(NULL, NULL);
	tja_add("colour: red\n" TKC_T120 "notes\n1:0 d\n");
	TKC_REFUSE("unknown key colour", 12);
	tkc_begin(NULL, NULL);
	tja_add("bpm: 120\n" TKC_T120 "notes\n1:0 d\n");
	TKC_REFUSE("unknown key bpm (the tempo is a line)", 12);
	tkc_begin(NULL, NULL);
	tja_add("artist: someone\nxx-key: v\n" TKC_T120 "notes\n1:0 d\n");
	TKC_REFUSE("xx- is not x-", 13);
	tkc_begin(NULL, NULL);
	tja_add("X-key: v\n" TKC_T120 "notes\n1:0 d\n");
	TKC_REFUSE("X- is not x-", 12);

	/* x- keys are kept and ignored */
	tkc_begin(NULL, NULL);
	tja_add("x-one: 1\nx-two: two words # and a comment\nx-3: v\n" TKC_T120
		"notes\n1:0 d\n");
	TKC_ACCEPT("x- keys", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 1, "note_count");

	/* a header key after the chart began is an error (line 13: after
	   the tempo line; line 15: under notes) */
	tkc_make(TKC_T120 "title: late\nnotes\n1:0 d\n");
	TKC_REFUSE("title after tempo", 13);
	tkc_make(TKC_T120 "notes\n1:0 d\nartist: late\n");
	TKC_REFUSE("artist under notes", 15);
	tkc_make(TKC_T120 "notes\n1:0 d\nlevel: 9\n");
	TKC_REFUSE("level under notes", 15);

	/* a key line without its colon is not a key and not a command */
	tkc_begin(NULL, NULL);
	tja_add("artist someone\n" TKC_T120 "notes\n1:0 d\n");
	TKC_REFUSE("artist without colon", 12);

	/* a command word the format does not have */
	TKC_REFUSE_BODY("unknown command", TKC_T120 "bpmchange 3:0 100 # @@\nnotes\n1:0 d\n");
	TKC_REFUSE_BODY("a TJA header line", "OFFSET:-1.5 # @@\n" TKC_T120 "notes\n1:0 d\n");
	return (0);
}
