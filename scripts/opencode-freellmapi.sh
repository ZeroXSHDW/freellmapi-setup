#!/bin/bash
# Opencode integration helper for freellmapi

set -e

CONFIG_DIR=~/freellmapi-system/opencode
OPENCODE_CONFIG=~/.config/opencode/opencode.json

usage() {
    cat <<EOF
Usage: $0 <command>

Commands:
  link        - Link freellmapi config to opencode
  unlink      - Remove freellmapi from opencode
  status      - Show current opencode config
  test        - Test freellmapi provider with opencode
  agent <name> - Run opencode with specific agent

Agents: fast, build, reasoning, coding, vision

Examples:
  $0 link
  $0 test
  $0 agent coding "Write a Python function"
EOF
}

link_config() {
    echo "Linking freellmapi config to opencode..."
    cp "$CONFIG_DIR/opencode.json" "$OPENCODE_CONFIG"
    echo "Done! Opencode now uses freellmapi provider."
}

unlink_config() {
    echo "Removing freellmapi from opencode config..."
    # This would require JSON manipulation - for now just backup
    cp "$OPENCODE_CONFIG" "$OPENCODE_CONFIG.backup.$(date +%s)"
    echo "Backed up config. Manual edit needed to remove freellmapi provider."
}

show_status() {
    echo "Current opencode config:"
    cat "$OPENCODE_CONFIG" | python3 -m json.tool | head -80
}

test_provider() {
    echo "Testing freellmapi provider with opencode..."
    opencode --provider freellmapi --model auto "Hello, this is a test message. Please respond briefly."
}

run_agent() {
    local agent=$1
    shift
    local prompt="$*"
    
    if [[ -z "$agent" ]]; then
        echo "Error: agent name required"
        usage
        exit 1
    fi
    
    if [[ -z "$prompt" ]]; then
        echo "Error: prompt required"
        usage
        exit 1
    fi
    
    echo "Running opencode with agent '$agent'..."
    opencode --provider freellmapi --model auto --agent "$agent" "$prompt"
}

case "${1:-}" in
    link) link_config ;;
    unlink) unlink_config ;;
    status) show_status ;;
    test) test_provider ;;
    agent) run_agent "$2" "${@:3}" ;;
    *) usage; exit 1 ;;
esac