#!/bin/bash
# Tool: git-tool
# Description: Safe git operations

set -e

cmd="$1"
shift
args="$*"

case "$cmd" in
    status|diff|log|branch|show|status)
        git "$cmd" $args
        ;;
    add|commit|push|pull|merge|rebase|checkout|switch)
        echo "❌ Write operations not allowed in this tool"
        exit 1
        ;;
    *)
        echo "Usage: git-tool <status|diff|log|branch|show>"
        exit 1
        ;;
esac