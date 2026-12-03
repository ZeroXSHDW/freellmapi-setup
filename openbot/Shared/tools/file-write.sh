#!/bin/bash
# Tool: file-write
# Description: Write content to file

set -e

# Read from stdin if no args, otherwise first arg is path, rest is content
if [[ $# -eq 0 ]]; then
    # Read from stdin
    content=$(cat)
    echo "Usage: file-write <path> [content]"
    echo "Or pipe content: echo 'content' | file-write <path>"
    exit 1
fi

path="$1"
content="${*:2}"

# If no content provided as args, read from stdin
if [[ -z "$content" ]]; then
    content=$(cat)
fi

# Safety checks
if [[ "$path" == *".."* ]]; then
    echo "❌ Path traversal blocked"
    exit 1
fi

# Create directory if needed
mkdir -p "$(dirname "$path")"

echo "$content" > "$path"
echo "✅ Written to $path"