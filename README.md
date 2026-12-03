# FreeLLMAPI System Folder

This is the organized system folder for the FreeLLMAPI gateway, providing unified access to all components.

## Quick Access

```bash
# System status
~/freellmapi-system/scripts/status.sh

# Start all services
~/freellmapi-system/scripts/start-all.sh

# Stop all services
~/freellmapi-system/scripts/stop-all.sh

# Restart all services
~/freellmapi-system/scripts/restart-all.sh

# Opencode integration
~/freellmapi-system/scripts/opencode-freellmapi.sh link
~/freellmapi-system/scripts/opencode-freellmapi.sh test
~/freellmapi-system/scripts/opencode-freellmapi.sh agent coding "Write a function"

# OpenBot integration
~/freellmapi-system/scripts/openbot-freellmapi.sh init
~/freellmapi-system/scripts/openbot-freellmapi.sh agent researcher "Analyze this"
```

## Directory Structure

```
freellmapi-system/
├── MANIFEST.md              # Complete system documentation
├── bin/                     # 96 CLI tools (freellmapi-*)
├── config/                  # All configuration files
│   ├── docker-compose.yml
│   ├── .env
│   ├── routing-prefs.json
│   ├── advanced-routing.json
│   ├── cost-config.json
│   ├── prometheus.yml
│   ├── grafana-dashboard.json
│   └── grafana-datasources.yml
├── launch-agents/           # 5 macOS launchd services
│   ├── com.freellmapi.plist
│   ├── com.freellmapi.alert.plist
│   ├── com.freellmapi.health.plist
│   ├── com.freellmapi.metrics.plist
│   └── com.freellmapi.warm.plist
├── opencode/                # Opencode configuration
│   └── opencode.json        # 37 models, 5 agents, 6 MCP servers
├── openbot/                 # OpenBot integration
│   ├── Agents/
│   ├── Downloads/
│   └── Shared/              # Shared context, prompts, outputs
├── docs/                    # Dashboard HTML files
│   ├── dashboard.html
│   ├── admin-dashboard.html
│   ├── interactive-dashboard.html
│   └── metrics-dashboard.html
├── scripts/                 # Utility scripts
│   ├── start-all.sh
│   ├── stop-all.sh
│   ├── restart-all.sh
│   ├── status.sh
│   ├── opencode-freellmapi.sh
│   └── openbot-freellmapi.sh
├── data/                    # Symlink to ~/.freellmapi (databases)
├── logs/                    # Symlink to ~/freellmapi/logs
└── backups/                 # Symlink to ~/freellmapi/backups
```

## Service Endpoints

| Service | URL | Auth |
|---------|-----|------|
| Gateway API | http://127.0.0.1:3001/v1 | Bearer token |
| Gateway Models | http://127.0.0.1:3001/v1/models | Bearer token |
| Metrics | http://127.0.0.1:9090/metrics | None |
| Metrics Dashboard | http://127.0.0.1:9090/dashboard | None |
| Health | http://127.0.0.1:8080/health | None |
| Interactive Dashboard | http://127.0.0.1:8081/interactive-dashboard.html | None |
| GraphQL Playground | http://127.0.0.1:4000 | None |

## API Authentication

The gateway authenticates requests with a bearer token. Set the token as an
environment variable before starting the system (never commit it to this repo):

```bash
export FREELLMAPI_API_KEY="your-secret-token-here"
```

Generate a strong token:

```bash
openssl rand -hex 32
```

Then pass it to the gateway via `config/.env` (see `config/.env.example`) or export
it in your shell. Scripts that call the gateway read `FREELLMAPI_API_KEY` at runtime.

## Opencode Usage

```bash
# With freellmapi provider
opencode --provider freellmapi --model auto "your prompt"

# With specific agent
opencode --provider freellmapi --model auto --agent coding "Write a Python function"
opencode --provider freellmapi --model auto --agent reasoning "Solve this problem"
opencode --provider freellmapi --model auto --agent vision "Analyze this image"
```

## CLI Tools (96 total)

Run `freellmapi-<TAB>` for completion. Key tools:

| Category | Tools |
|----------|-------|
| Core | status, verify, doctor, test, backup, restore |
| Monitoring | metrics, perf, daily-report, analytics, alert, alert-rules |
| Cost | cost, cost-budget, cost-optimizer, cost-forecast, chargeback |
| Reliability | circuit-breaker, anomaly-detect, sla, resilience-test, disaster-recovery |
| Models | benchmark, compare, capability-matrix, model-discovery, warm |
| Security | security, key-monitor, key-rotate, config-drift, policy, guardrails |
| MLOps | experiment, eval, serve, optimize, data, model-pipeline, model-registry, modelcard, federated, finetune, rag, agent |

## OpenBot Integration

OpenBot agents can access freellmapi via:

1. **Direct API**: `http://127.0.0.1:3001/v1` with Bearer token
2. **Opencode CLI**: Using the freellmapi provider
3. **Shared Context**: Files in `~/freellmapi-system/openbot/Shared/`

### Agent Model Mapping

| OpenBot Agent | freellmapi Model |
|---------------|------------------|
| researcher/analyst | glm-5.3 |
| coder/developer | qwen3-coder-30-a3b-instruct |
| reasoner | nemotron-3.5-lightning |
| visionary | gemini-2.5-flash |
| general | auto |

## Verification

```bash
# Full system verification
freellmapi-verify

# Run all 96 tests
freellmapi-test

# Check status
~/freellmapi-system/scripts/status.sh
```

## Backup & Recovery

```bash
# Manual backup
freellmapi-backup

# List backups
ls ~/freellmapi/backups/

# Restore
freellmapi-restore ~/freellmapi/backups/freeapi.db.20261202-163614.gz
```

## Logs

- Gateway: `~/freellmapi/freellmapi.log`
- Errors: `~/freellmapi/freellmapi-error.log`
- Alerts: `~/freellmapi/alert.log`
- Warmup: `~/freellmapi/warm.log`
- Metrics: `~/freellmapi/metrics.log`

## Troubleshooting

1. **Gateway not responding**: Check Docker `docker ps | grep freellmapi`
2. **Models not loading**: Verify API keys at `http://127.0.0.1:3001/keys`
3. **Opencode not working**: Run `freellmapi-verify` and check provider config
4. **Services not starting**: Check launchctl `launchctl list | grep freellmapi`

## Version

- System: FreeLLMAPI Gateway + Opencode + OpenBot
- CLI Tools: 96
- Launch Agents: 5
- Models: 338 (287 available, 125 with tools)
- Provider Keys: 71 (54 healthy, 7 invalid, 10 unknown)
## What this project does

FreeLLMAPI is a local-first AI gateway and orchestration system that unifies access to dozens of free and open LLM providers behind a single OpenAI-compatible endpoint (`http://127.0.0.1:3001/v1`). It routes, scores, caches, and load-balances requests across providers, with budgeting, quotas, guardrails, and observability.

It ships 90+ `freellmapi-*` CLI tools (routing, analytics, cost tracking, circuit breakers, model discovery, RAG, semantic cache, tenants, webhooks, etc.), an MCP server for tool-use, and ready-made integrations for OpenCode and OpenBot agent frameworks with shared agent registries, workflows, and dashboards.

## Setup

1. Copy this folder to `~/freellmapi-system`.
2. Fill in `config/.env` (see `config/.env.example`).
3. Run `scripts/start-all.sh`.
4. Link OpenCode/OpenBot via `scripts/opencode-freellmapi.sh` / `scripts/openbot-freellmapi.sh`.

## Architecture

```mermaid
flowchart LR
  Client[OpenCode / OpenBot / CLI] --> Gateway[FreeLLMAPI Gateway :3001]
  Gateway --> Router[Model Router & Scorer]
  Router --> Providers[(Free LLM Providers)]
  Gateway --> Cache[Semantic Cache]
  Gateway --> Obs[Metrics & Cost Tracking]
```

## Features

- Single OpenAI-compatible endpoint for 30+ free/open LLM providers
- Intelligent model routing, scoring, and load balancing
- Semantic caching and request deduplication
- Cost tracking, quotas, budgets, and chargeback
- Circuit breakers, smart retries, and resilience tests
- Multi-tenant support and feature flags
- Guardrails, policy enforcement, and audit logging
- RAG, prompt workbench, and model benchmarking
- Observability: Prometheus, Grafana dashboards, metrics server
- Ready-made OpenCode and OpenBot agent integrations

## CLI Tools

90+ `freellmapi-*` commands under `bin/`, including:
`freellmapi`, `freellmapi-router`, `freellmapi-model-select`, `freellmapi-cost`, `freellmapi-analytics`, `freellmapi-metrics`, `freellmapi-guardrails`, `freellmapi-tenant`, `freellmapi-rag`, `freellmapi-semantic-cache`, `freellmapi-circuit-breaker`, `freellmapi-load-test`, `freellmapi-doctor`.

## Repository Layout

- `bin/` — CLI tools
- `config/` — environment, routing, docker-compose, observability
- `scripts/` — service lifecycle and integration scripts
- `openbot/` — OpenBot agents, workflows, MCP servers
- `opencode/` — OpenCode configuration
- `api/` — REST API service
- `mcp/` — MCP integration
- `docs/` — documentation

## License

MIT
