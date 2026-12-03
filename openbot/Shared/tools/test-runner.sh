#!/bin/bash
# Tool: test-runner
# Description: Run tests for various languages

set -e

lang="$1"
path="${2:-.}"

case "$lang" in
    python|py)
        python -m pytest "$path" -v
        ;;
    javascript|js|node)
        npm test --prefix "$path"
        ;;
    go)
        go test ./... -v
        ;;
    rust|rs)
        cargo test --verbose
        ;;
    java)
        ./mvnw test
        ;;
    *)
        echo "Usage: test-runner <python|javascript|go|rust|java> [path]"
        exit 1
        ;;
esac