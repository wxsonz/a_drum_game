/* core/state/state_input.h: commands from the engine and this tick's
   intents. Also the colour and hand enums every system shares.
   Fields: game/FIELDS.md */
#ifndef STATE_INPUT_H
# define STATE_INPUT_H
# include <stdint.h>

# define INPUT_CMD_CAP 256
# define INPUT_HIT_CAP 64
# define INPUT_COURSE_CAP 16

typedef enum e_cmd_type
{
	CMD_NONE,
	CMD_START,
	CMD_STOP,
	CMD_TIME,
	CMD_HIT,
	CMD_TYPE_COUNT
}	e_cmd_type;

typedef enum e_input_color
{
	INPUT_COLOR_NONE,
	INPUT_DON,
	INPUT_KA,
	INPUT_COLOR_COUNT
}	e_input_color;

typedef enum e_input_hand
{
	INPUT_HAND_NONE,
	INPUT_LEFT,
	INPUT_RIGHT,
	INPUT_HAND_COUNT
}	e_input_hand;

/* one command. Each type uses only some fields; the rest stay 0.
   CMD_START: course from to speed offset_ms extra_lead_s alternate autoplay
              from_s to_s (a time span, chart s; set when to_s > from_s)
   CMD_STOP:  -          CMD_TIME: audio_s       CMD_HIT: color hand audio_s */
typedef struct s_cmd
{
	uint8_t		type;
	uint8_t		color;
	uint8_t		hand;
	uint8_t		alternate;
	uint8_t		autoplay;
	int32_t		offset_ms;
	uint32_t	from;
	uint32_t	to;
	double		speed;
	double		extra_lead_s;
	double		from_s;
	double		to_s;
	double		audio_s;
	char		course[INPUT_COURSE_CAP];
}	t_cmd;

typedef struct s_input_hit
{
	double		audio_s;
	uint8_t		color;
	uint8_t		hand;
}	t_input_hit;

typedef struct s_input_start
{
	char		course[INPUT_COURSE_CAP];
	uint32_t	from;
	uint32_t	to;
	double		speed;
	int32_t		offset_ms;
	double		extra_lead_s;
	double		from_s;
	double		to_s;
	uint8_t		alternate;
	uint8_t		autoplay;
}	t_input_start;

typedef struct s_input
{
	t_cmd			cmds[INPUT_CMD_CAP];
	uint32_t		cmds_count;
	uint32_t		cmds_dropped;
	t_input_hit		hits[INPUT_HIT_CAP];
	uint32_t		hits_count;
	uint32_t		hits_dropped;
	t_input_start	start;
	uint8_t			has_start;
	uint8_t			stop;
	uint8_t			has_now;
	double			now_audio_s;
}	t_input;

#endif
