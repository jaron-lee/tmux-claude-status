#!/usr/bin/env bash

# Test script to verify status bar functionality

STATUS_DIR="$HOME/.cache/tmux-claude-status"
mkdir -p "$STATUS_DIR"

echo "Testing Claude status bar..."

# Test 1: No Claude sessions
echo "Test 1: No Claude sessions"
rm -f "$STATUS_DIR"/*.status
./scripts/status-line.sh

# Test 2: One local Claude working
echo -e "\nTest 2: One local Claude working"
echo "working" > "$STATUS_DIR/test-session_w0_p0.status"
./scripts/status-line.sh

# Test 3: Multiple Claudes (including SSH)
echo -e "\nTest 3: Multiple Claudes (2 working, 1 done)"
echo "working" > "$STATUS_DIR/test-session_w0_p0.status"
echo "working" > "$STATUS_DIR/reachgpu_w0_p0-remote.status"
echo "done" > "$STATUS_DIR/another-session_w0_p0.status"
./scripts/status-line.sh

# Test 4: All Claudes ready
echo -e "\nTest 4: All Claudes ready"
echo "done" > "$STATUS_DIR/test-session_w0_p0.status"
echo "done" > "$STATUS_DIR/reachgpu_w0_p0-remote.status"
echo "done" > "$STATUS_DIR/another-session_w0_p0.status"
./scripts/status-line.sh

# Test 5: Multiple panes in same session
echo -e "\nTest 5: Multiple panes in same session (3 panes with different statuses)"
rm -f "$STATUS_DIR"/*.status
echo "working" > "$STATUS_DIR/dev_w0_p0.status"
echo "done" > "$STATUS_DIR/dev_w0_p1.status"
echo "working" > "$STATUS_DIR/dev_w1_p0.status"
./scripts/status-line.sh

# Test 6: Verify old-format files are ignored (regression test)
echo -e "\nTest 6: Old-format files should be ignored"
rm -f "$STATUS_DIR"/*.status
echo "working" > "$STATUS_DIR/old-session.status"  # Old format - should be ignored
echo "done" > "$STATUS_DIR/new-session_w0_p0.status"  # New format - should be counted
result=$(./scripts/status-line.sh)
# Should show "All Claudes ready" (1 done only), NOT "1 working" or "2" anything
if [[ "$result" == *"All Claudes ready"* ]] && [[ "$result" != *"working"* ]]; then
    echo "PASS: Only pane-level format file was counted"
else
    echo "FAIL: Old format file was incorrectly counted"
fi
echo "$result"

# Test 7: Switcher output format verification
echo -e "\nTest 7: Switcher format with pane-level files"
rm -f "$STATUS_DIR"/*.status
echo "done" > "$STATUS_DIR/project-a_w0_p0.status"
echo "done" > "$STATUS_DIR/project-a_w1_p2.status"
echo "done" > "$STATUS_DIR/project-b_w0_p0.status"
echo "Switcher should show session:window:pane format..."
./scripts/hook-based-switcher.sh 2>/dev/null || echo "(switcher requires fzf for interactive mode)"

# Cleanup
echo -e "\nCleaning up test files..."
rm -f "$STATUS_DIR/test-session_w0_p0.status"
rm -f "$STATUS_DIR/another-session_w0_p0.status"
rm -f "$STATUS_DIR/reachgpu_w0_p0-remote.status"
rm -f "$STATUS_DIR/dev_w0_p0.status"
rm -f "$STATUS_DIR/dev_w0_p1.status"
rm -f "$STATUS_DIR/dev_w1_p0.status"
rm -f "$STATUS_DIR/old-session.status"
rm -f "$STATUS_DIR/new-session_w0_p0.status"
rm -f "$STATUS_DIR/project-a_w0_p0.status"
rm -f "$STATUS_DIR/project-a_w1_p2.status"
rm -f "$STATUS_DIR/project-b_w0_p0.status"