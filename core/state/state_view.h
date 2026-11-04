/* core/state/state_view.h: everything the engine reads (ENGINE-4). Times
   are chart seconds; the engine places them with its own clock (G-001).
   Fields: game/FIELDS.md */
#ifndef STATE_VIEW_H
# define STATE_VIEW_H
# include <stdint.h>
# include "state/state_chart.h"
# include "state/state_score.h"

# define VIEW_NOTE_CAP 4096
# define VIEW_BAR_CAP 256
# define VIEW_EVENT_CAP 1024
# define VIEW_DENSITY_BINS 110
# define VIEW_TEXT_CAP 16

typedef enum e_view_event_type
{
	VIEW_EV_JUDGE,
	VIEW_EV_DRUM,
	VIEW_EV_BRANCH,
	VIEW_EV_OVER,
	VIEW_EV_TYPE_COUNT
}	e_view_event_type;

/* each type uses only some fields; the rest stay 0 (see view/CONTRACT.md) */
typedef struct s_view_event
{
	uint8_t		type;
	uint8_t		grade;
	uint8_t		kind;
	uint8_t		pressed;
	uint8_t		color;
	uint8_t		hand;
	uint8_t		slip;
	uint8_t		popped;
	uint8_t		branch;
	uint8_t		by_rolls;
	uint8_t		forfeit;
	uint32_t	note;
	uint32_t	combo;
	uint32_t	combo_lost;
	uint32_t	hits;
	uint32_t	group;
	double		t_s;
	double		dt_s;
	double		value;
	double		x;
	double		y;
}	t_view_event;

/* a note near now; hand is the label to show (after re-anchoring) */
typedef struct s_view_note
{
	double		t_s;
	double		end_s;
	double		bpm;
	double		scroll;
	uint32_t	id;
	uint32_t	roll_hits;
	uint32_t	count;
	uint8_t		kind;
	uint8_t		has_end;
	uint8_t		grade;
	uint8_t		hand;
	uint8_t		free;
}	t_view_note;

typedef struct s_view_bar
{
	double		t_s;
	double		bpm;
	double		scroll;
}	t_view_bar;

/* one judged hit note of the run, for the note log (NoteLog) */
typedef struct s_view_row
{
	double		t_s;
	double		dt_s;
	double		bpm;
	uint32_t	measure;
	uint32_t	ghost;
	uint8_t		kind;
	uint8_t		free;
	uint8_t		pressed;
	uint8_t		color;
	uint8_t		hand;
	uint8_t		grade;
}	t_view_row;

/* the run record's numbers, filled once, on the tick the run ends */
typedef struct s_view_result
{
	uint32_t	good;
	uint32_t	ok;
	uint32_t	bad;
	uint32_t	total;
	uint32_t	points;
	double		gauge_shown;
	uint32_t	max_combo;
	uint32_t	drum;
	uint32_t	slips;
	uint32_t	checked;
	uint32_t	hits;
	double		mean_s;
	double		sd_s;
	uint32_t	hist[SCORE_HIST_BINS];
	uint8_t		cleared;
	uint8_t		forfeit;
	uint8_t		partial;
	double		clear_pct;
	uint32_t	m_total;
	uint32_t	m_good[MEASURE_CAP];
	uint32_t	m_ok[MEASURE_CAP];
	uint32_t	m_bad[MEASURE_CAP];
	uint32_t	m_slip[MEASURE_CAP];
	uint8_t		route[GROUP_CAP];
	uint32_t	group_count;
	t_view_row	rows[NOTE_CAP];
	uint32_t	row_count;
}	t_view_result;

typedef struct s_view
{
	uint8_t			phase;
	uint8_t			forfeit;
	uint8_t			alternate;
	uint8_t			autoplay;
	uint32_t		from;
	uint32_t		to;
	double			speed;
	double			now_s;
	double			chart_offset_s;
	double			start_audio_s;
	char			course_name[VIEW_TEXT_CAP];
	char			course_level[VIEW_TEXT_CAP];
	uint32_t		good;
	uint32_t		ok;
	uint32_t		bad;
	uint32_t		combo;
	uint32_t		max_combo;
	uint32_t		points;
	double			gauge;
	double			gauge_shown;
	double			clear_pct;
	uint32_t		slips;
	uint32_t		drum;
	uint32_t		total;
	uint8_t			has_measure;
	uint8_t			gogo;
	uint8_t			branch_now;
	double			measure_t_s;
	double			measure_bpm;
	t_view_note		notes[VIEW_NOTE_CAP];
	uint32_t		notes_count;
	uint32_t		notes_dropped;
	t_view_bar		bars[VIEW_BAR_CAP];
	uint32_t		bars_count;
	uint32_t		bars_dropped;
	t_view_event	events[VIEW_EVENT_CAP];
	uint32_t		events_count;
	uint32_t		events_dropped;
	t_score_mark	marks[NOTE_CAP];
	uint32_t		marks_count;
	double			density[VIEW_DENSITY_BINS];
	double			span0_s;
	double			span1_s;
	uint8_t			has_result;
	t_view_result	result;
}	t_view;

#endif
