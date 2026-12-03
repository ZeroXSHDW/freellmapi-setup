# OpenBot Shared Context

## FreeLLMAPI Gateway
- Endpoint: http://127.0.0.1:3001/v1
- Models: 37 available via freellmapi provider
- API Key: freellmapi-d515b375e095973ed2fc259150d6858c7dccff944b5774d0

## Available Models (key ones)
- auto: Router picks best
- fusion: Panel + judge
- glm-5.3: Zhipu GLM 5.3 (800k context)
- gemini-2.5-flash: Google Gemini (1M context)
- qwen3.8-27b: Qwen 3.8 27B
- nemotron-3.5-lightning: NVIDIA fast reasoning
- gpt-oss-120b/20b: OpenAI GPT-OSS
- claude-sonnet-4.5/haiku-4.5: Anthropic (routed)

## Specialized Agents (via opencode)
- fast: Quick responses
- build: Parrot SSH operator
- reasoning: Complex reasoning (nemotron-3.5-lightning)
- coding: Code generation
- vision: Image analysis

## CLI Tools (96 tools)
Run `freellmapi-<tab>` for completion.

## Alert System
- 8 production alert rules with auto-incident creation
- Incident management with runbooks
- Run `freellmapi-alert-rules init-templates` for defaults



## ECC Harness (affaan-m/ECC v2.2.3)
- Installed globally for opencode (~/.config/opencode) and bridged to OpenBot.
- Provider: freellmapi (auto). ECC agents: build(primary)+26 subagents; commands: 26; skills: 341.
- Run ECC: `opencode run "/<cmd> <args>"` or Shared/tools/ecc-opencode.sh
- Key commands: /plan /tdd /code-review /security /build-fix /verify /e2e /refactor-clean
