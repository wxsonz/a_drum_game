/* core/state/state_run.h: the run section: its options, span, song time
   and phase. Fields: game/FIELDS.md */
#ifndef STATE_RUN_H
# define STATE_RUN_H
# include <stdint.h>

typedef enum e_run_phase
{
	RUN_WAITING,
	RUN_PLAYING,
	RUN_OVER,
	RUN_PHASE_COUNT
}	e_run_phase;

typedef struct s_run
{
	uint8_t		phase;
	uint8_t		started_now;
	uint8_t		ended_now;
	uint8_t		forfeit;
	uint8_t		alternate;
	uint8_t		autoplay;
	uint32_t	course;
	uint32_t	from;
	uint32_t	to;
	double		from_s;
	double		to_s;
	double		speed;
	double		offset_s;
	double		start_s;
	double		start_audio_s;
	double		end_s;
	double		now_s;
	double		clear_pct;
}	t_run;

#endif
