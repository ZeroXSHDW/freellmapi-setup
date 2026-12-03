#!/bin/bash
# Unified Model Router
# Single model routing logic for both opencode and openbot

set -e

ROUTER_DIR=~/freellmapi-system/openbot/Shared/router
mkdir -p "$ROUTER_DIR"/{config,cache,logs}

# Model capability matrix (from freellmapi gateway)
MODEL_CAPS_FILE="$ROUTER_DIR/config/model-capabilities.json"

init_router() {
    echo "🔄 Initializing unified model router..."
    
    # Fetch models from gateway with auth
    local api_key="freellmapi-d515b375e095973ed2fc259150d6858c7dccff944b5774d0"
    local models_json=$(curl -s -H "Authorization: Bearer $api_key" http://localhost:3001/v1/models)
    
    # Also get opencode config for detailed capabilities
    local oc_models=$(cat ~/.config/opencode/opencode.json | python3 -c "import sys,json; d=json.load(sys.stdin); print(json.dumps(d['provider']['freellmapi']['models']))")
    
    python3 <<PYEOF
import json, os, sys
models = json.loads('''$models_json''')
oc_models = json.loads('''$oc_models''')

# Build capability matrix
cap_matrix = {}
for model in models.get('data', []):
    model_id = model.get('id', '')
    # Gateway returns context_window, context_length, max_context_window
    ctx = model.get('context_window') or model.get('context_length') or model.get('max_context_window') or 0
    
    # Get detailed caps from opencode config
    oc_model = oc_models.get(model_id, {})
    modalities = oc_model.get('modalities', {})
    limits = oc_model.get('limit', {})
    
    # Infer tool support: models with vision or large context generally support tools
    supports_tools = False
    if 'image' in modalities.get('input', []):
        supports_tools = True
    if limits.get('context', 0) > 100000:
        supports_tools = True
    if 'coder' in model_id or 'coding' in model_id or 'reasoning' in model_id:
        supports_tools = True
    
    caps = {
        'id': model_id,
        'name': model.get('name', model_id),
        'supports_tools': supports_tools,
        'supports_vision': 'image' in modalities.get('input', []),
        'context_limit': ctx,
        'output_limit': limits.get('output', 8192),
    }
    cap_matrix[model_id] = caps

# Save to file
with open('$MODEL_CAPS_FILE', 'w') as f:
    json.dump(cap_matrix, f, indent=2)

print(f"✅ Model capability matrix saved: {len(cap_matrix)} models")
PYEOF
}

# Route task to best model
route_model() {
    local task_type=$1
    local require_tools=${2:-false}
    local require_vision=${3:-false}
    local max_context=${4:-0}
    local prefer_speed=${5:-false}
    local prefer_cost=${6:-false}
    
    python3 -c "
import json, os, sys

with open('$MODEL_CAPS_FILE') as f:
    models = json.load(f)

# Filter by requirements
candidates = []
for mid, caps in models.items():
    if '$require_tools' == 'true' and not caps['supports_tools']:
        continue
    if '$require_vision' == 'true' and not caps['supports_vision']:
        continue
    if $max_context > 0 and caps['context_limit'] < $max_context:
        continue
    candidates.append((mid, caps))

if not candidates:
    print('freellmapi/auto')
    sys.exit(0)

# Score candidates
scored = []
for mid, caps in candidates:
    score = 0
    
    # Task-specific scoring
    task_type = '$task_type'
    if task_type == 'coding':
        if 'coder' in mid or 'coding' in mid:
            score += 100
        if 'qwen' in mid and 'coder' in mid:
            score += 50
    elif task_type == 'reasoning':
        if 'reasoning' in mid or 'nemotron' in mid or 'glm' in mid or 'deepseek' in mid:
            score += 100
        if 'o1' in mid or 'r1' in mid:
            score += 50
    elif task_type == 'vision':
        if caps['supports_vision']:
            score += 50
    elif task_type == 'fast':
        if 'fast' in mid or 'flash' in mid or '20b' in mid or '8b' in mid or '4b' in mid:
            score += 100
    elif task_type == 'general':
        score += 10
    
    if '$prefer_speed' == 'true':
        if 'flash' in mid or 'fast' in mid or 'lite' in mid:
            score += 30
        if '20b' in mid or '8b' in mid or '4b' in mid:
            score += 20
    
    if '$prefer_cost' == 'true':
        if '20b' in mid or '8b' in mid or '4b' in mid or '3b' in mid:
            score += 30
        if 'flash' in mid or 'lite' in mid:
            score += 20
    
    if caps['supports_tools']:
        score += 20
    
    if caps['supports_vision']:
        score += 10
    
    if caps['context_limit'] > 100000:
        score += 10
    
    scored.append((mid, score, caps))

scored.sort(key=lambda x: x[1], reverse=True)

best = scored[0][0]
print(best)

for mid, score, caps in scored[:5]:
    print(f'  {mid}: score={score}, tools={caps[\"supports_tools\"]}, vision={caps[\"supports_vision\"]}, ctx={caps[\"context_limit\"]}', file=sys.stderr)
"
}

# Get model info
model_info() {
    local model_id=$1
    
    python3 <<PYEOF
import json, os, sys

with open('$MODEL_CAPS_FILE') as f:
    models = json.load(f)

if model_id in models:
    print(json.dumps(models[model_id], indent=2))
else:
    print(f"Model not found: {model_id}", file=sys.stderr)
    sys.exit(1)
PYEOF
}

# List models by capability
list_models() {
    local filter=$1
    
    python3 <<PYEOF
import json, os, sys

with open('$MODEL_CAPS_FILE') as f:
    models = json.load(f)

for mid, caps in models.items():
    if filter == "tools" and not caps['supports_tools']:
        continue
    if filter == "vision" and not caps['supports_vision']:
        continue
    if filter == "coding" and 'coder' not in mid and 'coding' not in mid:
        continue
    if filter == "reasoning" and 'reasoning' not in mid and 'nemotron' not in mid and 'glm' not in mid and 'deepseek' not in mid:
        continue
    if filter == "fast" and 'flash' not in mid and 'fast' not in mid and 'lite' not in mid and '20b' not in mid and '8b' not in mid:
        continue
    print(f"{mid}: tools={caps['supports_tools']}, vision={caps['supports_vision']}, ctx={caps['context_limit']}")
PYEOF
}

# Auto-route based on agent type
route_for_agent() {
    local agent=$1
    
    case "$agent" in
        coding|coder|developer|tester)
            route_model "coding" true false 0 false false
            ;;
        reasoning|reasoner|planner|architect|critic)
            route_model "reasoning" true false 0 false false
            ;;
        vision|visionary)
            route_model "vision" true true 0 false false
            ;;
        fast|documenter|synthesizer|executor)
            route_model "fast" false false 0 true false
            ;;
        researcher|analyst)
            route_model "general" true false 100000 false false
            ;;
        reviewer)
            route_model "reasoning" true false 0 false false
            ;;
        *)
            route_model "general" false false 0 false false
            ;;
    esac
}

# Update opencode config with routed models
update_opencode_config() {
    echo "🔄 Updating opencode config with routed models..."
    
    local config_file=~/.config/opencode/opencode.json
    
    python3 <<PYEOF
import json, os

with open('$config_file') as f:
    config = json.load(f)

# Route models for each agent
agents = config.get('agents', {})
for agent_name, agent_config in agents.items():
    # Use router to determine best model
    import subprocess
    result = subprocess.run(['$0', 'route-for-agent', agent_name], capture_output=True, text=True)
    if result.returncode == 0:
        model = result.stdout.strip()
        if model:
            agent_config['model'] = model
            print(f"  {agent_name}: {model}")

# Save updated config
with open('$config_file', 'w') as f:
    json.dump(config, f, indent=2)

print("✅ Opencode config updated")
PYEOF
}

# Update openbot agent configs with routed models
update_openbot_configs() {
    echo "🔄 Updating openbot agent configs with routed models..."
    
    for f in ~/freellmapi-system/openbot/Agents/*.json; do
        if [[ -f "$f" ]]; then
            agent=$(basename "$f" .json)
            model=$($0 route-for-agent "$agent" 2>/dev/null | tail -1)
            if [[ -n "$model" ]]; then
                python3 -c "
import json, os, sys
agent_name = sys.argv[1]
model_name = sys.argv[2]
file_path = sys.argv[3]
with open(file_path) as fp:
    data = json.load(fp)
data['model'] = model_name
with open(file_path, 'w') as fp:
    json.dump(data, fp, indent=2)
print(f'  {agent_name}: {model_name}')
" "$agent" "$model" "$f"
            fi
        fi
    done
    echo "✅ OpenBot configs updated"
}

# Benchmark model for task
benchmark_task() {
    local task_type=$1
    local prompt=$2
    local iterations=${3:-3}
    
    echo "🏁 Benchmarking models for task: $task_type"
    
    python3 <<PYEOF
import json, os, sys, subprocess, time

with open('$MODEL_CAPS_FILE') as f:
    models = json.load(f)

# Get candidate models for task
candidates = []
for mid, caps in models.items():
    if task_type == "coding" and ('coder' in mid or 'coding' in mid):
        candidates.append(mid)
    elif task_type == "reasoning" and ('reasoning' in mid or 'nemotron' in mid or 'glm' in mid or 'deepseek' in mid):
        candidates.append(mid)
    elif task_type == "fast" and ('flash' in mid or 'fast' in mid or 'lite' in mid or '20b' in mid):
        candidates.append(mid)

if not candidates:
    candidates = ['freellmapi/auto', 'freellmapi/gpt-oss-20b', 'freellmapi/qwen3.8-flash']

print(f"Testing {len(candidates)} models: {candidates}")

results = []
for model in candidates:
    times = []
    for i in range($iterations):
        start = time.time()
        try:
            result = subprocess.run(
                ['opencode', 'run', '--pure', '--agent', 'fast', '-m', model, '$prompt'],
                capture_output=True, text=True, timeout=60
            )
            elapsed = time.time() - start
            if result.returncode == 0:
                times.append(elapsed)
        except subprocess.TimeoutExpired:
            pass
    
    if times:
        avg = sum(times) / len(times)
        results.append((model, avg, min(times), max(times)))
        print(f"  {model}: avg={avg:.2f}s, min={min(times):.2f}s, max={max(times):.2f}s")

results.sort(key=lambda x: x[1])
print("\n🏆 Best model:", results[0][0] if results else "N/A")
PYEOF
}

usage() {
    cat <<EOF
Unified Model Router

Usage: $0 <command> [args]

Commands:
  init                              - Initialize router (fetch models from gateway)
  route <task_type> [tools] [vision] [context] [speed] [cost]  - Route to best model
  route-for-agent <agent>           - Route model for specific agent
  info <model_id>                   - Get model capabilities
  list [filter]                     - List models (tools|vision|coding|reasoning|fast)
  update-opencode                   - Update opencode config with routed models
  update-openbot                    - Update openbot configs with routed models
  benchmark <task_type> <prompt> [iterations]  - Benchmark models for task

Task Types: coding, reasoning, vision, fast, general

Examples:
  $0 init
  $0 route coding true false 0 false false
  $0 route-for-agent coding
  $0 list coding
  $0 update-opencode
  $0 benchmark coding "Write a Python function to parse JSON"
EOF
}

case "${1:-}" in
    init) init_router ;;
    route) route_model "$2" "$3" "$4" "$5" "$6" "$7" ;;
    route-for-agent) route_for_agent "$2" ;;
    info) model_info "$2" ;;
    list) list_models "$2" ;;
    update-opencode) update_opencode_config ;;
    update-openbot) update_openbot_configs ;;
    benchmark) benchmark_task "$2" "$3" "$4" ;;
    *) usage; exit 1 ;;
esac