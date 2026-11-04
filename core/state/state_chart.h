/* core/state/state_chart.h: the parsed chart.tja, every course of it.
   Read-only after init (G-004). Fields: game/FIELDS.md */
#ifndef STATE_CHART_H
# define STATE_CHART_H
# include <stdint.h>

/* the whole file (all courses), in arena_data */
# define CHART_COURSE_CAP 16
# define CHART_NOTE_CAP 32768
# define CHART_MEASURE_CAP 4096
# define CHART_GROUP_CAP 256
# define CHART_TEXT_CAP 16

/* one course: the size of every per-note, per-measure and per-group
   array in the run's sections. Measure numbers run 1..MEASURE_CAP-1. */
# define NOTE_CAP 20480
# define MEASURE_CAP 1024
# define GROUP_CAP 128

typedef enum e_chart_kind
{
	CHART_DON,
	CHART_KA,
	CHART_DON_BIG,
	CHART_KA_BIG,
	CHART_ROLL,
	CHART_ROLL_BIG,
	CHART_BALLOON,
	CHART_KIND_COUNT
}	e_chart_kind;

/* which branch a note is written in; NONE outside branch groups */
typedef enum e_chart_branch
{
	CHART_BRANCH_NONE,
	CHART_BRANCH_N,
	CHART_BRANCH_E,
	CHART_BRANCH_M,
	CHART_BRANCH_COUNT
}	e_chart_branch;

/* times are chart seconds from measure 1; audio time = t_s - offset_s */
typedef struct s_chart_note
{
	double		t_s;
	double		end_s;
	double		bpm;
	double		scroll;
	uint32_t	measure;
	int32_t		group;
	uint32_t	count;
	uint8_t		kind;
	uint8_t		has_end;
	uint8_t		branch;
	uint8_t		gogo;
}	t_chart_note;

typedef struct s_chart_measure
{
	double		t_s;
	double		bpm;
	double		scroll;
	uint32_t	m;
	uint8_t		gogo;
}	t_chart_measure;

typedef struct s_chart_group
{
	double		t_s;
	double		end_s;
	double		decide_s;
	double		section_s;
	double		x;
	double		y;
	uint32_t	m;
	uint32_t	end_m;
	uint8_t		by_rolls;
	uint8_t		first;
	uint8_t		has_count;
	uint8_t		has[3];
}	t_chart_group;

/* note, measure and group indexes inside a course are local:
   course note i is chart.notes[note_first + i] */
typedef struct s_chart_course
{
	char		name[CHART_TEXT_CAP];
	char		base[CHART_TEXT_CAP];
	char		level[CHART_TEXT_CAP];
	double		bpm;
	double		end_s;
	uint32_t	note_first;
	uint32_t	note_count;
	uint32_t	measure_first;
	uint32_t	measure_count;
	uint32_t	group_first;
	uint32_t	group_count;
}	t_chart_course;

typedef struct s_chart
{
	const t_chart_course	*courses;
	uint32_t				course_count;
	const t_chart_note		*notes;
	uint32_t				note_count;
	const t_chart_measure	*measures;
	uint32_t				measure_count;
	const t_chart_group		*groups;
	uint32_t				group_count;
	double					offset_s;
}	t_chart;

#endif
