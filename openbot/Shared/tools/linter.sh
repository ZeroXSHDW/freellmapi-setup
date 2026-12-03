#!/bin/bash
# Tool: linter
# Description: Run linters for various languages

set -e

lang="$1"
path="${2:-.}"

case "$lang" in
    python|py)
        ruff check "$path" && ruff format --check "$path"
        ;;
    javascript|js|ts|typescript)
        npx eslint "$path" && npx prettier --check "$path"
        ;;
    go)
        golangci-lint run "$path"
        ;;
    rust|rs)
        cargo clippy -- -D warnings
        ;;
    *)
        echo "Usage: linter <python|javascript|go|rust> [path]"
        exit 1
        ;;
esac