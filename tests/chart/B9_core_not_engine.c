/* B9 / spec section 7: the core does not check the audio file or its
   SHA-256: they are the engine side's. A chart whose audio is not in the
   file list, or whose hash is not that audio's, is read as any other. */
#include "tkc_test.h"

int	main(void)
{
	t_chart	chart;

	/* only chart.tkc is passed: no song.ogg anywhere */
	tkc_make(TKC_T120 "notes\n1:0 d\n");
	TKC_ACCEPT("audio not among the files", &chart);
	CHECK_U(tkc_course(&chart)->note_count, 1, "note_count");

	/* a hash that cannot be any audio's */
	tkc_begin("audio-sha256", "0000000000000000000000000000000000000000000000000000000000000000");
	tja_add(TKC_T120 "notes\n1:0 d\n");
	TKC_ACCEPT("all-zero hash", &chart);

	/* an audio name with spaces, brackets and a non-ASCII letter */
	tkc_begin("audio", "\xE3\x82\x86 song (1).ogg");
	tja_add(TKC_T120 "notes\n1:0 d\n");
	TKC_ACCEPT("odd audio name", &chart);
	return (0);
}
