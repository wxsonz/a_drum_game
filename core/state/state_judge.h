/* core/state/state_judge.h: the grade of every note, roll and balloon
   hits, and this tick's judgements. Fields: game/FIELDS.md */
#ifndef STATE_JUDGE_H
# define STATE_JUDGE_H
# include <stdint.h>
# include "state/state_chart.h"

# define JUDGE_JUDGED_CAP 512
# define JUDGE_DRUM_CAP 128

typedef enum e_judge_grade
{
	JUDGE_NONE,
	JUDGE_GOOD,
	JUDGE_OK,
	JUDGE_BAD,
	JUDGE_GRADE_COUNT
}	e_judge_grade;

/* pressed 1: a key hit (color, hand, dt_s set); 0: a miss */
typedef struct s_judge_judged
{
	uint32_t	note;
	uint8_t		grade;
	uint8_t		pressed;
	uint8_t		color;
	uint8_t		hand;
	double		dt_s;
}	t_judge_judged;

/* one hit on a roll or balloon; hits is that note's count after it */
typedef struct s_judge_drum
{
	uint32_t	note;
	uint32_t	hits;
	uint8_t		popped;
}	t_judge_drum;

typedef struct s_judge
{
	uint8_t			grade[NOTE_CAP];
	uint8_t			key_color[NOTE_CAP];
	uint8_t			key_hand[NOTE_CAP];
	double			dt_s[NOTE_CAP];
	uint32_t		ghost[NOTE_CAP];
	uint32_t		roll_hits[NOTE_CAP];
	uint32_t		cursor;
	uint32_t		route_seen;
	t_judge_judged	judged[JUDGE_JUDGED_CAP];
	uint32_t		judged_count;
	t_judge_drum	drums[JUDGE_DRUM_CAP];
	uint32_t		drums_count;
	uint32_t		drums_dropped;
}	t_judge;

#endif
