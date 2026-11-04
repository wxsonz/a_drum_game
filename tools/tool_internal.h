/* tools/tool_internal.h: the field table and the helpers that tools/run and
   tools/test_system share. Fields: game/FIELDS.md. Dumps: CHECK-2. */
#ifndef TOOL_INTERNAL_H
# define TOOL_INTERNAL_H
# include <stdbool.h>
# include <stddef.h>
# include <stdint.h>
# include <stdio.h>
# include "core.h"
# include "state/state.h"

# define TOOL_ERROR_CAP 256
# define TOOL_NAME_CAP 96

typedef struct s_tool_error
{
	char	text[TOOL_ERROR_CAP];
}	t_tool_error;

/* how a field is written in a dump and read back by set and expect */
typedef enum e_field_type
{
	FIELD_U8,
	FIELD_U32,
	FIELD_U64,
	FIELD_I32,
	FIELD_DOUBLE,
	FIELD_STRING,
	FIELD_TYPE_COUNT
}	e_field_type;

/* how many items a dump prints: a queue's count, a course's sizes, or cap */
typedef enum e_field_count
{
	FIELD_COUNT_ONE,
	FIELD_COUNT_CAP,
	FIELD_COUNT_CMDS,
	FIELD_COUNT_INPUT_HITS,
	FIELD_COUNT_AUTOPLAY_HITS,
	FIELD_COUNT_JUDGED,
	FIELD_COUNT_DRUMS,
	FIELD_COUNT_DECISIONS,
	FIELD_COUNT_SCORE_MARKS,
	FIELD_COUNT_SCORE_JUDGED,
	FIELD_COUNT_ERRORS,
	FIELD_COUNT_VIEW_NOTES,
	FIELD_COUNT_VIEW_BARS,
	FIELD_COUNT_VIEW_EVENTS,
	FIELD_COUNT_VIEW_MARKS,
	FIELD_COUNT_VIEW_ROWS,
	FIELD_COUNT_ROUTE_COUNT,
	FIELD_COUNT_COURSE_NOTES,
	FIELD_COUNT_COURSE_GROUPS,
	FIELD_COUNT_COURSE_LAST_M,
	FIELD_COUNT_RESULT_LAST_M,
	FIELD_COUNT_RESULT_GROUPS,
	FIELD_COUNT_CHART_COURSES,
	FIELD_COUNT_CHART_NOTES,
	FIELD_COUNT_CHART_MEASURES,
	FIELD_COUNT_CHART_GROUPS,
	FIELD_COUNT_DATA_JUDGE,
	FIELD_COUNT_DATA_COURSE,
	FIELD_COUNT_KIND_COUNT
}	e_field_count;

/* One row of the dump: `base[i].member`, or just `base` when stride is 0.
   ptr: the items live behind the pointer at offset. only_result: the field
   belongs to view.result, printed only when view.has_result is set. */
typedef struct s_field
{
	const char	*base;
	const char	*member;
	uint32_t	offset;
	uint32_t	stride;
	uint32_t	inner;
	uint32_t	cap;
	uint32_t	first;
	uint32_t	size;
	uint8_t		type;
	uint8_t		count;
	uint8_t		ptr;
	uint8_t		only_result;
}	t_field;

extern const t_field	field_table[];
extern const uint32_t	field_table_count;

typedef struct s_field_check
{
	bool		ok;
	char		got[64];
	t_tool_error	err;
}	t_field_check;

void	field_dump(const t_state *state, FILE *out,
			const char *const *prefixes, uint32_t prefix_count);
bool	field_set(t_state *state, const char *name, const char *text,
			t_tool_error *err);
bool	field_expect(const t_state *state, const char *name, const char *text,
			t_field_check *check);

typedef struct s_tool_state
{
	t_state	*state;
	void	*memory;
}	t_tool_state;

typedef struct s_tool_setup
{
	const char	*data_dir;
	const char	*chart_path;
	uint64_t	seed;
}	t_tool_setup;

bool	tool_read_file(const char *path, char **bytes, size_t *len,
			t_tool_error *err);
char	*tool_path_join(const char *dir, const char *name);
char	*tool_text_copy(const char *text);
void	tool_error_set(t_tool_error *err, const char *text);
void	tool_error_join(t_tool_error *err, const char *first,
			const char *second);
bool	tool_parse_u64(const char *text, uint64_t *out);
bool	tool_parse_u32(const char *text, uint32_t *out);
bool	tool_parse_i32(const char *text, int32_t *out);
bool	tool_parse_double(const char *text, double *out);
bool	tool_value_equal(const char *a, const char *b);
bool	tool_cmd_parse(const char *text, t_cmd *cmd, t_tool_error *err);
bool	tool_state_start(t_tool_state *tool, const t_tool_setup *setup,
			t_tool_error *err);
void	tool_state_stop(t_tool_state *tool);

#endif
