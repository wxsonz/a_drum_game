/* B3: each missing column stops init with "<file>:1: no column <name>".
   Each file is built from its columns minus one. */
#include "data_test.h"

static const char *const	g_jc[5] = {"name", "window_s", "gauge",
	"accuracy", "points"};
static const char *const	g_cc[2] = {"name", "clear_pct"};
static const char *const	g_pc[9] = {"lead_s", "end_pad_s", "over_pad_s",
	"break_reset_s", "clear_default_pct", "score_max", "drum_points",
	"hist_range_s", "auto_balloon_s"};

/* header + rows of dummy cells, without column skip. Row cells are "1"
   except column 0 of judge/course, which holds names. */
static void	build(char *out, size_t cap, const char *const *cols, int n,
				int skip, const char *const *names, int rows)
{
	int		r;
	int		c;
	size_t	len;

	len = 0;
	c = 0;
	while (c < n)
	{
		if (c != skip)
			len += (size_t)snprintf(out + len, cap - len, "%s%s",
					len ? "," : "", cols[c]);
		c++;
	}
	len += (size_t)snprintf(out + len, cap - len, "\n");
	r = 0;
	while (r < rows)
	{
		int first = 1;
		c = 0;
		while (c < n)
		{
			if (c != skip)
			{
				len += (size_t)snprintf(out + len, cap - len, "%s%s",
						first ? "" : ",", (names && c == 0) ? names[r] : "1");
				first = 0;
			}
			c++;
		}
		len += (size_t)snprintf(out + len, cap - len, "\n");
		r++;
	}
}

int	main(void)
{
	static const char *const	jn[3] = {"good", "ok", "bad"};
	static const char *const	cn[2] = {"Easy", "Oni"};
	char						j[512];
	char						c[512];
	char						p[512];
	char						want[128];
	int							i;

	build(j, sizeof(j), g_jc, 5, -1, jn, 3);
	build(c, sizeof(c), g_cc, 2, -1, cn, 2);
	build(p, sizeof(p), g_pc, 9, -1, NULL, 1);
	i = 0;
	while (i < 5)
	{
		build(j, sizeof(j), g_jc, 5, i, jn, 3);
		snprintf(want, sizeof(want), "judge.csv:1: no column %s", g_jc[i]);
		if (dt_expect_error(__FILE__, j, DT_COURSE, DT_PLAY, want))
			return (1);
		i++;
	}
	i = 0;
	while (i < 2)
	{
		build(c, sizeof(c), g_cc, 2, i, cn, 2);
		snprintf(want, sizeof(want), "course.csv:1: no column %s", g_cc[i]);
		if (dt_expect_error(__FILE__, DT_JUDGE, c, DT_PLAY, want))
			return (1);
		i++;
	}
	i = 0;
	while (i < 9)
	{
		build(p, sizeof(p), g_pc, 9, i, NULL, 1);
		snprintf(want, sizeof(want), "play.csv:1: no column %s", g_pc[i]);
		if (dt_expect_error(__FILE__, DT_JUDGE, DT_COURSE, p, want))
			return (1);
		i++;
	}
	return (0);
}
