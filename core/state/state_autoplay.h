/* core/state/state_autoplay.h: the hits autoplay makes this tick.
   Fields: game/FIELDS.md */
#ifndef STATE_AUTOPLAY_H
# define STATE_AUTOPLAY_H
# include <stdint.h>

# define AUTOPLAY_HIT_CAP 64

/* t_s is chart time, already exact: no offset is applied to it */
typedef struct s_autoplay_hit
{
	double		t_s;
	uint8_t		color;
	uint8_t		hand;
}	t_autoplay_hit;

typedef struct s_autoplay
{
	t_autoplay_hit	hits[AUTOPLAY_HIT_CAP];
	uint32_t		hits_count;
	uint32_t		hits_dropped;
	uint32_t		next;
	uint32_t		route_seen;
	uint32_t		mash_note;
	uint8_t			mashing;
	double			mash_s;
}	t_autoplay;

#endif
