/* tools/fields.c: one table of every field in game/FIELDS.md, in that
   order. Dump (CHECK-2), set and expect (CHECK-9) all read it. */
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include "state/state.h"
#include "tool_internal.h"

# define FIELD_TEXT_SIZE 16u

/* one row of the dump. The macros below fill in the shapes FIELDS.md uses:
   a scalar, an array in the state, an array behind a pointer, and text. */
#define FLD(base_, member_, off_, stride_, inner_, cap_, first_, type_, \
			count_, ptr_, only_) \
	{ .base = (base_), .member = (member_), .offset = (off_), \
	  .stride = (stride_), .inner = (inner_), .cap = (cap_), \
	  .first = (first_), .type = (type_), .count = (count_), \
	  .ptr = (ptr_), .only_result = (only_) }

#define F_ONE(field_, type_) \
	FLD(#field_, "", offsetof(t_state, field_), 0u, 0u, 1u, 0u, type_, \
		FIELD_COUNT_ONE, 0u, 0u)

#define F_ONE_RESULT(field_, type_) \
	FLD(#field_, "", offsetof(t_state, field_), 0u, 0u, 1u, 0u, type_, \
		FIELD_COUNT_ONE, 0u, 1u)

#define F_STR(field_) \
	{ .base = #field_, .member = "", .offset = offsetof(t_state, field_), \
	  .cap = 1u, .size = FIELD_TEXT_SIZE, .type = FIELD_STRING, \
	  .count = FIELD_COUNT_ONE }

#define F_ARR(field_, type_, count_, capacity_) \
	FLD(#field_, "", offsetof(t_state, field_), \
		(uint32_t)sizeof(((t_state *)0)->field_[0]), 0u, capacity_, 0u, \
		type_, count_, 0u, 0u)

#define F_ARR_RESULT(field_, type_, count_, capacity_) \
	FLD(#field_, "", offsetof(t_state, field_), \
		(uint32_t)sizeof(((t_state *)0)->field_[0]), 0u, capacity_, 0u, \
		type_, count_, 0u, 1u)

#define F_MEASURE(field_, type_, count_, capacity_) \
	FLD(#field_, "", offsetof(t_state, field_), \
		(uint32_t)sizeof(((t_state *)0)->field_[0]), 0u, capacity_, 1u, \
		type_, count_, 0u, 0u)

#define F_MEASURE_RESULT(field_, type_, count_, capacity_) \
	FLD(#field_, "", offsetof(t_state, field_), \
		(uint32_t)sizeof(((t_state *)0)->field_[0]), 0u, capacity_, 1u, \
		type_, count_, 0u, 1u)

#define F_ITEM(base_, member_, array_, item_, imember_, type_, count_, \
			capacity_) \
	FLD(base_, member_, offsetof(t_state, array_), (uint32_t)sizeof(item_), \
		offsetof(item_, imember_), capacity_, 0u, type_, count_, 0u, 0u)

#define F_ITEM_RESULT(base_, member_, array_, item_, imember_, type_, count_, \
			capacity_) \
	FLD(base_, member_, offsetof(t_state, array_), (uint32_t)sizeof(item_), \
		offsetof(item_, imember_), capacity_, 0u, type_, count_, 0u, 1u)

#define F_STR_ITEM(base_, member_, array_, item_, imember_, count_, capacity_) \
	{ .base = base_, .member = member_, \
	  .offset = offsetof(t_state, array_), \
	  .stride = (uint32_t)sizeof(item_), \
	  .inner = offsetof(item_, imember_), .cap = capacity_, \
	  .size = FIELD_TEXT_SIZE, .type = FIELD_STRING, .count = count_ }

#define F_PTR_ITEM(base_, member_, pfield_, item_, imember_, type_, count_, \
			capacity_) \
	FLD(base_, member_, offsetof(t_state, pfield_), \
		(uint32_t)sizeof(item_), offsetof(item_, imember_), capacity_, 0u, \
		type_, count_, 1u, 0u)

#define F_STR_PTR_ITEM(base_, member_, pfield_, item_, imember_, count_, \
			capacity_) \
	{ .base = base_, .member = member_, \
	  .offset = offsetof(t_state, pfield_), \
	  .stride = (uint32_t)sizeof(item_), \
	  .inner = offsetof(item_, imember_), .cap = capacity_, \
	  .size = FIELD_TEXT_SIZE, .type = FIELD_STRING, .count = count_, \
	  .ptr = 1u }

#define F_PTR_ONE(name_, pfield_, item_, imember_, type_) \
	FLD(name_, "", offsetof(t_state, pfield_), 0u, \
		offsetof(item_, imember_), 1u, 0u, type_, FIELD_COUNT_ONE, 1u, 0u)

_Static_assert(sizeof(((t_state *)0)->view.course_name) == FIELD_TEXT_SIZE,
	"tools: the view text fields are 16 bytes");
_Static_assert(sizeof(((t_chart_course *)0)->name) == FIELD_TEXT_SIZE,
	"tools: the chart text fields are 16 bytes");
_Static_assert(sizeof(((t_cmd *)0)->course) == FIELD_TEXT_SIZE,
	"tools: the command course is 16 bytes");
_Static_assert(sizeof(((t_data_judge *)0)->name) == FIELD_TEXT_SIZE,
	"tools: the data names are 16 bytes");

const t_field	field_table[] =
{
	/* core (writer: core.c, tick.c). arena_data and arena_tick are
	   structs with no single value, so they have no line of their own */
	F_ONE(core.tick, FIELD_U64),
	F_ONE(core.dt_s, FIELD_DOUBLE),
	F_ONE(core.seed, FIELD_U64),

	/* data (writer: data_init, at init only) */
	F_STR_PTR_ITEM("data.judge", "name", data.judge, t_data_judge, name,
		FIELD_COUNT_DATA_JUDGE, DATA_JUDGE_CAP),
	F_PTR_ITEM("data.judge", "window_s", data.judge, t_data_judge, window_s,
		FIELD_DOUBLE, FIELD_COUNT_DATA_JUDGE, DATA_JUDGE_CAP),
	F_PTR_ITEM("data.judge", "gauge", data.judge, t_data_judge, gauge,
		FIELD_DOUBLE, FIELD_COUNT_DATA_JUDGE, DATA_JUDGE_CAP),
	F_PTR_ITEM("data.judge", "accuracy", data.judge, t_data_judge, accuracy,
		FIELD_DOUBLE, FIELD_COUNT_DATA_JUDGE, DATA_JUDGE_CAP),
	F_PTR_ITEM("data.judge", "points", data.judge, t_data_judge, points,
		FIELD_DOUBLE, FIELD_COUNT_DATA_JUDGE, DATA_JUDGE_CAP),
	F_ONE(data.judge_count, FIELD_U32),
	F_ONE(data.row_good, FIELD_U32),
	F_ONE(data.row_ok, FIELD_U32),
	F_ONE(data.row_bad, FIELD_U32),
	F_STR_PTR_ITEM("data.course", "name", data.course, t_data_course, name,
		FIELD_COUNT_DATA_COURSE, DATA_COURSE_CAP),
	F_PTR_ITEM("data.course", "clear_pct", data.course, t_data_course,
		clear_pct, FIELD_DOUBLE, FIELD_COUNT_DATA_COURSE,
		DATA_COURSE_CAP),
	F_ONE(data.course_count, FIELD_U32),
	F_PTR_ONE("data.play->lead_s", data.play, t_data_play, lead_s,
		FIELD_DOUBLE),
	F_PTR_ONE("data.play->end_pad_s", data.play, t_data_play, end_pad_s,
		FIELD_DOUBLE),
	F_PTR_ONE("data.play->over_pad_s", data.play, t_data_play, over_pad_s,
		FIELD_DOUBLE),
	F_PTR_ONE("data.play->break_reset_s", data.play, t_data_play,
		break_reset_s, FIELD_DOUBLE),
	F_PTR_ONE("data.play->clear_default_pct", data.play, t_data_play,
		clear_default_pct, FIELD_DOUBLE),
	F_PTR_ONE("data.play->score_max", data.play, t_data_play, score_max,
		FIELD_DOUBLE),
	F_PTR_ONE("data.play->drum_points", data.play, t_data_play, drum_points,
		FIELD_DOUBLE),
	F_PTR_ONE("data.play->hist_range_s", data.play, t_data_play,
		hist_range_s, FIELD_DOUBLE),
	F_PTR_ONE("data.play->auto_balloon_s", data.play, t_data_play,
		auto_balloon_s, FIELD_DOUBLE),

	/* chart (writer: chart_init, at init only) */
	F_STR_PTR_ITEM("chart.courses", "name", chart.courses, t_chart_course,
		name, FIELD_COUNT_CHART_COURSES, CHART_COURSE_CAP),
	F_STR_PTR_ITEM("chart.courses", "base", chart.courses, t_chart_course,
		base, FIELD_COUNT_CHART_COURSES, CHART_COURSE_CAP),
	F_STR_PTR_ITEM("chart.courses", "level", chart.courses, t_chart_course,
		level, FIELD_COUNT_CHART_COURSES, CHART_COURSE_CAP),
	F_PTR_ITEM("chart.courses", "bpm", chart.courses, t_chart_course, bpm,
		FIELD_DOUBLE, FIELD_COUNT_CHART_COURSES, CHART_COURSE_CAP),
	F_PTR_ITEM("chart.courses", "end_s", chart.courses, t_chart_course,
		end_s, FIELD_DOUBLE, FIELD_COUNT_CHART_COURSES, CHART_COURSE_CAP),
	F_PTR_ITEM("chart.courses", "note_first", chart.courses, t_chart_course,
		note_first, FIELD_U32, FIELD_COUNT_CHART_COURSES,
		CHART_COURSE_CAP),
	F_PTR_ITEM("chart.courses", "note_count", chart.courses, t_chart_course,
		note_count, FIELD_U32, FIELD_COUNT_CHART_COURSES,
		CHART_COURSE_CAP),
	F_PTR_ITEM("chart.courses", "measure_first", chart.courses,
		t_chart_course, measure_first, FIELD_U32,
		FIELD_COUNT_CHART_COURSES, CHART_COURSE_CAP),
	F_PTR_ITEM("chart.courses", "measure_count", chart.courses,
		t_chart_course, measure_count, FIELD_U32,
		FIELD_COUNT_CHART_COURSES, CHART_COURSE_CAP),
	F_PTR_ITEM("chart.courses", "group_first", chart.courses, t_chart_course,
		group_first, FIELD_U32, FIELD_COUNT_CHART_COURSES,
		CHART_COURSE_CAP),
	F_PTR_ITEM("chart.courses", "group_count", chart.courses, t_chart_course,
		group_count, FIELD_U32, FIELD_COUNT_CHART_COURSES,
		CHART_COURSE_CAP),
	F_ONE(chart.course_count, FIELD_U32),
	F_PTR_ITEM("chart.notes", "t_s", chart.notes, t_chart_note, t_s,
		FIELD_DOUBLE, FIELD_COUNT_CHART_NOTES, CHART_NOTE_CAP),
	F_PTR_ITEM("chart.notes", "end_s", chart.notes, t_chart_note, end_s,
		FIELD_DOUBLE, FIELD_COUNT_CHART_NOTES, CHART_NOTE_CAP),
	F_PTR_ITEM("chart.notes", "bpm", chart.notes, t_chart_note, bpm,
		FIELD_DOUBLE, FIELD_COUNT_CHART_NOTES, CHART_NOTE_CAP),
	F_PTR_ITEM("chart.notes", "scroll", chart.notes, t_chart_note, scroll,
		FIELD_DOUBLE, FIELD_COUNT_CHART_NOTES, CHART_NOTE_CAP),
	F_PTR_ITEM("chart.notes", "measure", chart.notes, t_chart_note, measure,
		FIELD_U32, FIELD_COUNT_CHART_NOTES, CHART_NOTE_CAP),
	F_PTR_ITEM("chart.notes", "group", chart.notes, t_chart_note, group,
		FIELD_I32, FIELD_COUNT_CHART_NOTES, CHART_NOTE_CAP),
	F_PTR_ITEM("chart.notes", "count", chart.notes, t_chart_note, count,
		FIELD_U32, FIELD_COUNT_CHART_NOTES, CHART_NOTE_CAP),
	F_PTR_ITEM("chart.notes", "kind", chart.notes, t_chart_note, kind,
		FIELD_U8, FIELD_COUNT_CHART_NOTES, CHART_NOTE_CAP),
	F_PTR_ITEM("chart.notes", "has_end", chart.notes, t_chart_note, has_end,
		FIELD_U8, FIELD_COUNT_CHART_NOTES, CHART_NOTE_CAP),
	F_PTR_ITEM("chart.notes", "branch", chart.notes, t_chart_note, branch,
		FIELD_U8, FIELD_COUNT_CHART_NOTES, CHART_NOTE_CAP),
	F_PTR_ITEM("chart.notes", "gogo", chart.notes, t_chart_note, gogo,
		FIELD_U8, FIELD_COUNT_CHART_NOTES, CHART_NOTE_CAP),
	F_ONE(chart.note_count, FIELD_U32),
	F_PTR_ITEM("chart.measures", "t_s", chart.measures, t_chart_measure,
		t_s, FIELD_DOUBLE, FIELD_COUNT_CHART_MEASURES, CHART_MEASURE_CAP),
	F_PTR_ITEM("chart.measures", "bpm", chart.measures, t_chart_measure,
		bpm, FIELD_DOUBLE, FIELD_COUNT_CHART_MEASURES,
		CHART_MEASURE_CAP),
	F_PTR_ITEM("chart.measures", "scroll", chart.measures, t_chart_measure,
		scroll, FIELD_DOUBLE, FIELD_COUNT_CHART_MEASURES,
		CHART_MEASURE_CAP),
	F_PTR_ITEM("chart.measures", "m", chart.measures, t_chart_measure, m,
		FIELD_U32, FIELD_COUNT_CHART_MEASURES, CHART_MEASURE_CAP),
	F_PTR_ITEM("chart.measures", "gogo", chart.measures, t_chart_measure,
		gogo, FIELD_U8, FIELD_COUNT_CHART_MEASURES, CHART_MEASURE_CAP),
	F_ONE(chart.measure_count, FIELD_U32),
	F_PTR_ITEM("chart.groups", "t_s", chart.groups, t_chart_group, t_s,
		FIELD_DOUBLE, FIELD_COUNT_CHART_GROUPS, CHART_GROUP_CAP),
	F_PTR_ITEM("chart.groups", "end_s", chart.groups, t_chart_group, end_s,
		FIELD_DOUBLE, FIELD_COUNT_CHART_GROUPS, CHART_GROUP_CAP),
	F_PTR_ITEM("chart.groups", "decide_s", chart.groups, t_chart_group,
		decide_s, FIELD_DOUBLE, FIELD_COUNT_CHART_GROUPS,
		CHART_GROUP_CAP),
	F_PTR_ITEM("chart.groups", "section_s", chart.groups, t_chart_group,
		section_s, FIELD_DOUBLE, FIELD_COUNT_CHART_GROUPS,
		CHART_GROUP_CAP),
	F_PTR_ITEM("chart.groups", "x", chart.groups, t_chart_group, x,
		FIELD_DOUBLE, FIELD_COUNT_CHART_GROUPS, CHART_GROUP_CAP),
	F_PTR_ITEM("chart.groups", "y", chart.groups, t_chart_group, y,
		FIELD_DOUBLE, FIELD_COUNT_CHART_GROUPS, CHART_GROUP_CAP),
	F_PTR_ITEM("chart.groups", "m", chart.groups, t_chart_group, m,
		FIELD_U32, FIELD_COUNT_CHART_GROUPS, CHART_GROUP_CAP),
	F_PTR_ITEM("chart.groups", "end_m", chart.groups, t_chart_group, end_m,
		FIELD_U32, FIELD_COUNT_CHART_GROUPS, CHART_GROUP_CAP),
	F_PTR_ITEM("chart.groups", "by_rolls", chart.groups, t_chart_group,
		by_rolls, FIELD_U8, FIELD_COUNT_CHART_GROUPS, CHART_GROUP_CAP),
	F_PTR_ITEM("chart.groups", "first", chart.groups, t_chart_group, first,
		FIELD_U8, FIELD_COUNT_CHART_GROUPS, CHART_GROUP_CAP),
	F_PTR_ITEM("chart.groups", "has_count", chart.groups, t_chart_group,
		has_count, FIELD_U8, FIELD_COUNT_CHART_GROUPS, CHART_GROUP_CAP),
	FLD("chart.groups", "has[0]", offsetof(t_state, chart.groups),
		(uint32_t)sizeof(t_chart_group), offsetof(t_chart_group, has),
		CHART_GROUP_CAP, 0u, FIELD_U8, FIELD_COUNT_CHART_GROUPS, 1u, 0u),
	FLD("chart.groups", "has[1]", offsetof(t_state, chart.groups),
		(uint32_t)sizeof(t_chart_group), offsetof(t_chart_group, has) + 1u,
		CHART_GROUP_CAP, 0u, FIELD_U8, FIELD_COUNT_CHART_GROUPS, 1u, 0u),
	FLD("chart.groups", "has[2]", offsetof(t_state, chart.groups),
		(uint32_t)sizeof(t_chart_group), offsetof(t_chart_group, has) + 2u,
		CHART_GROUP_CAP, 0u, FIELD_U8, FIELD_COUNT_CHART_GROUPS, 1u, 0u),
	F_ONE(chart.group_count, FIELD_U32),
	F_ONE(chart.offset_s, FIELD_DOUBLE),

	/* input (writer: input; input.cmds also input_push) */
	F_ITEM("input.cmds", "type", input.cmds, t_cmd, type, FIELD_U8,
		FIELD_COUNT_CMDS, INPUT_CMD_CAP),
	F_ITEM("input.cmds", "color", input.cmds, t_cmd, color, FIELD_U8,
		FIELD_COUNT_CMDS, INPUT_CMD_CAP),
	F_ITEM("input.cmds", "hand", input.cmds, t_cmd, hand, FIELD_U8,
		FIELD_COUNT_CMDS, INPUT_CMD_CAP),
	F_ITEM("input.cmds", "alternate", input.cmds, t_cmd, alternate,
		FIELD_U8, FIELD_COUNT_CMDS, INPUT_CMD_CAP),
	F_ITEM("input.cmds", "autoplay", input.cmds, t_cmd, autoplay, FIELD_U8,
		FIELD_COUNT_CMDS, INPUT_CMD_CAP),
	F_ITEM("input.cmds", "offset_ms", input.cmds, t_cmd, offset_ms,
		FIELD_I32, FIELD_COUNT_CMDS, INPUT_CMD_CAP),
	F_ITEM("input.cmds", "from", input.cmds, t_cmd, from, FIELD_U32,
		FIELD_COUNT_CMDS, INPUT_CMD_CAP),
	F_ITEM("input.cmds", "to", input.cmds, t_cmd, to, FIELD_U32,
		FIELD_COUNT_CMDS, INPUT_CMD_CAP),
	F_ITEM("input.cmds", "speed", input.cmds, t_cmd, speed, FIELD_DOUBLE,
		FIELD_COUNT_CMDS, INPUT_CMD_CAP),
	F_ITEM("input.cmds", "extra_lead_s", input.cmds, t_cmd, extra_lead_s,
		FIELD_DOUBLE, FIELD_COUNT_CMDS, INPUT_CMD_CAP),
	F_ITEM("input.cmds", "from_s", input.cmds, t_cmd, from_s,
		FIELD_DOUBLE, FIELD_COUNT_CMDS, INPUT_CMD_CAP),
	F_ITEM("input.cmds", "to_s", input.cmds, t_cmd, to_s,
		FIELD_DOUBLE, FIELD_COUNT_CMDS, INPUT_CMD_CAP),
	F_ITEM("input.cmds", "audio_s", input.cmds, t_cmd, audio_s,
		FIELD_DOUBLE, FIELD_COUNT_CMDS, INPUT_CMD_CAP),
	F_STR_ITEM("input.cmds", "course", input.cmds, t_cmd, course,
		FIELD_COUNT_CMDS, INPUT_CMD_CAP),
	F_ONE(input.cmds_count, FIELD_U32),
	F_ONE(input.cmds_dropped, FIELD_U32),
	F_ITEM("input.hits", "audio_s", input.hits, t_input_hit, audio_s,
		FIELD_DOUBLE, FIELD_COUNT_INPUT_HITS, INPUT_HIT_CAP),
	F_ITEM("input.hits", "color", input.hits, t_input_hit, color,
		FIELD_U8, FIELD_COUNT_INPUT_HITS, INPUT_HIT_CAP),
	F_ITEM("input.hits", "hand", input.hits, t_input_hit, hand,
		FIELD_U8, FIELD_COUNT_INPUT_HITS, INPUT_HIT_CAP),
	F_ONE(input.hits_count, FIELD_U32),
	F_ONE(input.hits_dropped, FIELD_U32),
	F_STR(input.start.course),
	F_ONE(input.start.from, FIELD_U32),
	F_ONE(input.start.to, FIELD_U32),
	F_ONE(input.start.speed, FIELD_DOUBLE),
	F_ONE(input.start.offset_ms, FIELD_I32),
	F_ONE(input.start.extra_lead_s, FIELD_DOUBLE),
	F_ONE(input.start.from_s, FIELD_DOUBLE),
	F_ONE(input.start.to_s, FIELD_DOUBLE),
	F_ONE(input.start.alternate, FIELD_U8),
	F_ONE(input.start.autoplay, FIELD_U8),
	F_ONE(input.has_start, FIELD_U8),
	F_ONE(input.stop, FIELD_U8),
	F_ONE(input.has_now, FIELD_U8),
	F_ONE(input.now_audio_s, FIELD_DOUBLE),

	/* run (writer: run) */
	F_ONE(run.phase, FIELD_U8),
	F_ONE(run.started_now, FIELD_U8),
	F_ONE(run.ended_now, FIELD_U8),
	F_ONE(run.forfeit, FIELD_U8),
	F_ONE(run.alternate, FIELD_U8),
	F_ONE(run.autoplay, FIELD_U8),
	F_ONE(run.course, FIELD_U32),
	F_ONE(run.from, FIELD_U32),
	F_ONE(run.to, FIELD_U32),
	F_ONE(run.from_s, FIELD_DOUBLE),
	F_ONE(run.to_s, FIELD_DOUBLE),
	F_ONE(run.speed, FIELD_DOUBLE),
	F_ONE(run.offset_s, FIELD_DOUBLE),
	F_ONE(run.start_s, FIELD_DOUBLE),
	F_ONE(run.start_audio_s, FIELD_DOUBLE),
	F_ONE(run.end_s, FIELD_DOUBLE),
	F_ONE(run.now_s, FIELD_DOUBLE),
	F_ONE(run.clear_pct, FIELD_DOUBLE),

	/* route (writer: route) */
	F_ARR(route.order, FIELD_U32, FIELD_COUNT_ROUTE_COUNT, NOTE_CAP),
	F_ONE(route.count, FIELD_U32),
	F_ONE(route.hit_count, FIELD_U32),
	F_ARR(route.path, FIELD_U8, FIELD_COUNT_COURSE_GROUPS, GROUP_CAP),
	F_ARR(route.hand, FIELD_U8, FIELD_COUNT_COURSE_NOTES, NOTE_CAP),
	F_ARR(route.free, FIELD_U8, FIELD_COUNT_COURSE_NOTES, NOTE_CAP),
	F_ARR(route.seg, FIELD_U32, FIELD_COUNT_COURSE_NOTES, NOTE_CAP),
	F_ARR(route.flip, FIELD_U8, FIELD_COUNT_COURSE_NOTES, NOTE_CAP),
	F_ONE(route.version, FIELD_U32),
	F_ONE(route.branch_seen, FIELD_U32),

	/* autoplay (writer: autoplay) */
	F_ITEM("autoplay.hits", "t_s", autoplay.hits, t_autoplay_hit, t_s,
		FIELD_DOUBLE, FIELD_COUNT_AUTOPLAY_HITS, AUTOPLAY_HIT_CAP),
	F_ITEM("autoplay.hits", "color", autoplay.hits, t_autoplay_hit, color,
		FIELD_U8, FIELD_COUNT_AUTOPLAY_HITS, AUTOPLAY_HIT_CAP),
	F_ITEM("autoplay.hits", "hand", autoplay.hits, t_autoplay_hit, hand,
		FIELD_U8, FIELD_COUNT_AUTOPLAY_HITS, AUTOPLAY_HIT_CAP),
	F_ONE(autoplay.hits_count, FIELD_U32),
	F_ONE(autoplay.hits_dropped, FIELD_U32),
	F_ONE(autoplay.next, FIELD_U32),
	F_ONE(autoplay.route_seen, FIELD_U32),
	F_ONE(autoplay.mash_note, FIELD_U32),
	F_ONE(autoplay.mashing, FIELD_U8),
	F_ONE(autoplay.mash_s, FIELD_DOUBLE),

	/* judge (writer: judge) */
	F_ARR(judge.grade, FIELD_U8, FIELD_COUNT_COURSE_NOTES, NOTE_CAP),
	F_ARR(judge.key_color, FIELD_U8, FIELD_COUNT_COURSE_NOTES, NOTE_CAP),
	F_ARR(judge.key_hand, FIELD_U8, FIELD_COUNT_COURSE_NOTES, NOTE_CAP),
	F_ARR(judge.dt_s, FIELD_DOUBLE, FIELD_COUNT_COURSE_NOTES, NOTE_CAP),
	F_ARR(judge.ghost, FIELD_U32, FIELD_COUNT_COURSE_NOTES, NOTE_CAP),
	F_ARR(judge.roll_hits, FIELD_U32, FIELD_COUNT_COURSE_NOTES, NOTE_CAP),
	F_ONE(judge.cursor, FIELD_U32),
	F_ONE(judge.route_seen, FIELD_U32),
	F_ITEM("judge.judged", "note", judge.judged, t_judge_judged, note,
		FIELD_U32, FIELD_COUNT_JUDGED, JUDGE_JUDGED_CAP),
	F_ITEM("judge.judged", "grade", judge.judged, t_judge_judged, grade,
		FIELD_U8, FIELD_COUNT_JUDGED, JUDGE_JUDGED_CAP),
	F_ITEM("judge.judged", "pressed", judge.judged, t_judge_judged, pressed,
		FIELD_U8, FIELD_COUNT_JUDGED, JUDGE_JUDGED_CAP),
	F_ITEM("judge.judged", "color", judge.judged, t_judge_judged, color,
		FIELD_U8, FIELD_COUNT_JUDGED, JUDGE_JUDGED_CAP),
	F_ITEM("judge.judged", "hand", judge.judged, t_judge_judged, hand,
		FIELD_U8, FIELD_COUNT_JUDGED, JUDGE_JUDGED_CAP),
	F_ITEM("judge.judged", "dt_s", judge.judged, t_judge_judged, dt_s,
		FIELD_DOUBLE, FIELD_COUNT_JUDGED, JUDGE_JUDGED_CAP),
	F_ONE(judge.judged_count, FIELD_U32),
	F_ITEM("judge.drums", "note", judge.drums, t_judge_drum, note,
		FIELD_U32, FIELD_COUNT_DRUMS, JUDGE_DRUM_CAP),
	F_ITEM("judge.drums", "hits", judge.drums, t_judge_drum, hits,
		FIELD_U32, FIELD_COUNT_DRUMS, JUDGE_DRUM_CAP),
	F_ITEM("judge.drums", "popped", judge.drums, t_judge_drum, popped,
		FIELD_U8, FIELD_COUNT_DRUMS, JUDGE_DRUM_CAP),
	F_ONE(judge.drums_count, FIELD_U32),
	F_ONE(judge.drums_dropped, FIELD_U32),

	/* branch (writer: branch) */
	F_ARR(branch.want, FIELD_U8, FIELD_COUNT_COURSE_GROUPS, GROUP_CAP),
	F_ONE(branch.next, FIELD_U32),
	F_ONE(branch.version, FIELD_U32),
	F_ITEM("branch.decisions", "group", branch.decisions,
		t_branch_decision, group, FIELD_U32, FIELD_COUNT_DECISIONS,
		GROUP_CAP),
	F_ITEM("branch.decisions", "want", branch.decisions,
		t_branch_decision, want, FIELD_U8, FIELD_COUNT_DECISIONS,
		GROUP_CAP),
	F_ITEM("branch.decisions", "value", branch.decisions,
		t_branch_decision, value, FIELD_DOUBLE, FIELD_COUNT_DECISIONS,
		GROUP_CAP),
	F_ONE(branch.decisions_count, FIELD_U32),

	/* score (writer: score) */
	F_ONE(score.good, FIELD_U32),
	F_ONE(score.ok, FIELD_U32),
	F_ONE(score.bad, FIELD_U32),
	F_ONE(score.combo, FIELD_U32),
	F_ONE(score.max_combo, FIELD_U32),
	F_ONE(score.slips, FIELD_U32),
	F_ONE(score.checked, FIELD_U32),
	F_ONE(score.drum, FIELD_U32),
	F_ONE(score.total, FIELD_U32),
	F_ONE(score.points, FIELD_U32),
	F_ONE(score.last_hand, FIELD_U8),
	F_ONE(score.gauge, FIELD_DOUBLE),
	F_ONE(score.gauge_shown, FIELD_DOUBLE),
	F_MEASURE(score.m_good, FIELD_U32, FIELD_COUNT_COURSE_LAST_M,
		MEASURE_CAP),
	F_MEASURE(score.m_ok, FIELD_U32, FIELD_COUNT_COURSE_LAST_M,
		MEASURE_CAP),
	F_MEASURE(score.m_bad, FIELD_U32, FIELD_COUNT_COURSE_LAST_M,
		MEASURE_CAP),
	F_MEASURE(score.m_slip, FIELD_U32, FIELD_COUNT_COURSE_LAST_M,
		MEASURE_CAP),
	F_ARR(score.errs_s, FIELD_DOUBLE, FIELD_COUNT_ERRORS, NOTE_CAP),
	F_ONE(score.errs_count, FIELD_U32),
	F_ITEM("score.marks", "t_s", score.marks, t_score_mark, t_s,
		FIELD_DOUBLE, FIELD_COUNT_SCORE_MARKS, NOTE_CAP),
	F_ITEM("score.marks", "slip", score.marks, t_score_mark, slip,
		FIELD_U8, FIELD_COUNT_SCORE_MARKS, NOTE_CAP),
	F_ONE(score.marks_count, FIELD_U32),
	F_ITEM("score.judged", "note", score.judged, t_score_judged, note,
		FIELD_U32, FIELD_COUNT_SCORE_JUDGED, JUDGE_JUDGED_CAP),
	F_ITEM("score.judged", "grade", score.judged, t_score_judged, grade,
		FIELD_U8, FIELD_COUNT_SCORE_JUDGED, JUDGE_JUDGED_CAP),
	F_ITEM("score.judged", "pressed", score.judged, t_score_judged, pressed,
		FIELD_U8, FIELD_COUNT_SCORE_JUDGED, JUDGE_JUDGED_CAP),
	F_ITEM("score.judged", "color", score.judged, t_score_judged, color,
		FIELD_U8, FIELD_COUNT_SCORE_JUDGED, JUDGE_JUDGED_CAP),
	F_ITEM("score.judged", "hand", score.judged, t_score_judged, hand,
		FIELD_U8, FIELD_COUNT_SCORE_JUDGED, JUDGE_JUDGED_CAP),
	F_ITEM("score.judged", "dt_s", score.judged, t_score_judged, dt_s,
		FIELD_DOUBLE, FIELD_COUNT_SCORE_JUDGED, JUDGE_JUDGED_CAP),
	F_ITEM("score.judged", "slip", score.judged, t_score_judged, slip,
		FIELD_U8, FIELD_COUNT_SCORE_JUDGED, JUDGE_JUDGED_CAP),
	F_ITEM("score.judged", "combo", score.judged, t_score_judged, combo,
		FIELD_U32, FIELD_COUNT_SCORE_JUDGED, JUDGE_JUDGED_CAP),
	F_ITEM("score.judged", "combo_lost", score.judged, t_score_judged,
		combo_lost, FIELD_U32, FIELD_COUNT_SCORE_JUDGED,
		JUDGE_JUDGED_CAP),
	F_ONE(score.judged_count, FIELD_U32),
	F_ONE(score.final, FIELD_U8),
	F_ONE(score.cleared, FIELD_U8),
	F_ONE(score.mean_s, FIELD_DOUBLE),
	F_ONE(score.sd_s, FIELD_DOUBLE),
	F_ARR(score.hist, FIELD_U32, FIELD_COUNT_CAP, SCORE_HIST_BINS),

	/* view (writer: view) */
	F_ONE(view.phase, FIELD_U8),
	F_ONE(view.forfeit, FIELD_U8),
	F_ONE(view.alternate, FIELD_U8),
	F_ONE(view.autoplay, FIELD_U8),
	F_ONE(view.from, FIELD_U32),
	F_ONE(view.to, FIELD_U32),
	F_ONE(view.speed, FIELD_DOUBLE),
	F_ONE(view.now_s, FIELD_DOUBLE),
	F_ONE(view.chart_offset_s, FIELD_DOUBLE),
	F_ONE(view.start_audio_s, FIELD_DOUBLE),
	F_STR(view.course_name),
	F_STR(view.course_level),
	F_ONE(view.good, FIELD_U32),
	F_ONE(view.ok, FIELD_U32),
	F_ONE(view.bad, FIELD_U32),
	F_ONE(view.combo, FIELD_U32),
	F_ONE(view.max_combo, FIELD_U32),
	F_ONE(view.points, FIELD_U32),
	F_ONE(view.gauge, FIELD_DOUBLE),
	F_ONE(view.gauge_shown, FIELD_DOUBLE),
	F_ONE(view.clear_pct, FIELD_DOUBLE),
	F_ONE(view.slips, FIELD_U32),
	F_ONE(view.drum, FIELD_U32),
	F_ONE(view.total, FIELD_U32),
	F_ONE(view.has_measure, FIELD_U8),
	F_ONE(view.gogo, FIELD_U8),
	F_ONE(view.branch_now, FIELD_U8),
	F_ONE(view.measure_t_s, FIELD_DOUBLE),
	F_ONE(view.measure_bpm, FIELD_DOUBLE),
	F_ITEM("view.notes", "t_s", view.notes, t_view_note, t_s,
		FIELD_DOUBLE, FIELD_COUNT_VIEW_NOTES, VIEW_NOTE_CAP),
	F_ITEM("view.notes", "end_s", view.notes, t_view_note, end_s,
		FIELD_DOUBLE, FIELD_COUNT_VIEW_NOTES, VIEW_NOTE_CAP),
	F_ITEM("view.notes", "bpm", view.notes, t_view_note, bpm, FIELD_DOUBLE,
		FIELD_COUNT_VIEW_NOTES, VIEW_NOTE_CAP),
	F_ITEM("view.notes", "scroll", view.notes, t_view_note, scroll,
		FIELD_DOUBLE, FIELD_COUNT_VIEW_NOTES, VIEW_NOTE_CAP),
	F_ITEM("view.notes", "id", view.notes, t_view_note, id, FIELD_U32,
		FIELD_COUNT_VIEW_NOTES, VIEW_NOTE_CAP),
	F_ITEM("view.notes", "roll_hits", view.notes, t_view_note, roll_hits,
		FIELD_U32, FIELD_COUNT_VIEW_NOTES, VIEW_NOTE_CAP),
	F_ITEM("view.notes", "count", view.notes, t_view_note, count, FIELD_U32,
		FIELD_COUNT_VIEW_NOTES, VIEW_NOTE_CAP),
	F_ITEM("view.notes", "kind", view.notes, t_view_note, kind, FIELD_U8,
		FIELD_COUNT_VIEW_NOTES, VIEW_NOTE_CAP),
	F_ITEM("view.notes", "has_end", view.notes, t_view_note, has_end,
		FIELD_U8, FIELD_COUNT_VIEW_NOTES, VIEW_NOTE_CAP),
	F_ITEM("view.notes", "grade", view.notes, t_view_note, grade, FIELD_U8,
		FIELD_COUNT_VIEW_NOTES, VIEW_NOTE_CAP),
	F_ITEM("view.notes", "hand", view.notes, t_view_note, hand, FIELD_U8,
		FIELD_COUNT_VIEW_NOTES, VIEW_NOTE_CAP),
	F_ITEM("view.notes", "free", view.notes, t_view_note, free, FIELD_U8,
		FIELD_COUNT_VIEW_NOTES, VIEW_NOTE_CAP),
	F_ONE(view.notes_count, FIELD_U32),
	F_ONE(view.notes_dropped, FIELD_U32),
	F_ITEM("view.bars", "t_s", view.bars, t_view_bar, t_s, FIELD_DOUBLE,
		FIELD_COUNT_VIEW_BARS, VIEW_BAR_CAP),
	F_ITEM("view.bars", "bpm", view.bars, t_view_bar, bpm, FIELD_DOUBLE,
		FIELD_COUNT_VIEW_BARS, VIEW_BAR_CAP),
	F_ITEM("view.bars", "scroll", view.bars, t_view_bar, scroll,
		FIELD_DOUBLE, FIELD_COUNT_VIEW_BARS, VIEW_BAR_CAP),
	F_ONE(view.bars_count, FIELD_U32),
	F_ONE(view.bars_dropped, FIELD_U32),
	F_ITEM("view.events", "type", view.events, t_view_event, type,
		FIELD_U8, FIELD_COUNT_VIEW_EVENTS, VIEW_EVENT_CAP),
	F_ITEM("view.events", "grade", view.events, t_view_event, grade,
		FIELD_U8, FIELD_COUNT_VIEW_EVENTS, VIEW_EVENT_CAP),
	F_ITEM("view.events", "kind", view.events, t_view_event, kind,
		FIELD_U8, FIELD_COUNT_VIEW_EVENTS, VIEW_EVENT_CAP),
	F_ITEM("view.events", "pressed", view.events, t_view_event, pressed,
		FIELD_U8, FIELD_COUNT_VIEW_EVENTS, VIEW_EVENT_CAP),
	F_ITEM("view.events", "color", view.events, t_view_event, color,
		FIELD_U8, FIELD_COUNT_VIEW_EVENTS, VIEW_EVENT_CAP),
	F_ITEM("view.events", "hand", view.events, t_view_event, hand,
		FIELD_U8, FIELD_COUNT_VIEW_EVENTS, VIEW_EVENT_CAP),
	F_ITEM("view.events", "slip", view.events, t_view_event, slip,
		FIELD_U8, FIELD_COUNT_VIEW_EVENTS, VIEW_EVENT_CAP),
	F_ITEM("view.events", "popped", view.events, t_view_event, popped,
		FIELD_U8, FIELD_COUNT_VIEW_EVENTS, VIEW_EVENT_CAP),
	F_ITEM("view.events", "branch", view.events, t_view_event, branch,
		FIELD_U8, FIELD_COUNT_VIEW_EVENTS, VIEW_EVENT_CAP),
	F_ITEM("view.events", "by_rolls", view.events, t_view_event, by_rolls,
		FIELD_U8, FIELD_COUNT_VIEW_EVENTS, VIEW_EVENT_CAP),
	F_ITEM("view.events", "forfeit", view.events, t_view_event, forfeit,
		FIELD_U8, FIELD_COUNT_VIEW_EVENTS, VIEW_EVENT_CAP),
	F_ITEM("view.events", "note", view.events, t_view_event, note,
		FIELD_U32, FIELD_COUNT_VIEW_EVENTS, VIEW_EVENT_CAP),
	F_ITEM("view.events", "combo", view.events, t_view_event, combo,
		FIELD_U32, FIELD_COUNT_VIEW_EVENTS, VIEW_EVENT_CAP),
	F_ITEM("view.events", "combo_lost", view.events, t_view_event,
		combo_lost, FIELD_U32, FIELD_COUNT_VIEW_EVENTS,
		VIEW_EVENT_CAP),
	F_ITEM("view.events", "hits", view.events, t_view_event, hits,
		FIELD_U32, FIELD_COUNT_VIEW_EVENTS, VIEW_EVENT_CAP),
	F_ITEM("view.events", "group", view.events, t_view_event, group,
		FIELD_U32, FIELD_COUNT_VIEW_EVENTS, VIEW_EVENT_CAP),
	F_ITEM("view.events", "t_s", view.events, t_view_event, t_s,
		FIELD_DOUBLE, FIELD_COUNT_VIEW_EVENTS, VIEW_EVENT_CAP),
	F_ITEM("view.events", "dt_s", view.events, t_view_event, dt_s,
		FIELD_DOUBLE, FIELD_COUNT_VIEW_EVENTS, VIEW_EVENT_CAP),
	F_ITEM("view.events", "value", view.events, t_view_event, value,
		FIELD_DOUBLE, FIELD_COUNT_VIEW_EVENTS, VIEW_EVENT_CAP),
	F_ITEM("view.events", "x", view.events, t_view_event, x, FIELD_DOUBLE,
		FIELD_COUNT_VIEW_EVENTS, VIEW_EVENT_CAP),
	F_ITEM("view.events", "y", view.events, t_view_event, y, FIELD_DOUBLE,
		FIELD_COUNT_VIEW_EVENTS, VIEW_EVENT_CAP),
	F_ONE(view.events_count, FIELD_U32),
	F_ONE(view.events_dropped, FIELD_U32),
	F_ITEM("view.marks", "t_s", view.marks, t_score_mark, t_s,
		FIELD_DOUBLE, FIELD_COUNT_VIEW_MARKS, NOTE_CAP),
	F_ITEM("view.marks", "slip", view.marks, t_score_mark, slip, FIELD_U8,
		FIELD_COUNT_VIEW_MARKS, NOTE_CAP),
	F_ONE(view.marks_count, FIELD_U32),
	F_ARR(view.density, FIELD_DOUBLE, FIELD_COUNT_CAP,
		VIEW_DENSITY_BINS),
	F_ONE(view.span0_s, FIELD_DOUBLE),
	F_ONE(view.span1_s, FIELD_DOUBLE),
	F_ONE(view.has_result, FIELD_U8),
	F_ONE_RESULT(view.result.good, FIELD_U32),
	F_ONE_RESULT(view.result.ok, FIELD_U32),
	F_ONE_RESULT(view.result.bad, FIELD_U32),
	F_ONE_RESULT(view.result.total, FIELD_U32),
	F_ONE_RESULT(view.result.points, FIELD_U32),
	F_ONE_RESULT(view.result.gauge_shown, FIELD_DOUBLE),
	F_ONE_RESULT(view.result.max_combo, FIELD_U32),
	F_ONE_RESULT(view.result.drum, FIELD_U32),
	F_ONE_RESULT(view.result.slips, FIELD_U32),
	F_ONE_RESULT(view.result.checked, FIELD_U32),
	F_ONE_RESULT(view.result.hits, FIELD_U32),
	F_ONE_RESULT(view.result.mean_s, FIELD_DOUBLE),
	F_ONE_RESULT(view.result.sd_s, FIELD_DOUBLE),
	F_ARR_RESULT(view.result.hist, FIELD_U32, FIELD_COUNT_CAP,
		SCORE_HIST_BINS),
	F_ONE_RESULT(view.result.cleared, FIELD_U8),
	F_ONE_RESULT(view.result.forfeit, FIELD_U8),
	F_ONE_RESULT(view.result.clear_pct, FIELD_DOUBLE),
	F_ONE_RESULT(view.result.partial, FIELD_U8),
	F_ONE_RESULT(view.result.m_total, FIELD_U32),
	F_MEASURE_RESULT(view.result.m_good, FIELD_U32,
		FIELD_COUNT_RESULT_LAST_M, MEASURE_CAP),
	F_MEASURE_RESULT(view.result.m_ok, FIELD_U32,
		FIELD_COUNT_RESULT_LAST_M, MEASURE_CAP),
	F_MEASURE_RESULT(view.result.m_bad, FIELD_U32,
		FIELD_COUNT_RESULT_LAST_M, MEASURE_CAP),
	F_MEASURE_RESULT(view.result.m_slip, FIELD_U32,
		FIELD_COUNT_RESULT_LAST_M, MEASURE_CAP),
	F_ARR_RESULT(view.result.route, FIELD_U8, FIELD_COUNT_RESULT_GROUPS,
		GROUP_CAP),
	F_ONE_RESULT(view.result.group_count, FIELD_U32),
	F_ITEM_RESULT("view.result.rows", "t_s", view.result.rows,
		t_view_row, t_s, FIELD_DOUBLE, FIELD_COUNT_VIEW_ROWS, NOTE_CAP),
	F_ITEM_RESULT("view.result.rows", "dt_s", view.result.rows,
		t_view_row, dt_s, FIELD_DOUBLE, FIELD_COUNT_VIEW_ROWS,
		NOTE_CAP),
	F_ITEM_RESULT("view.result.rows", "bpm", view.result.rows,
		t_view_row, bpm, FIELD_DOUBLE, FIELD_COUNT_VIEW_ROWS, NOTE_CAP),
	F_ITEM_RESULT("view.result.rows", "measure", view.result.rows,
		t_view_row, measure, FIELD_U32, FIELD_COUNT_VIEW_ROWS, NOTE_CAP),
	F_ITEM_RESULT("view.result.rows", "ghost", view.result.rows,
		t_view_row, ghost, FIELD_U32, FIELD_COUNT_VIEW_ROWS, NOTE_CAP),
	F_ITEM_RESULT("view.result.rows", "kind", view.result.rows,
		t_view_row, kind, FIELD_U8, FIELD_COUNT_VIEW_ROWS, NOTE_CAP),
	F_ITEM_RESULT("view.result.rows", "free", view.result.rows,
		t_view_row, free, FIELD_U8, FIELD_COUNT_VIEW_ROWS, NOTE_CAP),
	F_ITEM_RESULT("view.result.rows", "pressed", view.result.rows,
		t_view_row, pressed, FIELD_U8, FIELD_COUNT_VIEW_ROWS, NOTE_CAP),
	F_ITEM_RESULT("view.result.rows", "color", view.result.rows,
		t_view_row, color, FIELD_U8, FIELD_COUNT_VIEW_ROWS, NOTE_CAP),
	F_ITEM_RESULT("view.result.rows", "hand", view.result.rows,
		t_view_row, hand, FIELD_U8, FIELD_COUNT_VIEW_ROWS, NOTE_CAP),
	F_ITEM_RESULT("view.result.rows", "grade", view.result.rows,
		t_view_row, grade, FIELD_U8, FIELD_COUNT_VIEW_ROWS, NOTE_CAP),
	F_ONE_RESULT(view.result.row_count, FIELD_U32)
};

const uint32_t	field_table_count =
	(uint32_t)(sizeof(field_table) / sizeof(field_table[0]));

/* 1. where an item is, and how many items a row prints */

static const unsigned char	*field_base(const t_state *state,
			const t_field *field)
{
	const unsigned char	*at;
	const unsigned char	*items;

	at = (const unsigned char *)state + field->offset;
	if (field->ptr == 0)
		return (at);
	memcpy(&items, at, sizeof(items));
	return (items);
}

static const t_chart_course	*course_of(const t_state *state)
{
	if (state->chart.courses == NULL)
		return (NULL);
	if (state->run.course >= state->chart.course_count)
		return (NULL);
	return (&state->chart.courses[state->run.course]);
}

static uint32_t	course_last_m(const t_state *state)
{
	const t_chart_course	*course;
	const t_chart_measure	*measure;
	uint32_t		at;

	course = course_of(state);
	if (course == NULL || course->measure_count == 0)
		return (0);
	if (state->chart.measures == NULL)
		return (0);
	at = course->measure_first + course->measure_count - 1;
	if (at >= state->chart.measure_count)
		return (0);
	measure = &state->chart.measures[at];
	return (measure->m);
}

static uint32_t	field_items(const t_state *state, const t_field *field)
{
	switch (field->count)
	{
	case FIELD_COUNT_ONE:
		return (1);
	case FIELD_COUNT_CAP:
		return (field->cap);
	case FIELD_COUNT_CMDS:
		return (state->input.cmds_count);
	case FIELD_COUNT_INPUT_HITS:
		return (state->input.hits_count);
	case FIELD_COUNT_AUTOPLAY_HITS:
		return (state->autoplay.hits_count);
	case FIELD_COUNT_JUDGED:
		return (state->judge.judged_count);
	case FIELD_COUNT_DRUMS:
		return (state->judge.drums_count);
	case FIELD_COUNT_DECISIONS:
		return (state->branch.decisions_count);
	case FIELD_COUNT_SCORE_MARKS:
		return (state->score.marks_count);
	case FIELD_COUNT_SCORE_JUDGED:
		return (state->score.judged_count);
	case FIELD_COUNT_ERRORS:
		return (state->score.errs_count);
	case FIELD_COUNT_VIEW_NOTES:
		return (state->view.notes_count);
	case FIELD_COUNT_VIEW_BARS:
		return (state->view.bars_count);
	case FIELD_COUNT_VIEW_EVENTS:
		return (state->view.events_count);
	case FIELD_COUNT_VIEW_MARKS:
		return (state->view.marks_count);
	case FIELD_COUNT_VIEW_ROWS:
		return (state->view.result.row_count);
	case FIELD_COUNT_ROUTE_COUNT:
		return (state->route.count);
	case FIELD_COUNT_COURSE_NOTES:
	{
		const t_chart_course	*course;

		course = course_of(state);
		return (course == NULL ? 0 : course->note_count);
	}
	case FIELD_COUNT_COURSE_GROUPS:
	{
		const t_chart_course	*course;

		course = course_of(state);
		return (course == NULL ? 0 : course->group_count);
	}
	case FIELD_COUNT_COURSE_LAST_M:
		return (course_last_m(state));
	case FIELD_COUNT_RESULT_LAST_M:
		return (state->view.result.m_total);
	case FIELD_COUNT_RESULT_GROUPS:
		return (state->view.result.group_count);
	case FIELD_COUNT_CHART_COURSES:
		return (state->chart.course_count);
	case FIELD_COUNT_CHART_NOTES:
		return (state->chart.note_count);
	case FIELD_COUNT_CHART_MEASURES:
		return (state->chart.measure_count);
	case FIELD_COUNT_CHART_GROUPS:
		return (state->chart.group_count);
	case FIELD_COUNT_DATA_JUDGE:
		return (state->data.judge_count);
	case FIELD_COUNT_DATA_COURSE:
		return (state->data.course_count);
	case FIELD_COUNT_KIND_COUNT:
		return (0);
	}
	return (0);
}

/* 2. text of one value, the same for dump and expect */

static void	field_text(const unsigned char *at, const t_field *field,
			char *text, size_t cap)
{
	switch (field->type)
	{
	case FIELD_U8:
		snprintf(text, cap, "%u", (unsigned)*(const uint8_t *)at);
		break;
	case FIELD_U32:
		snprintf(text, cap, "%u", (unsigned)*(const uint32_t *)at);
		break;
	case FIELD_U64:
		snprintf(text, cap, "%llu",
			(unsigned long long)*(const uint64_t *)at);
		break;
	case FIELD_I32:
		snprintf(text, cap, "%d", (int)*(const int32_t *)at);
		break;
	case FIELD_DOUBLE:
		snprintf(text, cap, "%.17g", *(const double *)at);
		break;
	case FIELD_STRING:
		snprintf(text, cap, "%.*s", (int)field->size, (const char *)at);
		break;
	case FIELD_TYPE_COUNT:
		text[0] = '\0';
		break;
	}
}

static void	field_name(char *text, size_t cap, const t_field *field,
			uint32_t index)
{
	if (field->stride == 0)
		snprintf(text, cap, "%s", field->base);
	else if (field->member[0] == '\0')
		snprintf(text, cap, "%s[%u]", field->base, index);
	else
		snprintf(text, cap, "%s[%u].%s", field->base, index, field->member);
}

/* 3. dump (CHECK-1, CHECK-2) */

static bool	field_wanted(const t_field *field, const char *const *prefixes,
			uint32_t prefix_count)
{
	uint32_t	i;
	size_t		len;

	if (prefix_count == 0)
		return (true);
	for (i = 0; i < prefix_count; i++)
	{
		len = strlen(prefixes[i]);
		if (strncmp(field->base, prefixes[i], len) == 0)
			return (true);
	}
	return (false);
}

void	field_dump(const t_state *state, FILE *out,
			const char *const *prefixes, uint32_t prefix_count)
{
	const t_field		*field;
	const unsigned char	*base;
	const unsigned char	*at;
	uint32_t		row;
	uint32_t		items;
	uint32_t		index;
	char			name[TOOL_NAME_CAP];
	char			text[64];

	fprintf(out, "tick %llu\n", (unsigned long long)state->core.tick);
	for (row = 0; row < field_table_count; row++)
	{
		field = &field_table[row];
		if (field->only_result != 0 && state->view.has_result == 0)
			continue;
		if (!field_wanted(field, prefixes, prefix_count))
			continue;
		items = field_items(state, field);
		if (items > field->cap - field->first)
			items = field->cap - field->first;
		if (items == 0)
			continue;
		base = field_base(state, field);
		if (base == NULL)
			continue;
		for (index = 0; index < items; index++)
		{
			at = base + (size_t)(field->first + index) * field->stride
				+ field->inner;
			field_name(name, sizeof(name), field, field->first + index);
			field_text(at, field, text, sizeof(text));
			fprintf(out, "%s %s\n", name, text);
		}
	}
}

/* 4. set and expect (CHECK-9) */

typedef struct s_field_at
{
	const t_field	*field;
	uint32_t	index;
}	t_field_at;

static bool	field_bad_name(t_tool_error *err, const char *name)
{
	snprintf(err->text, sizeof(err->text), "bad field name %s", name);
	return (false);
}

static bool	field_bad_value(t_tool_error *err, const char *name,
			const char *text)
{
	snprintf(err->text, sizeof(err->text), "bad value %s for %s", text,
		name);
	return (false);
}

static bool	field_find(const char *name, t_field_at *at, t_tool_error *err)
{
	char		base[TOOL_NAME_CAP];
	char		member[TOOL_NAME_CAP];
	char		digits[16];
	const char	*open;
	const char	*close;
	uint32_t	row;
	uint32_t	index;
	size_t		len;

	member[0] = '\0';
	index = 0;
	open = strchr(name, '[');
	if (open == NULL)
	{
		len = strlen(name);
		if (len >= sizeof(base))
			return (field_bad_name(err, name));
		memcpy(base, name, len + 1);
	}
	else
	{
		close = strchr(open, ']');
		if (close == NULL || close == open + 1)
			return (field_bad_name(err, name));
		if ((size_t)(open - name) >= sizeof(base))
			return (field_bad_name(err, name));
		memcpy(base, name, (size_t)(open - name));
		base[open - name] = '\0';
		len = (size_t)(close - open) - 1;
		if (len >= sizeof(digits))
			return (field_bad_name(err, name));
		memcpy(digits, open + 1, len);
		digits[len] = '\0';
		if (!tool_parse_u32(digits, &index))
			return (field_bad_name(err, name));
		if (close[1] == '.')
		{
			len = strlen(close + 2);
			if (len >= sizeof(member))
				return (field_bad_name(err, name));
			memcpy(member, close + 2, len + 1);
		}
		else if (close[1] != '\0')
			return (field_bad_name(err, name));
	}
	for (row = 0; row < field_table_count; row++)
	{
		if (strcmp(field_table[row].base, base) != 0)
			continue;
		if (strcmp(field_table[row].member, member) != 0)
			continue;
		if ((field_table[row].stride != 0) != (open != NULL))
			continue;
		if (open != NULL && index >= field_table[row].cap)
			break;
		at->field = &field_table[row];
		at->index = index;
		return (true);
	}
	snprintf(err->text, sizeof(err->text), "no field %s", name);
	return (false);
}

static unsigned char	*field_at(t_state *state, const t_field_at *at)
{
	unsigned char	*base;
	unsigned char	*items;

	base = (unsigned char *)state + at->field->offset;
	if (at->field->ptr != 0)
	{
		memcpy(&items, base, sizeof(items));
		base = items;
	}
	if (base == NULL)
		return (NULL);
	return (base + (size_t)at->index * at->field->stride + at->field->inner);
}

bool	field_set(t_state *state, const char *name, const char *text,
			t_tool_error *err)
{
	t_field_at	at;
	unsigned char	*at_value;
	uint64_t	value_u64;
	uint32_t	value_u32;
	int32_t		value_i32;
	double		value_double;
	size_t		len;

	if (strncmp(name, "data.", 5) == 0 || strncmp(name, "chart.", 6) == 0)
	{
		snprintf(err->text, sizeof(err->text), "cannot set %s", name);
		return (false);
	}
	if (!field_find(name, &at, err))
		return (false);
	at_value = field_at(state, &at);
	if (at_value == NULL)
	{
		snprintf(err->text, sizeof(err->text), "no value in %s", name);
		return (false);
	}
	switch (at.field->type)
	{
	case FIELD_U8:
	case FIELD_U32:
	case FIELD_U64:
		if (!tool_parse_u64(text, &value_u64))
			return (field_bad_value(err, name, text));
		if (at.field->type == FIELD_U8 && value_u64 > UINT8_MAX)
			return (field_bad_value(err, name, text));
		if (at.field->type == FIELD_U32 && value_u64 > UINT32_MAX)
			return (field_bad_value(err, name, text));
		if (at.field->type == FIELD_U8)
			*(uint8_t *)at_value = (uint8_t)value_u64;
		else if (at.field->type == FIELD_U32)
		{
			value_u32 = (uint32_t)value_u64;
			*(uint32_t *)at_value = value_u32;
		}
		else
			*(uint64_t *)at_value = value_u64;
		break;
	case FIELD_I32:
		if (!tool_parse_i32(text, &value_i32))
			return (field_bad_value(err, name, text));
		*(int32_t *)at_value = value_i32;
		break;
	case FIELD_DOUBLE:
		if (!tool_parse_double(text, &value_double))
			return (field_bad_value(err, name, text));
		*(double *)at_value = value_double;
		break;
	case FIELD_STRING:
		len = strlen(text);
		if (len >= at.field->size)
			return (field_bad_value(err, name, text));
		memset(at_value, 0, at.field->size);
		memcpy(at_value, text, len);
		break;
	case FIELD_TYPE_COUNT:
		return (field_bad_value(err, name, text));
	}
	return (true);
}

bool	field_expect(const t_state *state, const char *name, const char *text,
			t_field_check *check)
{
	t_field_at		at;
	const unsigned char	*base;
	const unsigned char	*items;
	const unsigned char	*at_value;

	check->ok = false;
	check->got[0] = '\0';
	check->err.text[0] = '\0';
	if (!field_find(name, &at, &check->err))
		return (false);
	base = (const unsigned char *)state + at.field->offset;
	if (at.field->ptr != 0)
	{
		memcpy(&items, base, sizeof(items));
		base = items;
	}
	if (base == NULL)
	{
		snprintf(check->err.text, sizeof(check->err.text),
			"cannot read %s", name);
		return (false);
	}
	at_value = base + (size_t)at.index * at.field->stride
		+ at.field->inner;
	field_text(at_value, at.field, check->got, sizeof(check->got));
	if (at.field->type == FIELD_DOUBLE)
		check->ok = tool_value_equal(check->got, text);
	else
		check->ok = (strcmp(check->got, text) == 0);
	return (true);
}
