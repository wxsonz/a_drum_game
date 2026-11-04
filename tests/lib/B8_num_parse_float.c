/* B8: lib_num_parse_float returns false when B7 says invalid; otherwise it
   writes the nearest double, correctly rounded like strtod. The expected
   values are C hex-float literals, so the test itself rounds nothing. */
#include <math.h>
#include <stdio.h>
#include <string.h>
#include "lib/lib_num.h"

#define FAIL(...) do { fprintf(stderr, "FAIL %s: ", __FILE__); \
	fprintf(stderr, __VA_ARGS__); fputc('\n', stderr); return (1); } while (0)

typedef struct s_case
{
	const char	*text;
	double		want;
}	t_case;

int	main(void)
{
	static const char *const	invalid[] = {"", "-", "+", ".", "e3", " 1",
		"1 ", "1,5", "1.2.3", "1e2-", "1ee2", "inf", "0x10", "--1", "1e+-2",
		"nan", "1f", NULL};
	/* the valid examples of the contract, and the cases the rule gives */
	static const t_case			cases[] = {
		{"120", 120.0}, {"-1.937", -0x1.efdf3b645a1cbp+0},
		{"+0.5", 0.5}, {".5", 0.5}, {"5.", 5.0}, {"1.e2", 100.0},
		{"1e3", 1000.0}, {"1E3", 1000.0}, {"1e", 1.0}, {"1e+", 1.0},
		{"1e-2", 0x1.47ae147ae147bp-7}, {"171.43", 0x1.56dc28f5c28f6p+7},
		{"0", 0.0}, {"007", 7.0}, {"-5.", -5.0}, {"-.5", -0.5},
		{"+.5", 0.5}, {"1e+5", 100000.0}, {"1E-2", 0x1.47ae147ae147bp-7},
		{"5.e", 5.0}, {"5.e-", 5.0}, {".5e3", 500.0}, {"1.5e", 1.5},
		{"1e007", 1e7}, {"00.00", 0.0}, {"000000001.5", 1.5},
		{"0.1", 0x1.999999999999ap-4}, {"0.30000000000000004",
			0x1.3333333333334p-2}, {"8.5e-5", 0x1.64840e1719f80p-14},
		{"0.000001", 0x1.0c6f7a0b5ed8dp-20}, {"1e21", 0x1.b1ae4d6e2ef50p+69},
		{"1e22", 0x1.0f0cf064dd592p+73}, {"1.5e300", 0x1.1eb2d66005835p+997},
		{"123456789.123456789", 0x1.d6f34547e6b75p+26},
		/* hard to round: the nearest double is not the naive one */
		{"1e23", 0x1.52d02c7e14af6p+76},
		{"123456789012345678901234567890", 0x1.8ee90ff6c373ep+96},
		{"9007199254740992", 0x1p+53},
		{"9007199254740993", 0x1p+53},
		{"9007199254740993.0000001", 0x1.0000000000001p+53},
		{"9007199254740995", 0x1.0000000000002p+53},
		{"0.1000000000000000055511151231257827021181583404541015625",
			0x1.999999999999ap-4},
		/* edges of the range: smallest normal, denormals, largest */
		{"2.2250738585072014e-308", 0x1p-1022},
		{"2.2250738585072011e-308", 0x0.fffffffffffffp-1022},
		{"4.9e-324", 0x0.0000000000001p-1022},
		{"5e-324", 0x0.0000000000001p-1022},
		{"2.5e-323", 0x0.0000000000005p-1022},
		{"3.0e-323", 0x0.0000000000006p-1022},
		{"2.4703282292062327e-324", 0.0},
		{"2.4703282292062328e-324", 0x0.0000000000001p-1022},
		{"1.7976931348623157e308", 0x1.fffffffffffffp+1023},
		{"1.7976931348623158e308", 0x1.fffffffffffffp+1023},
		{"1e-400", 0.0}, {"0e99999999999999999999", 0.0},
		{"1e-99999999999999999999", 0.0},
		{NULL, 0.0}
	};
	size_t						i;
	double						v;
	char						buf[64];

	for (i = 0; invalid[i] != NULL; i++)
	{
		v = 7.0;
		if (lib_num_parse_float(invalid[i], strlen(invalid[i]), &v))
			FAIL("'%s' parsed, want false (invalid)", invalid[i]);
	}
	for (i = 0; cases[i].text != NULL; i++)
	{
		v = -12345.0;
		if (!lib_num_parse_float(cases[i].text, strlen(cases[i].text), &v))
			FAIL("'%s' returned false, want true", cases[i].text);
		if (v != cases[i].want || signbit(v) != signbit(cases[i].want))
			FAIL("'%s' gave %.17g, want %.17g", cases[i].text, v,
				cases[i].want);
	}
	/* zero keeps its sign */
	v = 1.0;
	if (!lib_num_parse_float("-0", 2, &v) || v != 0.0 || !signbit(v))
		FAIL("'-0' is not negative zero");
	v = -1.0;
	if (!lib_num_parse_float("0", 1, &v) || v != 0.0 || signbit(v))
		FAIL("'0' is not positive zero");
	v = 1.0;
	if (!lib_num_parse_float("-1e-400", 7, &v) || v != 0.0 || !signbit(v))
		FAIL("'-1e-400' is not negative zero");
	/* too big: infinity, with the sign */
	v = 0.0;
	if (!lib_num_parse_float("1e400", 5, &v) || !isinf(v) || v < 0)
		FAIL("'1e400' is not +inf (got %g)", v);
	v = 0.0;
	if (!lib_num_parse_float("-1e400", 6, &v) || !isinf(v) || v > 0)
		FAIL("'-1e400' is not -inf (got %g)", v);
	v = 0.0;
	if (!lib_num_parse_float("1e99999999999999999999", 22, &v) || !isinf(v)
		|| v < 0)
		FAIL("'1e99999999999999999999' is not +inf (got %g)", v);
	v = 0.0;
	if (!lib_num_parse_float("1.797693134862315808e308", 24, &v) || !isinf(v))
		FAIL("1.797693134862315808e308 (half way past max) is not +inf");
	v = 0.0;
	if (!lib_num_parse_float("1.7976931348623159e308", 22, &v) || !isinf(v))
		FAIL("1.7976931348623159e308 is not +inf");
	/* a long mantissa, with the point and the exponent far apart */
	memset(buf, '0', sizeof(buf));
	memcpy(buf, "0.", 2);
	memcpy(buf + 40, "1e40", 4);
	v = 0.0;
	if (!lib_num_parse_float(buf, 44, &v) || v != 10.0)
		FAIL("0.<38 zeros>1e40 is %.17g, want 10", v);
	/* only len bytes are read */
	v = 0.0;
	if (!lib_num_parse_float("12abc", 2, &v) || v != 12.0)
		FAIL("'12abc' with len 2 gave %.17g, want 12", v);
	if (lib_num_parse_float("12abc", 5, &v))
		FAIL("'12abc' with len 5 parsed");
	v = 0.0;
	if (!lib_num_parse_float("1.5e3xyz", 5, &v) || v != 1500.0)
		FAIL("'1.5e3xyz' with len 5 gave %.17g, want 1500", v);
	v = 0.0;
	if (!lib_num_parse_float("1e5", 2, &v) || v != 1.0)
		FAIL("'1e' (len 2 of '1e5') gave %.17g, want 1", v);
	if (lib_num_parse_float("1.5", 0, &v))
		FAIL("len 0 parsed");
	return (0);
}
