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
#   limited  stopped on a quota or rate limit (TEAM-19)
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

# relayout [layout]: arrange the team window. The default, manager-left,
# puts the panel and the manager in the left column and the workers and QA
# in a grid on the right; tmux's own layouts (main-horizontal, tiled,
# main-vertical) also work.
relayout() {
	local layout
	layout=${1:-$(cat "$TEAM_HOME/run/layout" 2>/dev/null || echo manager-left)}
	echo "$layout" > "$TEAM_HOME/run/layout"
	if [ "$layout" = manager-left ]; then
		layout_manager_left
		return 0
	fi
	# the panel needs one line per agent plus 8 (title, header, log, keys)
	t set-option -w -t "$SESSION:team" main-pane-height \
		$(( $(roster_names | wc -l) + 9 ))
	# a panel row is about 108 characters wide (with a task name)
	t set-option -w -t "$SESSION:team" main-pane-width 112
	t select-layout -t "$SESSION:team" "$layout" >/dev/null
}

# layout_manager_left: the panel on top of the manager in a left column as
# wide as a panel row; every worker and QA (roster order) in a grid on the
# right, 3 to a row on a wide window. Built with pane moves, so it needs no
# layout string.
layout_manager_left() {
	local win="$SESSION:team" panel mgr ww wh lw ph cols rows n i j r w h
	local agents=() row=()
	panel=$(t list-panes -t "$win" -F '#{pane_id} #{pane_title}' \
		| awk '$2 == "panel" { print $1; exit }')
	mgr=$(pane_of "$(manager_name)")
	pane_alive "$panel" && pane_alive "$mgr" || {
		t select-layout -t "$win" main-horizontal >/dev/null
		return 0
	}
	for who in $(roster_names); do
		case $(roster_field "$who" 2) in
			worker|qa) pane_alive "$(pane_of "$who")" \
				&& agents+=("$(pane_of "$who")") ;;
		esac
	done
	# pane order: panel, manager, then the agents in roster order
	t swap-pane -d -s "$panel" -t "$win.0" 2>/dev/null
	t swap-pane -d -s "$mgr" -t "$win.1" 2>/dev/null
	for i in "${!agents[@]}"; do
		t swap-pane -d -s "${agents[$i]}" -t "$win.$((i + 2))" 2>/dev/null
	done
	ww=$(t display-message -p -t "$win" '#{window_width}')
	wh=$(t display-message -p -t "$win" '#{window_height}')
	lw=$(( ww * 45 / 100 ))
	[ "$lw" -gt 112 ] && lw=112
	ph=$(( $(roster_names | wc -l) + 9 ))
	# main-vertical: the panel alone on the left, everyone else stacked right
	t set-option -w -t "$win" main-pane-width "$lw"
	t select-layout -t "$win" main-vertical >/dev/null
	t join-pane -v -d -s "$mgr" -t "$panel" 2>/dev/null
	n=${#agents[@]}
	[ "$n" -gt 0 ] || { t resize-pane -t "$panel" -y "$ph"; return 0; }
	cols=3
	[ $(( ww - lw )) -lt 120 ] && cols=2
	[ "$n" -lt "$cols" ] && cols=$n
	rows=$(( (n + cols - 1) / cols ))
	# each row: its first pane stays in the right column, the rest join it
	for (( r = 0; r < rows; r++ )); do
		for (( j = 1; j < cols; j++ )); do
			i=$(( r * cols + j ))
			[ "$i" -lt "$n" ] || break
			t join-pane -h -d -s "${agents[$i]}" -t "${agents[$((i - 1))]}" \
				2>/dev/null
		done
	done
	# even sizes: the panel's height, then the rows, then each row's panes
	t resize-pane -t "$panel" -y "$ph"
	t resize-pane -t "$panel" -x "$lw"
	h=$(( (wh - rows + 1) / rows ))
	for (( r = 0; r < rows - 1; r++ )); do
		t resize-pane -t "${agents[$((r * cols))]}" -y "$h"
	done
	for (( r = 0; r < rows; r++ )); do
		row=("${agents[@]:$((r * cols)):$cols}")
		w=$(( (ww - lw - 1 - ${#row[@]} + 1) / ${#row[@]} ))
		for (( j = 0; j < ${#row[@]} - 1; j++ )); do
			t resize-pane -t "${row[$j]}" -x "$w"
		done
	done
	return 0
}

# manager_name: the first agent in team/roster with the role manager
manager_name() {
	awk '$1 !~ /^#/ && $2 == "manager" { print $1; exit }' "$TEAM_HOME/roster"
}

# human_name: the first one in team/roster with the role human
human_name() {
	awk '$1 !~ /^#/ && $2 == "human" { print $1; exit }' "$TEAM_HOME/roster"
}
