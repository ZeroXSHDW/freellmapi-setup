# FreeLLMAPI System Manifest

## Overview
Unified AI gateway system with freellmapi gateway, opencode integration, and openbot coordination.

## Directory Structure
```
~/freellmapi-system/
├── bin/                    # 96 CLI tools (freellmapi-*)
├── config/                 # Configuration files
│   ├── docker-compose.yml
│   ├── .env
│   ├── routing-prefs.json
│   ├── advanced-routing.json
│   ├── cost-config.json
│   ├── prometheus.yml
│   └── grafana-*.json
├── launch-agents/          # macOS launchd plists (5 services)
├── opencode/               # Opencode configuration
│   └── opencode.json
├── openbot/                # OpenBot integration
│   ├── Agents/
│   ├── Downloads/
│   └── Shared/
├── logs/                   # Runtime logs (symlinked to ~/freellmapi/logs)
├── data/                   # Databases (symlinked to ~/.freellmapi)
├── backups/                # Backup storage (symlinked to ~/freellmapi/backups)
├── docs/                   # Documentation
└── scripts/                # Utility scripts
```

## Core Services (LaunchAgents)

| Service | Port | Description |
|---------|------|-------------|
| com.freellmapi.plist | 3001 | Gateway Docker container |
| com.freellmapi.metrics.plist | 9090 | Prometheus metrics + dashboard |
| com.freellmapi.health.plist | 8080 | Health checks (liveness/readiness) |
| com.freellmapi.alert.plist | - | Alert daemon (60s interval) |
| com.freellmapi.warm.plist | - | Model warmup (1hr interval) |

## CLI Tools (96 tools)

Categories:
- **Core**: status, verify, doctor, test, backup, restore
- **Routing**: router, model-select, smart-retry, provider-score
- **Monitoring**: metrics, perf, daily-report, analytics, alert, alert-rules
- **Cost**: cost, cost-budget, cost-optimizer, cost-forecast, cost-anomaly, chargeback
- **Reliability**: circuit-breaker, anomaly-detect, sla, resilience-test, disaster-recovery
- **Models**: benchmark, compare, capability-matrix, model-discovery, warm
- **Security**: security, key-monitor, key-rotate, config-drift, policy, guardrails
- **Data**: logs, reqlog, request-log, session, prompts, prompt-workbench
- **Advanced**: ml-router, ab-test, cache, semantic-cache, trace, bandit, slo
- **MLOps**: experiment, eval, serve, optimize, data, model-pipeline, model-registry, modelcard, federated, finetune, rag, agent
- **Infrastructure**: deploy, integration-test, graphql, middleware, rate-limit, tenant, webhook, webhook-alert, feature-flag, canary, transform, plugin, completions, capacity

## Opencode Integration

### Provider: freellmapi
- Base URL: http://127.0.0.1:3001/v1
- API Key: freellmapi-d515b375e095973ed2fc259150d6858c7dccff944b5774d0
- 37 models available (auto, fusion, glm-5.3, gemini-*, qwen-*, nemotron-*, etc.)

### Agents (5 specialized)
| Agent | Model | Purpose |
|-------|-------|---------|
| fast | freellmapi/auto | Quick responses |
| build | freellmapi/auto | Parrot SSH operator |
| reasoning | freellmapi/nemotron-3.5-lightning | Complex reasoning |
| coding | freellmapi/auto | Code generation |
| vision | freellmapi/auto | Image analysis |

### MCP Servers (6 configured)
- parrot-ssh (local)
- midpage (remote)
- fetch (local)
- case-tracker-forensics (local)
- irish-law-local (local)
- ie-eli-mcp (local)

## OpenBot Integration

OpenBot agents can use freellmapi via:
1. Direct API calls to http://127.0.0.1:3001/v1
2. Opencode CLI with freellmapi provider
3. Shared context via ~/freellmapi-system/openbot/Shared/

## Quick Start

```bash
# Start all services
launchctl load ~/freellmapi-system/launch-agents/com.freellmapi.plist
launchctl load ~/freellmapi-system/launch-agents/com.freellmapi.metrics.plist
launchctl load ~/freellmapi-system/launch-agents/com.freellmapi.health.plist
launchctl load ~/freellmapi-system/launch-agents/com.freellmapi.alert.plist
launchctl load ~/freellmapi-system/launch-agents/com.freellmapi.warm.plist

# Or use the convenience script
~/freellmapi-system/scripts/start-all.sh

# Verify system
freellmapi-verify

# Run tests
freellmapi-test

# Use with opencode
opencode --provider freellmapi --model auto "your prompt"
```

## Key Endpoints

| Service | URL |
|---------|-----|
| Gateway API | http://127.0.0.1:3001/v1 |
| Gateway Models | http://127.0.0.1:3001/v1/models |
| Metrics | http://127.0.0.1:9090/metrics |
| Metrics Dashboard | http://127.0.0.1:9090/dashboard |
| Health | http://127.0.0.1:8080/health |
| Interactive Dashboard | http://127.0.0.1:8081/interactive-dashboard.html |
| GraphQL Playground | http://127.0.0.1:4000 |

## Databases

| Database | Location | Purpose |
|----------|----------|---------|
| freeapi.db | ~/freellmapi/freeapi.db | Gateway data |
| metrics.db | ~/.freellmapi/metrics.db | Prometheus metrics |
| logs.db | ~/.freellmapi/logs.db | Request/response logs |
| alerts.db | ~/.freellmapi/alerts.db | Alert rules/instances |
| incidents.db | ~/.freellmapi/incidents.db | Incident management |
| prompt_workbench.db | ~/.freellmapi/prompt_workbench.db | Prompt templates |
| dashboard.db | ~/.freellmapi/dashboard.db | Dashboard API data |

## Backup & Recovery

- Automated daily backups at 02:00 (cron)
- 30-day retention (18 backups verified)
- SHA256 checksums + manifest
- Restore: `freellmapi-restore <backup-file>`

## Alert Rules (8 production rules)

| Rule | Severity | Auto-Incident |
|------|----------|---------------|
| high_error_rate | sev2 | Yes |
| circuit_breaker_open | sev1 | Yes |
| composite_degraded | sev2 | Yes |
| cost_budget_exceeded | sev3 | Yes |
| provider_down | sev2 | Yes |
| quota_exceeded | sev3 | Yes |
| model_slow | sev3 | Yes |
| circuit_breaker_recovery | sev4 | No |

## Templates (10 default)

Run `freellmapi-alert-rules init-templates` to initialize.

## Version Info

- freellmapi gateway: Docker (port 3001)
- opencode: v1.19.6 (CLI mode; serve broken)
- 96 CLI tools in ~/freellmapi-system/bin/
- 5 launch agents
- 37 models via freellmapi
- 71 provider keys (54 healthy, 7 invalid, 10 unknown)