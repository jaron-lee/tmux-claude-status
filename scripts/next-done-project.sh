#!/usr/bin/env bash

# Find and switch to the next 'done' pane (pane-level tracking)

STATUS_DIR="$HOME/.cache/tmux-claude-status"

# Function to check if Claude is in a pane
has_claude_in_pane() {
    local pane_pid="$1"
    if pgrep -P "$pane_pid" -f "claude" >/dev/null 2>&1; then
        return 0
    fi
    return 1
}

# Function to check if pane is running SSH
is_ssh_pane() {
    local pane_cmd="$1"
    [ "$pane_cmd" = "ssh" ]
}

# Function to get Claude status for a pane
get_pane_status() {
    local pane_id="$1"  # Format: session_wN_pN

    # Check for remote status file first (for SSH panes)
    local remote_status="$STATUS_DIR/${pane_id}-remote.status"
    if [ -f "$remote_status" ]; then
        cat "$remote_status" 2>/dev/null
        return
    fi

    # Check local status files
    local status_file="$STATUS_DIR/${pane_id}.status"
    if [ -f "$status_file" ]; then
        cat "$status_file" 2>/dev/null || echo ""
    else
        echo ""
    fi
}

# Get current pane target
current_session=$(tmux display-message -p "#{session_name}")
current_window=$(tmux display-message -p "#{window_index}")
current_pane=$(tmux display-message -p "#{pane_index}")
current_target="${current_session}:${current_window}:${current_pane}"

# Check if we're being called with a pane to exclude (from wait-session-handler.sh)
# Exclude can be in format: session:window:pane or session_wN_pN
exclude_pane="$1"

# Collect all done panes with their completion times
done_panes_with_times=()
while IFS=$'\t' read -r session_name window_index pane_index pane_pid pane_cmd; do
    [ -z "$session_name" ] && continue

    local pane_id="${session_name}_w${window_index}_p${pane_index}"
    local display_target="${session_name}:${window_index}:${pane_index}"

    # Check if this pane should be excluded
    if [ "$display_target" = "$exclude_pane" ] || [ "$pane_id" = "$exclude_pane" ]; then
        continue
    fi

    # Check if Claude is present
    local claude_status=$(get_pane_status "$pane_id")
    local has_claude=false

    if has_claude_in_pane "$pane_pid"; then
        has_claude=true
    elif [ -n "$claude_status" ] && is_ssh_pane "$pane_cmd"; then
        # SSH pane with remote status
        has_claude=true
    fi

    if [ "$has_claude" = true ]; then
        [ -z "$claude_status" ] && claude_status="done"

        if [ "$claude_status" = "done" ]; then
            # Get completion time from status file modification time
            local status_file=""
            if is_ssh_pane "$pane_cmd"; then
                status_file="$STATUS_DIR/${pane_id}-remote.status"
            else
                status_file="$STATUS_DIR/${pane_id}.status"
            fi

            local completion_time=0
            if [ -f "$status_file" ]; then
                # macOS uses -f %m, Linux uses -c %Y
                if [[ "$(uname)" == "Darwin" ]]; then
                    completion_time=$(stat -f %m "$status_file" 2>/dev/null || echo 0)
                else
                    completion_time=$(stat -c %Y "$status_file" 2>/dev/null || echo 0)
                fi
            fi

            done_panes_with_times+=("$completion_time:$display_target")
        fi
    fi
done < <(tmux list-panes -a -F "#{session_name}	#{window_index}	#{pane_index}	#{pane_pid}	#{pane_current_command}" 2>/dev/null || echo "")

# Sort by completion time (most recent first) and extract pane targets
IFS=$'\n' sorted_panes=($(printf '%s\n' "${done_panes_with_times[@]}" | sort -t: -k1,1nr | cut -d: -f2-))
done_panes=("${sorted_panes[@]}")

# If no done panes, exit
if [ ${#done_panes[@]} -eq 0 ]; then
    tmux display-message "No done panes found"
    exit 0
fi

# Find current pane index in done panes
current_index=-1
for i in "${!done_panes[@]}"; do
    if [ "${done_panes[$i]}" = "$current_target" ]; then
        current_index=$i
        break
    fi
done

# Calculate next index
if [ $current_index -eq -1 ]; then
    # Current pane not in done list, switch to most recent done pane
    next_pane="${done_panes[0]}"
else
    # Switch to next done pane (wrap around to most recent after last)
    next_index=$(( (current_index + 1) % ${#done_panes[@]} ))
    next_pane="${done_panes[$next_index]}"
fi

# Parse and switch to the next done pane
session=$(echo "$next_pane" | cut -d: -f1)
window=$(echo "$next_pane" | cut -d: -f2)
pane=$(echo "$next_pane" | cut -d: -f3)

tmux switch-client -t "${session}:${window}.${pane}"
tmux display-message "Switched to next done pane: ${next_pane}"
