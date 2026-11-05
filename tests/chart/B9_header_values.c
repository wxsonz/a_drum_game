/* B9 (spec section 2): header values. id 32 lowercase hex; audio-sha256 64
   lowercase hex; rate, offset, preview integers (offset may be negative);
   kind one of easy normal hard oni ura; level an integer 1..20; source
   made, tja or osu (free text may follow). Each refusal names the key's own
   line. */
#include "tkc_test.h"

static void	bad(const char *key, const char *value)
{
	char	what[160];

	snprintf(what, sizeof what, "%s: %s", key, value);
	TKC_REFUSE_KEY(what, key, value);
}

static void	good(const char *key, const char *value)
{
	t_chart	chart;
	char	what[160];

	snprintf(what, sizeof what, "%s: %s", key, value);
	tkc_begin(key, value);
	tja_add(TKC_T120 "notes\n1:0 d\n");
	TKC_ACCEPT(what, &chart);
}

int	main(void)
{
	t_chart	chart;

	/* id */
	good("id", "ffffffffffffffffffffffffffffffff");
	good("id", "00000000000000000000000000000000");
	bad("id", "0123456789abcdef0123456789abcde");
	bad("id", "0123456789abcdef0123456789abcdef0");
	bad("id", "0123456789ABCDEF0123456789ABCDEF");
	bad("id", "0123456789abcdefg123456789abcdef");
	bad("id", "01234567-89ab-cdef-0123-456789abcdef");
	bad("id", "0123456789abcdef 0123456789abcdef");
	bad("id", "");

	/* audio-sha256 */
	good("audio-sha256", "0000000000000000000000000000000000000000000000000000000000000000");
	bad("audio-sha256", "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcde");
	bad("audio-sha256", TKC_SHA "0");
	bad("audio-sha256", "0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF");
	bad("audio-sha256", "g123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef");
	bad("audio-sha256", "");

	/* rate: an integer */
	good("rate", "44100");
	good("rate", "48000");
	bad("rate", "48000.5");
	bad("rate", "abc");
	bad("rate", "");
	bad("rate", "48 000");
	bad("rate", "48000hz");

	/* offset: an integer, negative allowed */
	good("offset", "0");
	good("offset", "-1");
	good("offset", "-5184");
	good("offset", "123456");
	bad("offset", "1.5");
	bad("offset", "0.108");
	bad("offset", "abc");
	bad("offset", "");
	bad("offset", "--5");
	bad("offset", "5 6");

	/* kind */
	good("kind", "easy");
	good("kind", "normal");
	good("kind", "hard");
	good("kind", "oni");
	good("kind", "ura");
	bad("kind", "Oni");
	bad("kind", "ONI");
	bad("kind", "edit");
	bad("kind", "extreme");
	bad("kind", "oni ura");
	bad("kind", "");

	/* level: an integer 1..20 */
	good("level", "1");
	good("level", "20");
	bad("level", "0");
	bad("level", "21");
	bad("level", "-1");
	bad("level", "100");
	bad("level", "5.5");
	bad("level", "x");
	bad("level", "");

	/* source: made, tja or osu, then free text */
	good("source", "made");
	good("source", "tja");
	good("source", "osu");
	good("source", "tja from a file called x.tja");
	good("source", "osu   mapped by someone");
	bad("source", "midi");
	bad("source", "");
	bad("source", "converted from tja");

	/* preview: an optional integer, at line 12 when written after the ten */
	tkc_begin(NULL, NULL);
	tja_add("preview: 1823616\n" TKC_T120 "notes\n1:0 d\n");
	TKC_ACCEPT("preview 1823616", &chart);
	tkc_begin(NULL, NULL);
	tja_add("preview: -5\n" TKC_T120 "notes\n1:0 d\n");
	TKC_ACCEPT("preview -5", &chart);
	tkc_begin(NULL, NULL);
	tja_add("preview: soon\n" TKC_T120 "notes\n1:0 d\n");
	TKC_REFUSE("preview soon", 12);
	tkc_begin(NULL, NULL);
	tja_add("preview: 1.5\n" TKC_T120 "notes\n1:0 d\n");
	TKC_REFUSE("preview 1.5", 12);
	tkc_begin(NULL, NULL);
	tja_add("preview:\n" TKC_T120 "notes\n1:0 d\n");
	TKC_REFUSE("preview empty", 12);
	return (0);
}
