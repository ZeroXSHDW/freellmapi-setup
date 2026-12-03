#!/bin/bash
# sanitize-for-public.sh
#
# Removes env variables and secrets from a tree so it is safe to publish as the
# public repo. Operates on a directory (default: current working directory).
#
# Usage:
#   ./scripts/sanitize-for-public.sh [target_dir]
#
# What it does:
#   - deletes config/.env, config/.env.*.local, backups/.env.*, any .env file
#   - replaces the hardcoded gateway API key with ${FREELLMAPI_API_KEY}
#   - prints a summary of what was removed/changed
#
set -euo pipefail

TARGET="${1:-.}"
TARGET="$(cd "$TARGET" && pwd)"

REMOVED=0
CHANGED=0

echo "==> sanitizing: $TARGET"

# --- Delete env / secret files ---
while IFS= read -r -d '' f; do
    rm -f "$f"
    REMOVED=$((REMOVED + 1))
    echo "   removed: $f"
done < <(find "$TARGET" -name '.env' -type f -print0 2>/dev/null || true)

# config/.env and config/.env.*.local (kept in dev, stripped for public)
shopt -s nullglob
for f in "$TARGET"/config/.env "$TARGET"/config/.env.*.local; do
    [ -e "$f" ] || continue
    rm -f "$f"
    REMOVED=$((REMOVED + 1))
    echo "   removed: $f"
done

# backups/.env.*
for f in "$TARGET"/backups/.env.*; do
    [ -e "$f" ] || continue
    rm -f "$f"
    REMOVED=$((REMOVED + 1))
    echo "   removed: $f"
done
shopt -u nullglob

# --- Replace hardcoded API key with env var reference ---
KEY="${FREELLMAPI_API_KEY}"
REPL='${FREELLMAPI_API_KEY}'
while IFS= read -r f; do
    [ -n "$f" ] || continue
    sed -i '' "s/${KEY}/${REPL}/g" "$f"
    CHANGED=$((CHANGED + 1))
    echo "   desensitized: $f"
done < <(grep -rlF "$KEY" "$TARGET" 2>/dev/null || true)

echo "==> done: removed=$REMOVED desensitized=$CHANGED"
