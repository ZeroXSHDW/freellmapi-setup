#!/bin/bash
# Unified Agent Execution Engine
# Run any agent from opencode or openbot with full interoperability

set -e

ENGINE_DIR=~/freellmapi-system/openbot/Shared/engine
mkdir -p "$ENGINE_DIR"/{runners,state,queue,results,logs}

# Inline cross-memory functions
store_context() {
    local session_id="$1"
    local system="$2"
    local agent="$3"
    local key="$4"
    local value="$5"
    local ctx_type="${6:-fact}"
    local tags="${7:-}"

    python3 -c "
import sqlite3, os, json, sys
from datetime import datetime, timezone

db = os.path.expanduser('~/.freellmapi/cross_memory.db')
os.makedirs(os.path.dirname(db), exist_ok=True)

conn = sqlite3.connect(db)
cursor = conn.cursor()

cursor.execute('''
    CREATE TABLE IF NOT EXISTS context (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        session_id TEXT NOT NULL,
        namespace TEXT NOT NULL,
        agent TEXT NOT NULL,
        key TEXT NOT NULL,
        value TEXT NOT NULL,
        type TEXT DEFAULT 'fact',
        tags TEXT,
        created_at TEXT DEFAULT CURRENT_TIMESTAMP,
        updated_at TEXT DEFAULT CURRENT_TIMESTAMP,
        UNIQUE(session_id, namespace, agent, key)
    )
''')

# Read from stdin to avoid escaping issues
import sys
value = sys.stdin.read()

cursor.execute('''
    INSERT OR REPLACE INTO context 
    (session_id, namespace, agent, key, value, type, tags, updated_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?)
''', ('$session_id', '$system', '$agent', '$key', value, '$ctx_type', '$tags', datetime.now(timezone.utc).isoformat()))

conn.commit()
conn.close()
" <<< "$value"
}

get_context() {
    local session_id="$1"
    local system="$2"
    local agent="$3"
    local key="$4"

    python3 -c "
import sqlite3, os, sys
db = os.path.expanduser('~/.freellmapi/cross_memory.db')
if not os.path.exists(db):
    sys.exit(1)
conn = sqlite3.connect(db)
cursor = conn.cursor()
cursor.execute('SELECT value FROM context WHERE session_id=? AND namespace=? AND agent=? AND key=?', ('$session_id', '$system', '$agent', '$key'))
row = cursor.fetchone()
if row:
    print(row[0])
conn.close()
"
}

# Agent registry cache
REGISTRY_FILE="$ENGINE_DIR/agent-registry.json"

# Initialize registry
init_registry() {
    python3 -c "
import json
import os

registry = {
    'opencode': {},
    'openbot': {},
    'last_updated': ''
}

# Load opencode agents
oc_config = os.path.expanduser('~/.config/opencode/opencode.json')
if os.path.exists(oc_config):
    with open(oc_config) as f:
        oc_data = json.load(f)
    for name, cfg in oc_data.get('agents', {}).items():
        registry['opencode'][name] = {
            'name': name,
            'model': cfg.get('model', 'freellmapi/auto'),
            'type': 'opencode',
            'description': cfg.get('description', ''),
            'tools': cfg.get('tools', []),
            'system_prompt': cfg.get('system_prompt', '')
        }

# Load openbot agents
ob_dir = os.path.expanduser('~/freellmapi-system/openbot/Agents')
if os.path.exists(ob_dir):
    for f in os.listdir(ob_dir):
        if f.endswith('.json'):
            with open(os.path.join(ob_dir, f)) as fp:
                data = json.load(fp)
            name = data.get('name', f[:-5])
            registry['openbot'][name] = {
                'name': name,
                'model': data.get('model', 'freellmapi/auto'),
                'type': 'openbot',
                'description': data.get('description', ''),
                'tools': data.get('tools', []),
                'system_prompt': data.get('system_prompt', ''),
                'skills': data.get('skills', []),
                'workflows': data.get('workflows', [])
            }

registry['last_updated'] = __import__('datetime').datetime.utcnow().isoformat()

with open('$REGISTRY_FILE', 'w') as f:
    json.dump(registry, f, indent=2)

print(f'Registry updated: {len(registry[\"opencode\"])} opencode + {len(registry[\"openbot\"])} openbot agents')
"
}

# Get agent info
get_agent() {
    local system="$1"
    local name="$2"
    
    python3 -c "
import json
with open('$REGISTRY_FILE') as f:
    registry = json.load(f)

if '$system' in registry and '$name' in registry['$system']:
    print(json.dumps(registry['$system']['$name'], indent=2))
else:
    print('Agent not found', file=__import__('sys').stderr)
    __import__('sys').exit(1)
"
}

# List all agents
list_agents() {
    python3 -c "
import json
with open('$REGISTRY_FILE') as f:
    registry = json.load(f)

print('=== Opencode Agents ===')
for name, info in registry['opencode'].items():
    print(f'  {name}: {info[\"model\"]} - {info[\"description\"][:60]}')

print()
print('=== OpenBot Agents ===')
for name, info in registry['openbot'].items():
    print(f'  {name}: {info[\"model\"]} - {info[\"description\"][:60]}')
"
}

# Run opencode agent
run_opencode_agent() {
    local agent_name="$1"
    local prompt="$2"
    local model="${3:-freellmapi/auto}"
    local session_id="${4:-$(uuidgen)}"
    
    echo "🤖 Running opencode agent: $agent_name (model: $model)"
    
    # Store prompt in cross-memory
    store_context "$session_id" "opencode" "$agent_name" "input" "$prompt"
    
    # Run with opencode
    local output
    output=$(opencode run --pure --agent "$agent_name" -m "$model" <<< "$prompt" 2>&1)
    local exit_code=$?
    
    # Store output
    store_context "$session_id" "opencode" "$agent_name" "output" "$output"
    store_context "$session_id" "opencode" "$agent_name" "exit_code" "$exit_code"
    
    echo "$output"
    return $exit_code
}

# Run openbot agent
run_openbot_agent() {
    local agent_name="$1"
    local prompt="$2"
    local model="${3:-freellmapi/auto}"
    local session_id="${4:-$(uuidgen)}"
    
    echo "🤖 Running openbot agent: $agent_name (model: $model)"
    
    # Store prompt in cross-memory
    store_context "$session_id" "openbot" "$agent_name" "input" "$prompt"
    
    # Run via opencode (openbot agents run through opencode)
    local output
    output=$(opencode run --pure --agent "$agent_name" -m "$model" <<< "$prompt" 2>&1)
    local exit_code=$?
    
    # Store output
    store_context "$session_id" "openbot" "$agent_name" "output" "$output"
    store_context "$session_id" "openbot" "$agent_name" "exit_code" "$exit_code"
    
    echo "$output"
    return $exit_code
}

# Unified run command - auto-detects system
run_agent() {
    local agent_name="$1"
    local prompt="$2"
    local model="${3:-}"
    local session_id="${4:-$(uuidgen)}"
    
    # Check registry
    local agent_info
    agent_info=$(python3 -c "
import json, sys, os
with open(os.path.expanduser('~/freellmapi-system/openbot/Shared/engine/agent-registry.json')) as f:
    registry = json.load(f)

for s in ['opencode', 'openbot']:
    if '$agent_name' in registry[s]:
        info = registry[s]['$agent_name']
        print(f'{s}|{info[\"model\"]}')
        sys.exit(0)
sys.exit(1)
")
    
    if [ $? -ne 0 ]; then
        echo "❌ Agent '$agent_name' not found in registry"
        return 1
    fi
    
    local system=$(echo "$agent_info" | cut -d'|' -f1)
    local default_model=$(echo "$agent_info" | cut -d'|' -f2)
    local use_model="${model:-$default_model}"
    
    echo "🚀 Running $system agent: $agent_name with model: $use_model"
    
    case "$system" in
        opencode)
            run_opencode_agent "$agent_name" "$prompt" "$use_model" "$session_id"
            ;;
        openbot)
            run_openbot_agent "$agent_name" "$prompt" "$use_model" "$session_id"
            ;;
    esac
}

# Run agent chain (sequential)
run_chain() {
    local session_id="${1:-$(uuidgen)}"
    shift
    
    # Parse chain: agent1:prompt1,agent2:prompt2,...
    local chain=("$@")
    local previous_output=""
    
    echo "⛓️  Running agent chain (session: $session_id)"
    store_context "$session_id" "system" "chain" "type" "sequential"
    store_context "$session_id" "system" "chain" "agents" "$(printf '%s\n' "${chain[@]}")"
    
    for step in "${chain[@]}"; do
        IFS=':' read -r agent_name prompt <<< "$step"
        
        # Use previous output as context if available
        if [ -n "$previous_output" ]; then
            prompt="$prompt

Previous agent output:
$previous_output"
        fi
        
        echo "  ➤ Step: $agent_name"
        local output
        output=$(run_agent "$agent_name" "$prompt" "" "$session_id")
        local exit_code=$?
        
        if [ $exit_code -ne 0 ]; then
            echo "  ❌ Step failed: $agent_name"
            store_context "$session_id" "system" "chain" "status" "failed"
            return 1
        fi
        
        previous_output="$output"
        store_context "$session_id" "system" "chain" "step_${agent_name}" "$output"
    done
    
    store_context "$session_id" "system" "chain" "status" "completed"
    store_context "$session_id" "system" "chain" "final_output" "$previous_output"
    
    echo "✅ Chain completed successfully"
    echo "$previous_output"
}

# Run agent parallel (fan-out)
run_parallel() {
    local session_id="${1:-$(uuidgen)}"
    local prompt="$2"
    shift 2
    local agents=("$@")
    
    echo "🔀 Running parallel agents (session: $session_id)"
    store_context "$session_id" "system" "parallel" "type" "fanout"
    store_context "$session_id" "system" "parallel" "agents" "$(printf '%s\n' "${agents[@]}")"
    
    local pids=()
    local outputs=()
    
    for agent in "${agents[@]}"; do
        (
            output=$(run_agent "$agent" "$prompt" "" "$session_id")
            echo "PARALLEL_OUTPUT:$agent:$output" > "$ENGINE_DIR/state/parallel_${session_id}_${agent}.out"
        ) &
        pids+=($!)
    done
    
    # Wait for all
    for pid in "${pids[@]}"; do
        wait $pid
    done
    
    # Collect outputs
    for agent in "${agents[@]}"; do
        if [ -f "$ENGINE_DIR/state/parallel_${session_id}_${agent}.out" ]; then
            local out=$(cat "$ENGINE_DIR/state/parallel_${session_id}_${agent}.out" | sed 's/^PARALLEL_OUTPUT:[^:]*://')
            outputs+=("$agent: $out")
            rm "$ENGINE_DIR/state/parallel_${session_id}_${agent}.out"
        fi
    done
    
    local combined=$(printf '%s\n\n' "${outputs[@]}")
    store_context "$session_id" "system" "parallel" "combined_output" "$combined"
    
    echo "$combined"
}

# Run debate (multiple agents, synthesize)
run_debate() {
    local session_id="${1:-$(uuidgen)}"
    local prompt="$2"
    local synthesizer="${3:-synthesizer}"
    shift 3
    local agents=("$@")
    
    echo "🗣️  Running debate (session: $session_id)"
    
    # Phase 1: Parallel opinions
    local opinions=$(run_parallel "$session_id" "$prompt" "${agents[@]}")
    
    # Phase 2: Synthesize
    local synth_prompt="Synthesize these perspectives into a unified answer:

$opinions

Original question: $prompt"
    
    local final=$(run_agent "$synthesizer" "$synth_prompt" "" "$session_id")
    
    store_context "$session_id" "system" "debate" "opinions" "$opinions"
    store_context "$session_id" "system" "debate" "synthesis" "$final"
    
    echo "$final"
}

# Run swarm (iterative refinement)
run_swarm() {
    local session_id="${1:-$(uuidgen)}"
    local prompt="$2"
    local iterations="${3:-3}"
    local agent="${4:-coder}"
    local reviewer="${5:-reviewer}"
    
    echo "🐝 Running swarm (session: $session_id, iterations: $iterations)"
    
    local current_output="$prompt"
    
    for i in $(seq 1 "$iterations"); do
        echo "  Iteration $i/$iterations"
        
        # Generate
        current_output=$(run_agent "$agent" "$current_output" "" "$session_id")
        
        # Review
        local review=$(run_agent "$reviewer" "Review and improve this output:

$current_output

Original task: $prompt" "" "$session_id")
        
        current_output="$review"
        store_context "$session_id" "system" "swarm" "iteration_$i" "$current_output"
    done
    
    store_context "$session_id" "system" "swarm" "final" "$current_output"
    echo "$current_output"
}

# Queue management
queue_add() {
    local task_id=$(uuidgen)
    local task_type="$1"
    local payload="$2"
    local priority="${3:-normal}"
    
    python3 -c "
import json, os, sys
from datetime import datetime

queue_file = '$ENGINE_DIR/queue/tasks.json'
os.makedirs(os.path.dirname(queue_file), exist_ok=True)

tasks = []
if os.path.exists(queue_file):
    with open(queue_file) as f:
        tasks = json.load(f)

tasks.append({
    'id': '$task_id',
    'type': '$task_type',
    'payload': json.loads('''$payload'''),
    'priority': '$priority',
    'status': 'queued',
    'created': datetime.utcnow().isoformat()
})

with open(queue_file, 'w') as f:
    json.dump(tasks, f, indent=2)

print(f'Task queued: $task_id')
"
}

queue_process() {
    python3 -c "
import json, os, subprocess, sys
from datetime import datetime

queue_file = '$ENGINE_DIR/queue/tasks.json'
if not os.path.exists(queue_file):
    print('No queue file')
    sys.exit(0)

with open(queue_file) as f:
    tasks = json.load(f)

# Sort by priority
priority_order = {'high': 0, 'normal': 1, 'low': 2}
tasks.sort(key=lambda t: priority_order.get(t['priority'], 1))

for task in tasks:
    if task['status'] != 'queued':
        continue
    
    print(f'Processing: {task[\"id\"]}')
    task['status'] = 'processing'
    task['started'] = datetime.utcnow().isoformat()
    
    # Write back
    with open(queue_file, 'w') as f:
        json.dump(tasks, f, indent=2)
    
    try:
        if task['type'] == 'agent':
            payload = task['payload']
            result = subprocess.run(
                [sys.executable, '-c', f'''
import sys
sys.path.insert(0, \"$ENGINE_DIR\")
from unified_agent_engine import run_agent
run_agent(\"{payload['agent']}\", \"{payload['prompt']}\", \"{payload.get('model', '')}\", \"{payload.get('session_id', '')}\")
'''],
                capture_output=True, text=True, timeout=300
            )
            task['result'] = result.stdout
            task['error'] = result.stderr
            task['exit_code'] = result.returncode
        elif task['type'] == 'chain':
            payload = task['payload']
            result = subprocess.run(
                ['bash', '$ENGINE_DIR/../unified-agent-engine.sh', 'chain', payload['session_id']] + payload['steps'],
                capture_output=True, text=True, timeout=600
            )
            task['result'] = result.stdout
            task['error'] = result.stderr
            task['exit_code'] = result.returncode
        
        task['status'] = 'completed' if task['exit_code'] == 0 else 'failed'
    except subprocess.TimeoutExpired:
        task['status'] = 'timeout'
        task['error'] = 'Task timed out'
    except Exception as e:
        task['status'] = 'error'
        task['error'] = str(e)
    
    task['completed'] = datetime.utcnow().isoformat()
    
    with open(queue_file, 'w') as f:
        json.dump(tasks, f, indent=2)
    
    print(f'  Completed: {task[\"id\"]} ({task[\"status\"]})')
"
}

# Get session results
get_session() {
    local session_id="$1"
    
    python3 -c "
import sqlite3, os, json

db = os.path.expanduser('~/.freellmapi/cross_memory.db')
if not os.path.exists(db):
    print('No cross-memory database')
    sys.exit(0)

conn = sqlite3.connect(db)
cursor = conn.cursor()

cursor.execute('''
    SELECT key, value, namespace, agent, created_at
    FROM context 
    WHERE session_id = ?
    ORDER BY created_at
''', ('$session_id',))

rows = cursor.fetchall()
for row in rows:
    print(f'[{row[4]}] {row[2]}.{row[3]}.{row[0]} = {row[1][:100]}...' if len(row[1]) > 100 else f'[{row[4]}] {row[2]}.{row[3]}.{row[0]} = {row[1]}')

conn.close()
"
}

# Cost estimation for agent run
estimate_cost() {
    local agent_name="$1"
    local prompt_tokens="${2:-1000}"
    local expected_output_tokens="${3:-2000}"
    
    python3 -c "
import json

with open('$REGISTRY_FILE') as f:
    registry = json.load(f)

model = None
for sys in ['opencode', 'openbot']:
    if '$agent_name' in registry[sys]:
        model = registry[sys]['$agent_name']['model']
        break

if not model:
    model = 'freellmapi/auto'

# Cost per 1k tokens
costs = {
    'gpt-4.1': (0.015, 0.06),
    'gpt-4o': (0.005, 0.015),
    'gemini-3.8-flash': (0.0001, 0.0004),
    'glm-5.3': (0.0005, 0.001),
    'glm-5.3-flash': (0.0001, 0.0003),
    'qwen3-coder-30b-a3b-instruct': (0.0002, 0.0006),
    'qwen3.8-27b': (0.0002, 0.0006),
    'auto': (0.001, 0.003),
    'fusion': (0.001, 0.003),
}

in_cost, out_cost = costs.get(model, (0.001, 0.003))
input_cost = ($prompt_tokens / 1000) * in_cost
output_cost = ($expected_output_tokens / 1000) * out_cost
total = input_cost + output_cost

print(f'Agent: $agent_name')
print(f'Model: {model}')
print(f'Estimated input tokens: $prompt_tokens')
print(f'Estimated output tokens: $expected_output_tokens')
print(f'Input cost: \${input_cost:.6f}')
print(f'Output cost: \${output_cost:.6f}')
print(f'Total estimated cost: \${total:.6f}')
"
}

usage() {
    cat <<EOF
Unified Agent Execution Engine

Usage: $0 <command> [args]

Commands:
  init                    - Initialize agent registry
  list                    - List all available agents
  get <system> <name>     - Get agent details
  run <agent> <prompt> [model] [session_id]  - Run any agent
  chain <session_id> <agent1:prompt1> <agent2:prompt2> ... - Run sequential chain
  parallel <session_id> <prompt> <agent1> <agent2> ... - Run parallel fan-out
  debate <session_id> <prompt> <synthesizer> <agent1> <agent2> ... - Run debate
  swarm <session_id> <prompt> [iterations] [agent] [reviewer] - Run swarm refinement
  queue-add <type> <json_payload> [priority] - Add task to queue
  queue-process           - Process queued tasks
  session <session_id>    - Get session results
  cost <agent> [prompt_tokens] [output_tokens] - Estimate cost

Examples:
  $0 init
  $0 list
  $0 run coding "Write a REST API" freellmapi/auto
  $0 chain sess-123 researcher:"Find best practices" coder:"Implement" reviewer:"Review"
  $0 parallel sess-123 "Analyze this code" analyst critic reviewer
  $0 debate sess-123 "Best architecture?" synthesizer architect coder reviewer
  $0 swarm sess-123 "Write tests" 3 coder reviewer
  $0 queue-add agent '{\"agent\":\"coding\",\"prompt\":\"Write tests\"}'
  $0 queue-process
  $0 session sess-123
  $0 cost coding 2000 4000
EOF
}

# Main
case "${1:-}" in
    init) init_registry ;;
    list) list_agents ;;
    get) get_agent "$2" "$3" ;;
    run) run_agent "$2" "$3" "$4" "$5" ;;
    chain) run_chain "$2" "${@:3}" ;;
    parallel) run_parallel "$2" "$3" "${@:4}" ;;
    debate) run_debate "$2" "$3" "$4" "${@:5}" ;;
    swarm) run_swarm "$2" "$3" "${4:-3}" "${5:-coder}" "${6:-reviewer}" ;;
    queue-add) queue_add "$2" "$3" "$4" ;;
    queue-process) queue_process ;;
    session) get_session "$2" ;;
    cost) estimate_cost "$2" "${3:-1000}" "${4:-2000}" ;;
    *) usage; exit 1 ;;
esac