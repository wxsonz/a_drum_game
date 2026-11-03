# team/bin/lib.sh: shared by the team scripts. See TEAM.md.
# shellcheck shell=bash
set -eu

TEAM_HOME=$(cd "${TEAM_HOME:-$(dirname "${BASH_SOURCE[0]}")/..}" && pwd)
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

# state_of <name>: waiting (no card yet), running (working on a card),
# done (sent its report)
state_of() { cat "$TEAM_HOME/run/$1.state" 2>/dev/null || echo none; }

# pane_idle <pane>: true when the screen didn't change for 2 seconds
pane_idle() {
	local a b
	a=$(t capture-pane -p -t "$1" | md5sum)
	sleep 2
	b=$(t capture-pane -p -t "$1" | md5sum)
	[ "$a" = "$b" ]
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
envs() {
	local e="TEAM_HOME='$TEAM_HOME' TEAM_SESSION='$SESSION' TEAM_AGENT='$1'"
	if [ -n "${TEAM_TMUX_SOCKET:-}" ]; then
		e="$e TEAM_TMUX_SOCKET='$TEAM_TMUX_SOCKET'"
	fi
	if [ -n "${TEAM_NOTIFY:-}" ]; then
		e="$e TEAM_NOTIFY='$TEAM_NOTIFY'"
	fi
	echo "$e"
}

# pane_alive <pane>: true if that tmux pane still exists
pane_alive() {
	[ -n "$1" ] && t display-message -p -t "$1" '#{pane_id}' >/dev/null 2>&1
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
