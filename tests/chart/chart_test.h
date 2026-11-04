/* tests/chart/chart_test.h: shared by the chart C tests. Builds a chart.tja
   in memory, runs chart_init over an arena on a local buffer. */
#ifndef CHART_TEST_H
# define CHART_TEST_H
# include <math.h>
# include <stdbool.h>
# include <stdint.h>
# include <stdio.h>
# include <stdlib.h>
# include <string.h>
# include "chart/chart.h"
# include "chart/chart_read.h"
# include "lib/lib_arena.h"
# include "state/state_input.h"

# define TEXT_CAP 1048576
# define ARENA_CAP 33554432

static char				g_text[TEXT_CAP];
static size_t			g_len;
static unsigned char	g_arena_mem[ARENA_CAP];

# define FAIL(msg) do { printf("FAIL %s: %s\n", __FILE__, msg); exit(1); } while (0)
# define CHECK(cond, msg) do { if (!(cond)) FAIL(msg); } while (0)

static inline void	fail_fmt(const char *file, int line, const char *what,
						const char *got, const char *want)
{
	printf("FAIL %s: line %d: %s: got %s, want %s\n", file, line, what, got, want);
	exit(1);
}

# define CHECK_U(got, want, what) do { char a_[32], b_[32]; \
	snprintf(a_, sizeof a_, "%llu", (unsigned long long)(got)); \
	snprintf(b_, sizeof b_, "%llu", (unsigned long long)(want)); \
	if ((unsigned long long)(got) != (unsigned long long)(want)) \
		fail_fmt(__FILE__, __LINE__, what, a_, b_); } while (0)

# define CHECK_D(got, want, what) do { char a_[40], b_[40]; \
	snprintf(a_, sizeof a_, "%.17g", (double)(got)); \
	snprintf(b_, sizeof b_, "%.17g", (double)(want)); \
	if ((double)(got) != (double)(want)) \
		fail_fmt(__FILE__, __LINE__, what, a_, b_); } while (0)

# define CHECK_S(got, want, what) do { \
	if (strcmp((got), (want)) != 0) \
		fail_fmt(__FILE__, __LINE__, what, (got), (want)); } while (0)

static inline void	tja_reset(void)
{
	g_len = 0;
	g_text[0] = '\0';
}

static inline void	tja_add(const char *s)
{
	size_t	n;

	n = strlen(s);
	if (g_len + n + 1 > TEXT_CAP)
		FAIL("test text too long");
	memcpy(g_text + g_len, s, n + 1);
	g_len += n;
}

static inline void	tja_repeat(const char *s, unsigned n)
{
	unsigned	i;

	for (i = 0; i < n; i++)
		tja_add(s);
}

/* one whole course: COURSE:<name> #START <body> #END */
static inline void	tja_course(const char *name, const char *body)
{
	tja_add("COURSE:");
	tja_add(name);
	tja_add("\n#START\n");
	tja_add(body);
	tja_add("#END\n");
}

/* chart_init over the text built so far, with the given file list */
static inline bool	run_files(const t_core_file *files, uint32_t count,
						t_chart *chart, t_core_error *err)
{
	t_core_config	cfg;
	t_arena			arena;

	memset(&cfg, 0, sizeof cfg);
	cfg.ups = 60;
	cfg.files = files;
	cfg.file_count = count;
	memset(chart, 0, sizeof *chart);
	memset(err, 0, sizeof *err);
	lib_arena_init(&arena, g_arena_mem, ARENA_CAP);
	return (chart_init(chart, &cfg, &arena, err));
}

static inline bool	run_text(t_chart *chart, t_core_error *err)
{
	t_core_file	file;

	file.name = "chart.tja";
	file.bytes = g_text;
	file.len = g_len;
	return (run_files(&file, 1, chart, err));
}

static inline bool	starts_with(const char *s, const char *prefix)
{
	return (strncmp(s, prefix, strlen(prefix)) == 0);
}

#endif
