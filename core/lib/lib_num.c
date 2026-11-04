/* core/lib/lib_num.c: numbers read from text the way Godot's String
   reads them. See lib/CONTRACT.md. No strtod: the decimal to double
   conversion is done here with exact big integer arithmetic. */
#include <string.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include "lib/lib_num.h"
#include "lib/lib_internal.h"

/* significant digits kept; the rest only shift the exponent, and a tie
   that a double can see never has more than ~340 digits */
# define LIB_NUM_DIGITS 1200
/* guard bits: value * 2^GUARD is an integer holding every double's
   mantissa with its exponent folded in (exponents down to 10^-400) */
# define LIB_NUM_GUARD 1600
/* the binary exponent below which a double is denormal */
# define LIB_NUM_DENORM_MIN (-1022)

typedef struct s_num_scan
{
	t_bn		dig;		/* the significant digits, as an integer */
	int64_t		e10;		/* value = dig * 10^e10, up to sticky */
	int32_t		sig;		/* significant digits kept */
	int32_t		dropped;	/* digits past the cap */
	bool		sticky;		/* a dropped digit was not zero */
	bool		neg;
	bool		any_digit;
}	t_scan;

/* add one mantissa digit: leading zeros change nothing, digits past
   the cap only mark that the value continues */
static void	keep_digit(t_scan *p, uint32_t d)
{
	p->any_digit = true;
	if (p->sig == 0 && d == 0)
		return;
	if (p->sig >= LIB_NUM_DIGITS)
	{
		p->dropped++;
		if (d != 0)
			p->sticky = true;
		return;
	}
	p->sig++;
	bn_mul_u32(&p->dig, 10);
	bn_add_u32(&p->dig, d);
}

/* read the number: optional sign, digits with at most one dot, then
   optionally e or E with a sign and digits that may be missing */
static bool	scan_num(t_scan *p, const char *s, size_t len)
{
	size_t		i;
	int64_t		frac;
	int64_t		exp_acc;
	bool		dot;
	bool		exp_neg;

	p->sig = 0;
	p->dropped = 0;
	p->sticky = false;
	p->neg = false;
	p->any_digit = false;
	p->e10 = 0;
	bn_zero(&p->dig);
	i = 0;
	/* 1. an optional sign */
	if (i < len && (s[i] == '+' || s[i] == '-'))
	{
		p->neg = s[i] == '-';
		i++;
	}
	/* 2. digits with at most one dot */
	frac = 0;
	dot = false;
	while (i < len)
	{
		if (s[i] >= '0' && s[i] <= '9')
		{
			keep_digit(p, (uint32_t)(s[i] - '0'));
			if (dot)
				frac++;
		}
		else if (s[i] == '.' && !dot)
			dot = true;
		else
			break;
		i++;
	}
	/* 3. an optional exponent */
	if (i < len && (s[i] == 'e' || s[i] == 'E'))
	{
		i++;
		exp_neg = false;
		if (i < len && (s[i] == '+' || s[i] == '-'))
		{
			exp_neg = s[i] == '-';
			i++;
		}
		exp_acc = 0;
		while (i < len && s[i] >= '0' && s[i] <= '9')
		{
			if (exp_acc < 100000)
				exp_acc = exp_acc * 10 + (s[i] - '0');
			i++;
		}
		if (exp_neg)
			p->e10 = -exp_acc;
		else
			p->e10 = exp_acc;
	}
	/* 4. nothing may follow, and a mantissa digit is required */
	if (i != len || !p->any_digit)
		return (false);
	/* 5. fold the fraction and the dropped digits into the exponent */
	p->e10 -= frac;
	p->e10 += p->dropped;
	return (true);
}

static uint64_t	bits_pack(bool neg, uint32_t exp, uint64_t frac)
{
	uint64_t	b;

	b = frac;
	b |= (uint64_t)exp << 52;
	if (neg)
		b |= (uint64_t)1 << 63;
	return (b);
}

static uint64_t	bits_inf(bool neg)
{
	return (bits_pack(neg, 0x7FF, 0));
}

static uint64_t	bits_zero(bool neg)
{
	return (bits_pack(neg, 0, 0));
}

/* round num / 2^n to nearest, half to even, the sticky flag breaking
   exact ties upwards; num has more than 53 bits */
static uint64_t	round_shr(const t_bn *num, uint32_t n, bool sticky)
{
	t_bn		t;
	uint64_t	q;

	bn_copy(&t, num);
	bn_shr(&t, n);
	q = bn_low64(&t);
	if (bn_bit(num, n - 1) && (bn_bits_below(num, n - 1) || sticky
			|| (q & 1) != 0))
		q++;
	return (q);
}

/* value = num * 2^e10 with num = dig * 5^e10: only power of two shifts */
static uint64_t	round_pow2(const t_scan *p, int64_t e10)
{
	t_bn		pow;
	t_bn		num;
	uint32_t	bl;
	int32_t		i;
	uint64_t	m;
	int64_t		e;

	/* 1. num = dig * 5^e10 */
	bn_set_u32(&pow, 1);
	i = 0;
	while (i < e10)
	{
		bn_mul_u32(&pow, 5);
		i++;
	}
	bn_mul_bn(&num, &p->dig, &pow);
	/* 2. round num to 53 bits; e is the binary exponent of the value */
	bl = bn_bitlen(&num);
	e = (int64_t)bl - 1 + e10;
	if (bl <= 53)
		m = bn_low64(&num) << (53 - bl);
	else
		m = round_shr(&num, bl - 53, p->sticky);
	/* 3. a carry out of the 53rd bit renormalises */
	if (m == ((uint64_t)1 << 53))
	{
		m = (uint64_t)1 << 52;
		e++;
	}
	/* 4. past the largest double is infinity */
	if (e > 1023)
		return (bits_inf(p->neg));
	return (bits_pack(p->neg, (uint32_t)(e + 1023),
			m - ((uint64_t)1 << 52)));
}

/* value = dig / (5^s * 2^s) with s = -e10: one big division against a
   guard shift gives the 53 bits and the rounding exactly */
static uint64_t	round_quotient(const t_scan *p, int64_t e10)
{
	t_bn		pow;
	t_bn		de;
	t_bn		nu;
	t_bn		q;
	t_bn		rem;
	t_bn		t;
	t_bn		u;
	int32_t		s;
	int32_t		i;
	int64_t		e;
	int64_t		l;
	int64_t		scale;
	uint64_t	hi;
	uint64_t	m;
	int			c;
	bool		up;

	/* 1. de = 5^s << s, nu = dig << guard */
	s = (int32_t)(-e10);
	bn_set_u32(&pow, 1);
	i = 0;
	while (i < s)
	{
		bn_mul_u32(&pow, 5);
		i++;
	}
	bn_copy(&de, &pow);
	bn_shl(&de, (uint32_t)s);
	bn_copy(&nu, &p->dig);
	bn_shl(&nu, LIB_NUM_GUARD);
	/* 2. Q = floor(value * 2^guard), so value = (Q + rem/de) / 2^guard */
	bn_divmod(&q, &rem, &nu, &de);
	/* 3. the binary exponent of the value */
	e = (int64_t)bn_bitlen(&q) - LIB_NUM_GUARD - 1;
	if (e > 1023)
		return (bits_inf(p->neg));
	/* 4. m = round((Q + rem/de) * 2^(scale - guard)), half to even */
	scale = 52 - e;
	if (e < LIB_NUM_DENORM_MIN)
		scale = 1074;
	l = LIB_NUM_GUARD - scale;
	bn_copy(&t, &q);
	bn_shr(&t, (uint32_t)l);
	hi = bn_low64(&t);
	bn_shl(&t, (uint32_t)l);
	bn_copy(&u, &q);
	bn_sub(&u, &t);
	bn_mul_bn(&t, &u, &de);
	bn_add_bn(&t, &rem);
	bn_shl(&t, 1);
	bn_copy(&u, &de);
	bn_shl(&u, (uint32_t)l);
	c = bn_cmp(&t, &u);
	up = c > 0 || (c == 0 && (p->sticky || (hi & 1) != 0));
	m = hi;
	if (up)
		m++;
	/* 5. below the normal range: denormal, or zero when it rounds there */
	if (e < LIB_NUM_DENORM_MIN)
	{
		if (m == 0)
			return (bits_zero(p->neg));
		if (m < ((uint64_t)1 << 52))
			return (bits_pack(p->neg, 0, m));
		return (bits_pack(p->neg, 1, 0));
	}
	/* 6. a carry out of the 53rd bit renormalises */
	if (m == ((uint64_t)1 << 53))
	{
		m = (uint64_t)1 << 52;
		e++;
		if (e > 1023)
			return (bits_inf(p->neg));
	}
	return (bits_pack(p->neg, (uint32_t)(e + 1023),
			m - ((uint64_t)1 << 52)));
}

static uint64_t	round_double(const t_scan *p)
{
	/* 1. a mantissa of zeros is a signed zero, whatever the exponent */
	if (p->sig == 0)
		return (bits_zero(p->neg));
	/* 2. clamps: value = dig * 10^e10 with dig in [10^(sig-1), 10^sig),
	   so 10^(e10 + sig - 1) <= value < 10^(e10 + sig) */
	if (p->e10 + p->sig - 1 >= 309)
		return (bits_inf(p->neg));
	if (p->e10 + p->sig <= -400)
		return (bits_zero(p->neg));
	/* 3. two shapes: an integer times a power of two, or a quotient */
	if (p->e10 >= 0)
		return (round_pow2(p, p->e10));
	return (round_quotient(p, p->e10));
}

bool	lib_num_is_float(const char *s, size_t len)
{
	t_scan	p;

	return (scan_num(&p, s, len));
}

bool	lib_num_parse_float(const char *s, size_t len, double *out)
{
	t_scan		p;
	uint64_t	bits;

	if (!scan_num(&p, s, len))
		return (false);
	bits = round_double(&p);
	memcpy(out, &bits, sizeof(bits));
	return (true);
}

/* Godot's String.to_int: up to the first dot, every digit counts, a
   minus seen while the value is still zero flips the sign */
int64_t	lib_num_to_int(const char *s, size_t len)
{
	uint64_t	mag;
	uint64_t	d;
	size_t		i;
	bool		neg;
	bool		sat;

	mag = 0;
	neg = false;
	sat = false;
	i = 0;
	while (i < len)
	{
		if (s[i] == '.')
			break;
		if (s[i] >= '0' && s[i] <= '9')
		{
			d = (uint64_t)(s[i] - '0');
			if (!sat)
			{
				if (mag > ((uint64_t)INT64_MAX + 1 - d) / 10)
					sat = true;
				else
					mag = mag * 10 + d;
			}
		}
		else if (s[i] == '-' && mag == 0 && !sat)
			neg = !neg;
		i++;
	}
	if (sat || mag > (uint64_t)INT64_MAX)
	{
		if (neg)
			return (INT64_MIN);
		return (INT64_MAX);
	}
	if (neg)
		return (-(int64_t)mag);
	return ((int64_t)mag);
}
