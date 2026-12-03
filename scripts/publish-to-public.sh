#!/bin/bash
# publish-to-public.sh
#
# Publishes the private `stable` tree to the public GitHub repo
# (freellmapi-setup) as a secret-free commit on its `main` branch.
#
# This intentionally does NOT merge branches or push private history. It takes
# only the sanitized working tree of `stable` (no .env, no hardcoded keys) and
# commits it into the public repo, so the public repo never contains secrets
# even in its history.
#
# Usage:
#   ./scripts/publish-to-public.sh [public_repo_path]
#
# Default public_repo_path: ../freellmapi-github (sibling of this private repo)
#
set -euo pipefail

PRIVATE_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PUBLIC_ROOT="${1:-$(cd "$PRIVATE_ROOT/.." && pwd)/freellmapi-github}"

echo "==> publish-to-public"
echo "   private (stable): $PRIVATE_ROOT"
echo "   public:           $PUBLIC_ROOT"

# --- Guard: must be on stable ---
if [ "$(git -C "$PRIVATE_ROOT" rev-parse --abbrev-ref HEAD)" != "stable" ]; then
    echo "ERROR: must run from the stable branch" >&2
    exit 1
fi

if [ ! -d "$PUBLIC_ROOT/.git" ]; then
    echo "ERROR: public repo not found at $PUBLIC_ROOT" >&2
    exit 1
fi

# --- Ensure public repo working tree is clean ---
if ! git -C "$PUBLIC_ROOT" diff --quiet || ! git -C "$PUBLIC_ROOT" diff --cached --quiet; then
    echo "ERROR: public repo working tree is dirty. Commit or stash first." >&2
    git -C "$PUBLIC_ROOT" status --short
    exit 1
fi

# --- Export the secret-free stable tree ---
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
git -C "$PRIVATE_ROOT" archive stable | tar -x -C "$TMP"

# --- Replace public tree with the sanitized stable tree ---
git -C "$PUBLIC_ROOT" rm -r --cached --ignore-unmatch . >/dev/null 2>&1 || true
git -C "$PUBLIC_ROOT" ls-files -z | xargs -0 rm -f 2>/dev/null || true
cp -a "$TMP"/. "$PUBLIC_ROOT"/
git -C "$PUBLIC_ROOT" add -A

# Safety: refuse to commit if any secret-looking content remains.
if grep -rlF "${FREELLMAPI_API_KEY}" "$PUBLIC_ROOT" 2>/dev/null | grep -q .; then
    echo "ERROR: hardcoded API key still present in public tree — aborting" >&2
    exit 1
fi
if [ -f "$PUBLIC_ROOT/config/.env" ]; then
    echo "ERROR: config/.env still present in public tree — aborting" >&2
    exit 1
fi

NEXT_VERSION="$(grep -m1 '^version' "$PUBLIC_ROOT/pyproject.toml" | sed -E 's/version *= *"([^"]+)"/\1/')"

git -C "$PUBLIC_ROOT" commit -q -m "public: release $NEXT_VERSION (secret-free)

- published from private stable
- all env variables / secrets removed
- no hardcoded API keys" || echo "WARN: no changes to commit"

git -C "$PUBLIC_ROOT" push origin main

echo "==> public repo updated and pushed to origin/main"
