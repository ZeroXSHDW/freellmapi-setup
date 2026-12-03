#!/bin/bash
# Tool: json-query
# Description: Query JSON with jq

set -e

query="$1"
file="$2"

if [[ -z "$query" ]] || [[ -z "$file" ]]; then
    echo "Usage: json-query <jq-query> <file>"
    exit 1
fi

jq "$query" "$file"