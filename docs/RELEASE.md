# Private dev -> stable -> public release flow

This repository (`freellmapi-private`) is the private source of truth. It runs
three branches:

- `dev` — development branch. Contains local secrets (`config/.env`,
  `backups/.env.*`, hardcoded API keys) needed to run the system locally. This
  is where you build and test.
- `stable` — secret-free release baseline. Built from `dev` only after the dev
  build passes lint + tests. Uses env-based secrets (`${FREELLMAPI_API_KEY}`)
  and `config/.env.example` only. No `.env` is tracked.
- `main` — not used for releases (kept for compatibility).

## Releasing a new version

From the private repo, on the `dev` branch:

```bash
# 1. Make sure you are on dev with a clean tree
git checkout dev
git status --short   # must be clean

# 2. Build + test, then promote to stable (bumps version + tags)
./scripts/promote-to-stable.sh patch   # or minor / major

# 3. Publish the secret-free tree to the public repo
./scripts/publish-to-public.sh
```

### What `promote-to-stable.sh` does
- Runs `ruff check` (lint) and `pytest` (tests). Aborts if either fails.
- Computes the next version from `pyproject.toml` (`patch` by default).
- Exports `dev`, strips secrets (`config/.env`, `backups/.env.*`, `.env`),
  replaces the hardcoded API key with `${FREELLMAPI_API_KEY}`, bumps the
  version.
- Replaces the `stable` tree with the sanitized tree, commits, and tags
  `v<version>`.
- Returns you to `dev`.

### What `publish-to-public.sh` does
- Runs from `stable`.
- Exports the secret-free `stable` tree into the public repo
  (`freellmapi-setup`, default sibling path `../freellmapi-github`).
- Replaces the public tree, verifies no hardcoded key / `.env` remains,
  commits, and pushes to `origin/main`.
- Does not push private history — the public repo never sees secrets.

## Environment variables

Local dev requires `config/.env` (private only, gitignored). Copy
`config/.env.example` to `config/.env` and fill in values:

```
ENCRYPTION_KEY=<32-byte hex>
PORT=3001
HOST_BIND=127.0.0.1
FREELLMAPI_API_KEY=<strong bearer token>
```

Scripts that call the gateway read `FREELLMAPI_API_KEY` at runtime; never
commit the real value.
