/* core/chart/chart_internal.h: what the chart parser's files share. A port
   of scripts/tja.gd's read_file, parse, _build and _num (CONVERT-8).
   See core/chart/CONTRACT.md */
#ifndef CHART_INTERNAL_H
# define CHART_INTERNAL_H
# include <stdbool.h>
# include <stddef.h>
# include <stdint.h>
# include "core.h"
# include "state/state_chart.h"

/* a piece of the chart file's bytes */
typedef struct s_chart_span
{
	const char	*ptr;
	size_t		len;
}	t_chart_span;

/* a line split at single spaces, as `split(" ", false)` does: empty
   parts are dropped, so a tab is not a split. `at` is the read head */
typedef struct s_chart_scan
{
	const char	*ptr;
	size_t		len;
	size_t		at;
	bool		done;
}	t_chart_scan;

/* one place in a measure: a note character, or a command line applied
   where it stands (tja.gd `tokens`) */
typedef struct s_chart_token
{
	const char	*cmd;	/* the line, NULL for a character */
	uint32_t	len;	/* that line's length */
	char		ch;		/* the character, 0 for a command */
}	t_chart_token;

/* the state a branch group starts from (tja.gd `save`) */
typedef struct s_chart_save
{
	double	bpm;
	double	scroll;
	double	num;
	double	den;
	uint8_t	gogo;
}	t_chart_save;

/* the header values the old parser keeps in `meta` */
typedef struct s_chart_meta
{
	t_chart_span	bpm;
	t_chart_span	level;
	t_chart_span	offset;
	bool			has_level;
}	t_chart_meta;

/* Two scratch caps of the port. CHART_TOKEN_CAP is the 65536-token cap B4
   names: a measure past it is refused, where the old parser, which has no
   token cap, reads the measure on — a known difference of the port.
   CHART_BALLOON_CAP drops the BALLOON: values past a course's note cap;
   the old parser keeps them, but a course's notes can consume at most
   NOTE_CAP of them, so the drop never shows. */
# define CHART_TOKEN_CAP 65536
# define CHART_BALLOON_CAP NOTE_CAP
# define CHART_NUMBER_CAP 32
# define CHART_PIECE_CAP 64

/* one course's running state while its lines are read (tja.gd `s`) */
typedef struct s_chart_build
{
	t_chart_course	*course;
	t_chart_note	*notes;
	t_chart_measure	*measures;
	t_chart_group	*groups;
	t_chart_token	*tokens;
	int64_t			*balloons;
	uint32_t		balloon_count;
	uint32_t		token_count;
	uint32_t		note_base;
	uint32_t		note_count;
	uint32_t		measure_base;
	uint32_t		measure_count;
	uint32_t		group_base;
	uint32_t		group_count;
	double			bpm;
	double			scroll;
	double			num;
	double			den;
	double			t;
	double			section_t;
	double			prev_section_t;
	uint32_t		m;
	uint32_t		balloon;
	int32_t			roll;
	int32_t			grp;
	uint8_t			branch;
	uint8_t			gogo;
	t_chart_save	save;
	t_core_error	*err;
	bool			failed;
}	t_chart_build;

/* chart_text.c */
void	chart_text_strip(t_chart_span in, t_chart_span *out);
bool	chart_text_starts(t_chart_span text, const char *prefix);
bool	chart_text_span_is(t_chart_span span, const char *upper);
bool	chart_text_key(t_chart_span text, size_t *colon);
double	chart_text_num(t_chart_span text, double fallback);
bool	chart_text_utf8_ok(const char *bytes, size_t len);
bool	chart_scan_next(t_chart_scan *scan, t_chart_span *out);
bool	chart_scan_span(t_chart_scan *scan, t_chart_span *out);
double	chart_text_piece_num(t_chart_span piece, char *buf, size_t cap);
char	chart_text_note(char ch);
void	chart_text_copy(char *dst, size_t cap, t_chart_span src);
void	chart_text_append(char *dst, size_t cap, const char *text);
void	chart_text_upper(char *text);
void	chart_err_clear(t_core_error *err);
void	chart_err_text(t_core_error *err, const char *text);
void	chart_err_uint(t_core_error *err, uint32_t value);

/* chart_build.c */
void	chart_build_start(t_chart_build *b);
void	chart_build_line(t_chart_build *b, t_chart_span line);
void	chart_build_finish(t_chart_build *b);

#endif
