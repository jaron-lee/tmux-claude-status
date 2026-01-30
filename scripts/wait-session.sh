#!/usr/bin/env bash

# Put current pane in wait mode with a timer
# Now works at pane level instead of session level

STATUS_DIR="$HOME/.cache/tmux-claude-status"
WAIT_DIR="$STATUS_DIR/wait"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Get current pane info
current_session=$(tmux display-message -p "#{session_name}")
current_window=$(tmux display-message -p "#{window_index}")
current_pane=$(tmux display-message -p "#{pane_index}")
current_pane_target="${current_session}:${current_window}:${current_pane}"
pane_id="${current_session}_w${current_window}_p${current_pane}"

# Check if pane has Claude running
has_claude_in_pane() {
    local pane_pid=$(tmux display-message -p "#{pane_pid}")
    if pgrep -P "$pane_pid" -f "claude" >/dev/null 2>&1; then
        return 0
    fi
    return 1
}

# Check if pane is running SSH
is_ssh_pane() {
    local pane_cmd=$(tmux display-message -p "#{pane_current_command}")
    [ "$pane_cmd" = "ssh" ]
}

# Check if pane has Claude or is SSH pane
if ! has_claude_in_pane && ! is_ssh_pane; then
    # Also check if pane has a status file (might be from a finished Claude)
    if [ ! -f "$STATUS_DIR/${pane_id}.status" ] && [ ! -f "$STATUS_DIR/${pane_id}-remote.status" ]; then
        tmux display-message "Pane $current_pane_target has no Claude running"
        exit 1
    fi
fi

# Prompt for wait time using command-prompt
# This will call our handler script with the pane target and wait time
tmux command-prompt -p "Wait time in minutes:" "run-shell '$SCRIPT_DIR/wait-session-handler.sh \"$current_pane_target\" %1'"
