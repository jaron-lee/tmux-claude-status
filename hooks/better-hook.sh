#!/usr/bin/env bash

# Claude Code hook for tmux status integration
# Updates tmux pane status files based on Claude's working state
# Status tracked at pane level: {session}_w{window}_p{pane}.status

STATUS_DIR="$HOME/.cache/tmux-claude-status"
mkdir -p "$STATUS_DIR"
mkdir -p "$STATUS_DIR/wait"

# Read JSON from stdin (required by Claude Code hooks)
JSON_INPUT=$(cat)

# Get tmux session, window, and pane if in tmux OR if we're in an SSH session
if [ -n "$TMUX" ] || [ -n "$SSH_CONNECTION" ] || [ -n "$SSH_TTY" ]; then
    # Try to get session/window/pane info via tmux command first
    TMUX_SESSION=$(tmux display-message -p '#{session_name}' 2>/dev/null)
    TMUX_WINDOW=$(tmux display-message -p '#{window_index}' 2>/dev/null)
    TMUX_PANE=$(tmux display-message -p '#{pane_index}' 2>/dev/null)

    # If that fails (e.g., when called from Claude hooks or over SSH)
    if [ -z "$TMUX_SESSION" ]; then
        # For SSH sessions, try to auto-detect session name from the SSH connection
        if [ -n "$SSH_CONNECTION" ] || [ -n "$SSH_TTY" ]; then
            # Use a simple heuristic: assume session name matches common SSH aliases
            # Check if we're on known servers and map to likely session names
            case $(hostname -s) in
                instance-*) TMUX_SESSION="reachgpu" ;;  # Your GPU server
                keen-schrodinger) TMUX_SESSION="sd1" ;;
                sam-l4-workstation-image) TMUX_SESSION="l4-workstation" ;;
                persistent-faraday) TMUX_SESSION="tig" ;;
                instance-20250620-122051) TMUX_SESSION="reachgpu" ;;
                *) TMUX_SESSION=$(hostname -s) ;;       # Default to hostname
            esac
            # For SSH, default to window 0, pane 0 if not detected
            [ -z "$TMUX_WINDOW" ] && TMUX_WINDOW="0"
            [ -z "$TMUX_PANE" ] && TMUX_PANE="0"
        else
            # TMUX format: /tmp/tmux-1000/default,3847,10
            # Extract session name from socket path
            SOCKET_PATH=$(echo "$TMUX" | cut -d',' -f1)
            TMUX_SESSION=$(basename "$SOCKET_PATH")
            # Default window/pane if not detected
            [ -z "$TMUX_WINDOW" ] && TMUX_WINDOW="0"
            [ -z "$TMUX_PANE" ] && TMUX_PANE="0"
        fi
    fi

    if [ -n "$TMUX_SESSION" ]; then
        HOOK_TYPE="$1"
        # Pane-level status file: {session}_w{window}_p{pane}.status
        PANE_ID="${TMUX_SESSION}_w${TMUX_WINDOW}_p${TMUX_PANE}"
        STATUS_FILE="$STATUS_DIR/${PANE_ID}.status"
        REMOTE_STATUS_FILE="$STATUS_DIR/${PANE_ID}-remote.status"
        WAIT_FILE="$STATUS_DIR/wait/${PANE_ID}.wait"
        
        case "$HOOK_TYPE" in
            "PreToolUse")
                # Claude is starting to work - cancel wait mode if active
                if [ -f "$WAIT_FILE" ]; then
                    rm -f "$WAIT_FILE"  # Remove wait timer
                fi
                echo "working" > "$STATUS_FILE"
                # Only write to remote status file if we're in an SSH session
                if [ -n "$SSH_CONNECTION" ] || [ -n "$SSH_TTY" ]; then
                    echo "working" > "$REMOTE_STATUS_FILE" 2>/dev/null
                fi
                ;;
            "Stop"|"SubagentStop")
                # Claude has finished responding
                echo "done" > "$STATUS_FILE"
                # Only write to remote status file if we're in an SSH session
                if [ -n "$SSH_CONNECTION" ] || [ -n "$SSH_TTY" ]; then
                    echo "done" > "$REMOTE_STATUS_FILE" 2>/dev/null
                fi
                
                # Play notification sound when Claude finishes
                notification_sound="/usr/share/sounds/freedesktop/stereo/complete.oga"
                if command -v paplay >/dev/null 2>&1 && [ -f "$notification_sound" ]; then
                    paplay "$notification_sound" 2>/dev/null &
                elif command -v afplay >/dev/null 2>&1; then
                    afplay /System/Library/Sounds/Glass.aiff 2>/dev/null &
                elif command -v beep >/dev/null 2>&1; then
                    beep 2>/dev/null &
                else
                    echo -ne '\a'
                fi
                ;;
            "Notification")
                # Claude is waiting for user input
                echo "done" > "$STATUS_FILE"
                # Only write to remote status file if we're in an SSH session
                if [ -n "$SSH_CONNECTION" ] || [ -n "$SSH_TTY" ]; then
                    echo "done" > "$REMOTE_STATUS_FILE" 2>/dev/null
                fi
                ;;
        esac
    fi
fi

# Always exit successfully
exit 0