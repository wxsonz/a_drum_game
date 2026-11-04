/* core/lib/lib_internal.h: the big integer the number reader needs to
   round decimals exactly like strtod. See lib/CONTRACT.md */
#ifndef LIB_INTERNAL_H
# define LIB_INTERNAL_H
# include <stdbool.h>
# include <stdint.h>

/* Enough limbs for every input the reader can be given: 1200 kept
   digits plus 5^1600 plus the guard shift, with room to spare. */
# define LIB_BN_LIMBS 384

typedef struct s_bn
{
	uint32_t	limb[LIB_BN_LIMBS];
	int32_t		n;	/* limbs in use; the value is 0 when n is 0 */
}	t_bn;

void	bn_zero(t_bn *a);
void	bn_set_u32(t_bn *a, uint32_t v);
void	bn_copy(t_bn *dst, const t_bn *src);
void	bn_mul_u32(t_bn *a, uint32_t m);
void	bn_add_u32(t_bn *a, uint32_t v);
void	bn_mul_bn(t_bn *out, const t_bn *a, const t_bn *b);
void	bn_add_bn(t_bn *a, const t_bn *b);
void	bn_sub(t_bn *a, const t_bn *b);
int		bn_cmp(const t_bn *a, const t_bn *b);
void	bn_shl(t_bn *a, uint32_t bits);
void	bn_shr(t_bn *a, uint32_t bits);
uint32_t	bn_bit(const t_bn *a, uint32_t i);
void	bn_set_bit(t_bn *a, uint32_t i);
bool	bn_bits_below(const t_bn *a, uint32_t i);
uint32_t	bn_bitlen(const t_bn *a);
uint64_t	bn_low64(const t_bn *a);
void	bn_divmod(t_bn *q, t_bn *rem, const t_bn *nu, const t_bn *de);

#endif
