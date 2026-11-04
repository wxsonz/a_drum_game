/* B6: lib_slice_is(s, text) is true when the slice equals text */
#include <stdio.h>
#include <string.h>
#include "lib/lib_csv.h"

#define FAIL(...) do { fprintf(stderr, "FAIL %s: ", __FILE__); \
	fprintf(stderr, __VA_ARGS__); fputc('\n', stderr); return (1); } while (0)

int	main(void)
{
	t_lib_slice	s;
	const char	*abc = "abc";

	s.ptr = abc;
	s.len = 3;
	if (!lib_slice_is(s, "abc"))
		FAIL("'abc' is not 'abc'");
	if (lib_slice_is(s, "abd"))
		FAIL("'abc' is 'abd'");
	if (lib_slice_is(s, "ab"))
		FAIL("'abc' is 'ab' (text is shorter)");
	if (lib_slice_is(s, "abcd"))
		FAIL("'abc' is 'abcd' (text is longer)");
	if (lib_slice_is(s, "ABC"))
		FAIL("'abc' is 'ABC' (case must matter)");
	if (lib_slice_is(s, ""))
		FAIL("'abc' is ''");
	/* the slice length rules, not the end of the string behind it */
	s.len = 2;
	if (!lib_slice_is(s, "ab"))
		FAIL("slice of 2 bytes of 'abc' is not 'ab'");
	if (lib_slice_is(s, "abc"))
		FAIL("slice of 2 bytes of 'abc' is 'abc'");
	s.ptr = abc + 1;
	if (!lib_slice_is(s, "bc"))
		FAIL("slice at offset 1 is not 'bc'");
	/* empty */
	s.len = 0;
	if (!lib_slice_is(s, ""))
		FAIL("empty slice is not ''");
	if (lib_slice_is(s, "a"))
		FAIL("empty slice is 'a'");
	s.ptr = "";
	if (!lib_slice_is(s, ""))
		FAIL("empty slice on '' is not ''");
	/* spaces and a differing last byte */
	s.ptr = "a b";
	s.len = 3;
	if (!lib_slice_is(s, "a b") || lib_slice_is(s, "a  ") || lib_slice_is(s, "ab"))
		FAIL("'a b' compared wrong");
	return (0);
}
