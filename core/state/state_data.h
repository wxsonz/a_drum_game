/* core/state/state_data.h: the data tables, parsed at init (DATA-5).
   Tables: game/DATA.md. Fields: game/FIELDS.md */
#ifndef STATE_DATA_H
# define STATE_DATA_H
# include <stdint.h>

# define DATA_JUDGE_CAP 8
# define DATA_COURSE_CAP 16
# define DATA_NAME_CAP 16

/* data/judge.csv: one row per grade (good, ok, bad) */
typedef struct s_data_judge
{
	char	name[DATA_NAME_CAP];
	double	window_s;
	double	gauge;
	double	accuracy;
	double	points;
}	t_data_judge;

/* data/course.csv: one row per course name */
typedef struct s_data_course
{
	char	name[DATA_NAME_CAP];
	double	clear_pct;
}	t_data_course;

/* data/play.csv: exactly one row */
typedef struct s_data_play
{
	double	lead_s;
	double	end_pad_s;
	double	over_pad_s;
	double	break_reset_s;
	double	clear_default_pct;
	double	score_max;
	double	drum_points;
	double	hist_range_s;
	double	auto_balloon_s;
}	t_data_play;

typedef struct s_data
{
	const t_data_judge	*judge;
	uint32_t			judge_count;
	uint32_t			row_good;
	uint32_t			row_ok;
	uint32_t			row_bad;
	const t_data_course	*course;
	uint32_t			course_count;
	const t_data_play	*play;
}	t_data;

#endif
