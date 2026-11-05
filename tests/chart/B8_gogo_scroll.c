/* B8: gogo POS - POS runs from the first position up to, not including, the
   second; scroll POS X changes the speed from POS on. A note has the state
   at its own position; a measure has the state at its bar line.
   Spec: CHART_FORMAT.md section 4 (scroll, gogo). */
#include "tkc_test.h"

int	main(void)
{
	t_chart	chart;

	/* gogo over whole bars: 2:0 up to 4:0 */
	tkc_make(TKC_T120 "gogo 2:0 - 4:0\nnotes\n"
		"1:3 d\n2:0 d\n3:3 k\n4:0 d\n5:0 roll to 5:1\n");
	TKC_ACCEPT("gogo bars", &chart);
	CHECK_U(tkc_note(&chart, 0)->gogo, 0, "1:3 before gogo");
	CHECK_U(tkc_note(&chart, 1)->gogo, 1, "2:0 is the first gogo position");
	CHECK_U(tkc_note(&chart, 2)->gogo, 1, "3:3 inside gogo");
	CHECK_U(tkc_note(&chart, 3)->gogo, 0, "4:0 is not gogo: the end is excluded");
	CHECK_U(tkc_note(&chart, 4)->gogo, 0, "5:0 after gogo");
	CHECK_U(tkc_measure(&chart, 0)->gogo, 0, "bar 1");
	CHECK_U(tkc_measure(&chart, 1)->gogo, 1, "bar 2");
	CHECK_U(tkc_measure(&chart, 2)->gogo, 1, "bar 3");
	CHECK_U(tkc_measure(&chart, 3)->gogo, 0, "bar 4: gogo ended at its line");
	CHECK_U(tkc_measure(&chart, 4)->gogo, 0, "bar 5");

	/* gogo mid-bar: 6:2 up to 7:2; a measure has the state at its line */
	tkc_make(TKC_T120 "gogo 6:2 - 7:2\nnotes\n"
		"6:1 d\n6:2 d\n6:3 k\n7:1 d\n7:2 d\n8:0 d\n");
	TKC_ACCEPT("gogo mid-bar", &chart);
	CHECK_U(tkc_note(&chart, 0)->gogo, 0, "6:1");
	CHECK_U(tkc_note(&chart, 1)->gogo, 1, "6:2 starts it");
	CHECK_U(tkc_note(&chart, 2)->gogo, 1, "6:3");
	CHECK_U(tkc_note(&chart, 3)->gogo, 1, "7:1");
	CHECK_U(tkc_note(&chart, 4)->gogo, 0, "7:2 ends it");
	CHECK_U(tkc_note(&chart, 5)->gogo, 0, "8:0");
	CHECK_U(tkc_course(&chart)->measure_count, 8, "measure_count");
	CHECK_U(tkc_measure(&chart, 5)->gogo, 0, "bar 6 starts before gogo");
	CHECK_U(tkc_measure(&chart, 6)->gogo, 1, "bar 7 starts inside gogo");
	CHECK_U(tkc_measure(&chart, 7)->gogo, 0, "bar 8 starts after gogo");

	/* gogo from the very first position; two ranges; a roll's gogo is its start */
	tkc_make(TKC_T120 "gogo 1:0 - 1:2\ngogo 3:1 - 3:3\nnotes\n"
		"1:0 d\n1:1 k\n1:2 d\n3:0 d\n3:1 roll to 3:3\n3:3 d\n");
	TKC_ACCEPT("two gogo ranges", &chart);
	CHECK_U(tkc_note(&chart, 0)->gogo, 1, "1:0");
	CHECK_U(tkc_note(&chart, 1)->gogo, 1, "1:1");
	CHECK_U(tkc_note(&chart, 2)->gogo, 0, "1:2");
	CHECK_U(tkc_note(&chart, 3)->gogo, 0, "3:0");
	CHECK_U(tkc_note(&chart, 4)->gogo, 1, "roll at 3:1");
	CHECK_U(tkc_note(&chart, 5)->gogo, 0, "3:3");
	CHECK_U(tkc_measure(&chart, 0)->gogo, 1, "bar 1 starts in gogo");
	CHECK_U(tkc_measure(&chart, 1)->gogo, 0, "bar 2");
	CHECK_U(tkc_measure(&chart, 2)->gogo, 0, "bar 3");

	/* scroll: from POS on; the default is 1 */
	tkc_make(TKC_T120 "scroll 2:0 2\nscroll 3:2 0.5\nscroll 5:0 1\nnotes\n"
		"1:3 d\n2:0 d\n3:1 k\n3:2 d\n3:3 d\n4:0 k\n5:0 d\n6:0 d\n");
	TKC_ACCEPT("scroll", &chart);
	CHECK_D(tkc_note(&chart, 0)->scroll, 1.0, "1:3");
	CHECK_D(tkc_note(&chart, 1)->scroll, 2.0, "2:0 from POS on");
	CHECK_D(tkc_note(&chart, 2)->scroll, 2.0, "3:1");
	CHECK_D(tkc_note(&chart, 3)->scroll, 0.5, "3:2");
	CHECK_D(tkc_note(&chart, 4)->scroll, 0.5, "3:3");
	CHECK_D(tkc_note(&chart, 5)->scroll, 0.5, "4:0");
	CHECK_D(tkc_note(&chart, 6)->scroll, 1.0, "5:0");
	CHECK_D(tkc_note(&chart, 7)->scroll, 1.0, "6:0");
	CHECK_U(tkc_course(&chart)->measure_count, 6, "measure_count");
	CHECK_D(tkc_measure(&chart, 0)->scroll, 1.0, "bar 1");
	CHECK_D(tkc_measure(&chart, 1)->scroll, 2.0, "bar 2");
	CHECK_D(tkc_measure(&chart, 2)->scroll, 2.0, "bar 3 (0.5 starts mid-bar)");
	CHECK_D(tkc_measure(&chart, 3)->scroll, 0.5, "bar 4");
	CHECK_D(tkc_measure(&chart, 4)->scroll, 1.0, "bar 5");

	/* scroll and tempo are separate: scroll never changes a time */
	tkc_make(TKC_T120 "scroll 1:0 3\nnotes\n1:1 d\n2:0 d\n");
	TKC_ACCEPT("scroll at 1:0", &chart);
	CHECK_NEAR(tkc_note(&chart, 0)->t_s, 0.5, "scroll does not move time");
	CHECK_D(tkc_note(&chart, 0)->scroll, 3.0, "scroll from 1:0");
	CHECK_D(tkc_measure(&chart, 0)->scroll, 3.0, "bar 1 scroll 3");

	/* a decimal scroll */
	tkc_make(TKC_T120 "scroll 2:0 1.25\nnotes\n1:0 d\n2:0 d\n");
	TKC_ACCEPT("scroll 1.25", &chart);
	CHECK_D(tkc_note(&chart, 1)->scroll, 1.25, "scroll 1.25");
	return (0);
}
