#!/bin/bash
# Tool: shell-exec
# Description: Execute shell commands safely

set -e

ARGS="$*"

# Safety checks
if [[ "$ARGS" == *"rm -rf"* ]] || [[ "$ARGS" == *"rm -rf"* ]]; then
    echo "❌ Dangerous command blocked: rm -rf"
    exit 1
fi

if [[ "$ARGS" == *"sudo"* ]]; then
    echo "❌ sudo not allowed"
    exit 1
fi

# Execute
eval "$ARGS"