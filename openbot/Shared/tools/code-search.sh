#!/bin/bash
# Tool: code-search
# Description: Search code with ripgrep

set -e

pattern="$1"
path="${2:-.}"

if [[ -z "$pattern" ]]; then
    echo "Usage: code-search <pattern> [path]"
    exit 1
fi

rg --line-number --color=never "$pattern" "$path"