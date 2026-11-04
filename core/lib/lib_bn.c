/* core/lib/lib_bn.c: a fixed size unsigned big integer, just enough for
   the exact decimal to double conversion of lib_num.c. See
   lib/CONTRACT.md */
#include <stdbool.h>
#include <stdint.h>
#include "lib/lib_internal.h"

/* drop the zero limbs on top, so the top limb is never zero */
static void	bn_trim(t_bn *a)
{
	while (a->n > 0 && a->limb[a->n - 1] == 0)
		a->n--;
}

void	bn_zero(t_bn *a)
{
	a->n = 0;
}

void	bn_set_u32(t_bn *a, uint32_t v)
{
	a->limb[0] = v;
	if (v == 0)
		a->n = 0;
	else
		a->n = 1;
}

void	bn_copy(t_bn *dst, const t_bn *src)
{
	*dst = *src;
}

void	bn_mul_u32(t_bn *a, uint32_t m)
{
	uint64_t	carry;
	int32_t		i;

	carry = 0;
	i = 0;
	while (i < a->n)
	{
		carry += (uint64_t)a->limb[i] * m;
		a->limb[i] = (uint32_t)carry;
		carry >>= 32;
		i++;
	}
	if (carry != 0)
	{
		a->limb[a->n] = (uint32_t)carry;
		a->n++;
	}
	bn_trim(a);
}

void	bn_add_u32(t_bn *a, uint32_t v)
{
	uint64_t	cur;
	int32_t		i;

	cur = v;
	i = 0;
	while (cur != 0)
	{
		if (i >= a->n)
		{
			a->limb[i] = 0;
			a->n = i + 1;
		}
		cur += a->limb[i];
		a->limb[i] = (uint32_t)cur;
		cur >>= 32;
		i++;
	}
}

void	bn_mul_bn(t_bn *out, const t_bn *a, const t_bn *b)
{
	t_bn		t;
	uint64_t	cur;
	uint64_t	carry;
	int32_t		i;
	int32_t		j;

	/* 1. zero times anything is zero */
	bn_zero(&t);
	if (a->n == 0 || b->n == 0)
	{
		*out = t;
		return;
	}
	/* 2. zero the limbs in the temporary product */
	t.n = a->n + b->n;
	i = 0;
	while (i < t.n)
	{
		t.limb[i] = 0;
		i++;
	}
	/* 3. multiply each limb of a by each limb of b, adding into t */
	i = 0;
	while (i < a->n)
	{
		carry = 0;
		j = 0;
		while (j < b->n)
		{
			cur = (uint64_t)t.limb[i + j]
				+ (uint64_t)a->limb[i] * b->limb[j] + carry;
			t.limb[i + j] = (uint32_t)cur;
			carry = cur >> 32;
			j++;
		}
		t.limb[i + b->n] = (uint32_t)carry;
		i++;
	}
	/* 4. drop high zero limbs and store the result */
	bn_trim(&t);
	*out = t;
}

void	bn_add_bn(t_bn *a, const t_bn *b)
{
	uint64_t	cur;
	int32_t		i;

	cur = 0;
	i = 0;
	while (i < b->n || cur != 0)
	{
		if (i >= a->n)
		{
			a->limb[i] = 0;
			a->n = i + 1;
		}
		cur += (uint64_t)a->limb[i];
		if (i < b->n)
			cur += b->limb[i];
		a->limb[i] = (uint32_t)cur;
		cur >>= 32;
		i++;
	}
}

/* a -= b, with a >= b */
void	bn_sub(t_bn *a, const t_bn *b)
{
	int64_t		d;
	int64_t		borrow;
	int32_t		i;

	borrow = 0;
	i = 0;
	while (i < a->n)
	{
		d = (int64_t)a->limb[i] - borrow;
		if (i < b->n)
			d -= b->limb[i];
		if (d < 0)
		{
			d += ((int64_t)1 << 32);
			borrow = 1;
		}
		else
			borrow = 0;
		a->limb[i] = (uint32_t)d;
		i++;
	}
	bn_trim(a);
}

int		bn_cmp(const t_bn *a, const t_bn *b)
{
	int32_t		i;

	if (a->n != b->n)
	{
		if (a->n < b->n)
			return (-1);
		return (1);
	}
	i = a->n;
	while (i > 0)
	{
		i--;
		if (a->limb[i] != b->limb[i])
		{
			if (a->limb[i] < b->limb[i])
				return (-1);
			return (1);
		}
	}
	return (0);
}

void	bn_shl(t_bn *a, uint32_t bits)
{
	uint32_t	limbs;
	uint32_t	sh;
	uint32_t	carry;
	uint32_t	next;
	int32_t		old;
	int32_t		i;

	/* 1. shifting zero or by zero bits changes nothing */
	if (a->n == 0 || bits == 0)
		return;
	/* 2. shift whole limbs upwards and zero the low limbs */
	limbs = bits / 32;
	sh = bits % 32;
	old = a->n;
	i = old - 1;
	while (i >= 0)
	{
		a->limb[i + limbs] = a->limb[i];
		i--;
	}
	i = 0;
	while (i < (int32_t)limbs)
	{
		a->limb[i] = 0;
		i++;
	}
	a->n = old + limbs;
	if (sh == 0)
		return;
	/* 3. shift within limbs by sh bits with carry */
	carry = 0;
	i = 0;
	while (i < a->n)
	{
		next = a->limb[i] >> (32 - sh);
		a->limb[i] = (a->limb[i] << sh) | carry;
		carry = next;
		i++;
	}
	if (carry != 0)
	{
		a->limb[a->n] = carry;
		a->n++;
	}
}

void	bn_shr(t_bn *a, uint32_t bits)
{
	uint32_t	limbs;
	uint32_t	sh;
	uint32_t	v;
	int32_t		i;

	if (a->n == 0 || bits == 0)
		return;
	limbs = bits / 32;
	sh = bits % 32;
	if (limbs >= (uint32_t)a->n)
	{
		a->n = 0;
		return;
	}
	i = 0;
	while (i < a->n - (int32_t)limbs)
	{
		v = a->limb[i + limbs] >> sh;
		if (sh != 0 && i + (int32_t)limbs + 1 < a->n)
			v |= a->limb[i + limbs + 1] << (32 - sh);
		a->limb[i] = v;
		i++;
	}
	a->n -= limbs;
	bn_trim(a);
}

uint32_t	bn_bit(const t_bn *a, uint32_t i)
{
	if (i >= (uint32_t)a->n * 32)
		return (0);
	return ((a->limb[i / 32] >> (i % 32)) & 1);
}

void	bn_set_bit(t_bn *a, uint32_t i)
{
	int32_t		l;

	l = (int32_t)(i / 32) + 1;
	while (a->n < l)
	{
		a->limb[a->n] = 0;
		a->n++;
	}
	a->limb[i / 32] |= (uint32_t)1 << (i % 32);
}

/* true when any bit below i is set */
bool	bn_bits_below(const t_bn *a, uint32_t i)
{
	uint32_t	full;
	uint32_t	k;

	full = i / 32;
	if (full > (uint32_t)a->n)
		full = (uint32_t)a->n;
	k = 0;
	while (k < full)
	{
		if (a->limb[k] != 0)
			return (true);
		k++;
	}
	if (i % 32 != 0 && full < (uint32_t)a->n
		&& (a->limb[full] & (((uint32_t)1 << (i % 32)) - 1)) != 0)
		return (true);
	return (false);
}

uint32_t	bn_bitlen(const t_bn *a)
{
	uint32_t	v;
	uint32_t	b;

	if (a->n == 0)
		return (0);
	v = a->limb[a->n - 1];
	b = 0;
	while (v != 0)
	{
		v >>= 1;
		b++;
	}
	return (32 * (uint32_t)(a->n - 1) + b);
}

uint64_t	bn_low64(const t_bn *a)
{
	uint64_t	v;

	v = 0;
	if (a->n > 0)
		v = a->limb[0];
	if (a->n > 1)
		v |= (uint64_t)a->limb[1] << 32;
	return (v);
}

/* q and rem get nu = q * de + rem with rem < de, by shift and subtract */
void	bn_divmod(t_bn *q, t_bn *rem, const t_bn *nu, const t_bn *de)
{
	t_bn		r;
	uint32_t	i;

	/* 1. zero the quotient and the running remainder */
	bn_zero(q);
	bn_zero(&r);
	/* 2. shift-and-subtract division from top bit down to bit 0 */
	i = bn_bitlen(nu);
	while (i > 0)
	{
		i--;
		bn_shl(&r, 1);
		if (bn_bit(nu, i) != 0)
		{
			if (r.n == 0)
			{
				r.limb[0] = 1;
				r.n = 1;
			}
			else
				r.limb[0] |= 1;
		}
		if (bn_cmp(&r, de) >= 0)
		{
			bn_sub(&r, de);
			bn_set_bit(q, i);
		}
	}
	/* 3. store the final remainder */
	bn_copy(rem, &r);
}
