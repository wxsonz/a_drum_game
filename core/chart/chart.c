/* core/chart/chart.c: chart_init, the chart.tja reader. Ports
   scripts/tja.gd's read_file and parse (CONVERT-8).
   See core/chart/CONTRACT.md */
#include <string.h>
#include "chart/chart.h"
#include "chart/chart_internal.h"
#include "lib/lib_arena.h"
#include "lib/lib_num.h"

/* one run's worth of parsing: where each array stands, and the course the
   file is inside of (tja.gd `parse`'s cur and meta) */
typedef struct s_chart_reader
{
	t_chart_course	*courses;
	t_chart_note	*notes;
	t_chart_measure	*measures;
	t_chart_group	*groups;
	t_chart_token	*tokens;
	int64_t			*balloons;
	uint32_t		course_count;
	uint32_t		note_count;
	uint32_t		measure_count;
	uint32_t		group_count;
	uint32_t		balloon_count;
	t_chart_course	course;
	t_chart_build	build;
	t_chart_meta	meta;
	uint8_t			live;
	uint8_t			done;
	uint8_t			in_chart;
	uint8_t			failed;
	t_core_error	*err;
}	t_chart_reader;

/* 1. errors */
static void	chart_fail_text(t_core_error *err, const char *text)
{
	chart_err_clear(err);
	chart_err_text(err, text);
}

static void	chart_fail_cap(t_chart_reader *r, const char *what,
				uint32_t cap)
{
	if (r->failed)
		return ;
	r->failed = true;
	chart_err_clear(r->err);
	chart_err_text(r->err, "chart.tja: more than ");
	chart_err_uint(r->err, cap);
	chart_err_text(r->err, " ");
	chart_err_text(r->err, what);
}

/* 2. the charts's arrays, all of them at their caps (MEM-1: no malloc) */
static bool	chart_alloc(t_chart_reader *r, t_arena *arena)
{
	r->courses = lib_arena_take(arena,
			CHART_COURSE_CAP * sizeof *r->courses, 8);
	r->notes = lib_arena_take(arena, CHART_NOTE_CAP * sizeof *r->notes, 8);
	r->measures = lib_arena_take(arena,
			CHART_MEASURE_CAP * sizeof *r->measures, 8);
	r->groups = lib_arena_take(arena, CHART_GROUP_CAP * sizeof *r->groups,
			8);
	r->tokens = lib_arena_take(arena, CHART_TOKEN_CAP * sizeof *r->tokens,
			8);
	r->balloons = lib_arena_take(arena,
			(CHART_BALLOON_CAP * sizeof *r->balloons), 8);
	if (r->courses == NULL || r->notes == NULL || r->measures == NULL
		|| r->groups == NULL || r->tokens == NULL || r->balloons == NULL)
	{
		chart_fail_text(r->err, "chart.tja: out of memory");
		return (false);
	}
	return (true);
}

/* 3. the file with a name, wherever it stands in the list */
static const t_core_file	*chart_file(const t_core_config *cfg,
								const char *name)
{
	uint32_t	i;

	if (cfg->files == NULL)
		return (NULL);
	for (i = 0; i < cfg->file_count; i++)
	{
		if (cfg->files[i].name == NULL)
			continue ;
		if (strcmp(cfg->files[i].name, name) == 0)
			return (&cfg->files[i]);
	}
	return (NULL);
}

static t_chart_span	chart_span(const char *text)
{
	t_chart_span	span;

	span.ptr = text;
	span.len = strlen(text);
	return (span);
}

/* 4. the course a COURSE: line names, or the text itself */
static void	chart_course_name(t_chart_reader *r, t_chart_span name)
{
	if (chart_text_span_is(name, "0"))
		chart_text_copy(r->course.name, CHART_TEXT_CAP,
			chart_span("Easy"));
	else if (chart_text_span_is(name, "1"))
		chart_text_copy(r->course.name, CHART_TEXT_CAP,
			chart_span("Normal"));
	else if (chart_text_span_is(name, "2"))
		chart_text_copy(r->course.name, CHART_TEXT_CAP,
			chart_span("Hard"));
	else if (chart_text_span_is(name, "3"))
		chart_text_copy(r->course.name, CHART_TEXT_CAP,
			chart_span("Oni"));
	else if (chart_text_span_is(name, "4"))
		chart_text_copy(r->course.name, CHART_TEXT_CAP,
			chart_span("Edit"));
	else
		chart_text_copy(r->course.name, CHART_TEXT_CAP, name);
	r->course.base[0] = '\0';
	chart_text_copy(r->course.level, CHART_TEXT_CAP, chart_span("?"));
	r->course.bpm = chart_text_num(r->meta.bpm, 120.0);
	r->course.note_first = r->note_count;
	r->course.measure_first = r->measure_count;
	r->course.group_first = r->group_count;
	r->balloon_count = 0;
	r->live = 1;
	r->done = 0;
}

/* 5. #START with no course of its own: the P2 half of a double chart, or a
   file whose course lived in the site's database */
static void	chart_course_next(t_chart_reader *r)
{
	if (!r->live)
	{
		chart_text_copy(r->course.name, CHART_TEXT_CAP,
			chart_span("Oni"));
		r->course.base[0] = '\0';
		chart_text_copy(r->course.level, CHART_TEXT_CAP,
			r->meta.has_level ? r->meta.level : chart_span("?"));
		r->course.bpm = chart_text_num(r->meta.bpm, 120.0);
		r->balloon_count = 0;
	}
	else
		chart_text_copy(r->course.name, CHART_TEXT_CAP,
			chart_span(r->course.base));
	r->course.note_first = r->note_count;
	r->course.measure_first = r->measure_count;
	r->course.group_first = r->group_count;
	r->live = 1;
	r->done = 0;
}

/* 6. BALLOON: the value with its spaces turned into commas, read as int() */
static void	chart_balloons(t_chart_reader *r, t_chart_span value)
{
	size_t	at = 0;
	size_t	from;

	r->balloon_count = 0;
	while (at < value.len)
	{
		if (value.ptr[at] == ',' || value.ptr[at] == ' ')
		{
			at++;
			continue ;
		}
		from = at;
		while (at < value.len && value.ptr[at] != ','
				&& value.ptr[at] != ' ')
			at++;
		if (r->balloon_count >= CHART_BALLOON_CAP)
			continue ;
		r->balloons[r->balloon_count] = lib_num_to_int(value.ptr + from,
				at - from);
		/* a value above UINT32_MAX counts as UINT32_MAX (B4) */
		if (r->balloons[r->balloon_count] > (int64_t)UINT32_MAX)
			r->balloons[r->balloon_count] = (int64_t)UINT32_MAX;
		r->balloon_count++;
	}
}

/* 7. the header keys the chart keeps in `meta`: a LEVEL line before any
   course stands in for the course the site's database named */
static void	chart_meta_set(t_chart_reader *r, t_chart_span key,
				t_chart_span value)
{
	if (chart_text_span_is(key, "BPM"))
		r->meta.bpm = value;
	else if (chart_text_span_is(key, "LEVEL"))
	{
		r->meta.level = value;
		r->meta.has_level = true;
	}
	else if (chart_text_span_is(key, "OFFSET"))
		r->meta.offset = value;
}

/* 8. #START: the course begins; its notes are read from here to #END */
static void	chart_start(t_chart_reader *r, t_chart_span line)
{
	t_chart_span	side;
	char			buf[CHART_NUMBER_CAP];

	/* 1. a course with no #START of its own: the last course's half,
	   or the file's course from the site's database */
	if (!r->live || r->done)
		chart_course_next(r);
	/* 2. the name the next half of a double chart takes */
	if (r->course.base[0] == '\0')
		chart_text_copy(r->course.base, CHART_TEXT_CAP,
			chart_span(r->course.name));
	/* 3. a P1 or P2 side names the course after its base */
	side.ptr = line.ptr + 6;
	side.len = line.len - 6;
	chart_text_strip(side, &side);
	chart_text_copy(buf, sizeof buf, side);
	chart_text_upper(buf);
	if (strcmp(buf, "P1") == 0 || strcmp(buf, "P2") == 0)
	{
		chart_text_copy(r->course.name, CHART_TEXT_CAP,
			chart_span(r->course.base));
		chart_text_append(r->course.name, CHART_TEXT_CAP, " ");
		chart_text_append(r->course.name, CHART_TEXT_CAP, buf);
	}
	/* 4. the build reads from where the file stands */
	r->in_chart = 1;
	r->build.course = &r->course;
	r->build.balloon_count = r->balloon_count;
	r->build.note_base = r->course.note_first;
	r->build.measure_base = r->course.measure_first;
	r->build.group_base = r->course.group_first;
	chart_build_start(&r->build);
}

/* 9. #END: the course is built, and kept when the file has room for it */
static void	chart_end(t_chart_reader *r)
{
	r->in_chart = 0;
	chart_build_finish(&r->build);
	if (r->build.failed)
	{
		r->failed = 1;
		return ;
	}
	if (r->course_count >= CHART_COURSE_CAP)
	{
		chart_fail_cap(r, "courses", CHART_COURSE_CAP);
		return ;
	}
	r->courses[r->course_count] = r->course;
	r->course_count++;
	r->note_count = r->build.note_base + r->build.note_count;
	r->measure_count = r->build.measure_base + r->build.measure_count;
	r->group_count = r->build.group_base + r->build.group_count;
	r->done = 1;
}

/* 10. a line outside a chart: #START, a key, or nothing. The old parser
   keeps one dict: a LEVEL or BPM line after #END still changes the course
   it just closed, so it is written through to the stored copy (B1) */
static void	chart_header(t_chart_reader *r, t_chart_span line)
{
	t_chart_span	key;
	t_chart_span	value;
	size_t			colon;

	if (chart_text_starts(line, "#START"))
	{
		chart_start(r, line);
		return ;
	}
	if (!chart_text_key(line, &colon))
		return ;
	key.ptr = line.ptr;
	key.len = colon;
	value.ptr = line.ptr + colon + 1;
	value.len = line.len - colon - 1;
	chart_text_strip(value, &value);
	if (chart_text_span_is(key, "COURSE"))
		chart_course_name(r, value);
	else if (r->live && chart_text_span_is(key, "LEVEL"))
	{
		chart_text_copy(r->course.level, CHART_TEXT_CAP, value);
		if (r->done)
			chart_text_copy(
				r->courses[r->course_count - 1].level,
				CHART_TEXT_CAP, value);
	}
	else if (r->live && chart_text_span_is(key, "BALLOON"))
		chart_balloons(r, value);
	else if (r->live && chart_text_span_is(key, "BPM"))
	{
		r->course.bpm = chart_text_num(value, 120.0);
		if (r->done)
			r->courses[r->course_count - 1].bpm = r->course.bpm;
	}
	else
		chart_meta_set(r, key, value);
}

/* 11. every line of the file, in order */
static void	chart_lines(t_chart_reader *r, t_chart_span text)
{
	t_chart_span	line;
	size_t			at = 0;
	size_t			from = 0;
	size_t			cut;

	/* 1. each line: up to its newline, its // comment and its edges gone */
	while (from <= text.len)
	{
		at = from;
		while (at < text.len && text.ptr[at] != '\n')
			at++;
		line.ptr = text.ptr + from;
		line.len = at - from;
		from = at + 1;
		cut = 0;
		while (cut + 1 < line.len
				&& (line.ptr[cut] != '/' || line.ptr[cut + 1] != '/'))
			cut++;
		if (cut + 1 < line.len)
			line.len = cut;
		chart_text_strip(line, &line);
		if (line.len == 0)
			continue ;
		/* 2. a line of the chart: #END closes the course, the rest
		   builds the measure it stands in */
		if (r->in_chart)
		{
			if (chart_text_starts(line, "#END"))
			{
				chart_end(r);
				if (r->failed)
					return ;
				continue ;
			}
			chart_build_line(&r->build, line);
			if (r->build.failed)
			{
				r->failed = 1;
				return ;
			}
			continue ;
		}
		/* 3. a header line: #START, a key, or nothing */
		chart_header(r, line);
		if (r->failed)
			return ;
	}
}

bool	chart_init(t_chart *chart, const t_core_config *cfg, t_arena *arena,
			t_core_error *err)
{
	t_chart_reader		r;
	const t_core_file	*file;
	const t_core_file	*tkc;
	t_chart_span		text;

	chart_err_clear(err);
	memset(chart, 0, sizeof *chart);
	/* 1. the file, or why there is none (B4); chart.tkc has a reader of
	   its own (B7), and the two together are refused */
	file = chart_file(cfg, "chart.tja");
	tkc = chart_file(cfg, "chart.tkc");
	if (file != NULL && tkc != NULL)
	{
		chart_fail_text(err, "chart: both chart.tja and chart.tkc");
		return (false);
	}
	if (tkc != NULL)
		return (chart_tkc_init(chart, tkc, arena, err));
	if (file == NULL)
	{
		chart_fail_text(err, "chart.tja: missing");
		return (false);
	}
	memset(&r, 0, sizeof r);
	r.err = err;
	if (!chart_alloc(&r, arena))
		return (false);
	r.build.notes = r.notes;
	r.build.measures = r.measures;
	r.build.groups = r.groups;
	r.build.tokens = r.tokens;
	r.build.balloons = r.balloons;
	r.build.err = err;
	r.meta.bpm = chart_span("120");
	r.meta.level = chart_span("?");
	r.meta.offset = chart_span("0");
	/* 2. the bytes: a valid UTF-8 file drops its BOM, any other is read
	   byte for byte, its notes and commands being ASCII (read_file) */
	text.ptr = file->bytes;
	text.len = file->len;
	if (text.len >= 3 && chart_text_utf8_ok(text.ptr, text.len)
		&& (unsigned char)text.ptr[0] == 0xEF
		&& (unsigned char)text.ptr[1] == 0xBB
		&& (unsigned char)text.ptr[2] == 0xBF)
	{
		text.ptr += 3;
		text.len -= 3;
	}
	/* 3. the courses */
	chart_lines(&r, text);
	if (r.failed)
		return (false);
	if (r.course_count == 0)
	{
		chart_fail_text(err, "chart.tja: no playable course");
		return (false);
	}
	/* 4. what a reader of the chart sees */
	chart->courses = r.courses;
	chart->course_count = r.course_count;
	chart->notes = r.notes;
	chart->note_count = r.note_count;
	chart->measures = r.measures;
	chart->measure_count = r.measure_count;
	chart->groups = r.groups;
	chart->group_count = r.group_count;
	chart->offset_s = chart_text_num(r.meta.offset, 0.0);
	return (true);
}
