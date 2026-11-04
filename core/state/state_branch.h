/* core/state/state_branch.h: the branch wanted for each group and this
   tick's decisions. Fields: game/FIELDS.md */
#ifndef STATE_BRANCH_H
# define STATE_BRANCH_H
# include <stdint.h>
# include "state/state_chart.h"

typedef struct s_branch_decision
{
	uint32_t	group;
	uint8_t		want;
	double		value;
}	t_branch_decision;

/* want[g] is an e_chart_branch; NONE means not decided yet, played as N */
typedef struct s_branch
{
	uint8_t				want[GROUP_CAP];
	uint32_t			next;
	uint32_t			version;
	t_branch_decision	decisions[GROUP_CAP];
	uint32_t			decisions_count;
}	t_branch;

#endif
