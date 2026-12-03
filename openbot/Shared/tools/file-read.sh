#!/bin/bash
# Tool: file-read
# Description: Read file contents

set -e

ARGS="$*"

if [[ -z "$ARGS" ]]; then
    echo "Usage: file-read <path>"
    exit 1
fi

# Safety: prevent directory traversal
if [[ "$ARGS" == *".."* ]]; then
    echo "❌ Path traversal blocked"
    exit 1
fi

cat "$ARGS"