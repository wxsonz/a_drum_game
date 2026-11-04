/* core/state/state_score.h: the run's numbers: counts, combo, gauge,
   slips, per measure, timing, and the final figures. Fields: game/FIELDS.md */
#ifndef STATE_SCORE_H
# define STATE_SCORE_H
# include <stdint.h>
# include "state/state_chart.h"
# include "state/state_judge.h"

# define SCORE_HIST_BINS 40

/* a judgement with what score made of it: the view's events come from these */
typedef struct s_score_judged
{
	uint32_t	note;
	uint8_t		grade;
	uint8_t		pressed;
	uint8_t		color;
	uint8_t		hand;
	uint8_t		slip;
	uint32_t	combo;
	uint32_t	combo_lost;
	double		dt_s;
}	t_score_judged;

/* where the run went wrong: slip 0 = a BAD, 1 = a same-hand slip */
typedef struct s_score_mark
{
	double		t_s;
	uint8_t		slip;
}	t_score_mark;

typedef struct s_score
{
	uint32_t		good;
	uint32_t		ok;
	uint32_t		bad;
	uint32_t		combo;
	uint32_t		max_combo;
	uint32_t		slips;
	uint32_t		checked;
	uint32_t		drum;
	uint32_t		total;
	uint32_t		points;
	uint8_t			last_hand;
	double			gauge;
	double			gauge_shown;
	uint32_t		m_good[MEASURE_CAP];
	uint32_t		m_ok[MEASURE_CAP];
	uint32_t		m_bad[MEASURE_CAP];
	uint32_t		m_slip[MEASURE_CAP];
	double			errs_s[NOTE_CAP];
	uint32_t		errs_count;
	t_score_mark	marks[NOTE_CAP];
	uint32_t		marks_count;
	t_score_judged	judged[JUDGE_JUDGED_CAP];
	uint32_t		judged_count;
	uint8_t			final;
	uint8_t			cleared;
	double			mean_s;
	double			sd_s;
	uint32_t		hist[SCORE_HIST_BINS];
}	t_score;

#endif
