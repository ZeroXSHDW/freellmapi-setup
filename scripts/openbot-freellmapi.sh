#!/bin/bash
# OpenBot integration with freellmapi

set -e

OPENBOT_DIR=~/freellmapi-system/openbot
SHARED_DIR="$OPENBOT_DIR/Shared"

usage() {
    cat <<EOF
Usage: $0 <command>

Commands:
  init        - Initialize OpenBot shared directory
  share <file> - Share a file with OpenBot agents
  list        - List shared files
  context     - Show current shared context
  agent <name> <prompt> - Run freellmapi model as OpenBot agent
  ecc <message>  - Run an ECC skill/command/agent via opencode (freellmapi)
  ecc-cmd <cmd> <message> - Run a specific ECC slash-command (e.g. /code-review)

Examples:
  $0 init
  $0 share ~/freellmapi-system/MANIFEST.md
  $0 agent researcher "Analyze the system architecture"
  $0 ecc "Plan and implement a caching layer"
  $0 ecc-cmd /security "Review the auth module"
EOF
}

init_openbot() {
    echo "Initializing OpenBot integration..."
    mkdir -p "$SHARED_DIR"/{context,prompts,outputs,configs}
    
    # Create shared context file
    cat > "$SHARED_DIR/context/system.md" <<'CTXEOF'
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

CTXEOF

    echo "OpenBot initialized at $OPENBOT_DIR"
}

share_file() {
    local file=$1
    if [[ -z "$file" || ! -f "$file" ]]; then
        echo "Error: file required and must exist"
        exit 1
    fi
    
    cp "$file" "$SHARED_DIR/"
    echo "Shared: $(basename "$file") -> $SHARED_DIR/"
}

list_shared() {
    echo "Shared files:"
    ls -la "$SHARED_DIR"/ 2>/dev/null || echo "  (none)"
}

show_context() {
    cat "$SHARED_DIR/context/system.md" 2>/dev/null || echo "No context. Run '$0 init' first."
}

run_agent() {
    local agent=$1
    shift
    local prompt="$*"
    
    if [[ -z "$agent" || -z "$prompt" ]]; then
        echo "Error: agent and prompt required"
        usage
        exit 1
    fi
    
    # Map OpenBot agent names to freellmapi models
    local model="auto"
    case "$agent" in
        researcher|analyst) model="glm-5.3" ;;
        coder|developer) model="qwen3-coder-30-a3b-instruct" ;;
        reasoner) model="nemotron-3.5-lightning" ;;
        visionary) model="gemini-2.5-flash" ;;
        *) model="auto" ;;
    esac
    
    echo "OpenBot agent '$agent' using model '$model'..."
    
    # Save prompt to shared context
    echo "$prompt" > "$SHARED_DIR/prompts/$(date +%s)_${agent}.md"
    
    # Run via opencode or direct API
    opencode --provider freellmapi --model "$model" "$prompt" > "$SHARED_DIR/outputs/$(date +%s)_${agent}.md"
    
    echo "Output saved to $SHARED_DIR/outputs/"
}

run_ecc() {
    local prompt="$*"
    if [[ -z "$prompt" ]]; then echo "Error: message required"; usage; exit 1; fi
    echo "Running ECC via opencode (freellmapi/auto)..."
    opencode run "$prompt"
}

run_ecc_cmd() {
    local cmd="$1"; shift
    local prompt="$*"
    if [[ -z "$cmd" ]]; then echo "Error: ECC command required (e.g. /code-review)"; usage; exit 1; fi
    echo "Running ECC command '$cmd' via opencode (freellmapi/auto)..."
    opencode run "$cmd $prompt"
}

case "${1:-}" in
    init) init_openbot ;;
    share) share_file "$2" ;;
    list) list_shared ;;
    context) show_context ;;
    agent) run_agent "$2" "${@:3}" ;;
    ecc) run_ecc "${@:2}" ;;
    ecc-cmd) run_ecc_cmd "$2" "${@:3}" ;;
    *) usage; exit 1 ;;
esac