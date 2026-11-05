/* core/chart/chart_internal.h: what the chart parser's files share. A port
   of scripts/tja.gd's read_file, parse, _build and _num (CONVERT-8).
   See core/chart/CONTRACT.md */
#ifndef CHART_INTERNAL_H
# define CHART_INTERNAL_H
# include <stdbool.h>
# include <stddef.h>
# include <stdint.h>
# include "core.h"
# include "lib/lib_arena.h"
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

/* ---- the .tkc reader (game/CHART_FORMAT.md, B7-B10) ---- */

/* what one chart.tkc may hold besides its notes: scratch caps of the
   reader, named in an error as B9 names the others */
# define TKC_TEMPO_CAP 2048
# define TKC_SCROLL_CAP 2048
# define TKC_BARLINE_CAP 1024
# define TKC_GOGO_CAP 1024
# define TKC_SECTION_CAP 256
# define TKC_PATTERN_CAP 256
# define TKC_CELL_CAP 16384
# define TKC_PNOTE_CAP 4096
# define TKC_USE_CAP 4096
/* a meter's NUM and DEN, and a bar number's digits */
# define TKC_METER_MAX 1000

/* an exact position: BAR:BEAT+NUM/DEN. num 0 means no fraction (den 1).
   A pattern's cells or offsets added to a use's position may make a den
   past 192 (a lcm), never past 36864. A block pattern's note holds its
   offsets in the same shape with bar 0: beats from the use, not a bar */
typedef struct s_tkc_pos
{
	uint32_t	bar;
	uint32_t	beat;
	uint32_t	num;
	uint32_t	den;
}	t_tkc_pos;

/* a note as written (or expanded), before the sort and the times */
typedef struct s_tkc_note
{
	t_tkc_pos	pos;
	t_tkc_pos	end;
	uint32_t	line;
	uint32_t	count;
	uint8_t		kind;
	uint8_t		has_end;
}	t_tkc_note;

/* tempo, scroll and barline lines. For a tempo, q and t are its place in
   quarter notes and seconds, worked out once the meters are known. A
   scroll with `ease` 1 runs to the next scroll line's value along the
   Bezier through (0,0), (bez[0],bez[1]), (bez[2],bez[3]), (1,1): X1 Y1 X2
   Y2 as written (`linear` is 0 0 1 1) */
typedef struct s_tkc_event
{
	t_tkc_pos	pos;
	double		value;
	double		q;
	double		t;
	double		bez[4];
	uint32_t	line;
	uint8_t		on;
	uint8_t		ease;
}	t_tkc_event;

typedef struct s_tkc_range
{
	t_tkc_pos	from;
	t_tkc_pos	to;
	uint32_t	line;
}	t_tkc_range;

typedef struct s_tkc_meter
{
	uint32_t	bar;
	uint32_t	num;
	uint32_t	den;
	uint32_t	line;
}	t_tkc_meter;

typedef struct s_tkc_section
{
	uint32_t	from;
	uint32_t	to;
	uint32_t	line;
}	t_tkc_section;

/* a pattern: the short form has a grid and cells; the block form (grid 0)
   has note_count notes from note_first of t->pnotes */
typedef struct s_tkc_pattern
{
	t_chart_span	name;
	uint32_t		grid;
	uint32_t		cell_first;
	uint32_t		cell_count;
	uint32_t		note_first;
	uint32_t		note_count;
	uint32_t		line;
}	t_tkc_pattern;

typedef struct s_tkc_use
{
	t_chart_span	name;
	t_tkc_pos		pos;
	uint32_t		line;
}	t_tkc_use;

/* one bar: its meter, and where it starts in quarter notes */
typedef struct s_tkc_bar
{
	uint32_t	num;
	uint32_t	den;
	double		q;
}	t_tkc_bar;

/* a word of a line; a quoted one has its quotes gone */
typedef struct s_tkc_word
{
	t_chart_span	span;
	bool			quoted;
}	t_tkc_word;

typedef enum e_tkc_posr
{
	TKC_POS_OK,
	TKC_POS_FORMAT,
	TKC_POS_BAR_ZERO,
	TKC_POS_BAR_CAP,
	TKC_POS_FRACTION,
	TKC_POS_LOWEST
}	e_tkc_posr;

/* one chart.tkc being read: the header values the core needs, and every
   list the lines fill. All arrays live in the arena (no malloc) */
typedef struct s_tkc
{
	t_core_error	*err;
	bool			failed;
	uint32_t		err_line;
	uint32_t		line;
	uint32_t		last_line;
	uint32_t		head_line;
	bool			header_open;
	bool			notes_open;
	bool			block_open;
	uint32_t		seen;
	uint32_t		end_bar;
	int64_t			rate;
	int64_t			offset;
	uint8_t			kind;
	t_chart_span	level;
	t_tkc_note		*notes;
	t_tkc_event		*tempos;
	t_tkc_event		*scrolls;
	t_tkc_event		*barlines;
	t_tkc_range		*gogos;
	t_tkc_meter		*meters;
	t_tkc_section	*sections;
	t_tkc_pattern	*patterns;
	t_tkc_use		*uses;
	t_tkc_note		*pnotes;
	char			*cells;
	t_tkc_bar		*bars;
	uint32_t		note_count;
	uint32_t		tempo_count;
	uint32_t		scroll_count;
	uint32_t		barline_count;
	uint32_t		gogo_count;
	uint32_t		meter_count;
	uint32_t		section_count;
	uint32_t		pattern_count;
	uint32_t		use_count;
	uint32_t		cell_count;
	uint32_t		pnote_count;
}	t_tkc;

/* the arrays a parsed chart.tkc is handed on in (what a reader sees) */
typedef struct s_tkc_out
{
	t_chart_course	*course;
	t_chart_note	*notes;
	t_chart_measure	*measures;
	t_chart_group	*groups;
}	t_tkc_out;

/* chart.c: the .tkc reader, when chart.tkc was the file passed */
bool	chart_tkc_init(t_chart *chart, const t_core_file *file,
			t_arena *arena, t_core_error *err);

/* chart_tkc_text.c: errors, words, numbers, positions */
void		tkc_fail(t_tkc *t, uint32_t line, const char *what,
				const t_chart_span *word);
void		tkc_fail_pos(t_tkc *t, uint32_t line, const char *what,
				const t_tkc_pos *pos);
void		tkc_fail_cap(t_tkc *t, uint32_t line, const char *what,
				uint32_t cap);
const char	*tkc_kind_name(uint8_t kind);
t_chart_span	tkc_lit(const char *text);
bool		tkc_is(t_chart_span span, const char *text);
bool		tkc_clean(t_tkc *t, t_chart_span raw, t_chart_span *out);
bool		tkc_word(t_chart_scan *scan, t_tkc_word *word);
bool		tkc_uint(t_chart_span span, size_t digits, uint64_t *out);
bool		tkc_int(t_chart_span span, int64_t *out);
bool		tkc_decimal(t_chart_span span, double *out);
bool		tkc_pos(t_tkc *t, t_chart_span word, t_tkc_pos *out);
bool		tkc_offset(t_tkc *t, t_chart_span word, t_tkc_pos *out);
int			tkc_pos_cmp(const t_tkc_pos *a, const t_tkc_pos *b);
bool		tkc_pos_add(const t_tkc *t, const t_tkc_pos *from,
				const t_tkc_pos *off, t_tkc_pos *out);

/* chart_tkc_head.c: the header lines */
bool	tkc_header_shaped(t_chart_span line);
void	tkc_header_line(t_tkc *t, t_chart_span line);
void	tkc_header_close(t_tkc *t);

/* chart_tkc_line.c: the lines after the header */
void	tkc_line(t_tkc *t, t_chart_span line);

/* chart_tkc_fix.c: what is checked and made once every line is read */
bool	tkc_fix(t_tkc *t);

/* chart_tkc_emit.c: the times, and the chart.* arrays */
double	tkc_quarters(const t_tkc *t, const t_tkc_pos *pos);
double	tkc_time(const t_tkc *t, const t_tkc_pos *pos);
void	tkc_emit(t_tkc *t, const t_tkc_out *out);

/* chart_tkc_curve.c: the speed inside an eased scroll span (section 4b) */
double	tkc_curve_speed(const t_tkc *t, const t_tkc_event *from,
			const t_tkc_pos *pos);

#endif
