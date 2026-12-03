#!/bin/bash
# Tool: file-list
# Description: List files in directory

set -e

ARGS="${*:-.}"

# Safety checks
if [[ "$ARGS" == *".."* ]]; then
    echo "❌ Path traversal blocked"
    exit 1
fi

ls -la "$ARGS"