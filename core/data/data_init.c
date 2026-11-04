/* core/data/data_init.c: parses data tables at init (DATA-5).
   See core/data/CONTRACT.md */
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>
#include "core.h"
#include "data/data.h"
#include "data/data_internal.h"
#include "lib/lib_arena.h"
#include "lib/lib_csv.h"
#include "lib/lib_num.h"
#include "state/state_data.h"

static void	err_buf_cat(char *dst, size_t cap, const char *src)
{
	size_t	len;
	size_t	i;

	len = strlen(dst);
	i = 0;
	while (src[i] && (len + i + 1) < cap)
	{
		dst[len + i] = src[i];
		i++;
	}
	dst[len + i] = '\0';
}

static void	err_buf_cat_slice(char *dst, size_t cap, const char *ptr,
				size_t slen)
{
	size_t	len;
	size_t	i;

	len = strlen(dst);
	i = 0;
	while (i < slen && (len + i + 1) < cap)
	{
		dst[len + i] = ptr[i];
		i++;
	}
	dst[len + i] = '\0';
}

static void	err_buf_cat_uint(char *dst, size_t cap, uint32_t val)
{
	char	rev[16];
	char	tmp[16];
	int32_t	rpos;
	int32_t	pos;

	rpos = 0;
	pos = 0;
	if (val == 0)
		tmp[pos++] = '0';
	else
	{
		while (val > 0)
		{
			rev[rpos++] = (char)('0' + (val % 10));
			val /= 10;
		}
		while (rpos > 0)
			tmp[pos++] = rev[--rpos];
	}
	tmp[pos] = '\0';
	err_buf_cat(dst, cap, tmp);
}

static bool	err_missing_file(const t_data_ctx *ctx)
{
	ctx->err->text[0] = '\0';
	err_buf_cat(ctx->err->text, sizeof(ctx->err->text), ctx->file);
	err_buf_cat(ctx->err->text, sizeof(ctx->err->text), ": missing");
	return (false);
}

static bool	err_missing_col(const t_data_ctx *ctx, const char *col)
{
	ctx->err->text[0] = '\0';
	err_buf_cat(ctx->err->text, sizeof(ctx->err->text), ctx->file);
	err_buf_cat(ctx->err->text, sizeof(ctx->err->text), ":1: no column ");
	err_buf_cat(ctx->err->text, sizeof(ctx->err->text), col);
	return (false);
}

static bool	err_name_too_long(const t_data_ctx *ctx, uint32_t line)
{
	ctx->err->text[0] = '\0';
	err_buf_cat(ctx->err->text, sizeof(ctx->err->text), ctx->file);
	err_buf_cat(ctx->err->text, sizeof(ctx->err->text), ":");
	err_buf_cat_uint(ctx->err->text, sizeof(ctx->err->text), line);
	err_buf_cat(ctx->err->text, sizeof(ctx->err->text), ": name too long");
	return (false);
}

static bool	err_too_many_rows(const t_data_ctx *ctx, uint32_t line)
{
	ctx->err->text[0] = '\0';
	err_buf_cat(ctx->err->text, sizeof(ctx->err->text), ctx->file);
	err_buf_cat(ctx->err->text, sizeof(ctx->err->text), ":");
	err_buf_cat_uint(ctx->err->text, sizeof(ctx->err->text), line);
	err_buf_cat(ctx->err->text, sizeof(ctx->err->text), ": too many rows");
	return (false);
}

static bool	err_bad_num(const t_data_ctx *ctx, uint32_t line,
				t_lib_slice cell, const char *col)
{
	ctx->err->text[0] = '\0';
	err_buf_cat(ctx->err->text, sizeof(ctx->err->text), ctx->file);
	err_buf_cat(ctx->err->text, sizeof(ctx->err->text), ":");
	err_buf_cat_uint(ctx->err->text, sizeof(ctx->err->text), line);
	err_buf_cat(ctx->err->text, sizeof(ctx->err->text), ": bad number '");
	err_buf_cat_slice(ctx->err->text, sizeof(ctx->err->text),
		cell.ptr, cell.len);
	err_buf_cat(ctx->err->text, sizeof(ctx->err->text), "' in ");
	err_buf_cat(ctx->err->text, sizeof(ctx->err->text), col);
	return (false);
}

static bool	err_no_row(const t_data_ctx *ctx, const char *name)
{
	ctx->err->text[0] = '\0';
	err_buf_cat(ctx->err->text, sizeof(ctx->err->text), ctx->file);
	err_buf_cat(ctx->err->text, sizeof(ctx->err->text), ": no row '");
	err_buf_cat(ctx->err->text, sizeof(ctx->err->text), name);
	err_buf_cat(ctx->err->text, sizeof(ctx->err->text), "'");
	return (false);
}

static bool	err_play_rows(const t_data_ctx *ctx)
{
	ctx->err->text[0] = '\0';
	err_buf_cat(ctx->err->text, sizeof(ctx->err->text),
		"play.csv: needs exactly one row");
	return (false);
}

static const t_core_file	*find_file(const t_core_config *cfg,
								const char *name)
{
	uint32_t	i;

	if (!cfg || !cfg->files)
		return (NULL);
	i = 0;
	while (i < cfg->file_count)
	{
		if (cfg->files[i].name && strcmp(cfg->files[i].name, name) == 0)
			return (&cfg->files[i]);
		i++;
	}
	return (NULL);
}

static int32_t	find_col(const t_lib_csv_row *row, const char *name)
{
	uint32_t	i;

	i = 0;
	while (i < row->count)
	{
		if (lib_slice_is(row->cells[i], name))
			return ((int32_t)i);
		i++;
	}
	return (-1);
}

static bool	bind_col(const t_data_ctx *ctx, const t_lib_csv_row *header,
				const char *name, t_data_col *col)
{
	col->name = name;
	col->idx = find_col(header, name);
	if (col->idx < 0)
		return (err_missing_col(ctx, name));
	return (true);
}

static bool	parse_field(const t_data_ctx *ctx, const t_lib_csv_row *row,
				const t_data_col *col, double *out)
{
	t_lib_slice	cell;

	cell.ptr = "";
	cell.len = 0;
	if (col->idx >= 0 && (uint32_t)col->idx < row->count)
		cell = row->cells[col->idx];
	if (!lib_num_is_float(cell.ptr, cell.len))
		return (err_bad_num(ctx, row->line, cell, col->name));
	lib_num_parse_float(cell.ptr, cell.len, out);
	return (true);
}

static bool	parse_name(const t_data_ctx *ctx, const t_lib_csv_row *row,
				int32_t col_idx, char *dst)
{
	t_lib_slice	cell;

	cell.ptr = "";
	cell.len = 0;
	if (col_idx >= 0 && (uint32_t)col_idx < row->count)
		cell = row->cells[col_idx];
	if (cell.len >= DATA_NAME_CAP)
		return (err_name_too_long(ctx, row->line));
	memcpy(dst, cell.ptr, cell.len);
	dst[cell.len] = '\0';
	return (true);
}

static bool	parse_judge(t_data *data, const t_core_config *cfg,
				t_arena *arena, t_core_error *err)
{
	t_data_ctx			ctx;
	t_data_col			c_win;
	t_data_col			c_gauge;
	t_data_col			c_acc;
	t_data_col			c_pts;
	t_data_judge		rows[DATA_JUDGE_CAP];
	t_lib_csv			csv;
	t_lib_csv_row		header;
	t_lib_csv_row		r;
	t_data_judge		*mem;
	const t_core_file	*f;
	int32_t				col_name;
	int32_t				good_idx;
	int32_t				ok_idx;
	int32_t				bad_idx;
	uint32_t			count;
	uint32_t			i;

	/* 1. find file */
	ctx.file = "judge.csv";
	ctx.err = err;
	f = find_file(cfg, ctx.file);
	if (!f)
		return (err_missing_file(&ctx));

	/* 2. parse header */
	lib_csv_start(&csv, f->bytes, f->len);
	if (!lib_csv_next(&csv, &header))
		header.count = 0;
	col_name = find_col(&header, "name");
	if (col_name < 0)
		return (err_missing_col(&ctx, "name"));
	if (!bind_col(&ctx, &header, "window_s", &c_win))
		return (false);
	if (!bind_col(&ctx, &header, "gauge", &c_gauge))
		return (false);
	if (!bind_col(&ctx, &header, "accuracy", &c_acc))
		return (false);
	if (!bind_col(&ctx, &header, "points", &c_pts))
		return (false);

	/* 3. parse data rows */
	count = 0;
	while (lib_csv_next(&csv, &r))
	{
		if (count >= DATA_JUDGE_CAP)
			return (err_too_many_rows(&ctx, r.line));
		if (!parse_name(&ctx, &r, col_name, rows[count].name))
			return (false);
		if (!parse_field(&ctx, &r, &c_win, &rows[count].window_s))
			return (false);
		if (!parse_field(&ctx, &r, &c_gauge, &rows[count].gauge))
			return (false);
		if (!parse_field(&ctx, &r, &c_acc, &rows[count].accuracy))
			return (false);
		if (!parse_field(&ctx, &r, &c_pts, &rows[count].points))
			return (false);
		count++;
	}

	/* 4. find required rows */
	good_idx = -1;
	ok_idx = -1;
	bad_idx = -1;
	i = 0;
	while (i < count)
	{
		if (good_idx < 0 && strcmp(rows[i].name, "good") == 0)
			good_idx = (int32_t)i;
		if (ok_idx < 0 && strcmp(rows[i].name, "ok") == 0)
			ok_idx = (int32_t)i;
		if (bad_idx < 0 && strcmp(rows[i].name, "bad") == 0)
			bad_idx = (int32_t)i;
		i++;
	}
	if (good_idx < 0)
		return (err_no_row(&ctx, "good"));
	if (ok_idx < 0)
		return (err_no_row(&ctx, "ok"));
	if (bad_idx < 0)
		return (err_no_row(&ctx, "bad"));

	/* 5. allocate and store in state */
	mem = lib_arena_take(arena, sizeof(t_data_judge) * count,
			_Alignof(t_data_judge));
	if (!mem)
		return (false);
	memcpy(mem, rows, sizeof(t_data_judge) * count);
	data->judge = mem;
	data->judge_count = count;
	data->row_good = (uint32_t)good_idx;
	data->row_ok = (uint32_t)ok_idx;
	data->row_bad = (uint32_t)bad_idx;
	return (true);
}

static bool	parse_course(t_data *data, const t_core_config *cfg,
				t_arena *arena, t_core_error *err)
{
	t_data_ctx			ctx;
	t_data_col			c_clear;
	t_data_course		rows[DATA_COURSE_CAP];
	t_lib_csv			csv;
	t_lib_csv_row		header;
	t_lib_csv_row		r;
	t_data_course		*mem;
	const t_core_file	*f;
	int32_t				col_name;
	uint32_t			count;

	/* 1. find file */
	ctx.file = "course.csv";
	ctx.err = err;
	f = find_file(cfg, ctx.file);
	if (!f)
		return (err_missing_file(&ctx));

	/* 2. parse header */
	lib_csv_start(&csv, f->bytes, f->len);
	if (!lib_csv_next(&csv, &header))
		header.count = 0;
	col_name = find_col(&header, "name");
	if (col_name < 0)
		return (err_missing_col(&ctx, "name"));
	if (!bind_col(&ctx, &header, "clear_pct", &c_clear))
		return (false);

	/* 3. parse data rows */
	count = 0;
	while (lib_csv_next(&csv, &r))
	{
		if (count >= DATA_COURSE_CAP)
			return (err_too_many_rows(&ctx, r.line));
		if (!parse_name(&ctx, &r, col_name, rows[count].name))
			return (false);
		if (!parse_field(&ctx, &r, &c_clear, &rows[count].clear_pct))
			return (false);
		count++;
	}

	/* 4. allocate and store in state */
	mem = NULL;
	if (count > 0)
	{
		mem = lib_arena_take(arena, sizeof(t_data_course) * count,
				_Alignof(t_data_course));
		if (!mem)
			return (false);
		memcpy(mem, rows, sizeof(t_data_course) * count);
	}
	data->course = mem;
	data->course_count = count;
	return (true);
}

static bool	parse_play(t_data *data, const t_core_config *cfg,
				t_arena *arena, t_core_error *err)
{
	t_data_ctx			ctx;
	t_data_col			c_lead;
	t_data_col			c_end_pad;
	t_data_col			c_over_pad;
	t_data_col			c_break;
	t_data_col			c_clear;
	t_data_col			c_score;
	t_data_col			c_drum;
	t_data_col			c_hist;
	t_data_col			c_auto;
	t_data_play			row_data;
	t_lib_csv			csv;
	t_lib_csv_row		header;
	t_lib_csv_row		r;
	t_data_play			*mem;
	const t_core_file	*f;
	uint32_t			count;

	/* 1. find file */
	ctx.file = "play.csv";
	ctx.err = err;
	f = find_file(cfg, ctx.file);
	if (!f)
		return (err_missing_file(&ctx));

	/* 2. parse header */
	lib_csv_start(&csv, f->bytes, f->len);
	if (!lib_csv_next(&csv, &header))
		header.count = 0;
	if (!bind_col(&ctx, &header, "lead_s", &c_lead))
		return (false);
	if (!bind_col(&ctx, &header, "end_pad_s", &c_end_pad))
		return (false);
	if (!bind_col(&ctx, &header, "over_pad_s", &c_over_pad))
		return (false);
	if (!bind_col(&ctx, &header, "break_reset_s", &c_break))
		return (false);
	if (!bind_col(&ctx, &header, "clear_default_pct", &c_clear))
		return (false);
	if (!bind_col(&ctx, &header, "score_max", &c_score))
		return (false);
	if (!bind_col(&ctx, &header, "drum_points", &c_drum))
		return (false);
	if (!bind_col(&ctx, &header, "hist_range_s", &c_hist))
		return (false);
	if (!bind_col(&ctx, &header, "auto_balloon_s", &c_auto))
		return (false);

	/* 3. parse data rows */
	count = 0;
	while (lib_csv_next(&csv, &r))
	{
		count++;
		if (count > 1)
			return (err_play_rows(&ctx));
		if (!parse_field(&ctx, &r, &c_lead, &row_data.lead_s))
			return (false);
		if (!parse_field(&ctx, &r, &c_end_pad, &row_data.end_pad_s))
			return (false);
		if (!parse_field(&ctx, &r, &c_over_pad, &row_data.over_pad_s))
			return (false);
		if (!parse_field(&ctx, &r, &c_break, &row_data.break_reset_s))
			return (false);
		if (!parse_field(&ctx, &r, &c_clear, &row_data.clear_default_pct))
			return (false);
		if (!parse_field(&ctx, &r, &c_score, &row_data.score_max))
			return (false);
		if (!parse_field(&ctx, &r, &c_drum, &row_data.drum_points))
			return (false);
		if (!parse_field(&ctx, &r, &c_hist, &row_data.hist_range_s))
			return (false);
		if (!parse_field(&ctx, &r, &c_auto, &row_data.auto_balloon_s))
			return (false);
	}
	if (count != 1)
		return (err_play_rows(&ctx));

	/* 4. allocate and store in state */
	mem = lib_arena_take(arena, sizeof(t_data_play), _Alignof(t_data_play));
	if (!mem)
		return (false);
	memcpy(mem, &row_data, sizeof(t_data_play));
	data->play = mem;
	return (true);
}

bool	data_init(t_data *data, const t_core_config *cfg, t_arena *arena,
			t_core_error *err)
{
	/* 1. clear state and check arguments */
	if (!data || !cfg || !arena || !err)
		return (false);
	memset(data, 0, sizeof(*data));
	err->text[0] = '\0';

	/* 2. parse judge.csv */
	if (!parse_judge(data, cfg, arena, err))
		return (false);

	/* 3. parse course.csv */
	if (!parse_course(data, cfg, arena, err))
		return (false);

	/* 4. parse play.csv */
	if (!parse_play(data, cfg, arena, err))
		return (false);

	return (true);
}
