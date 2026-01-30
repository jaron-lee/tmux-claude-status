#!/usr/bin/env bash

# Status line script for tmux status bar
# Shows Claude status across all panes (pane-level tracking)

STATUS_DIR="$HOME/.cache/tmux-claude-status"
NOTIFICATION_SOUND="/usr/share/sounds/freedesktop/stereo/complete.oga"
LAST_STATUS_FILE="$STATUS_DIR/.last-status-summary"

# Validate pane-level filename format: session_wN_pN
is_valid_pane_format() {
    local filename="$1"
    [[ "$filename" =~ ^(.+)_w([0-9]+)_p([0-9]+)$ ]]
}

# Count Claude panes by status
count_claude_status() {
    local working=0
    local done=0
    local total_claude=0

    # Check all status files (pane-level: session_wN_pN.status)
    for status_file in "$STATUS_DIR"/*.status; do
        [ ! -f "$status_file" ] && continue

        # Extract pane_id from filename
        local pane_id=$(basename "$status_file" .status)

        # Skip remote files in this loop (will be handled separately)
        if [[ "$pane_id" == *"-remote" ]]; then
            continue
        fi

        # Validate pane-level format (skip old session-level files)
        if ! is_valid_pane_format "$pane_id"; then
            continue
        fi

        # Read status
        local status=$(cat "$status_file" 2>/dev/null)
        if [ -n "$status" ]; then
            ((total_claude++))
            case "$status" in
                "working") ((working++)) ;;
                "done") ((done++)) ;;
                "wait") ((working++)) ;;  # Treat wait as working for status line
            esac
        fi
    done

    # Also count remote status files
    for remote_file in "$STATUS_DIR"/*-remote.status; do
        [ ! -f "$remote_file" ] && continue

        # Extract pane_id (strip -remote suffix) and validate format
        local remote_pane_id=$(basename "$remote_file" -remote.status)
        if ! is_valid_pane_format "$remote_pane_id"; then
            continue
        fi

        local status=$(cat "$remote_file" 2>/dev/null)
        if [ -n "$status" ]; then
            ((total_claude++))
            case "$status" in
                "working") ((working++)) ;;
                "done") ((done++)) ;;
                "wait") ((working++)) ;;
            esac
        fi
    done

    echo "$working:$done:$total_claude"
}

# Play notification sound
play_notification() {
    if command -v paplay >/dev/null 2>&1 && [ -f "$NOTIFICATION_SOUND" ]; then
        paplay "$NOTIFICATION_SOUND" 2>/dev/null &
    elif command -v afplay >/dev/null 2>&1; then
        # macOS fallback
        afplay /System/Library/Sounds/Glass.aiff 2>/dev/null &
    elif command -v beep >/dev/null 2>&1; then
        # Terminal beep fallback
        beep 2>/dev/null &
    else
        # Last resort: terminal bell
        echo -ne '\a'
    fi
}

# Get current status
IFS=':' read -r working done total_claude <<< "$(count_claude_status)"

# Load previous status
prev_working=0
if [ -f "$LAST_STATUS_FILE" ]; then
    prev_working=$(cat "$LAST_STATUS_FILE" 2>/dev/null || echo "0")
fi

# Save current working count
echo "$working" > "$LAST_STATUS_FILE"

# Check if any Claude just finished (working count decreased)
if [ "$prev_working" -gt "$working" ] && [ "$prev_working" -gt 0 ]; then
    play_notification
fi

# Generate status line output
if [ "$total_claude" -eq 0 ]; then
    # No Claude panes
    echo ""
elif [ "$working" -eq 0 ] && [ "$done" -gt 0 ]; then
    # All Claudes are done
    echo "#[fg=green,bold]✓ All Claudes ready#[default]"
elif [ "$working" -gt 0 ] && [ "$done" -gt 0 ]; then
    # Some working, some done
    echo "#[fg=yellow,bold]⚡ $working working#[default] #[fg=green]✓ $done done#[default]"
elif [ "$working" -gt 0 ]; then
    # All Claudes are working
    if [ "$working" -eq 1 ]; then
        echo "#[fg=yellow,bold]⚡ Claude is working#[default]"
    else
        echo "#[fg=yellow,bold]⚡ $working Claudes are working#[default]"
    fi
fi
