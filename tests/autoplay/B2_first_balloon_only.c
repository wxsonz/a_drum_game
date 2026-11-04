/* B2: two balloons overlap in time (a chart file can't make that): only the
   first in route order is mashed, once per tick; the other is left alone. */
#include <stdio.h>
#include <stdlib.h>
#include "autoplay/autoplay.h"

static int	fails;

#define CHECK(c, what) do { if (!(c)) { printf("FAIL B2_first_balloon_only: %s\n", what); fails++; } } while (0)

int	main(void)
{
	static t_chart_course	course;
	static t_chart_note		notes[2];
	static t_data_play		play;
	static unsigned char	mem[1024];
	t_state					*state;
	t_arena					scratch;

	state = calloc(1, sizeof *state);
	if (!state)
		return (1);
	lib_arena_init(&scratch, mem, sizeof mem);
	notes[0] = (t_chart_note){.t_s = 1.0, .end_s = 5.0, .kind = CHART_BALLOON, .has_end = 1};
	notes[1] = (t_chart_note){.t_s = 2.0, .end_s = 6.0, .kind = CHART_BALLOON, .has_end = 1};
	course.note_first = 0;
	course.note_count = 2;
	state->chart.courses = &course;
	state->chart.course_count = 1;
	state->chart.notes = notes;
	state->chart.note_count = 2;
	play.auto_balloon_s = 0.07;
	state->data.play = &play;
	state->run.phase = RUN_PLAYING;
	state->run.autoplay = 1;
	state->run.speed = 1.0;
	state->run.now_s = 3.0;
	state->route.count = 2;

	/* order [1, 0]: balloon 1 is first in the route, so it is the one mashed */
	state->route.order[0] = 1;
	state->route.order[1] = 0;
	autoplay_update(&state->autoplay, state, &scratch);
	CHECK(state->autoplay.hits_count == 1, "order [1,0]: one hit");
	CHECK(state->autoplay.mash_note == 1, "order [1,0]: mash_note is 1");
	CHECK(state->autoplay.mashing == 1, "order [1,0]: mashing");
	CHECK(state->autoplay.hits[0].t_s == 3.0, "order [1,0]: hit at now_s");

	/* order [0, 1]: balloon 0 first */
	state->autoplay = (t_autoplay){0};
	state->route.order[0] = 0;
	state->route.order[1] = 1;
	autoplay_update(&state->autoplay, state, &scratch);
	CHECK(state->autoplay.hits_count == 1, "order [0,1]: one hit");
	CHECK(state->autoplay.mash_note == 0, "order [0,1]: mash_note is 0");

	/* a later tick, period over: still balloon 0, one hit, never balloon 1 */
	state->run.now_s = 3.1;
	autoplay_update(&state->autoplay, state, &scratch);
	CHECK(state->autoplay.hits_count == 1, "tick 2: one hit");
	CHECK(state->autoplay.mash_note == 0, "tick 2: mash_note stays 0");
	CHECK(state->autoplay.mash_s == 3.1, "tick 2: mash_s is now_s");

	/* tick 3 inside the period: no hit, mash_note stays */
	state->run.now_s = 3.12;
	autoplay_update(&state->autoplay, state, &scratch);
	CHECK(state->autoplay.hits_count == 0, "tick 3: no hit inside the period");
	CHECK(state->autoplay.mash_note == 0, "tick 3: mash_note stays 0");
	free(state);
	return (fails ? 1 : 0);
}
