#!/usr/bin/env bash

# Handler for wait pane - called with wait time as argument
# Now works at pane level instead of session level

STATUS_DIR="$HOME/.cache/tmux-claude-status"
WAIT_DIR="$STATUS_DIR/wait"
mkdir -p "$WAIT_DIR"

# Get current pane info - these are passed as arguments or detected
if [ -n "$1" ] && [ -n "$2" ]; then
    # Called with pane target and wait minutes
    current_pane_target="$1"
    wait_minutes="$2"
else
    # Detect current pane
    current_session=$(tmux display-message -p "#{session_name}")
    current_window=$(tmux display-message -p "#{window_index}")
    current_pane=$(tmux display-message -p "#{pane_index}")
    current_pane_target="${current_session}:${current_window}:${current_pane}"
    wait_minutes="$1"
fi

# Parse pane target to get pane_id for status file
# Target format: session:window:pane
session=$(echo "$current_pane_target" | cut -d: -f1)
window=$(echo "$current_pane_target" | cut -d: -f2)
pane=$(echo "$current_pane_target" | cut -d: -f3)
pane_id="${session}_w${window}_p${pane}"

# Validate input
if ! [[ "$wait_minutes" =~ ^[0-9]+$ ]] || [ "$wait_minutes" -eq 0 ]; then
    tmux display-message "Invalid wait time: $wait_minutes"
    exit 1
fi

# Calculate expiry time
expiry_time=$(($(date +%s) + (wait_minutes * 60)))

# Create wait file with expiry time FIRST (before changing status)
echo "$expiry_time" > "$WAIT_DIR/$pane_id.wait"

# Small delay to ensure wait file is written
sync

# Set pane status to wait
# Check if it's an SSH pane by looking for remote status file
if [ -f "$STATUS_DIR/${pane_id}-remote.status" ]; then
    echo "wait" > "$STATUS_DIR/${pane_id}-remote.status"
else
    echo "wait" > "$STATUS_DIR/${pane_id}.status"
fi

tmux display-message "Pane $current_pane_target will wait for $wait_minutes minutes"

# Switch to next done pane or show completion message
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NEXT_DONE_SCRIPT="$SCRIPT_DIR/next-done-project.sh"

if [ -f "$NEXT_DONE_SCRIPT" ]; then
    # Try to switch to next done pane (excluding current pane)
    if ! bash "$NEXT_DONE_SCRIPT" "$current_pane_target" 2>/dev/null; then
        # No done panes available
        tmux display-message "✓ All done! No more panes to work on."
    fi
else
    tmux display-message "Wait mode activated"
fi
