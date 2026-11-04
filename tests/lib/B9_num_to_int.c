/* B9: lib_num_to_int is Godot's String.to_int: it reads up to the first '.',
   adding every digit; a '-' seen while the value is still 0 flips the sign;
   no digits is 0; too big is INT64_MAX (INT64_MIN when negative). */
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include "lib/lib_num.h"

#define FAIL(...) do { fprintf(stderr, "FAIL %s: ", __FILE__); \
	fprintf(stderr, __VA_ARGS__); fputc('\n', stderr); return (1); } while (0)

typedef struct s_case
{
	const char	*text;
	int64_t		want;
}	t_case;

int	main(void)
{
	static const t_case	cases[] = {
		/* the contract's examples */
		{"a1b2", 12}, {"1e3", 13}, {"-3", -3}, {"--3", 3}, {"0-3", -3},
		{"1-2", 12},
		/* plain */
		{"0", 0}, {"7", 7}, {"42", 42}, {"007", 7}, {"1234567890", 1234567890},
		{"  42  ", 42}, {"+5", 5}, {"-0", 0}, {"-007", -7},
		/* no digits */
		{"", 0}, {"abc", 0}, {"-", 0}, {"+", 0}, {".", 0}, {".5", 0},
		{"--", 0}, {" ", 0}, {"-.5", 0},
		/* stops at the first '.' */
		{"12.7", 12}, {"-12.9", -12}, {"1.2.3", 1}, {"5.", 5},
		{"5.99999999999999999999", 5}, {"a.1", 0}, {"-.", 0},
		{"x1.9y2", 1},
		/* every digit counts, other characters are skipped */
		{"1,5", 15}, {"1 2", 12}, {"1_000", 1000}, {"a1b2c3", 123},
		{"- 3", -3}, {"1e-2", 12}, {"0x10", 10},
		/* '-' flips only while the value is 0 */
		{"-1-2", -12}, {"10-5", 105}, {"1-2-3", 123}, {"00-3", -3},
		{"0-0-3", 3}, {"---3", -3}, {"--0-3", -3}, {"-a-3", 3},
		{"-0-3", 3}, {"-3-", -3}, {"3-", 3}, {"-1e-2", -12},
		/* too big */
		{"9223372036854775806", INT64_MAX - 1},
		{"9223372036854775807", INT64_MAX},
		{"9223372036854775808", INT64_MAX},
		{"9223372036854775810", INT64_MAX},
		{"10000000000000000000", INT64_MAX},
		{"99999999999999999999", INT64_MAX},
		{"99999999999999999999999999999999999999999", INT64_MAX},
		{"99999999999999999999.5", INT64_MAX},
		{"-9223372036854775807", INT64_MIN + 1},
		{"-9223372036854775808", INT64_MIN},
		{"-9223372036854775809", INT64_MIN},
		{"-99999999999999999999", INT64_MIN},
		{"-99999999999999999999999999999999999999999", INT64_MIN},
		{"--99999999999999999999", INT64_MAX},
		{"0-99999999999999999999", INT64_MIN},
		{NULL, 0}
	};
	size_t				i;
	int64_t				v;

	for (i = 0; cases[i].text != NULL; i++)
	{
		v = lib_num_to_int(cases[i].text, strlen(cases[i].text));
		if (v != cases[i].want)
			FAIL("'%s' is %lld, want %lld", cases[i].text, (long long)v,
				(long long)cases[i].want);
	}
	/* only len bytes are read */
	if (lib_num_to_int("123456", 3) != 123)
		FAIL("'123456' with len 3 is not 123");
	if (lib_num_to_int("12.5", 4) != 12)
		FAIL("'12.5' with len 4 is not 12");
	if (lib_num_to_int("-12", 1) != 0)
		FAIL("'-' (len 1 of '-12') is not 0");
	if (lib_num_to_int("12", 0) != 0)
		FAIL("len 0 is not 0");
	if (lib_num_to_int("99999999999999999999", 5) != 99999)
		FAIL("'99999' (len 5 of a long run) is not 99999");
	if (lib_num_to_int("1.9", 1) != 1)
		FAIL("'1' (len 1 of '1.9') is not 1");
	return (0);
}
