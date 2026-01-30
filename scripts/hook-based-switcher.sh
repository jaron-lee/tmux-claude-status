#!/usr/bin/env bash

# Hook-based pane switcher that reads status from files
# Shows all panes/windows running Claude, grouped by status

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATUS_DIR="$HOME/.cache/tmux-claude-status"

# Function to check if Claude is running in a specific pane
has_claude_in_pane() {
    local pane_pid="$1"
    # Use ps instead of pgrep -P as pgrep is unreliable on macOS for finding children
    if ps -e -o ppid,command | awk -v ppid="$pane_pid" '$1 == ppid' | grep -q "claude"; then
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

# Get all panes with Claude and their formatted output
get_panes_with_status() {
    local working_panes=()
    local done_panes=()
    local wait_panes=()
    local no_claude_panes=()

    # Collect all panes across all sessions
    while IFS=$'\t' read -r session_name window_index window_name pane_index pane_pid pane_cmd pane_current_path; do
        [ -z "$session_name" ] && continue

        local pane_id="${session_name}_w${window_index}_p${pane_index}"
        local display_name="${session_name}:${window_index}:${pane_index}"
        local formatted_line=""

        # Check if it's an SSH pane
        local ssh_indicator=""
        if is_ssh_pane "$pane_cmd"; then
            ssh_indicator="[🌐 ssh]"
        fi

        # Get the current directory basename for context
        local dir_name=$(basename "$pane_current_path" 2>/dev/null || echo "")

        # Check if Claude is present
        local claude_status=$(get_pane_status "$pane_id")
        local has_claude=false

        if has_claude_in_pane "$pane_pid"; then
            has_claude=true
        elif [ -n "$claude_status" ] && is_ssh_pane "$pane_cmd"; then
            # SSH pane with remote status
            has_claude=true
        else
            # Clean up stale status file if Claude is not running
            if [ -n "$claude_status" ] && ! is_ssh_pane "$pane_cmd"; then
                rm -f "$STATUS_DIR/${pane_id}.status" 2>/dev/null
            fi
        fi

        if [ "$has_claude" = true ]; then
            # Default to "done" if no status file exists
            [ -z "$claude_status" ] && claude_status="done"

            if [ "$claude_status" = "working" ]; then
                if [ -n "$ssh_indicator" ]; then
                    formatted_line=$(printf "%-25s %-15s %s [⚡ working]" "$display_name" "$dir_name" "$ssh_indicator")
                else
                    formatted_line=$(printf "%-25s %-15s [⚡ working]" "$display_name" "$dir_name")
                fi
                working_panes+=("$formatted_line")
            elif [ "$claude_status" = "wait" ]; then
                # Calculate remaining wait time
                local wait_file="$STATUS_DIR/wait/${pane_id}.wait"
                local wait_info=""
                if [ -f "$wait_file" ]; then
                    local expiry_time=$(cat "$wait_file" 2>/dev/null)
                    local current_time=$(date +%s)
                    local remaining=$(( expiry_time - current_time ))
                    if [ "$remaining" -gt 0 ]; then
                        local remaining_minutes=$(( remaining / 60 ))
                        wait_info="(${remaining_minutes}m)"
                    fi
                fi
                if [ -n "$ssh_indicator" ]; then
                    formatted_line=$(printf "%-25s %-15s %s [⏳ wait] %s" "$display_name" "$dir_name" "$ssh_indicator" "$wait_info")
                else
                    formatted_line=$(printf "%-25s %-15s [⏳ wait] %s" "$display_name" "$dir_name" "$wait_info")
                fi
                wait_panes+=("$formatted_line")
            else
                if [ -n "$ssh_indicator" ]; then
                    formatted_line=$(printf "%-25s %-15s %s [✓ done]" "$display_name" "$dir_name" "$ssh_indicator")
                else
                    formatted_line=$(printf "%-25s %-15s [✓ done]" "$display_name" "$dir_name")
                fi
                done_panes+=("$formatted_line")
            fi
        else
            if [ -n "$ssh_indicator" ]; then
                formatted_line=$(printf "%-25s %-15s %s [no claude]" "$display_name" "$dir_name" "$ssh_indicator")
            else
                formatted_line=$(printf "%-25s %-15s [no claude]" "$display_name" "$dir_name")
            fi
            no_claude_panes+=("$formatted_line")
        fi
    done < <(tmux list-panes -a -F "#{session_name}	#{window_index}	#{window_name}	#{pane_index}	#{pane_pid}	#{pane_current_command}	#{pane_current_path}" 2>/dev/null || echo "")

    # Output grouped panes with separators

    # Working panes
    if [ ${#working_panes[@]} -gt 0 ]; then
        echo -e "\033[1;33m━━━ ⚡ WORKING ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
        printf '%s\n' "${working_panes[@]}"
    fi

    # Done panes
    if [ ${#done_panes[@]} -gt 0 ]; then
        [ ${#working_panes[@]} -gt 0 ] && echo
        echo -e "\033[1;32m━━━ ✓ DONE ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
        printf '%s\n' "${done_panes[@]}"
    fi

    # Wait panes
    if [ ${#wait_panes[@]} -gt 0 ]; then
        [ ${#working_panes[@]} -gt 0 ] || [ ${#done_panes[@]} -gt 0 ] && echo
        echo -e "\033[1;36m━━━ ⏳ WAIT ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
        printf '%s\n' "${wait_panes[@]}"
    fi

    # No Claude panes
    if [ ${#no_claude_panes[@]} -gt 0 ]; then
        [ ${#working_panes[@]} -gt 0 ] || [ ${#done_panes[@]} -gt 0 ] || [ ${#wait_panes[@]} -gt 0 ] && echo
        echo -e "\033[1;90m━━━ NO CLAUDE ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m"
        printf '%s\n' "${no_claude_panes[@]}"
    fi
}

# Handle --no-fzf flag for daemon refresh
if [ "$1" = "--no-fzf" ]; then
    get_panes_with_status
    exit 0
fi

# Function to perform full reset
perform_full_reset() {
    # Stop daemons
    pkill -f "daemon-monitor.sh" 2>/dev/null
    pkill -f "smart-monitor.sh" 2>/dev/null

    # Clear only stale cache files, not active working status
    # Clear PID files
    find "$STATUS_DIR" -type f -name "*.pid" -delete 2>/dev/null

    # Clear wait files
    find "$STATUS_DIR/wait" -type f -name "*.wait" -delete 2>/dev/null

    # Clear temp files
    rm -f "$STATUS_DIR"/.*.status.tmp 2>/dev/null

    # Check each status file and only remove if Claude is not running in that pane
    for status_file in "$STATUS_DIR"/*.status; do
        [ ! -f "$status_file" ] && continue

        # Extract pane_id from filename (e.g., session_w0_p0.status -> session_w0_p0)
        pane_id=$(basename "$status_file" .status)

        # Skip remote status files
        if [[ "$pane_id" == *"-remote" ]]; then
            continue
        fi

        # Parse pane_id to get session, window, pane
        # Format: session_wN_pN
        if [[ "$pane_id" =~ ^(.+)_w([0-9]+)_p([0-9]+)$ ]]; then
            local session="${BASH_REMATCH[1]}"
            local window="${BASH_REMATCH[2]}"
            local pane="${BASH_REMATCH[3]}"

            # Get pane PID and check if Claude is running
            local pane_pid=$(tmux display-message -t "${session}:${window}.${pane}" -p '#{pane_pid}' 2>/dev/null)
            if [ -n "$pane_pid" ] && ! has_claude_in_pane "$pane_pid"; then
                # Claude is not running, safe to remove stale status
                rm -f "$status_file"
            fi
        else
            # Old format status file, remove it
            rm -f "$status_file"
        fi
    done

    # Restart smart-monitor daemon
    "$SCRIPT_DIR/../smart-monitor.sh" stop >/dev/null 2>&1
    "$SCRIPT_DIR/../smart-monitor.sh" start >/dev/null 2>&1

    # Restart daemon monitor
    "$SCRIPT_DIR/daemon-monitor.sh" >/dev/null 2>&1 &
}

# Handle --reset flag for full reset
if [ "$1" = "--reset" ]; then
    perform_full_reset
    get_panes_with_status
    exit 0
fi

# Main
panes=$(get_panes_with_status)

# Add the reminder at the bottom of the pane list
panes_with_reminder=$(echo -e "$(get_panes_with_status)\n\n\033[1;36m━━━ Hit Ctrl-R to clear caches and reset everything! ━━━━━━━━━━━━━━━━━━━━━━━━\033[0m")

# Use fzf with manual refresh (Ctrl-R)
selected=$(echo "$panes_with_reminder" | fzf \
    --ansi \
    --no-sort \
    --header="Panes grouped by Claude status (session:window:pane) | j/k: navigate | Enter: select | Esc: cancel | Ctrl-R: full reset" \
    --preview 'if echo {} | grep -q "━━━"; then echo "Category separator"; else target=$(echo {} | awk "{print \$1}"); session=$(echo "$target" | cut -d: -f1); window=$(echo "$target" | cut -d: -f2); pane=$(echo "$target" | cut -d: -f3); tmux capture-pane -pJ -t "${session}:${window}.${pane}" 2>/dev/null | cat -s || echo "No preview available"; fi' \
    --preview-window=right:40% \
    --prompt="Pane> " \
    --bind="j:down,k:up,ctrl-j:preview-down,ctrl-k:preview-up" \
    --bind="ctrl-r:reload(bash '$0' --reset)" \
    --layout=reverse \
    --info=inline)

# Switch to selected pane (skip separator lines)
if [ -n "$selected" ] && ! echo "$selected" | grep -q "━━━"; then
    target=$(echo "$selected" | awk '{print $1}')
    session=$(echo "$target" | cut -d: -f1)
    window=$(echo "$target" | cut -d: -f2)
    pane=$(echo "$target" | cut -d: -f3)
    # Switch to the specific pane
    tmux switch-client -t "${session}:${window}.${pane}"
fi
