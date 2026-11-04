/* tests/data/data_test.h: helpers shared by the data tests (header only,
   so each test stays one program). Test files are written here, never
   gathered: the B1 and B6 text is a copy of the data/ csv files. */
#ifndef DATA_TEST_H
# define DATA_TEST_H
# include <stdbool.h>
# include <stdio.h>
# include <string.h>
# include "core.h"
# include "state/state.h"
# include "lib/lib_arena.h"
# include "data/data.h"
# include "data/data_read.h"

# define DT_JUDGE "name,window_s,gauge,accuracy,points\n" \
	"good,0.025,1.0,1.0,2\nok,0.075,0.5,0.5,1\nbad,0.108,-1.0,0.0,0\n"
# define DT_COURSE "name,clear_pct\nEasy,60\nNormal,70\nHard,70\nOni,80\n"
# define DT_PLAY_HEAD "lead_s,end_pad_s,over_pad_s,break_reset_s," \
	"clear_default_pct,score_max,drum_points,hist_range_s,auto_balloon_s"
# define DT_PLAY DT_PLAY_HEAD "\n2.0,1.0,0.5,1.5,80,1000000,100,0.08,0.07\n"

# define CHECK(cond, what) \
	do { if (!(cond)) { printf("FAIL %s: %s\n", __FILE__, what); \
		return (1); } } while (0)
# define CHECK_D(got, want, what) \
	do { double g_ = (got); double w_ = (want); if (g_ != w_) { \
		printf("FAIL %s: %s: got %.17g, want %.17g\n", __FILE__, what, \
			g_, w_); return (1); } } while (0)
# define CHECK_U(got, want, what) \
	do { unsigned long g_ = (got); unsigned long w_ = (want); if (g_ != w_) { \
		printf("FAIL %s: %s: got %lu, want %lu\n", __FILE__, what, \
			g_, w_); return (1); } } while (0)
# define CHECK_S(got, want, what) \
	do { if (strcmp((got), (want)) != 0) { \
		printf("FAIL %s: %s: got '%s', want '%s'\n", __FILE__, what, \
			(got), (want)); return (1); } } while (0)

/* A run of data_init over in-memory files. A NULL text is a missing file. */
typedef struct s_dt
{
	t_data			data;
	t_core_error	err;
	t_arena			arena;
	unsigned char	mem[8192];
	t_core_file		files[4];
	t_core_config	cfg;
	bool			ok;
}	t_dt;

static inline void	dt_run(t_dt *dt, const char *judge, const char *course,
						const char *play)
{
	const char	*names[3] = {"judge.csv", "course.csv", "play.csv"};
	const char	*texts[3];
	int			i;

	texts[0] = judge;
	texts[1] = course;
	texts[2] = play;
	memset(dt, 0, sizeof(*dt));
	memset(dt->err.text, 'Z', sizeof(dt->err.text) - 1);
	dt->err.text[0] = '\0';
	dt->files[0].name = "chart.tja";
	dt->files[0].bytes = "#START\n#END\n";
	dt->files[0].len = strlen(dt->files[0].bytes);
	dt->cfg.file_count = 1;
	i = 0;
	while (i < 3)
	{
		if (texts[i])
		{
			dt->files[dt->cfg.file_count].name = names[i];
			dt->files[dt->cfg.file_count].bytes = texts[i];
			dt->files[dt->cfg.file_count].len = strlen(texts[i]);
			dt->cfg.file_count++;
		}
		i++;
	}
	dt->cfg.ups = 60;
	dt->cfg.files = dt->files;
	lib_arena_init(&dt->arena, dt->mem, sizeof(dt->mem));
	dt->ok = data_init(&dt->data, &dt->cfg, &dt->arena, &dt->err);
}

/* Expect init to fail with this exact text. Returns 0 on pass. */
static inline int	dt_expect_error(const char *me, const char *judge,
						const char *course, const char *play,
						const char *want)
{
	t_dt	dt;

	dt_run(&dt, judge, course, play);
	if (dt.ok)
	{
		printf("FAIL %s: data_init returned true, want false (%s)\n",
			me, want);
		return (1);
	}
	if (strcmp(dt.err.text, want) != 0)
	{
		printf("FAIL %s: err->text got '%s', want '%s'\n", me,
			dt.err.text, want);
		return (1);
	}
	return (0);
}

/* The values of DT_JUDGE / DT_COURSE / DT_PLAY, found by name. */
static inline int	dt_check_shipped(const char *me, const t_dt *dt)
{
	static const char *const	jn[3] = {"good", "ok", "bad"};
	static const double			jv[3][4] = {{0.025, 1.0, 1.0, 2},
		{0.075, 0.5, 0.5, 1}, {0.108, -1.0, 0.0, 0}};
	static const char *const	cn[4] = {"Easy", "Normal", "Hard", "Oni"};
	static const double			cv[4] = {60, 70, 70, 80};
	static const double			pv[9] = {2.0, 1.0, 0.5, 1.5, 80, 1000000,
		100, 0.08, 0.07};
	const t_data_play			*p;
	const uint32_t				rows[3] = {dt->data.row_good,
		dt->data.row_ok, dt->data.row_bad};
	uint32_t					i;

	if (!dt->ok)
	{
		printf("FAIL %s: data_init returned false: '%s'\n", me,
			dt->err.text);
		return (1);
	}
	if (!dt->data.judge || !dt->data.course || !dt->data.play)
	{
		printf("FAIL %s: a table pointer is NULL\n", me);
		return (1);
	}
	CHECK_U(dt->data.judge_count, 3, "judge_count");
	CHECK_U(dt->data.course_count, 4, "course_count");
	i = 0;
	while (i < 3)
	{
		CHECK(rows[i] < 3, "row_* out of range");
		CHECK_S(dt->data.judge[rows[i]].name, jn[i], "judge name");
		CHECK_D(dt->data.judge[rows[i]].window_s, jv[i][0], "window_s");
		CHECK_D(dt->data.judge[rows[i]].gauge, jv[i][1], "gauge");
		CHECK_D(dt->data.judge[rows[i]].accuracy, jv[i][2], "accuracy");
		CHECK_D(dt->data.judge[rows[i]].points, jv[i][3], "points");
		i++;
	}
	i = 0;
	while (i < 4)
	{
		CHECK_S(dt->data.course[i].name, cn[i], "course name");
		CHECK_D(dt->data.course[i].clear_pct, cv[i], "clear_pct");
		i++;
	}
	p = dt->data.play;
	CHECK_D(p->lead_s, pv[0], "lead_s");
	CHECK_D(p->end_pad_s, pv[1], "end_pad_s");
	CHECK_D(p->over_pad_s, pv[2], "over_pad_s");
	CHECK_D(p->break_reset_s, pv[3], "break_reset_s");
	CHECK_D(p->clear_default_pct, pv[4], "clear_default_pct");
	CHECK_D(p->score_max, pv[5], "score_max");
	CHECK_D(p->drum_points, pv[6], "drum_points");
	CHECK_D(p->hist_range_s, pv[7], "hist_range_s");
	CHECK_D(p->auto_balloon_s, pv[8], "auto_balloon_s");
	return (0);
}

#endif
