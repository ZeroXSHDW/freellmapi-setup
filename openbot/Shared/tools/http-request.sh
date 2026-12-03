#!/bin/bash
# Tool: http-request
# Description: Make HTTP requests

set -e

method="${1:-GET}"
url="$2"
data="$3"

if [[ -z "$url" ]]; then
    echo "Usage: http-request <method> <url> [data]"
    exit 1
fi

if [[ -n "$data" ]]; then
    curl -s -X "$method" -H "Content-Type: application/json" -d "$data" "$url"
else
    curl -s -X "$method" "$url"
fi