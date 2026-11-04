# team/bin/lib.sh: shared by the team scripts. See TEAM.md.
# shellcheck shell=bash
set -eu

TEAM_HOME=$(cd "${TEAM_HOME:-$(dirname "${BASH_SOURCE[0]}")/..}" && pwd)
# a task's worktree (<repo>@<task>) has its own copy of team/: the mail,
# the roster and the run state live only in the main checkout's
case $(basename "$(dirname "$TEAM_HOME")") in
	*@*)
		main=$(git -C "$TEAM_HOME" rev-parse --path-format=absolute \
			--git-common-dir 2>/dev/null || true)
		if [ -n "$main" ] && [ -d "$(dirname "$main")/team" ]; then
			TEAM_HOME=$(dirname "$main")/team
		fi
		;;
esac
export TEAM_HOME
REPO=$(cd "$TEAM_HOME/.." && pwd)
SESSION=${TEAM_SESSION:-team-$(basename "$REPO")}
# tasks branch from the branch the main checkout is on
BASE=${TEAM_BASE:-$(git -C "$REPO" branch --show-current 2>/dev/null || true)}
BASE=${BASE:-main}

# t: tmux. Tests set TEAM_TMUX_SOCKET to use a private tmux server.
t() { tmux ${TEAM_TMUX_SOCKET:+-L "$TEAM_TMUX_SOCKET"} "$@"; }

die() { echo "team: $*" >&2; exit 1; }

# roster_field <name> <n>: field n of that agent's line in team/roster
# (1 name, 2 role, 3 harness, 4 model, 5 command)
roster_field() {
	awk -v n="$1" -v f="$2" '$1 !~ /^#/ && $1 == n { print $f }' \
		"$TEAM_HOME/roster"
}

roster_names() { awk '$1 !~ /^#/ && NF { print $1 }' "$TEAM_HOME/roster"; }

pane_of() { cat "$TEAM_HOME/run/$1.pane" 2>/dev/null || true; }

# state_of <name>: one word per agent, kept in run/<name>.state
#   waiting  no card yet (a worker or QA)
#   running  busy: on a card, or (the manager) talking with the human
#   idle     busy, but its screen has been still for TEAM_IDLE seconds
#   done     sent its report or problem
state_of() { cat "$TEAM_HOME/run/$1.state" 2>/dev/null || echo none; }

# screen_sig <pane>: a fingerprint of what the pane shows, with the digits
# left out. A status bar clock (Hermes has one) or a token counter changes
# every second even when the agent is idle; without the digits, an idle
# screen stays the same.
screen_sig() { t capture-pane -p -t "$1" | tr -d '0-9' | md5sum; }

# screen_tail <pane> <n>: the last n lines of text on the pane
screen_tail() {
	t capture-pane -p -t "$1" | sed -e 's/[[:space:]]*$//' | awk 'NF' \
		| tail -n "$2"
}

# wt_path <task>: a task's worktree, next to the repo (<repo>@<task>), so
# paths like ../other_project still work from inside it
wt_path() {
	echo "${TEAM_WT_ROOT:-$(dirname "$REPO")}/$(basename "$REPO")@$1"
}

# link_shared <worktree>: link each folder listed in team/shared (assets
# kept out of git) from the main checkout into a worktree
link_shared() {
	local wt=$1 p
	[ -f "$TEAM_HOME/shared" ] || return 0
	while IFS= read -r p; do
		case $p in
			''|'#'*) continue ;;
		esac
		if [ -e "$REPO/$p" ] && [ ! -e "$wt/$p" ]; then
			mkdir -p "$(dirname "$wt/$p")"
			ln -s "$REPO/$p" "$wt/$p"
		fi
	done < "$TEAM_HOME/shared"
}

# poke_line <name>: the one line typed into an agent's pane
poke_line() { echo "You have new mail. Run: $TEAM_HOME/bin/inbox $1"; }

# envs <name>: the environment every pane gets
# (and the TEAM_ settings you set before sclaude, see TEAM.md)
envs() {
	local e="TEAM_HOME='$TEAM_HOME' TEAM_SESSION='$SESSION' TEAM_AGENT='$1'" v
	for v in TEAM_TMUX_SOCKET TEAM_NOTIFY TEAM_IDLE TEAM_STALL TEAM_REPOKE; do
		if [ -n "${!v:-}" ]; then
			e="$e $v='${!v}'"
		fi
	done
	echo "$e"
}

# pane_alive <pane>: true if that tmux pane still exists. tmux 3.8 answers
# a question about a closed pane with an empty line and success, so the
# answer itself is checked.
pane_alive() {
	[ -n "$1" ] \
		&& [ "$(t display-message -p -t "$1" '#{pane_id}' 2>/dev/null)" = "$1" ]
}

# start_pane <name>: give an agent its pane in the team window. The manager
# starts its harness; workers and QA wait there for their first card.
start_pane() {
	local who=$1 harness cmd pane
	mkdir -p "$TEAM_HOME/mail/$who/tmp" "$TEAM_HOME/mail/$who/new" \
		"$TEAM_HOME/mail/$who/cur"
	harness=$(roster_field "$who" 3)
	if [ "$harness" = none ]; then
		return 0
	fi
	if [ "$(roster_field "$who" 2)" = manager ]; then
		cmd="'$TEAM_HOME/harness/$harness' manager \
			'$(roster_field "$who" 4)' '$(roster_field "$who" 5)'"
		echo running > "$TEAM_HOME/run/$who.state"
	else
		cmd="'$TEAM_HOME/bin/idle' '$who'"
		echo waiting > "$TEAM_HOME/run/$who.state"
	fi
	t select-layout -t "$SESSION:team" tiled >/dev/null
	pane=$(t split-window -t "$SESSION:team" -c "$REPO" -P -F '#{pane_id}' \
		"env $(envs "$who") $cmd")
	echo "$pane" > "$TEAM_HOME/run/$who.pane"
	t select-pane -t "$pane" -T "$who"
	t set-option -p -t "$pane" allow-set-title off
}

# relayout [layout]: arrange the team window. The default keeps the panel
# on top and the agents side by side below it.
relayout() {
	local layout
	layout=${1:-$(cat "$TEAM_HOME/run/layout" 2>/dev/null || echo main-horizontal)}
	echo "$layout" > "$TEAM_HOME/run/layout"
	# the panel needs one line per agent plus 8 (title, header, log, keys)
	t set-option -w -t "$SESSION:team" main-pane-height \
		$(( $(roster_names | wc -l) + 9 ))
	t set-option -w -t "$SESSION:team" main-pane-width 96
	t select-layout -t "$SESSION:team" "$layout" >/dev/null
}

# manager_name: the first agent in team/roster with the role manager
manager_name() {
	awk '$1 !~ /^#/ && $2 == "manager" { print $1; exit }' "$TEAM_HOME/roster"
}
