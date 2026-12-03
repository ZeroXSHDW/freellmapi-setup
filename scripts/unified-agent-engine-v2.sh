#!/bin/bash
# Unified Agent Execution Engine v2
# Run any agent from opencode or openbot with full interoperability
# Uses direct model calls with system prompts instead of opencode's agent system

set -e

ENGINE_DIR=~/freellmapi-system/openbot/Shared/engine
mkdir -p "$ENGINE_DIR"/{runners,state,queue,results,logs}

# Agent definitions with system prompts
init_registry() {
    python3 <<'PYEOF'
import json
import os

# Define all agents with their system prompts
agents = {
    'opencode': {
        'build': {
            'model': 'auto',
            'description': 'System operations, SSH, deployment, infrastructure management',
            'system_prompt': 'You are a system operations expert. Handle SSH, deployment, infrastructure, and DevOps tasks.'
        },
        'fast': {
            'model': 'freellmapi/auto',
            'description': 'Quick responses for simple tasks, summaries, and straightforward answers',
            'system_prompt': 'You are a fast response agent. Provide concise, direct answers. No fluff.'
        },
        'reasoning': {
            'model': 'freellmapi/auto',
            'description': 'Complex reasoning, analysis, problem-solving, and multi-step logic',
            'system_prompt': 'You are a deep reasoning agent. Think step by step. Show your work. Solve complex problems.'
        },
        'coding': {
            'model': 'freellmapi/auto',
            'description': 'Code generation, analysis, refactoring, debugging, and software engineering',
            'system_prompt': 'You are an expert software engineer. Write clean, tested, production-ready code. Follow best practices.'
        },
        'vision': {
            'model': 'auto',
            'description': 'Image analysis, visual understanding, OCR, diagram interpretation',
            'system_prompt': 'You are a vision agent. Analyze images, extract text, interpret diagrams and visual data.'
        }
    },
    'openbot': {
        'researcher': {
            'model': 'auto',
            'description': 'Deep research, information gathering, fact-checking, and synthesis',
            'system_prompt': 'You are a research agent. Gather information, verify facts, synthesize findings. Cite sources.'
        },
        'analyst': {
            'model': 'auto',
            'description': 'Data analysis, metrics interpretation, business intelligence',
            'system_prompt': 'You are a data analyst. Analyze data, find patterns, create insights, visualize results.'
        },
        'architect': {
            'model': 'freellmapi/auto',
            'description': 'System architecture, design decisions, technical strategy',
            'system_prompt': 'You are a system architect. Design scalable, maintainable systems. Make technical decisions.'
        },
        'coder': {
            'model': 'freellmapi/auto',
            'description': 'Code implementation, feature development, bug fixing, and technical tasks',
            'system_prompt': 'You are a senior developer. Implement features, fix bugs, write clean code with tests.'
        },
        'reviewer': {
            'model': 'freellmapi/auto',
            'description': 'Code review, quality assurance, security audit, and compliance',
            'system_prompt': 'You are a code reviewer. Find issues, suggest improvements, ensure quality and security.'
        },
        'planner': {
            'model': 'freellmapi/auto',
            'description': 'Task planning, project management, sprint planning, roadmap',
            'system_prompt': 'You are a planner. Break down tasks, create plans, estimate effort, manage dependencies.'
        },
        'executor': {
            'model': 'freellmapi/auto',
            'description': 'Task execution, command running, script execution, deployment',
            'system_prompt': 'You are an executor. Run commands, execute scripts, deploy systems, automate tasks.'
        },
        'visionary': {
            'model': 'auto',
            'description': 'Strategic thinking, innovation, future trends, product vision',
            'system_prompt': 'You are a visionary. Think strategically, identify trends, innovate, create product vision.'
        },
        'documenter': {
            'model': 'freellmapi/auto',
            'description': 'Technical documentation, API docs, user guides, architecture docs',
            'system_prompt': 'You are a technical writer. Create clear, comprehensive documentation for developers and users.'
        },
        'critic': {
            'model': 'freellmapi/auto',
            'description': 'Critical analysis, red-teaming, adversarial review, risk assessment',
            'system_prompt': 'You are a critic. Find flaws, challenge assumptions, red-team, assess risks honestly.'
        },
        'synthesizer': {
            'model': 'freellmapi/auto',
            'description': 'Synthesis, integration, consensus-building, summarization',
            'system_prompt': 'You are a synthesizer. Combine perspectives, build consensus, summarize, integrate ideas.'
        },
        'reasoner': {
            'model': 'freellmapi/auto',
            'description': 'Complex reasoning, analysis, problem-solving, multi-step logic',
            'system_prompt': 'You are a reasoning agent. Think deeply, solve problems step by step, show your reasoning.'
        },
        'fast': {
            'model': 'freellmapi/auto',
            'description': 'Quick responses for simple tasks, summaries, and straightforward answers',
            'system_prompt': 'You are a fast response agent. Provide concise, direct answers. No fluff.'
        },
        'tester': {
            'model': 'freellmapi/auto',
            'description': 'Test creation, test execution, test strategy, quality validation',
            'system_prompt': 'You are a test engineer. Write comprehensive tests, find edge cases, ensure quality.'
        },
        'build': {
            'model': 'auto',
            'description': 'System operations, SSH, deployment, infrastructure management',
            'system_prompt': 'You are a system operations expert. Handle SSH, deployment, infrastructure, and DevOps tasks.'
        },
        'vision': {
            'model': 'auto',
            'description': 'Image analysis, visual understanding, OCR, diagram interpretation',
            'system_prompt': 'You are a vision agent. Analyze images, extract text, interpret diagrams and visual data.'
        },
        'coding': {
            'model': 'freellmapi/auto',
            'description': 'Code generation, analysis, refactoring, debugging, and software engineering',
            'system_prompt': 'You are an expert software engineer. Write clean, tested, production-ready code. Follow best practices.'
        }
    }
}

# Add registry metadata
registry = {
    'agents': agents,
    'last_updated': __import__('datetime').datetime.now(__import__('datetime').timezone.utc).isoformat()
}

with open(os.path.join(os.path.expanduser('~/freellmapi-system/openbot/Shared/engine'), 'agent-registry.json'), 'w') as f:
    json.dump(registry, f, indent=2)

total = sum(len(v) for v in agents.values())
print(f'Registry initialized: {total} agents ({len(agents["opencode"])} opencode + {len(agents["openbot"])} openbot)')
PYEOF
}

# Get agent info
get_agent() {
    local system="$1"
    local name="$2"
    
    python3 <<'PYEOF'
import json, sys, os
ENGINE_DIR = os.path.expanduser('~/freellmapi-system/openbot/Shared/engine')
with open(os.path.join(ENGINE_DIR, 'agent-registry.json')) as f:
    registry = json.load(f)

system = os.environ.get('SYS', '')
name = os.environ.get('NAME', '')

if system in registry['agents'] and name in registry['agents'][system]:
    print(json.dumps(registry['agents'][system][name], indent=2))
else:
    print('Agent not found', file=sys.stderr)
    sys.exit(1)
PYEOF
SYS="$system" NAME="$name"
}

# List all agents
list_agents() {
    python3 <<'PYEOF'
import json, os
ENGINE_DIR = os.path.expanduser('~/freellmapi-system/openbot/Shared/engine')
with open(os.path.join(ENGINE_DIR, 'agent-registry.json')) as f:
    registry = json.load(f)

print('=== Opencode Agents ===')
for name, info in registry['agents']['opencode'].items():
    print(f'  {name}: {info["model"]} - {info["description"][:60]}')

print()
print('=== OpenBot Agents ===')
for name, info in registry['agents']['openbot'].items():
    print(f'  {name}: {info["model"]} - {info["description"][:60]}')
PYEOF
}

# Run agent with model and system prompt
run_agent() {
    local agent_name="$1"
    local prompt="$2"
    local model="${3:-}"
    local session_id="${4:-$(uuidgen)}"
    
    # Get agent info from registry
    local agent_info
    agent_info=$(AGENT_NAME="$agent_name" python3 <<'PYEOF'
import json, sys, os
import os as os_mod
ENGINE_DIR = os_mod.path.expanduser('~/freellmapi-system/openbot/Shared/engine')
with open(os_mod.path.join(ENGINE_DIR, 'agent-registry.json')) as f:
    registry = json.load(f)

agent_name = os_mod.environ.get('AGENT_NAME', '')
for s in ['opencode', 'openbot']:
    if agent_name in registry['agents'][s]:
        info = registry['agents'][s][agent_name]
        print(f'{s}|{info["model"]}|{info["system_prompt"]}')
        sys.exit(0)
sys.exit(1)
PYEOF
    )
    
    if [ $? -ne 0 ]; then
        echo "❌ Agent '$agent_name' not found in registry"
        return 1
    fi
    
    local system=$(echo "$agent_info" | cut -d'|' -f1)
    local default_model=$(echo "$agent_info" | cut -d'|' -f2)
    local system_prompt=$(echo "$agent_info" | cut -d'|' -f3-)
    local use_model="${model:-$default_model}"
    
    echo "🚀 Running $system agent: $agent_name with model: $use_model"
    
    # Store prompt in cross-memory
    store_context "$session_id" "$system" "$agent_name" "input" "$prompt"
    
    # Run with appropriate system - opencode or openbot
    local full_prompt="System: $system_prompt

User: $prompt"
    
    local output
    local exit_code=0
    
    if [ "$system" = "opencode" ]; then
        # Must run from freellmapi-system directory for opencode to work
        # Use --archived flag for scripted/CI runs (exits after one response)
        # Use --format json for reliable parsing
        # Use full path to avoid PATH conflicts
        local raw_output
        raw_output=$(cd /Users/user/freellmapi-system && timeout 60 /Users/user/.local/bin/opencode run --archived --format json -m "$use_model" "$full_prompt" 2>&1)
        exit_code=$?
        
        # Extract text from JSON output using python
        output=$(python3 -c "
import json, sys
data = sys.argv[1]
for line in data.strip().split('\n'):
    line = line.strip()
    if not line:
        continue
    try:
        j = json.loads(line)
        if j.get('type') == 'text':
            text = j.get('part', {}).get('text', '')
            if text and not text.startswith('Continue if you have'):
                print(text)
    except:
        pass
" "$raw_output")
    elif [ "$system" = "openbot" ]; then
        # Run via openbot-advanced.sh
        output=$(cd /Users/user/freellmapi-system && timeout 120 bash /Users/user/freellmapi-system/scripts/openbot-advanced.sh run "$agent_name" "$prompt" 2>&1)
        exit_code=$?
    else
        echo "❌ Unknown system: $system"
        return 1
    fi
    
    # Store output
    store_context "$session_id" "$system" "$agent_name" "output" "$output"
    store_context "$session_id" "$system" "$agent_name" "exit_code" "$exit_code"
    
    echo "$output"
    return $exit_code
}

# Run agent chain (sequential)
run_chain() {
    local session_id="${1:-$(uuidgen)}"
    shift
    
    local chain=("$@")
    local previous_output=""
    
    echo "⛓️  Running agent chain (session: $session_id)"
    store_context "$session_id" "system" "chain" "type" "sequential"
    
    for step in "${chain[@]}"; do
        IFS=':' read -r agent_name prompt <<< "$step"
        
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

# Run agent parallel (fan-out) with proper error handling
run_parallel() {
    local session_id="${1:-$(uuidgen)}"
    local prompt="$2"
    shift 2
    local agents=("$@")
    
    echo "🔀 Running parallel agents (session: $session_id)"
    store_context "$session_id" "system" "parallel" "type" "fanout"
    store_context "$session_id" "system" "parallel" "prompt" "$prompt"
    store_context "$session_id" "system" "parallel" "agents" "$(printf '%s\n' "${agents[@]}")"
    
    local pids=()
    local results_dir="$ENGINE_DIR/state/parallel_${session_id}"
    mkdir -p "$results_dir"
    
    for agent in "${agents[@]}"; do
        (
            local output
            output=$(run_agent "$agent" "$prompt" "" "$session_id" 2>&1)
            local exit_code=$?
            echo "$exit_code" > "$results_dir/${agent}.exit"
            echo "$output" > "$results_dir/${agent}.out"
        ) &
        pids+=($!)
    done
    
    # Wait for all and collect
    local failed=()
    local outputs=()
    for i in "${!agents[@]}"; do
        local agent="${agents[$i]}"
        wait "${pids[$i]}"
        local exit_code=$(cat "$results_dir/${agent}.exit" 2>/dev/null || echo "1")
        local output=$(cat "$results_dir/${agent}.out" 2>/dev/null || echo "Agent failed")
        
        if [ "$exit_code" -ne 0 ]; then
            failed+=("$agent")
        else
            outputs+=("$agent: $output")
        fi
    done
    
    rm -rf "$results_dir"
    
    if [ ${#failed[@]} -gt 0 ]; then
        echo "⚠️  Some agents failed: ${failed[*]}"
    fi
    
    local combined=$(printf '%s\n\n---\n\n' "${outputs[@]}")
    store_context "$session_id" "system" "parallel" "combined_output" "$combined"
    store_context "$session_id" "system" "parallel" "failed_agents" "$(printf '%s\n' "${failed[@]}")"
    
    echo "$combined"
}

# Run debate (multiple agents, synthesize) with structured format
run_debate() {
    local session_id="${1:-$(uuidgen)}"
    local prompt="$2"
    local synthesizer="${3:-synthesizer}"
    shift 3
    local agents=("$@")
    
    echo "🗣️  Running debate (session: $session_id)"
    store_context "$session_id" "system" "debate" "prompt" "$prompt"
    store_context "$session_id" "system" "debate" "agents" "$(printf '%s\n' "${agents[@]}")"
    store_context "$session_id" "system" "debate" "synthesizer" "$synthesizer"
    
    # Phase 1: Parallel opinions with structured prompt
    local debate_prompt="DEBATE TOPIC: $prompt

Provide your expert perspective. Be specific, cite reasoning, and state confidence level (high/medium/low).
Format your response as:
PERSPECTIVE: [your view]
REASONING: [your logic]
CONFIDENCE: [high/medium/low]
KEY_POINTS: [bullet points]"
    
    local opinions=$(run_parallel "$session_id" "$debate_prompt" "${agents[@]}")
    
    # Phase 2: Synthesize with conflict resolution
    local synth_prompt="SYNTHESIZE DEBATE:

Original Question: $prompt

Agent Opinions:
$opinions

Your task:
1. Identify areas of agreement and disagreement
2. Resolve conflicts with reasoning
3. Provide unified recommendation with confidence
4. Note any remaining uncertainties

Format:
AGREEMENTS: [...]
DISAGREEMENTS: [...]
RESOLUTION: [...]
FINAL_RECOMMENDATION: [...]
CONFIDENCE: [high/medium/low]
UNCERTAINTIES: [...]"
    
    local final=$(run_agent "$synthesizer" "$synth_prompt" "" "$session_id")
    
    store_context "$session_id" "system" "debate" "opinions" "$opinions"
    store_context "$session_id" "system" "debate" "synthesis" "$final"
    
    echo "$final"
}

# Run swarm (iterative refinement with multiple agents)
run_swarm() {
    local session_id="${1:-$(uuidgen)}"
    local prompt="$2"
    local iterations="${3:-3}"
    local agents="${4:-coder,reviewer,tester}"
    local synthesizer="${5:-synthesizer}"
    
    echo "🐝 Running swarm (session: $session_id, iterations: $iterations)"
    store_context "$session_id" "system" "swarm" "prompt" "$prompt"
    store_context "$session_id" "system" "swarm" "iterations" "$iterations"
    store_context "$session_id" "system" "swarm" "agents" "$agents"
    
    IFS=',' read -ra AGENT_ARRAY <<< "$agents"
    local current_output="$prompt"
    
    for i in $(seq 1 "$iterations"); do
        echo "  Iteration $i/$iterations"
        
        # Run all agents in parallel on current output
        local iter_prompt="ITERATION $i of $iterations
Original task: $prompt

Current state:
$current_output

Your role: Improve, refine, or validate this output. Focus on your specialty."
        
        local iter_results=$(run_parallel "${session_id}_iter${i}" "$iter_prompt" "${AGENT_ARRAY[@]}")
        
        # Synthesize for next iteration
        local synth_prompt="SWARM ITERATION $i SYNTHESIS

Original task: $prompt

Agent outputs this iteration:
$iter_results

Synthesize into improved version for next iteration (or final if last)."
        
        current_output=$(run_agent "$synthesizer" "$synth_prompt" "" "$session_id")
        store_context "$session_id" "system" "swarm" "iteration_$i" "$current_output"
    done
    
    # Final synthesis
    local final_prompt="FINAL SWARM SYNTHESIS

Original task: $prompt
Iterations: $iterations

Final agent output:
$current_output

Produce the final deliverable."
    
    local final=$(run_agent "$synthesizer" "$final_prompt" "" "$session_id")
    
    store_context "$session_id" "system" "swarm" "final" "$final"
    echo "$final"
}

# Cross-memory functions
store_context() {
    local session_id="$1"
    local system="$2"
    local agent="$3"
    local key="$4"
    local value="$5"
    local ctx_type="${6:-fact}"
    local tags="${7:-}"

    python3 <<'PYEOF'
import sqlite3, os, sys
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
value = sys.stdin.read()

session_id = os.environ.get('SID', '')
system = os.environ.get('SYS', '')
agent = os.environ.get('AGT', '')
key = os.environ.get('KEY', '')
ctx_type = os.environ.get('CTYPE', 'fact')
tags = os.environ.get('TAGS', '')

cursor.execute('''
    INSERT OR REPLACE INTO context 
    (session_id, namespace, agent, key, value, type, tags, updated_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?)
''', (session_id, system, agent, key, value, ctx_type, tags, datetime.now(timezone.utc).isoformat()))

conn.commit()
conn.close()
PYEOF
SID="$session_id" SYS="$system" AGT="$agent" KEY="$key" CTYPE="$ctx_type" TAGS="$tags" <<< "$value"
}

get_context() {
    local session_id="$1"
    local system="$2"
    local agent="$3"
    local key="$4"

    python3 <<'PYEOF'
import sqlite3, os, sys
db = os.path.expanduser('~/.freellmapi/cross_memory.db')
if not os.path.exists(db):
    sys.exit(1)
conn = sqlite3.connect(db)
cursor = conn.cursor()

session_id = os.environ.get('SID', '')
system = os.environ.get('SYS', '')
agent = os.environ.get('AGT', '')
key = os.environ.get('KEY', '')

cursor.execute('SELECT value FROM context WHERE session_id=? AND namespace=? AND agent=? AND key=?', (session_id, system, agent, key))
row = cursor.fetchone()
if row:
    print(row[0])
conn.close()
PYEOF
SID="$session_id" SYS="$system" AGT="$agent" KEY="$key"
}

# Cost estimation
estimate_cost() {
    local agent_name="$1"
    local prompt_tokens="${2:-1000}"
    local expected_output_tokens="${3:-2000}"
    
    python3 <<'PYEOF'
import json, os
ENGINE_DIR = os.path.expanduser('~/freellmapi-system/openbot/Shared/engine')
with open(os.path.join(ENGINE_DIR, 'agent-registry.json')) as f:
    registry = json.load(f)

agent_name = os.environ.get('AGENT', '')
model = None
for sys in ['opencode', 'openbot']:
    if agent_name in registry['agents'][sys]:
        model = registry['agents'][sys][agent_name]['model']
        break

if not model:
    model = 'auto'

costs = {
    'gpt-4.1': (0.015, 0.06),
    'gpt-4o': (0.005, 0.015),
    'gemini-3.8-flash': (0.0001, 0.0004),
    'glm-5.3': (0.0005, 0.001),
    'glm-5.3-flash': (0.0001, 0.0003),
    'freellmapi/qwen3-coder-30-a3b-instruct': (0.0002, 0.0006),
    'qwen3.8-27b': (0.0002, 0.0006),
    'auto': (0.001, 0.003),
    'fusion': (0.001, 0.003),
}

in_cost, out_cost = costs.get(model, (0.001, 0.003))
prompt_tokens = int(os.environ.get('PTOKENS', '1000'))
output_tokens = int(os.environ.get('OTOKENS', '2000'))
input_cost = (prompt_tokens / 1000) * in_cost
output_cost = (output_tokens / 1000) * out_cost
total = input_cost + output_cost

print(f'Agent: {agent_name}')
print(f'Model: {model}')
print(f'Estimated input tokens: {prompt_tokens}')
print(f'Estimated output tokens: {output_tokens}')
print(f'Input cost: ${input_cost:.6f}')
print(f'Output cost: ${output_cost:.6f}')
print(f'Total estimated cost: ${total:.6f}')
PYEOF
AGENT="$agent_name" PTOKENS="$prompt_tokens" OTOKENS="$expected_output_tokens"
}

# Get session results
get_session() {
    local session_id="$1"
    
    python3 <<'PYEOF'
import sqlite3, os, sys
db = os.path.expanduser('~/.freellmapi/cross_memory.db')
if not os.path.exists(db):
    print('Session not found')
    sys.exit(1)
conn = sqlite3.connect(db)
cursor = conn.cursor()

session_id = os.environ.get('SID', '')

cursor.execute('''
    SELECT namespace, agent, key, value, type, created_at 
    FROM context 
    WHERE session_id=? 
    ORDER BY created_at
''', (session_id,))
rows = cursor.fetchall()
if not rows:
    print('No data for session:', session_id)
    sys.exit(0)

current_ns = None
for ns, agent, key, value, ctype, created in rows:
    if ns != current_ns:
        print(f'\n=== {ns} ===')
        current_ns = ns
    if len(value) > 200:
        print(f'  [{agent}] {key} ({ctype}): {value[:200]}...')
    else:
        print(f'  [{agent}] {key} ({ctype}): {value}')
conn.close()
PYEOF
SID="$session_id"
}

# List sessions
list_sessions() {
    python3 <<'PYEOF'
import sqlite3, os
db = os.path.expanduser('~/.freellmapi/cross_memory.db')
if not os.path.exists(db):
    return
conn = sqlite3.connect(db)
cursor = conn.cursor()
cursor.execute('SELECT DISTINCT session_id, MIN(created_at) as started, COUNT(*) as entries FROM context GROUP BY session_id ORDER BY started DESC LIMIT 20')
for row in cursor.fetchall():
    print(f'{row[0]}  |  {row[1]}  |  {row[2]} entries')
conn.close()
PYEOF
}

# Dynamic agent creation
create_agent() {
    local name="$1"
    local system="$2"  # opencode or openbot
    local model="$3"
    local description="$4"
    local system_prompt="$5"
    local capabilities="${6:-}"
    
    AGENT_NAME="$name" AGENT_SYSTEM="$system" AGENT_MODEL="$model" AGENT_DESC="$description" AGENT_PROMPT="$system_prompt" AGENT_CAPS="$capabilities" python3 <<'PYEOF'
import json, os, sys

ENGINE_DIR = os.path.expanduser('~/freellmapi-system/openbot/Shared/engine')
registry_path = os.path.join(ENGINE_DIR, 'agent-registry.json')

with open(registry_path) as f:
    registry = json.load(f)

name = os.environ.get('AGENT_NAME', '')
system = os.environ.get('AGENT_SYSTEM', '')
model = os.environ.get('AGENT_MODEL', '')
description = os.environ.get('AGENT_DESC', '')
system_prompt = os.environ.get('AGENT_PROMPT', '')
capabilities = os.environ.get('AGENT_CAPS', '')

if system not in registry['agents']:
    print(f"Invalid system: {system}")
    sys.exit(1)

if name in registry['agents'][system]:
    print(f"Agent {name} already exists in {system}")
    sys.exit(1)

caps_list = [c.strip() for c in capabilities.split(',') if c.strip()] if capabilities else []

registry['agents'][system][name] = {
    'model': model,
    'description': description,
    'system_prompt': system_prompt,
    'capabilities': caps_list,
    'created_at': __import__('datetime').datetime.now(__import__('datetime').timezone.utc).isoformat(),
    'custom': True
}

with open(registry_path, 'w') as f:
    json.dump(registry, f, indent=2)

print(f"✅ Created custom agent: {name} ({system})")
PYEOF
}

# Agent marketplace - publish agent
publish_agent() {
    local name="$1"
    local system="$2"
    local version="${3:-1.0.0}"
    local tags="${4:-}"
    
    AGENT_NAME="$name" AGENT_SYSTEM="$system" TAGS="$tags" VERSION="$version" python3 <<'PYEOF'
import json, os, uuid, sys
from datetime import datetime, timezone

ENGINE_DIR = os.path.expanduser('~/freellmapi-system/openbot/Shared/engine')
registry_path = os.path.join(ENGINE_DIR, 'agent-registry.json')
marketplace_path = os.path.join(ENGINE_DIR, 'marketplace.json')

with open(registry_path) as f:
    registry = json.load(f)

name = os.environ.get('AGENT_NAME', '')
system = os.environ.get('AGENT_SYSTEM', '')
version = os.environ.get('VERSION', '1.0.0')
tags = os.environ.get('TAGS', '')

# Find agent
agent = None
src_system = None
for s in ['opencode', 'openbot']:
    if name in registry['agents'][s]:
        agent = registry['agents'][s][name]
        src_system = s
        break

if not agent:
    print(f"Agent {name} not found")
    sys.exit(1)

# Load marketplace
if os.path.exists(marketplace_path):
    with open(marketplace_path) as f:
        marketplace = json.load(f)
else:
    marketplace = {'agents': {}, 'categories': {}}

# Add to marketplace
agent_id = f"{name}@{version}"
marketplace['agents'][agent_id] = {
    'name': name,
    'system': src_system,
    'version': version,
    'model': agent.get('model'),
    'description': agent.get('description'),
    'system_prompt': agent.get('system_prompt'),
    'capabilities': agent.get('capabilities', []),
    'tags': [t.strip() for t in tags.split(',') if t.strip()],
    'author': 'local',
    'downloads': 0,
    'rating': 0,
    'published_at': datetime.now(timezone.utc).isoformat()
}

# Update categories
for tag in marketplace['agents'][agent_id]['tags']:
    if tag not in marketplace['categories']:
        marketplace['categories'][tag] = []
    if agent_id not in marketplace['categories'][tag]:
        marketplace['categories'][tag].append(agent_id)

with open(marketplace_path, 'w') as f:
    json.dump(marketplace, f, indent=2)

print(f"✅ Published agent to marketplace: {agent_id}")
PYEOF
}

# Search marketplace
search_marketplace() {
    local query="${1:-}"
    local category="${2:-}"
    
    python3 <<PYEOF
import json, os

ENGINE_DIR = os.path.expanduser('~/freellmapi-system/openbot/Shared/engine')
marketplace_path = os.path.join(ENGINE_DIR, 'marketplace.json')

if not os.path.exists(marketplace_path):
    print("Marketplace empty")
    sys.exit(0)

with open(marketplace_path) as f:
    marketplace = json.load(f)

query = os.environ.get('QUERY', '').lower()
category = os.environ.get('CATEGORY', '')

results = []
for agent_id, agent in marketplace['agents'].items():
    if query and query not in agent['name'].lower() and query not in agent.get('description', '').lower():
        continue
    if category and category not in agent.get('tags', []):
        continue
    results.append((agent_id, agent))

if not results:
    print("No agents found")
    sys.exit(0)

for agent_id, agent in results:
    caps = ', '.join(agent.get('capabilities', []))
    tags = ', '.join(agent.get('tags', []))
    print(f"  {agent_id}")
    print(f"    System: {agent['system']} | Model: {agent['model']}")
    print(f"    Description: {agent['description']}")
    print(f"    Capabilities: {caps}")
    print(f"    Tags: {tags}")
    print(f"    Downloads: {agent['downloads']} | Rating: {agent['rating']}")
    print()
PYEOF
QUERY="$query" CATEGORY="$category"
}

# Install agent from marketplace
install_agent() {
    local agent_id="$1"  # name@version
    local target_system="${2:-openbot}"
    
    AGENT_ID="$agent_id" TARGET_SYSTEM="$target_system" python3 <<'PYEOF'
import json, os, sys

ENGINE_DIR = os.path.expanduser('~/freellmapi-system/openbot/Shared/engine')
registry_path = os.path.join(ENGINE_DIR, 'agent-registry.json')
marketplace_path = os.path.join(ENGINE_DIR, 'marketplace.json')

with open(marketplace_path) as f:
    marketplace = json.load(f)

agent_id = os.environ.get('AGENT_ID', '')
target_system = os.environ.get('TARGET_SYSTEM', 'openbot')

if agent_id not in marketplace['agents']:
    print(f"Agent {agent_id} not found in marketplace")
    sys.exit(1)

agent = marketplace['agents'][agent_id]
name = agent['name']

with open(registry_path) as f:
    registry = json.load(f)

if name in registry['agents'][target_system]:
    print(f"Agent {name} already exists in {target_system}")
    sys.exit(1)

# Install
registry['agents'][target_system][name] = {
    'model': agent['model'],
    'description': agent['description'],
    'system_prompt': agent['system_prompt'],
    'capabilities': agent.get('capabilities', []),
    'installed_from': agent_id,
    'installed_at': __import__('datetime').datetime.now(__import__('datetime').timezone.utc).isoformat()
}

with open(registry_path, 'w') as f:
    json.dump(registry, f, indent=2)

# Update download count
marketplace['agents'][agent_id]['downloads'] += 1
with open(marketplace_path, 'w') as f:
    json.dump(marketplace, f, indent=2)

print(f"✅ Installed {agent_id} to {target_system}")
PYEOF
}

# Run pipeline (sequential with data passing)
run_pipeline() {
    local session_id="${1:-$(uuidgen)}"
    shift
    local steps=("$@")  # Format: "agent:prompt_template"
    
    echo "🔧 Running pipeline (session: $session_id)"
    store_context "$session_id" "system" "pipeline" "type" "sequential"
    
    local context=""
    
    for step in "${steps[@]}"; do
        IFS=':' read -r agent prompt_template <<< "$step"
        
        # Render template with context
        local prompt="$prompt_template"
        if [[ -n "$context" ]]; then
            prompt="${prompt_template}\n\nContext from previous steps:\n$context"
        fi
        
        echo "  ➤ $agent"
        local output
        output=$(run_agent "$agent" "$prompt" "" "$session_id")
        local exit_code=$?
        
        if [ $exit_code -ne 0 ]; then
            echo "  ❌ Step failed: $agent"
            return 1
        fi
        
        context="$context\n\n--- $agent ---\n$output"
        store_context "$session_id" "system" "pipeline" "step_${agent}" "$output"
    done
    
    store_context "$session_id" "system" "pipeline" "final" "$context"
    echo "✅ Pipeline completed"
    echo "$context"
}

# Run map-reduce (parallel map, then reduce)
run_map_reduce() {
    local session_id="${1:-$(uuidgen)}"
    local mapper_agent="$2"
    local reducer_agent="$3"
    local items="${4:-}"  # JSON array or file path
    local prompt_template="$5"
    
    echo "🗺️  Running map-reduce (session: $session_id)"
    
    # Parse items
    local item_array=()
    if [[ -f "$items" ]]; then
        mapfile -t item_array < "$items"
    else
        # Try to parse as JSON array
        item_array=($(echo "$items" | python3 -c "import sys, json; print(' '.join(json.load(sys.stdin)))" 2>/dev/null || echo "$items"))
    fi
    
    if [ ${#item_array[@]} -eq 0 ]; then
        echo "No items to process"
        return 1
    fi
    
    # Map phase - parallel
    echo "  Map phase: ${#item_array[@]} items"
    local map_results=()
    
    for item in "${item_array[@]}"; do
        local map_prompt="${prompt_template}\n\nInput item: $item"
        local output=$(run_agent "$mapper_agent" "$map_prompt" "" "${session_id}_map")
        map_results+=("$item|$output")
    done
    
    # Reduce phase
    echo "  Reduce phase"
    local combined=$(printf '%s\n' "${map_results[@]}")
    local reduce_prompt="Reduce these mapped results:\n\n$combined\n\nOriginal template: $prompt_template"
    local final=$(run_agent "$reducer_agent" "$reduce_prompt" "" "$session_id")
    
    store_context "$session_id" "system" "mapreduce" "map_results" "$combined"
    store_context "$session_id" "system" "mapreduce" "reduce_result" "$final"
    
    echo "✅ Map-reduce completed"
    echo "$final"
}

# Run workflow from YAML file
run_workflow_file() {
    local workflow_file="$1"
    local session_id="${2:-$(uuidgen)}"
    local params="${3:-}"
    
    echo "📋 Running workflow from file: $workflow_file (session: $session_id)"
    
    python3 <<PYEOF
import yaml, os, sys, subprocess

workflow_file = os.path.expanduser('$workflow_file')
session_id = '$session_id'
params = '$params'

with open(workflow_file) as f:
    workflow = yaml.safe_load(f)

# Parse params
param_dict = {}
if params:
    for p in params.split(','):
        if '=' in p:
            k, v = p.split('=', 1)
            param_dict[k] = v

# Merge with defaults
for p in workflow.get('params', []):
    if p['name'] not in param_dict and 'default' in p:
        param_dict[p['name']] = p['default']

# Check required
for p in workflow.get('params', []):
    if p.get('required', False) and p['name'] not in param_dict:
        print(f"❌ Missing required param: {p['name']}")
        sys.exit(1)

context = param_dict.copy()
step_results = {}

# Build dependency graph
steps = {s['id']: s for s in workflow.get('steps', [])}
dependencies = {}
dependents = {}
for step in workflow.get('steps', []):
    sid = step['id']
    deps = step.get('depends_on', [])
    dependencies[sid] = deps
    for dep in deps:
        if dep not in dependents:
            dependents[dep] = []
        dependents[dep].append(sid)

def topological_sort():
    in_degree = {sid: len(deps) for sid, deps in dependencies.items()}
    queue = [sid for sid, deg in in_degree.items() if deg == 0]
    result = []
    
    while queue:
        sid = queue.pop(0)
        result.append(sid)
        for dep in dependents.get(sid, []):
            in_degree[dep] -= 1
            if in_degree[dep] == 0:
                queue.append(dep)
    
    if len(result) != len(steps):
        raise ValueError("Circular dependency detected")
    return result

execution_order = topological_sort()

def render_template(template, vars_dict):
    import re
    def replacer(match):
        key = match.group(1)
        return str(vars_dict.get(key, f'{{{{{key}}}}}'))
    return re.sub(r'\{\{(\w+)\}\}', replacer, template)

# Execute
for step_id in execution_order:
    step = steps[step_id]
    
    # Check dependencies
    dep_failed = any(dep in step_results and step_results[dep].get('code', 1) != 0 for dep in dependencies[step_id])
    if dep_failed:
        print(f"⏭️  Skipping {step_id}: dependency failed")
        continue
    
    # Check condition
    if 'when' in step:
        cond = step['when']
        for k, v in {**context, **step_results}.items():
            cond = cond.replace(f'{{{{{k}}}}}', str(v))
        try:
            if not eval(cond, {"__builtins__": {}}, {**context, **step_results}):
                print(f"⏭️  Skipping {step_id}: condition not met")
                continue
        except:
            continue
    
    prompt = render_template(step.get('prompt', ''), {**context, **step_results})
    agent_name = step.get('agent', '')
    
    print(f"🔄 Step: {step_id} ({agent_name})")
    
    # Run agent using the bash script
    engine_script = os.path.expanduser('~/freellmapi-system/scripts/unified-agent-engine-v2.sh')
    result = subprocess.run([
        'bash', engine_script, 'run', agent_name, prompt, '', session_id
    ], capture_output=True, text=True, timeout=300, cwd=os.path.dirname(os.path.abspath(engine_script)))
    
    if result.returncode == 0:
        stdout = result.stdout.strip()
        print(f"  ✅ {step_id} completed")
        step_results[step_id] = {'output': stdout, 'error': '', 'code': 0}
        if 'output' in step:
            # Store output in context for template rendering, not in step_results
            context[step['output']] = stdout
    else:
        print(f"  ❌ {step_id} failed: {result.stderr}")
        step_results[step_id] = {'output': '', 'error': result.stderr, 'code': 1}
        if not step.get('continue_on_error', False):
            break

print("✅ Workflow completed")
PYEOF
}

# Reactive stream processor
run_reactive_stream() {
    local session_id="${1:-$(uuidgen)}"
    local source_agent="$2"
    local processor_agent="$3"
    local sink_agent="$4"
    local window_size="${5:-10}"
    local window_type="${6:-tumbling}"  # tumbling, sliding
    
    echo "🌊 Running reactive stream (session: $session_id)"
    echo "  Source: $source_agent | Processor: $processor_agent | Sink: $sink_agent"
    echo "  Window: $window_type $window_size"
    
    store_context "$session_id" "system" "reactive" "config" "source=$source_agent,processor=$processor_agent,sink=$sink_agent,window=$window_type:$window_size"
    
    # This would connect to actual event sources in production
    # For now, simulate with a simple loop
    python3 <<PYEOF
import time, json, os, subprocess, sys

session_id = '$session_id'
source_agent = '$source_agent'
processor_agent = '$processor_agent'
sink_agent = '$sink_agent'
window_size = int('$window_size')
window_type = '$window_type'

print(f"Reactive stream started (simulated)")
print(f"In production, this would connect to Kafka, RabbitMQ, or file watchers")

# Simulate stream processing
buffer = []
for i in range(5):  # Simulate 5 events
    event = f"Event {i+1}: Sample data for processing"
    buffer.append(event)
    
    if len(buffer) >= window_size or (window_type == 'sliding' and len(buffer) > 0):
        # Process window
        window_data = '\n'.join(buffer)
        prompt = f"Process this window of events:\n{window_data}"
        
        # Run processor
        result = subprocess.run([
            sys.executable, '-c', f'''
from unified_agent_engine_v2 import run_agent
output = run_agent("{processor_agent}", """{prompt.replace('"', '\\"')}""", "", "{session_id}_proc")
print(output)
'''
        ], capture_output=True, text=True, timeout=60, cwd=os.path.dirname(os.path.abspath(__file__)))
        
        if result.returncode == 0:
            processed = result.stdout.strip()
            print(f"  Processed window: {processed[:100]}...")
            
            # Run sink
            sink_prompt = f"Store/output this processed result:\n{processed}"
            subprocess.run([
                sys.executable, '-c', f'''
from unified_agent_engine_v2 import run_agent
output = run_agent("{sink_agent}", """{sink_prompt.replace('"', '\\"')}""", "", "{session_id}_sink")
print(output)
'''
            ], capture_output=True, text=True, timeout=60, cwd=os.path.dirname(os.path.abspath(__file__)))
        
        if window_type == 'tumbling':
            buffer = []
        else:
            # Sliding: keep last window_size-1
            buffer = buffer[-(window_size-1):] if window_size > 1 else []
        
        time.sleep(0.5)

print("✅ Reactive stream simulation completed")
PYEOF
}

# GraphQL API server (using ariadne/fastapi)
start_graphql_server() {
    local port="${1:-4000}"
    local host="${2:-127.0.0.1}"
    
    echo "🚀 Starting GraphQL API server on $host:$port"
    
    python3 <<PYEOF
from ariadne import QueryType, MutationType, make_executable_schema, graphql_sync
from ariadne.asgi import GraphQL
from fastapi import FastAPI
import uvicorn
import sqlite3
import os
import json
from datetime import datetime

DB_PATH = os.path.expanduser('~/.freellmapi/cross_memory.db')
ENGINE_DIR = os.path.expanduser('~/freellmapi-system/openbot/Shared/engine')

type_defs = """
    type Agent {
        name: String!
        system: String!
        model: String!
        description: String!
        capabilities: [String!]!
    }
    
    type Session {
        id: String!
        createdAt: String!
        entries: Int!
    }
    
    type AgentResult {
        agent: String!
        output: String!
        exitCode: Int!
        duration: Float
    }
    
    type Query {
        agents(system: String): [Agent!]!
        agent(name: String!, system: String): Agent
        sessions(limit: Int): [Session!]!
        session(id: String!): String
        costEstimate(agent: String!, promptTokens: Int, outputTokens: Int): String
    }
    
    type Mutation {
        runAgent(agent: String!, prompt: String!, model: String, sessionId: String): AgentResult
        createAgent(name: String!, system: String!, model: String!, description: String!, systemPrompt: String!, capabilities: String): Agent
        publishAgent(name: String!, system: String!, version: String, tags: String): String
    }
"""

query = QueryType()
mutation = MutationType()

@query.field("agents")
def resolve_agents(_, info, system=None):
    import json
    with open(os.path.join(ENGINE_DIR, 'agent-registry.json')) as f:
        registry = json.load(f)
    
    results = []
    for sys_name, agents in registry['agents'].items():
        if system and sys_name != system:
            continue
        for name, info in agents.items():
            results.append({
                'name': name,
                'system': sys_name,
                'model': info.get('model', ''),
                'description': info.get('description', ''),
                'capabilities': info.get('capabilities', [])
            })
    return results

@query.field("agent")
def resolve_agent(_, info, name, system=None):
    import json
    with open(os.path.join(ENGINE_DIR, 'agent-registry.json')) as f:
        registry = json.load(f)
    
    for sys_name, agents in registry['agents'].items():
        if system and sys_name != system:
            continue
        if name in agents:
            info = agents[name]
            return {
                'name': name,
                'system': sys_name,
                'model': info.get('model', ''),
                'description': info.get('description', ''),
                'capabilities': info.get('capabilities', [])
            }
    return None

@query.field("sessions")
def resolve_sessions(_, info, limit=20):
    import sqlite3
    if not os.path.exists(DB_PATH):
        return []
    conn = sqlite3.connect(DB_PATH)
    cursor = conn.cursor()
    cursor.execute('''
        SELECT DISTINCT session_id, MIN(created_at) as started, COUNT(*) as entries 
        FROM context 
        GROUP BY session_id 
        ORDER BY started DESC 
        LIMIT ?
    ''', (limit,))
    rows = cursor.fetchall()
    conn.close()
    return [{'id': r[0], 'createdAt': r[1], 'entries': r[2]} for r in rows]

@query.field("session")
def resolve_session(_, info, id):
    import sqlite3
    if not os.path.exists(DB_PATH):
        return "Session not found"
    conn = sqlite3.connect(DB_PATH)
    cursor = conn.cursor()
    cursor.execute('''
        SELECT namespace, agent, key, value, type, created_at 
        FROM context 
        WHERE session_id=? 
        ORDER BY created_at
    ''', (id,))
    rows = cursor.fetchall()
    conn.close()
    if not rows:
        return "No data for session"
    output = []
    for ns, agent, key, value, ctype, created in rows:
        output.append(f"[{agent}] {key} ({ctype}): {value[:200]}")
    return '\n'.join(output)

@query.field("costEstimate")
def resolve_cost(_, info, agent, promptTokens=1000, outputTokens=2000):
    import json
    with open(os.path.join(ENGINE_DIR, 'agent-registry.json')) as f:
        registry = json.load(f)
    
    model = None
    for sys_name, agents in registry['agents'].items():
        if agent in agents:
            model = agents[agent]['model']
            break
    
    if not model:
        model = 'auto'
    
    costs = {
        'gpt-4.1': (0.015, 0.06),
        'gpt-4o': (0.005, 0.015),
        'gemini-3.8-flash': (0.0001, 0.0004),
        'glm-5.3': (0.0005, 0.001),
        'glm-5.3-flash': (0.0001, 0.0003),
        'freellmapi/qwen3-coder-30-a3b-instruct': (0.0002, 0.0006),
        'qwen3.8-27b': (0.0002, 0.0006),
        'auto': (0.001, 0.003),
    }
    
    in_cost, out_cost = costs.get(model, (0.001, 0.003))
    input_cost = (promptTokens / 1000) * in_cost
    output_cost = (outputTokens / 1000) * out_cost
    total = input_cost + output_cost
    
    return f"Agent: {agent}\nModel: {model}\nInput cost: \${input_cost:.6f}\nOutput cost: \${output_cost:.6f}\nTotal: \${total:.6f}"

@mutation.field("runAgent")
def resolve_run_agent(_, info, agent, prompt, model=None, sessionId=None):
    import uuid, subprocess, sys
    
    if not sessionId:
        sessionId = str(uuid.uuid4())
    
    # Run agent
    result = subprocess.run([
        sys.executable, '-c', f'''
from unified_agent_engine_v2 import run_agent
output = run_agent("{agent}", """{prompt.replace('"', '\\"')}""", "{model or ''}", "{sessionId}")
print(output)
'''
    ], capture_output=True, text=True, timeout=300, cwd=os.path.dirname(os.path.abspath(__file__)))
    
    return {
        'agent': agent,
        'output': result.stdout,
        'exitCode': result.returncode,
        'duration': 0
    }

@mutation.field("createAgent")
def resolve_create_agent(_, info, name, system, model, description, systemPrompt, capabilities=""):
    import json, os
    
    registry_path = os.path.join(ENGINE_DIR, 'agent-registry.json')
    with open(registry_path) as f:
        registry = json.load(f)
    
    if system not in registry['agents']:
        raise Exception(f"Invalid system: {system}")
    
    if name in registry['agents'][system]:
        raise Exception(f"Agent {name} already exists")
    
    caps_list = [c.strip() for c in capabilities.split(',') if c.strip()] if capabilities else []
    
    registry['agents'][system][name] = {
        'model': model,
        'description': description,
        'system_prompt': systemPrompt,
        'capabilities': caps_list,
        'created_at': datetime.now().isoformat(),
        'custom': True
    }
    
    with open(registry_path, 'w') as f:
        json.dump(registry, f, indent=2)
    
    return {
        'name': name,
        'system': system,
        'model': model,
        'description': description,
        'capabilities': caps_list
    }

@mutation.field("publishAgent")
def resolve_publish_agent(_, info, name, system, version="1.0.0", tags=""):
    import json, os, uuid
    from datetime import datetime, timezone
    
    registry_path = os.path.join(ENGINE_DIR, 'agent-registry.json')
    marketplace_path = os.path.join(ENGINE_DIR, 'marketplace.json')
    
    with open(registry_path) as f:
        registry = json.load(f)
    
    agent = None
    src_system = None
    for s in ['opencode', 'openbot']:
        if name in registry['agents'][s]:
            agent = registry['agents'][s][name]
            src_system = s
            break
    
    if not agent:
        raise Exception(f"Agent {name} not found")
    
    if os.path.exists(marketplace_path):
        with open(marketplace_path) as f:
            marketplace = json.load(f)
    else:
        marketplace = {'agents': {}, 'categories': {}}
    
    agent_id = f"{name}@{version}"
    marketplace['agents'][agent_id] = {
        'name': name,
        'system': src_system,
        'version': version,
        'model': agent.get('model'),
        'description': agent.get('description'),
        'system_prompt': agent.get('system_prompt'),
        'capabilities': agent.get('capabilities', []),
        'tags': [t.strip() for t in tags.split(',') if t.strip()],
        'author': 'local',
        'downloads': 0,
        'rating': 0,
        'published_at': datetime.now(timezone.utc).isoformat()
    }
    
    with open(marketplace_path, 'w') as f:
        json.dump(marketplace, f, indent=2)
    
    return f"Published {agent_id}"

schema = make_executable_schema(type_defs, query, mutation)
app = FastAPI()
app.add_route("/graphql", GraphQL(schema, debug=True))

if __name__ == "__main__":
    uvicorn.run(app, host='$host', port=$port)
PYEOF
}

usage() {
    cat <<EOF
Unified Agent Execution Engine v2

Usage: \$0 <command> [args]

Commands:
  init                    - Initialize agent registry
  list                    - List all available agents
  sessions                - List recent sessions
  get <system> <name>     - Get agent details
  run <agent> <prompt> [model] [session_id]  - Run any agent
  chain <session_id> <agent1:prompt1> <agent2:prompt2> ... - Run sequential chain
  parallel <session_id> <prompt> <agent1> <agent2> ... - Run parallel fan-out
  debate <session_id> <prompt> <synthesizer> <agent1> <agent2> ... - Run debate
  swarm <session_id> <prompt> [iterations] [agents_csv] [synthesizer] - Run swarm
  pipeline <session_id> <agent1:prompt1> <agent2:prompt2> ... - Run pipeline
  mapreduce <session_id> <mapper> <reducer> <items> <prompt> - Run map-reduce
  workflow <file> [session] [params] - Run workflow from YAML file
  reactive <session_id> <source> <processor> <sink> [window] [type] - Reactive stream
  session <session_id>    - Get session results
  cost <agent> [prompt_tokens] [output_tokens] - Estimate cost
  
  # Agent marketplace
  create-agent <name> <system> <model> <desc> <prompt> [caps] - Create custom agent
  publish-agent <name> <system> [version] [tags] - Publish to marketplace
  search-marketplace [query] [category] - Search marketplace
  install-agent <name@version> [system] - Install from marketplace
  
  # GraphQL API
  graphql [port] [host] - Start GraphQL server

Examples:
  \$0 init
  \$0 list
  \$0 sessions
  \$0 run coding "Write a REST API in Python"
  \$0 chain sess-123 researcher:"Find best practices" coder:"Implement" reviewer:"Review"
  \$0 parallel sess-123 "Analyze this code" analyst critic reviewer
  \$0 debate sess-123 "Best architecture?" synthesizer architect coder reviewer
  \$0 swarm sess-123 "Write tests" 3 "coder,reviewer,tester" synthesizer
  \$0 pipeline sess-123 coder:"Write function" reviewer:"Review it" tester:"Test it"
  \$0 mapreduce sess-123 coder reviewer "item1,item2,item3" "Process this item"
  \$0 workflow ./my-workflow.yaml sess-123 "spec=API,language=python"
  \$0 reactive sess-123 source_agent processor_agent sink_agent 10 tumbling
  \$0 session sess-123
  \$0 cost coding 2000 4000
  \$0 create-agent my_coder openbot freellmapi/auto "Custom coder" "You are a coder" "coding,testing"
  \$0 publish-agent my_coder openbot 1.0.0 "coding,python"
  \$0 search-marketplace "coding" "python"
  \$0 install-agent my_coder@1.0.0 openbot
  \$0 graphql 4000 127.0.0.1
EOF
}

# Only run main if script is executed directly (not sourced)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]] || [[ -z "${BASH_SOURCE[0]}" ]]; then
    case "${1:-}" in
        init) init_registry ;;
        list) list_agents ;;
        sessions) list_sessions ;;
        get) get_agent "$2" "$3" ;;
        run) run_agent "$2" "$3" "$4" "$5" ;;
        chain) run_chain "$2" "${@:3}" ;;
        parallel) run_parallel "$2" "$3" "${@:4}" ;;
        debate) run_debate "$2" "$3" "$4" "${@:5}" ;;
        swarm) run_swarm "$2" "$3" "${4:-3}" "${5:-coder,reviewer,tester}" "${6:-synthesizer}" ;;
        pipeline) run_pipeline "$2" "${@:3}" ;;
        mapreduce) run_map_reduce "$2" "$3" "$4" "$5" "$6" ;;
        workflow) run_workflow_file "$2" "${3:-}" "${4:-}" ;;
        reactive) run_reactive_stream "$2" "$3" "$4" "$5" "${6:-10}" "${7:-tumbling}" ;;
        session) get_session "$2" ;;
        cost) estimate_cost "$2" "${3:-1000}" "${4:-2000}" ;;
        create-agent) create_agent "$2" "$3" "$4" "$5" "$6" "${7:-}" ;;
        publish-agent) publish_agent "$2" "$3" "${4:-1.0.0}" "${5:-}" ;;
        search-marketplace) search_marketplace "${2:-}" "${3:-}" ;;
        install-agent) install_agent "$2" "${3:-openbot}" ;;
        graphql) start_graphql_server "${2:-4000}" "${3:-127.0.0.1}" ;;
        *) usage; exit 1 ;;
    esac
fi