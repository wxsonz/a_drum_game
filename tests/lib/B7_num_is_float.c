/* B7: lib_num_is_float is Godot's String.is_valid_float. Every valid and
   invalid example of the contract is a case, then the cases the rule
   gives. */
#include <stdio.h>
#include <string.h>
#include "lib/lib_num.h"

#define FAIL(...) do { fprintf(stderr, "FAIL %s: ", __FILE__); \
	fprintf(stderr, __VA_ARGS__); fputc('\n', stderr); return (1); } while (0)

static int	check(const char *const *list, int want)
{
	size_t	i;

	for (i = 0; list[i] != NULL; i++)
		if (lib_num_is_float(list[i], strlen(list[i])) != (bool)want)
			FAIL("'%s' is %s, want %s", list[i], want ? "invalid" : "valid",
				want ? "valid" : "invalid");
	return (0);
}

int	main(void)
{
	/* contract examples, valid */
	static const char *const	valid[] = {"120", "-1.937", "+0.5", ".5",
		"5.", "1.e2", "1e3", "1E3", "1e", "1e+", "1e-2", NULL};
	/* contract examples, invalid (the first is the empty string) */
	static const char *const	invalid[] = {"", "-", "+", ".", "e3", " 1",
		"1 ", "1,5", "1.2.3", "1e2-", "1ee2", "inf", "0x10", NULL};
	/* valid by the rule */
	static const char *const	valid2[] = {"0", "007", "-0", "+0", "-.5",
		"+.5", "-5.", "0.0", "123456789.987654321", "1e+5", "1E-2", "1E+2",
		"1.5e", "1.5E", "5.e", "5.e-", ".5e3", "-1e-3", "+1e+3", "1e007",
		"1e99999999999999999999", "00.00", NULL};
	/* invalid by the rule */
	static const char *const	invalid2[] = {"--1", "++1", "+-1", "-+1",
		"- 1", "1-", "1+", "1-2", "..", ".e2", "-.", "+.", "-e3", "+e3", "e",
		"E", "E3", "e-3", "-.e2", "1e2.5", "1e2e3", "1e+-2", "1e-+2", "1e--2",
		"1e2+", "1.2.", ".1.2", "1..2", "1 2", "1\t", "\t1", "1\n", "\n1",
		"1_0", "1f", "1d", "nan", "NaN", "-inf", "+inf", "infinity", "0x",
		"1e 2", "1 e2", "1.e 2", "1,000", "1\xC2\xA0", "abc", "1a", "a1",
		"1e2a", NULL};
	static const char			three[] = "12abc";
	static const char			nul[] = "1\0" "2";

	if (check(valid, 1) || check(invalid, 0) || check(valid2, 1)
		|| check(invalid2, 0))
		return (1);
	/* only len bytes are read: the rest of the string is not looked at */
	if (!lib_num_is_float(three, 2))
		FAIL("'12abc' with len 2 is not valid");
	if (lib_num_is_float(three, 5))
		FAIL("'12abc' with len 5 is valid");
	if (!lib_num_is_float("1e5", 3) || !lib_num_is_float("1e5", 2)
		|| !lib_num_is_float("1e5", 1))
		FAIL("prefixes '1e5', '1e', '1' are not all valid");
	if (lib_num_is_float("-1", 1))
		FAIL("'-' (len 1 of '-1') is valid");
	if (lib_num_is_float("1.5", 0))
		FAIL("len 0 is valid");
	/* a NUL byte is not a digit */
	if (lib_num_is_float(nul, 3))
		FAIL("'1<NUL>2' is valid");
	if (!lib_num_is_float(nul, 1))
		FAIL("'1' (len 1 of '1<NUL>2') is not valid");
	return (0);
}
