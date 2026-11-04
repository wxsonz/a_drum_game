/* tests/route/B3_B4_B5_hand_built.c: what a parsed chart can't be made to
   show: a group with no branch written (B3), many notes on the same t_s
   (B4: ties keep course order), a roll at exactly prev.t or this t, a roll
   without an end, a roll of a branch off the path (B5). The chart is built
   by hand; route_update runs on a start tick (B2). */
#include <stdio.h>
#include <stdint.h>
#include <string.h>
#include "route/route.h"
#include "state/state.h"
#include "state/state_input.h"

# define N_CAP 512

static t_state			g_state;
static t_data_play		g_play;
static t_chart_course	g_course;
static t_chart_note		g_notes[N_CAP];
static t_chart_group	g_groups[4];
static unsigned char	g_scratch[1 << 16];
static int				g_fail;

static void	fail(const char *what, uint32_t at, uint32_t got, uint32_t want)
{
	printf("FAIL B3_B4_B5_hand_built %s: [%u] got %u, want %u\n",
		what, (unsigned)at, (unsigned)got, (unsigned)want);
	g_fail = 1;
}

static void	check(const char *what, uint32_t at, uint32_t got, uint32_t want)
{
	if (got != want)
		fail(what, at, got, want);
}

/* a fresh state around notes[0..count) and groups[0..groups) */
static void	setup(uint32_t count, uint32_t groups)
{
	memset(&g_state, 0, sizeof(g_state));
	g_play.break_reset_s = 1.5;
	g_state.data.play = &g_play;
	memset(&g_course, 0, sizeof(g_course));
	g_course.note_count = count;
	g_course.group_count = groups;
	g_state.chart.courses = &g_course;
	g_state.chart.course_count = 1;
	g_state.chart.notes = g_notes;
	g_state.chart.note_count = count;
	g_state.chart.groups = g_groups;
	g_state.chart.group_count = groups;
	g_state.core.arena_tick.base = g_scratch;
	g_state.core.arena_tick.used = 0;
	g_state.core.arena_tick.cap = sizeof(g_scratch);
	g_state.run.phase = RUN_PLAYING;
	g_state.run.started_now = 1;
	g_state.run.course = 0;
	g_state.run.from = 1;
	g_state.run.to = 0;
	g_state.run.speed = 1.0;
}

static void	note(uint32_t i, uint8_t kind, double t, int32_t group,
				uint8_t branch)
{
	memset(&g_notes[i], 0, sizeof(g_notes[i]));
	g_notes[i].kind = kind;
	g_notes[i].t_s = t;
	g_notes[i].measure = 1;
	g_notes[i].group = group;
	g_notes[i].branch = branch;
}

static void	roll(uint32_t i, double t, int32_t group, uint8_t branch,
				uint8_t has_end)
{
	note(i, CHART_ROLL, t, group, branch);
	g_notes[i].has_end = has_end;
	g_notes[i].end_s = has_end ? t + 0.25 : 0.0;
}

static void	lay(void)
{
	g_state.core.arena_tick.used = 0;
	route_update(&g_state.route, &g_state, &g_state.core.arena_tick);
}

static void	again(void)
{
	g_state.run.started_now = 0;
	g_state.branch.version++;
	lay();
}

/* B4: 300 hit notes on 4 times, in course order i; the order is by time,
   and inside one time by course order */
static void	test_ties(void)
{
	uint32_t	i;
	uint32_t	k;
	uint32_t	t;

	setup(300, 0);
	for (i = 0; i < 300; i++)
		note(i, (uint8_t)(i % 2 == 0 ? CHART_DON : CHART_KA),
			(double)(i % 4) * 0.5, -1, CHART_BRANCH_NONE);
	lay();
	check("ties count", 0, g_state.route.count, 300);
	check("ties hit_count", 0, g_state.route.hit_count, 300);
	k = 0;
	for (t = 0; t < 4; t++)
	{
		for (i = t; i < 300; i += 4)
		{
			if (k < 300 && g_state.route.order[k] != i)
			{
				fail("ties order", k, g_state.route.order[k], i);
				return ;
			}
			k++;
		}
	}
}

/* B4: ties between a branch note and plain notes, both paths */
static void	test_ties_branch(void)
{
	uint32_t	n;

	setup(5, 1);
	g_groups[0].has_count = 2;
	g_groups[0].has[0] = CHART_BRANCH_N;
	g_groups[0].has[1] = CHART_BRANCH_E;
	note(0, CHART_DON, 1.0, 0, CHART_BRANCH_N);
	note(1, CHART_DON, 1.0, 0, CHART_BRANCH_E);
	note(2, CHART_DON, 1.0, -1, CHART_BRANCH_NONE);
	note(3, CHART_DON, 1.0, -1, CHART_BRANCH_NONE);
	note(4, CHART_DON, 0.5, -1, CHART_BRANCH_NONE);
	lay();
	n = g_state.route.count;
	check("ties N count", 0, n, 4);
	check("ties N order", 0, g_state.route.order[0], 4);
	check("ties N order", 1, g_state.route.order[1], 0);
	check("ties N order", 2, g_state.route.order[2], 2);
	check("ties N order", 3, g_state.route.order[3], 3);
	g_state.branch.want[0] = CHART_BRANCH_E;
	again();
	check("ties E count", 0, g_state.route.count, 4);
	check("ties E order", 0, g_state.route.order[0], 4);
	check("ties E order", 1, g_state.route.order[1], 1);
	check("ties E order", 2, g_state.route.order[2], 2);
	check("ties E order", 3, g_state.route.order[3], 3);
}

/* B3: a group with no branch written plays M, whatever is wanted; a group
   with one written plays that one when its fallbacks have none */
static void	test_none_written(void)
{
	uint8_t		want;

	for (want = CHART_BRANCH_NONE; want <= CHART_BRANCH_M; want++)
	{
		setup(3, 1);
		g_groups[0].has_count = 0;
		note(0, CHART_DON, 1.0, 0, CHART_BRANCH_M);
		note(1, CHART_DON, 1.0, 0, CHART_BRANCH_N);
		note(2, CHART_DON, 1.0, 0, CHART_BRANCH_E);
		g_state.branch.want[0] = want;
		lay();
		check("no has: path", want, g_state.route.path[0], CHART_BRANCH_M);
		check("no has: count", want, g_state.route.count, 1);
		check("no has: order", want, g_state.route.order[0], 0);
	}
}

/* B5: a roll at exactly prev.t or exactly this t does not free; a roll
   without an end does not free; with an end it does */
static void	test_roll_strict(void)
{
	setup(8, 0);
	note(0, CHART_DON, 0.0, -1, 0);
	roll(1, 0.0, -1, 0, 1);
	note(2, CHART_KA, 1.0, -1, 0);
	note(3, CHART_DON, 2.0, -1, 0);
	roll(4, 2.0, -1, 0, 1);
	note(5, CHART_KA, 3.0, -1, 0);
	roll(6, 3.5, -1, 0, 0);
	note(7, CHART_DON, 4.0, -1, 0);
	lay();
	check("roll strict: hit_count", 0, g_state.route.hit_count, 5);
	check("roll strict: free 0", 0, g_state.route.free[0], 1);
	check("roll strict: free 2 (roll at prev.t)", 2, g_state.route.free[2], 0);
	check("roll strict: free 3 (roll at this t)", 3, g_state.route.free[3], 0);
	check("roll strict: free 5 (roll at prev.t)", 5, g_state.route.free[5], 0);
	check("roll strict: free 7 (roll without end)", 7,
		g_state.route.free[7], 0);
	check("roll strict: seg 7", 7, g_state.route.seg[7], 0);
	check("roll strict: hand 0", 0, g_state.route.hand[0], INPUT_RIGHT);
	check("roll strict: hand 2", 2, g_state.route.hand[2], INPUT_LEFT);
	check("roll strict: hand 3", 3, g_state.route.hand[3], INPUT_RIGHT);
	check("roll strict: hand 5", 5, g_state.route.hand[5], INPUT_LEFT);
	check("roll strict: hand 7", 7, g_state.route.hand[7], INPUT_RIGHT);
	g_notes[6].has_end = 1;
	g_notes[6].end_s = 3.75;
	g_state.run.started_now = 1;
	lay();
	check("roll end: free 7", 7, g_state.route.free[7], 1);
	check("roll end: seg 7", 7, g_state.route.seg[7], 1);
	check("roll end: hand 7", 7, g_state.route.hand[7], INPUT_RIGHT);
	check("roll end: free 5", 5, g_state.route.free[5], 0);
	check("roll end: seg 5", 5, g_state.route.seg[5], 0);
}

/* B5: a roll of a branch off the path is not in the order, so it frees
   nothing; on the path it does */
static void	test_roll_off_path(void)
{
	setup(3, 1);
	g_groups[0].has_count = 2;
	g_groups[0].has[0] = CHART_BRANCH_N;
	g_groups[0].has[1] = CHART_BRANCH_E;
	note(0, CHART_DON, 0.0, -1, CHART_BRANCH_NONE);
	roll(1, 0.5, 0, CHART_BRANCH_E, 1);
	note(2, CHART_DON, 1.0, -1, CHART_BRANCH_NONE);
	g_state.branch.want[0] = CHART_BRANCH_N;
	lay();
	check("roll off path: count", 0, g_state.route.count, 2);
	check("roll off path: free 2", 2, g_state.route.free[2], 0);
	g_state.branch.want[0] = CHART_BRANCH_E;
	again();
	check("roll on path: count", 0, g_state.route.count, 3);
	check("roll on path: free 2", 2, g_state.route.free[2], 1);
	check("roll on path: seg 2", 2, g_state.route.seg[2], 1);
}

int	main(void)
{
	test_ties();
	test_ties_branch();
	test_none_written();
	test_roll_strict();
	test_roll_off_path();
	if (g_fail == 0)
		printf("B3_B4_B5_hand_built: pass\n");
	return (g_fail);
}
